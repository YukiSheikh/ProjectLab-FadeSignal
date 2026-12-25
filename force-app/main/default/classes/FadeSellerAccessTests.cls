/** A seller who has only this app's access: what works, and what stays out of reach. */
@IsTest
private class FadeSellerAccessTests {
    static User seller() {
        User u = new User(FirstName = 'Sam', LastName = 'Seller', Username = 'seller' + Crypto.getRandomInteger() + '@example.test',
            Email = 'nobody@example.com', Alias = 'seller', ProfileId = [SELECT Id FROM Profile WHERE Name = 'Minimum Access - Salesforce'].Id,
            UserRoleId = [SELECT Id FROM UserRole WHERE DeveloperName = 'FadeSignal_Seller'].Id,
            TimeZoneSidKey = 'America/Chicago', LocaleSidKey = 'en_US', EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US');
        insert u;
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'FadeSignal_User'].Id);
        return u;
    }

    @IsTest
    static void aSellerGetsTheirOwnAccountsOnly() {
        User s;
        System.runAs(new User(Id = UserInfo.getUserId())) { s = seller(); }
        Account mine = new Account(Name = 'Willow Test Supply', OwnerId = s.Id);
        Account outside = new Account(Name = 'Outside Test Family');
        insert new List<Account>{ mine, outside };
        insert new Order_Summary__c(Account__c = mine.Id, Week_Start__c = Date.today(), Volume__c = 10, Revenue__c = 100);
        insert new Case(AccountId = mine.Id, Subject = 'Late delivery', Status = 'New');
        insert new Opportunity(AccountId = mine.Id, Name = 'Renewal', StageName = 'Prospecting', CloseDate = Date.today().addDays(30), Amount = 5000);
        System.runAs(s) {
            System.assert(ask('Willow').contains('Renewal'), ask('Willow'));
            System.assert(ask('Outside Test Family').contains('could not find'), ask('Outside'));
            System.assertEquals(0, [SELECT COUNT() FROM Account WHERE Name = 'Outside Test Family']);
            System.assertEquals(false, FeatureManagement.checkPermission('DC_Manage'));
        }
    }

    /** Being in another app is refused by the account lookup too, even for someone who can see the record. */
    @IsTest
    static void theLookupSkipsAccountsFromOtherApps() {
        Account outside = new Account(Name = 'Outside Test Family');
        insert outside;
        System.assert(ask('Outside Test Family').contains('could not find'));
        GetAccountBriefAction.Request r = new GetAccountBriefAction.Request();
        r.accountId = outside.Id;
        System.assert(GetAccountBriefAction.run(new List<GetAccountBriefAction.Request>{ r })[0].brief.contains('could not find'));
    }

    static String ask(String name) {
        GetAccountBriefAction.Request r = new GetAccountBriefAction.Request();
        r.accountName = name;
        return GetAccountBriefAction.run(new List<GetAccountBriefAction.Request>{ r })[0].brief;
    }
}
