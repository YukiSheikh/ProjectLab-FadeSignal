/**
 * Read-only data for the public portfolio site.
 *
 * Site visitors are not signed in and get NO object or field access. This class is
 * the only thing they can call. It runs without sharing on purpose, and is safe because:
 *   - it takes no input, so a visitor cannot ask for anything else
 *   - it only reads sample accounts (AccountNumber starts with FS-DEMO-)
 *   - it returns display values only: no record IDs, owners or contacts
 *   - it never writes
 */
public without sharing class FadeSignalShowcase {

    private static final String DEMO_FILTER = 'FS-DEMO-%';

    public class AccountView {
        @AuraEnabled public String name;
        @AuraEnabled public Boolean flagged = false;
        @AuraEnabled public Decimal declinePct;
        @AuraEnabled public Decimal weeksDeclining;
        @AuraEnabled public Decimal revenueAtRisk;
        @AuraEnabled public List<Decimal> trend = new List<Decimal>(); // oldest to newest
        @AuraEnabled public Decimal baseline;
        @AuraEnabled public List<String> context = new List<String>(); // service cases, open deals
        @AuraEnabled public String status;
        @AuraEnabled public Integer daysSinceDetected;
        @AuraEnabled public Integer daysToContact;  // null until contacted
        @AuraEnabled public String taskSubject;     // the task the Flow gave the seller
        @AuraEnabled public String taskPriority;
        @AuraEnabled public Date taskDue;
    }
    public class Showcase {
        @AuraEnabled public Date asOf;              // the day the newest sample signal was found
        @AuraEnabled public FadeScorecardService.Scorecard scorecard;
        @AuraEnabled public List<AccountView> accounts = new List<AccountView>(); // flagged first
    }

    @AuraEnabled(cacheable=true)
    public static Showcase getShowcase() {
        Showcase result = new Showcase();
        Map<Id, AccountView> views = new Map<Id, AccountView>();
        for (Account a : [
            SELECT Name FROM Account WHERE AccountNumber LIKE :DEMO_FILTER
            WITH SYSTEM_MODE ORDER BY Name LIMIT 50
        ]) {
            AccountView v = new AccountView();
            v.name = a.Name;
            views.put(a.Id, v);
        }

        for (Order_Summary__c w : [
            SELECT Account__c, Volume__c FROM Order_Summary__c
            WHERE Account__c IN :views.keySet() WITH SYSTEM_MODE ORDER BY Week_Start__c ASC LIMIT 2000
        ]) {
            views.get(w.Account__c).trend.add(w.Volume__c == null ? 0 : w.Volume__c);
        }
        for (Case c : [
            SELECT AccountId, Subject FROM Case
            WHERE AccountId IN :views.keySet() AND IsClosed = false WITH SYSTEM_MODE LIMIT 100
        ]) {
            views.get(c.AccountId).context.add('Open service case: ' + c.Subject);
        }
        for (Opportunity o : [
            SELECT AccountId, Name, StageName FROM Opportunity
            WHERE AccountId IN :views.keySet() AND IsClosed = false WITH SYSTEM_MODE LIMIT 100
        ]) {
            views.get(o.AccountId).context.add('Open deal: ' + o.Name + ' (' + o.StageName + ')');
        }

        List<Fade_Signal__c> signals = [
            SELECT Account__c, Status__c, Decline_Pct__c, Weeks_Declining__c, Revenue_At_Risk__c,
                   Detected_On__c, Contacted_On__c
            FROM Fade_Signal__c WHERE Account__c IN :views.keySet()
            WITH SYSTEM_MODE ORDER BY Revenue_At_Risk__c DESC NULLS LAST LIMIT 500
        ];
        result.asOf = Date.today();
        Date newest;
        for (Fade_Signal__c s : signals) {
            if (s.Detected_On__c != null && (newest == null || s.Detected_On__c > newest)) newest = s.Detected_On__c;
        }
        if (newest != null) result.asOf = newest;
        result.scorecard = FadeScorecardService.compute(signals, result.asOf);
        for (Fade_Signal__c s : signals) {
            AccountView v = views.get(s.Account__c);
            if (v.flagged || (s.Status__c != 'New' && s.Status__c != 'Contacted')) continue;
            v.flagged = true;
            v.declinePct = s.Decline_Pct__c;
            v.weeksDeclining = s.Weeks_Declining__c;
            v.revenueAtRisk = s.Revenue_At_Risk__c;
            v.status = s.Status__c;
            if (s.Detected_On__c != null) {
                v.daysSinceDetected = s.Detected_On__c.daysBetween(result.asOf);
                if (s.Contacted_On__c != null) v.daysToContact = s.Detected_On__c.daysBetween(s.Contacted_On__c);
            }
            result.accounts.add(v);
        }
        for (Task t : [
            SELECT WhatId, Subject, Priority, ActivityDate FROM Task
            WHERE WhatId IN :views.keySet() AND IsClosed = false AND Subject LIKE 'FadeSignal:%'
            WITH SYSTEM_MODE ORDER BY CreatedDate ASC LIMIT 200
        ]) {
            AccountView v = views.get(t.WhatId);
            v.taskSubject = t.Subject;
            v.taskPriority = t.Priority;
            v.taskDue = t.ActivityDate;
        }
        for (AccountView v : views.values()) {
            v.baseline = FadeSignalService.baselineOf(v.trend);
            if (!v.flagged) result.accounts.add(v);
        }
        return result;
    }
}
