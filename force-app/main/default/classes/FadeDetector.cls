/**
 * FadeSignal: nightly detection job.
 * Compares each account's last weeks of order volume (Order_Summary__c)
 * with its normal level (the 13 weeks before that). An account that stays
 * 20%+ below normal for 3+ weeks in a row gets a Fade_Signal__c.
 * A record-triggered Flow then creates a task for the account owner.
 *
 * Runs as a system job so it sees every account. Seller-facing code
 * (FadeSignalService) runs with sharing.
 */
public without sharing class FadeDetector implements Database.Batchable<SObject>, Schedulable {

    public static final Decimal DECLINE_THRESHOLD = 0.20; // 20% below normal
    public static final Integer MIN_WEEKS = 3;            // for 3+ weeks in a row
    public static final Integer BASELINE_WEEKS = 13;      // "normal" = 13-week average
    public static final Integer HISTORY_WEEKS = 16;

    // Schedule nightly: System.schedule('FadeSignal nightly', '0 0 2 * * ?', new FadeDetector());
    public void execute(SchedulableContext sc) {
        Database.executeBatch(new FadeDetector(), 200);
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id FROM Account
            WHERE Id IN (SELECT Account__c FROM Order_Summary__c)
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Account> scope) {
        evaluate(new Map<Id, Account>(scope).keySet());
    }

    public void finish(Database.BatchableContext bc) {}

    /** Detection logic, callable directly (used by the demo data script and tests). */
    public static Integer evaluate(Set<Id> accountIds) {
        Map<Id, List<Order_Summary__c>> weeksByAccount = new Map<Id, List<Order_Summary__c>>();
        for (Account a : [
            SELECT Id,
                (SELECT Week_Start__c, Volume__c, Revenue__c
                 FROM Order_Summaries__r
                 ORDER BY Week_Start__c DESC
                 LIMIT :HISTORY_WEEKS)
            FROM Account WHERE Id IN :accountIds
        ]) {
            weeksByAccount.put(a.Id, a.Order_Summaries__r);
        }

        Map<Id, Fade_Signal__c> openSignals = new Map<Id, Fade_Signal__c>();
        for (Fade_Signal__c s : [
            SELECT Id, Account__c FROM Fade_Signal__c
            WHERE Account__c IN :accountIds AND Status__c IN ('New', 'Contacted')
        ]) {
            openSignals.put(s.Account__c, s);
        }

        List<Fade_Signal__c> toInsert = new List<Fade_Signal__c>();
        List<Fade_Signal__c> toUpdate = new List<Fade_Signal__c>();

        for (Id accId : weeksByAccount.keySet()) {
            List<Order_Summary__c> weeks = weeksByAccount.get(accId); // newest first
            if (weeks.size() < HISTORY_WEEKS) continue;

            Decimal baseVol = 0, baseRev = 0;
            for (Integer i = MIN_WEEKS; i < MIN_WEEKS + BASELINE_WEEKS; i++) {
                baseVol += nz(weeks[i].Volume__c);
                baseRev += nz(weeks[i].Revenue__c);
            }
            baseVol = baseVol / BASELINE_WEEKS;
            baseRev = baseRev / BASELINE_WEEKS;
            if (baseVol <= 0) continue;

            // Consecutive weeks (from the newest) at 20%+ below normal.
            Integer weeksDown = 0;
            for (Order_Summary__c w : weeks) {
                if (nz(w.Volume__c) <= baseVol * (1 - DECLINE_THRESHOLD)) weeksDown++;
                else break;
            }
            if (weeksDown < MIN_WEEKS) continue;

            Decimal recentVol = 0, recentRev = 0;
            for (Integer i = 0; i < MIN_WEEKS; i++) {
                recentVol += nz(weeks[i].Volume__c);
                recentRev += nz(weeks[i].Revenue__c);
            }
            recentVol = recentVol / MIN_WEEKS;
            recentRev = recentRev / MIN_WEEKS;
            Decimal pct = ((1 - recentVol / baseVol) * 100).setScale(1);
            Decimal atRisk = ((baseRev - recentRev) * 52).setScale(0);

            Fade_Signal__c sig = new Fade_Signal__c(
                Decline_Pct__c = pct,
                Weeks_Declining__c = weeksDown,
                Baseline_Weekly_Revenue__c = baseRev.setScale(2),
                Recent_Weekly_Revenue__c = recentRev.setScale(2),
                Revenue_At_Risk__c = atRisk,
                Detected_On__c = Date.today(),
                Reason__c = 'Volume down ' + pct.setScale(0) + '% vs. its 13-week normal for '
                    + weeksDown + ' weeks in a row (about $' + atRisk.format() + ' a year at risk).'
            );
            if (openSignals.containsKey(accId)) {
                sig.Id = openSignals.get(accId).Id;
                toUpdate.add(sig);
            } else {
                sig.Account__c = accId;
                sig.Status__c = 'New';
                toInsert.add(sig);
            }
        }
        insert toInsert;
        update toUpdate;
        return toInsert.size() + toUpdate.size();
    }

    private static Decimal nz(Decimal d) { return d == null ? 0 : d; }
}
