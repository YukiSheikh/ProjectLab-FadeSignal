@IsTest
private class FadeSignalShowcaseTests {

    private static Account make(String name, String accountNumber, Integer recent) {
        Account a = new Account(Name = name, AccountNumber = accountNumber);
        insert a;
        List<Order_Summary__c> rows = new List<Order_Summary__c>();
        Date start = Date.today().toStartOfWeek().addDays(-7 * 16);
        for (Integer i = 0; i < 16; i++) {
            Integer v = i >= 13 ? recent : 100;
            rows.add(new Order_Summary__c(Account__c = a.Id, Week_Start__c = start.addDays(7 * i), Volume__c = v, Revenue__c = v * 10));
        }
        insert rows;
        return a;
    }

    @TestSetup
    static void setup() {
        Account fading = make('Sample Fading', 'FS-DEMO-91', 60);
        Account steady = make('Sample Steady', 'FS-DEMO-92', 100);
        Account hidden = make('Private Customer', 'REAL-1', 50);
        FadeDetector.evaluate(new Set<Id>{ fading.Id, steady.Id, hidden.Id });
        insert new Case(AccountId = fading.Id, Subject = 'Late delivery', Status = 'New', Origin = 'Phone');
        insert new Opportunity(AccountId = fading.Id, Name = 'Renewal', StageName = 'Prospecting', CloseDate = Date.today().addDays(30));
    }

    @IsTest
    static void showsOnlySampleAccounts() {
        FadeSignalShowcase.Showcase s = FadeSignalShowcase.getShowcase();
        System.assertEquals(2, s.accounts.size(), 'Accounts outside the sample set must never appear');
        System.assertEquals('Sample Fading', s.accounts[0].name, 'Flagged accounts come first');
        System.assertEquals(40.0, s.accounts[0].declinePct);
        System.assertEquals(16, s.accounts[0].trend.size());
        System.assertEquals(100, s.accounts[0].baseline);
        System.assertEquals(2, s.accounts[0].context.size());
        System.assertEquals(false, s.accounts[1].flagged);
        System.assertEquals(1, s.scorecard.openSignals, 'Scorecard must exclude other accounts');
        System.assertEquals('New', s.accounts[0].status);
        System.assertEquals(0, s.accounts[0].daysSinceDetected);
        System.assert(s.accounts[0].taskSubject.startsWith('FadeSignal: Sample Fading'), 'The Flow task is shown');
        System.assertEquals(Date.today().addDays(3), s.accounts[0].taskDue);
    }

    @IsTest
    static void sampleDataDoesNotAge() {
        Fade_Signal__c sig = [SELECT Id FROM Fade_Signal__c WHERE Account__r.Name = 'Sample Fading'];
        sig.Detected_On__c = Date.today().addDays(-60);
        update sig;
        FadeSignalShowcase.Showcase s = FadeSignalShowcase.getShowcase();
        System.assertEquals(Date.today().addDays(-60), s.asOf);
        System.assertEquals(0, s.scorecard.dueForTouch, 'A new sample signal must not become overdue');
    }

    @IsTest
    static void showsContactedSignals() {
        Fade_Signal__c sig = [SELECT Id FROM Fade_Signal__c WHERE Account__r.Name = 'Sample Fading'];
        FadeSignalService.setStatus(sig.Id, 'Contacted');
        FadeSignalShowcase.Showcase s = FadeSignalShowcase.getShowcase();
        System.assertEquals('Contacted', s.accounts[0].status);
        System.assertEquals(0, s.accounts[0].daysToContact);
    }

    @IsTest
    static void worksForUserWithNoObjectAccess() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Minimum Access - Salesforce'];
        User u = new User(ProfileId = p.Id, LastName = 'Visitor', Alias = 'visitor', Email = 'visitor@example.com',
            Username = 'visitor' + Crypto.getRandomInteger() + '@fadesignal.example.com', TimeZoneSidKey = 'America/Chicago',
            LocaleSidKey = 'en_US', LanguageLocaleKey = 'en_US', EmailEncodingKey = 'UTF-8');
        System.runAs(u) {
            System.assertEquals(false, Schema.sObjectType.Fade_Signal__c.isAccessible());
            System.assertEquals(2, FadeSignalShowcase.getShowcase().accounts.size());
        }
    }
}
