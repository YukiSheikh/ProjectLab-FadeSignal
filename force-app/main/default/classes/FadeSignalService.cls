/**
 * FadeSignal: seller-facing service.
 * Runs WITH SHARING, so a seller (and the agent acting as that seller) only
 * sees accounts allowed by sharing rules and the role hierarchy.
 * Used by the Lightning components and the Agentforce actions.
 */
public with sharing class FadeSignalService {

    public class SignalView {
        @AuraEnabled public Id signalId;
        @AuraEnabled public Id accountId;
        @AuraEnabled public String accountName;
        @AuraEnabled public Decimal declinePct;
        @AuraEnabled public Decimal weeksDeclining;
        @AuraEnabled public Decimal revenueAtRisk;
        @AuraEnabled public String reason;
        @AuraEnabled public String status;
        @AuraEnabled public List<Decimal> trend;   // oldest to newest weekly volume
        @AuraEnabled public Decimal baseline;      // normal weekly volume
    }

    /** "Your accounts to call this week", ranked by revenue at risk. */
    @AuraEnabled(cacheable=false)
    public static List<SignalView> getOpenSignals(Integer maxRows) {
        Integer lim = (maxRows == null || maxRows <= 0) ? 25 : maxRows;
        List<Fade_Signal__c> sigs = [
            SELECT Id, Account__c, Account__r.Name, Decline_Pct__c, Weeks_Declining__c,
                   Revenue_At_Risk__c, Reason__c, Status__c
            FROM Fade_Signal__c
            WHERE Status__c IN ('New', 'Contacted')
            WITH USER_MODE
            ORDER BY Revenue_At_Risk__c DESC NULLS LAST
            LIMIT :lim
        ];
        Set<Id> accIds = new Set<Id>();
        for (Fade_Signal__c s : sigs) accIds.add(s.Account__c);
        Map<Id, List<Decimal>> trends = trendsFor(accIds);

        List<SignalView> out = new List<SignalView>();
        for (Fade_Signal__c s : sigs) {
            out.add(toView(s, trends.get(s.Account__c)));
        }
        return out;
    }

    /** Trend and open signal for one account (Account page card). */
    @AuraEnabled(cacheable=false)
    public static SignalView getAccountView(Id accountId) {
        Map<Id, List<Decimal>> trends = trendsFor(new Set<Id>{ accountId });
        List<Fade_Signal__c> sigs = [
            SELECT Id, Account__c, Account__r.Name, Decline_Pct__c, Weeks_Declining__c,
                   Revenue_At_Risk__c, Reason__c, Status__c
            FROM Fade_Signal__c
            WHERE Account__c = :accountId AND Status__c IN ('New', 'Contacted')
            WITH USER_MODE
            ORDER BY CreatedDate DESC LIMIT 1
        ];
        if (!sigs.isEmpty()) return toView(sigs[0], trends.get(accountId));
        SignalView v = new SignalView();
        v.accountId = accountId;
        v.trend = trends.get(accountId);
        v.baseline = baselineOf(v.trend);
        return v;
    }

    @AuraEnabled
    public static void setStatus(Id signalId, String status) {
        Fade_Signal__c s = new Fade_Signal__c(Id = signalId, Status__c = status);
        if (status == 'Contacted') {
            Fade_Signal__c cur = [SELECT Contacted_On__c FROM Fade_Signal__c WHERE Id = :signalId WITH USER_MODE];
            if (cur.Contacted_On__c == null) s.Contacted_On__c = Date.today();
        }
        Database.update(s, AccessLevel.USER_MODE);
    }

    // ---------- Agentforce action ----------

    public class BriefRequest {
        @InvocableVariable(label='Account ID' description='The account to brief the seller on' required=true)
        public Id accountId;
    }
    public class BriefResult {
        @InvocableVariable(label='Brief' description='Facts about the account decline, recent cases, open opportunities and last touch')
        public String brief;
    }

    @InvocableMethod(
        label='Get Account Decline Brief'
        description='Returns grounded facts for a seller about why an account is declining: order volume trend vs. normal, revenue at risk, open service cases, open opportunities and the last logged touch. Only returns data the running user can see.'
        category='FadeSignal')
    public static List<BriefResult> getBrief(List<BriefRequest> requests) {
        List<BriefResult> results = new List<BriefResult>();
        for (BriefRequest r : requests) {
            BriefResult res = new BriefResult();
            res.brief = buildBrief(r.accountId);
            results.add(res);
        }
        return results;
    }

    @AuraEnabled(cacheable=false)
    public static String buildBrief(Id accountId) {
        List<Account> accs = [SELECT Id, Name, Owner.Name FROM Account WHERE Id = :accountId WITH USER_MODE];
        if (accs.isEmpty()) return 'No access to this account, or it does not exist.';
        Account a = accs[0];
        List<String> lines = new List<String>{ 'Account: ' + a.Name + ' (seller who owns this account: ' + a.Owner.Name + ')' };

        SignalView v = getAccountView(accountId);
        if (v.signalId != null) {
            lines.add('Fade signal: ' + v.reason);
        } else {
            lines.add('No open fade signal.');
        }
        if (v.trend != null && !v.trend.isEmpty()) {
            List<String> last = new List<String>();
            Integer n = v.trend.size();
            for (Integer i = Math.max(0, n - 6); i < n; i++) last.add(String.valueOf(v.trend[i].setScale(0)));
            lines.add('Weekly orders, last 6 weeks (oldest first): ' + String.join(last, ', ')
                + '. Normal level: about ' + (v.baseline == null ? '?' : String.valueOf(v.baseline.setScale(0))) + ' a week.');
        }

        List<Case> cases = [
            SELECT CaseNumber, Subject, Status, CreatedDate FROM Case
            WHERE AccountId = :accountId AND IsClosed = false
            WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 3
        ];
        if (cases.isEmpty()) lines.add('Open service cases: none.');
        for (Case c : cases) {
            lines.add('Open case ' + c.CaseNumber + ': ' + c.Subject + ' (' + c.Status + ', opened ' + c.CreatedDate.date().format() + ')');
        }

        List<Opportunity> opps = [
            SELECT Name, StageName, Amount, CloseDate FROM Opportunity
            WHERE AccountId = :accountId AND IsClosed = false
            WITH USER_MODE ORDER BY Amount DESC NULLS LAST LIMIT 3
        ];
        if (opps.isEmpty()) lines.add('Open opportunities: none.');
        for (Opportunity o : opps) {
            lines.add('Open opportunity: ' + o.Name + ', ' + o.StageName
                + (o.Amount == null ? '' : ', $' + o.Amount.setScale(0).format()) + ', closes ' + o.CloseDate.format());
        }

        List<Task> touches = [
            SELECT Subject, ActivityDate, Status FROM Task
            WHERE WhatId = :accountId AND Status = 'Completed'
            WITH USER_MODE ORDER BY ActivityDate DESC NULLS LAST LIMIT 1
        ];
        lines.add(touches.isEmpty()
            ? 'Last logged seller touch: none on record.'
            : 'Last logged seller touch: ' + touches[0].Subject
                + (touches[0].ActivityDate == null ? '' : ' on ' + touches[0].ActivityDate.format()));
        return String.join(lines, '\n');
    }

    // ---------- helpers ----------

    private static Map<Id, List<Decimal>> trendsFor(Set<Id> accIds) {
        Map<Id, List<Decimal>> out = new Map<Id, List<Decimal>>();
        for (Id i : accIds) out.put(i, new List<Decimal>());
        for (Order_Summary__c w : [
            SELECT Account__c, Week_Start__c, Volume__c FROM Order_Summary__c
            WHERE Account__c IN :accIds
            WITH USER_MODE
            ORDER BY Account__c, Week_Start__c ASC
        ]) {
            out.get(w.Account__c).add(w.Volume__c == null ? 0 : w.Volume__c);
        }
        return out;
    }

    public static Decimal baselineOf(List<Decimal> trend) {
        // Normal = average of the 13 weeks before the latest 3.
        if (trend == null || trend.size() < 16) return null;
        Integer n = trend.size();
        Decimal sum = 0;
        for (Integer i = n - 16; i < n - 3; i++) sum += trend[i];
        return sum / 13;
    }

    private static SignalView toView(Fade_Signal__c s, List<Decimal> trend) {
        SignalView v = new SignalView();
        v.signalId = s.Id;
        v.accountId = s.Account__c;
        v.accountName = s.Account__r.Name;
        v.declinePct = s.Decline_Pct__c;
        v.weeksDeclining = s.Weeks_Declining__c;
        v.revenueAtRisk = s.Revenue_At_Risk__c;
        v.reason = s.Reason__c;
        v.status = s.Status__c;
        v.trend = trend;
        v.baseline = baselineOf(trend);
        return v;
    }
}
