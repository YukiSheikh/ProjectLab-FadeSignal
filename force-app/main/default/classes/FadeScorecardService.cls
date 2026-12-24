/**
 * Pilot scorecard metrics, computed live from Fade_Signal__c.
 * Runs with sharing, so a seller or manager sees the numbers for the accounts they can see.
 */
public with sharing class FadeScorecardService {

    public class Scorecard {
        @AuraEnabled public Integer openSignals = 0;
        @AuraEnabled public Decimal openRevenueAtRisk = 0;
        @AuraEnabled public Integer totalSignals = 0;
        @AuraEnabled public Integer dueForTouch = 0;        // contacted, or detected 7+ days ago
        @AuraEnabled public Integer touchedWithin7 = 0;
        @AuraEnabled public Decimal touchedWithin7Pct;      // null until there is something to measure
        @AuraEnabled public Decimal avgDaysToTouch;
        @AuraEnabled public Integer stabilized = 0;
        @AuraEnabled public Decimal revenueKept = 0;        // annual revenue at risk on stabilized accounts
        @AuraEnabled public Integer dismissed = 0;
        @AuraEnabled public Integer awaitingTouch = 0;      // open and not contacted yet
    }

    @AuraEnabled(cacheable=false)
    public static Scorecard getScorecard() {
        return compute([
            SELECT Status__c, Detected_On__c, Contacted_On__c, Revenue_At_Risk__c
            FROM Fade_Signal__c WITH USER_MODE LIMIT 50000
        ]);
    }

    /** The metric math, shared with the public showcase. */
    public static Scorecard compute(List<Fade_Signal__c> signals) {
        return compute(signals, Date.today());
    }

    /** Same math as of a given day, so the public sample data does not age. */
    public static Scorecard compute(List<Fade_Signal__c> signals, Date asOf) {
        Scorecard sc = new Scorecard();
        Integer daysSum = 0, touched = 0;
        for (Fade_Signal__c s : signals) {
            sc.totalSignals++;
            Decimal risk = s.Revenue_At_Risk__c == null ? 0 : s.Revenue_At_Risk__c;
            if (s.Status__c == 'New' || s.Status__c == 'Contacted') {
                sc.openSignals++;
                sc.openRevenueAtRisk += risk;
            }
            if (s.Status__c == 'New') sc.awaitingTouch++;
            if (s.Status__c == 'Stabilized') { sc.stabilized++; sc.revenueKept += risk; }
            if (s.Status__c == 'Dismissed') { sc.dismissed++; continue; }

            Boolean due = s.Contacted_On__c != null
                || (s.Detected_On__c != null && s.Detected_On__c.daysBetween(asOf) >= 7);
            if (!due) continue;
            sc.dueForTouch++;
            if (s.Contacted_On__c != null && s.Detected_On__c != null) {
                Integer d = s.Detected_On__c.daysBetween(s.Contacted_On__c);
                daysSum += d;
                touched++;
                if (d <= 7) sc.touchedWithin7++;
            }
        }
        if (sc.dueForTouch > 0) {
            sc.touchedWithin7Pct = (100.0 * sc.touchedWithin7 / sc.dueForTouch).setScale(0);
        }
        if (touched > 0) sc.avgDaysToTouch = (Decimal.valueOf(daysSum) / touched).setScale(1);
        return sc;
    }
}
