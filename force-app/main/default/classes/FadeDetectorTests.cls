@IsTest
private class FadeDetectorTests {

    private static Account makeAccount(String name, List<Integer> volumes) {
        Account a = new Account(Name = name);
        insert a;
        List<Order_Summary__c> rows = new List<Order_Summary__c>();
        Date start = Date.today().toStartOfWeek().addDays(-7 * volumes.size());
        for (Integer i = 0; i < volumes.size(); i++) {
            rows.add(new Order_Summary__c(Account__c = a.Id, Week_Start__c = start.addDays(7 * i),
                Volume__c = volumes[i], Revenue__c = volumes[i] * 25));
        }
        insert rows;
        return a;
    }

    @IsTest
    static void flagsSustainedDeclineOnly() {
        // 13 normal weeks at 100, then 3 weeks at 70 (30% down) -> flagged
        Account declining = makeAccount('Declining Co', new List<Integer>{100,100,100,100,100,100,100,100,100,100,100,100,100,70,70,70});
        // Only 2 weeks down -> not flagged
        Account dip = makeAccount('Dip Co', new List<Integer>{100,100,100,100,100,100,100,100,100,100,100,100,100,100,70,70});
        Account steady = makeAccount('Steady Co', new List<Integer>{100,100,100,100,100,100,100,100,100,100,100,100,100,100,100,100});

        Test.startTest();
        Database.executeBatch(new FadeDetector());
        Test.stopTest();

        List<Fade_Signal__c> sigs = [SELECT Account__c, Decline_Pct__c, Weeks_Declining__c, Revenue_At_Risk__c FROM Fade_Signal__c];
        System.assertEquals(1, sigs.size(), 'Only the sustained decline should be flagged');
        System.assertEquals(declining.Id, sigs[0].Account__c);
        System.assertEquals(30.0, sigs[0].Decline_Pct__c);
        System.assertEquals(3, sigs[0].Weeks_Declining__c);
        System.assertEquals(39000, sigs[0].Revenue_At_Risk__c); // (2500-1750)*52

        // Re-running updates the open signal instead of duplicating it
        FadeDetector.evaluate(new Set<Id>{ declining.Id, dip.Id, steady.Id });
        System.assertEquals(1, [SELECT COUNT() FROM Fade_Signal__c]);
    }

    @IsTest
    static void serviceAndBrief() {
        Account a = makeAccount('Brief Co', new List<Integer>{100,100,100,100,100,100,100,100,100,100,100,100,100,60,60,60});
        FadeDetector.evaluate(new Set<Id>{ a.Id });
        insert new Case(AccountId = a.Id, Subject = 'Late deliveries', Status = 'New', Origin = 'Phone');

        List<FadeSignalService.SignalView> open = FadeSignalService.getOpenSignals(10);
        System.assertEquals(1, open.size());
        System.assertEquals(16, open[0].trend.size());
        System.assertEquals(100, open[0].baseline);

        FadeSignalService.BriefRequest req = new FadeSignalService.BriefRequest();
        req.accountId = a.Id;
        String brief = FadeSignalService.getBrief(new List<FadeSignalService.BriefRequest>{ req })[0].brief;
        System.assert(brief.contains('Brief Co'));
        System.assert(brief.contains('Late deliveries'));

        FadeSignalService.setStatus(open[0].signalId, 'Contacted');
        System.assertEquals('Contacted', [SELECT Status__c FROM Fade_Signal__c LIMIT 1].Status__c);
        System.assertNotEquals(null, FadeSignalService.getAccountView(a.Id).signalId);

        String cron = '0 0 2 * * ?';
        System.schedule('FadeSignal test', cron, new FadeDetector());
    }
}
