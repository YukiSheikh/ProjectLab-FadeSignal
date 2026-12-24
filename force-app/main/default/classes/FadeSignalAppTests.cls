@IsTest
private class FadeSignalAppTests {

    @TestSetup
    static void setup() {
        Account a = new Account(Name = 'Alder Test Builders');
        insert a;
        List<Order_Summary__c> rows = new List<Order_Summary__c>();
        Date start = Date.today().toStartOfWeek().addDays(-7 * 16);
        for (Integer i = 0; i < 16; i++) {
            Integer v = i >= 13 ? 60 : 100;
            rows.add(new Order_Summary__c(Account__c = a.Id, Week_Start__c = start.addDays(7 * i), Volume__c = v, Revenue__c = v * 30));
        }
        insert rows;
        FadeDetector.evaluate(new Set<Id>{ a.Id });
        insert new Fade_Signal__c(Account__c = a.Id, Status__c = 'Stabilized', Detected_On__c = Date.today().addDays(-30),
            Contacted_On__c = Date.today().addDays(-27), Revenue_At_Risk__c = 100000);
        insert new Fade_Signal__c(Account__c = a.Id, Status__c = 'Dismissed', Detected_On__c = Date.today().addDays(-20));
    }

    @IsTest
    static void scorecard() {
        FadeScorecardService.Scorecard sc = FadeScorecardService.getScorecard();
        System.assertEquals(3, sc.totalSignals);
        System.assertEquals(1, sc.openSignals);
        System.assertEquals(1, sc.stabilized);
        System.assertEquals(1, sc.dismissed);
        System.assertEquals(100000, sc.revenueKept);
        System.assertEquals(1, sc.touchedWithin7);
        System.assertEquals(3.0, sc.avgDaysToTouch);
    }

    @IsTest
    static void contactedSetsDate() {
        Fade_Signal__c s = [SELECT Id FROM Fade_Signal__c WHERE Status__c = 'New' LIMIT 1];
        FadeSignalService.setStatus(s.Id, 'Contacted');
        System.assertEquals(Date.today(), [SELECT Contacted_On__c FROM Fade_Signal__c WHERE Id = :s.Id].Contacted_On__c);
    }

    @IsTest
    static void agentActions() {
        GetAccountBriefAction.Request r = new GetAccountBriefAction.Request();
        r.accountName = 'Alder Test';
        String brief = GetAccountBriefAction.run(new List<GetAccountBriefAction.Request>{ r })[0].brief;
        System.assert(brief.contains('Alder Test Builders'), brief);

        GetAccountBriefAction.Request missing = new GetAccountBriefAction.Request();
        missing.accountName = 'Nobody Here';
        System.assert(GetAccountBriefAction.run(new List<GetAccountBriefAction.Request>{ missing })[0].brief.startsWith('I could not find'));

        ListFadingAccountsAction.Request l = new ListFadingAccountsAction.Request();
        l.maxAccounts = 3;
        String list1 = ListFadingAccountsAction.run(new List<ListFadingAccountsAction.Request>{ l })[0].accounts;
        System.assert(list1.startsWith('1. Alder Test Builders'), list1);
    }
}
