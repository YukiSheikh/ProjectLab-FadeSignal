// FadeSignal sample data: 12 made-up customers of Harborline Supply, 16 weeks each.
// Safe to re-run: removes only its own accounts (AccountNumber starts with "FS-DEMO-") first.
delete [SELECT Id FROM Case WHERE Account.AccountNumber LIKE 'FS-DEMO-%'];
delete [SELECT Id FROM Account WHERE AccountNumber LIKE 'FS-DEMO-%'];

// FadeSignal has its own record types, so its records stay apart from other apps in the org.
Id accountType = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('FadeSignal_Customer').getRecordTypeId();
Id caseType = Schema.SObjectType.Case.getRecordTypeInfosByDeveloperName().get('FadeSignal_Case').getRecordTypeId();
Id dealType = Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName().get('FadeSignal_Deal').getRecordTypeId();

// pattern, normal weekly order lines, average $ per line
// 0 steady, 1 sharp drop (5 wks), 2 gradual slide, 3 short dip (2 wks, should NOT flag), 4 growing, 5 newer drop (3 wks)
Map<String, List<Integer>> plan = new Map<String, List<Integer>>{
    'Alder Creek Builders'      => new List<Integer>{ 1, 340, 36 },
    'Marlowe Street Hotels'     => new List<Integer>{ 5, 480, 33 },
    'Tidewater Cafe Group'      => new List<Integer>{ 2, 290, 29 },
    'Fennel and Rye Kitchens'   => new List<Integer>{ 2, 170, 41 },
    'Cobalt Lane Auto Service'  => new List<Integer>{ 3, 310, 28 },
    'Gullwing Event Rentals'    => new List<Integer>{ 3, 220, 31 },
    'Juniper Row Clinics'       => new List<Integer>{ 0, 410, 39 },
    'Old Mill Learning Centers' => new List<Integer>{ 0, 260, 23 },
    'Sandbar Fitness Studios'   => new List<Integer>{ 0, 180, 27 },
    'Stonebridge Office Parks'  => new List<Integer>{ 0, 330, 25 },
    'Pinecrest Property Care'   => new List<Integer>{ 4, 240, 30 },
    'Larkspur Dental Partners'  => new List<Integer>{ 4, 200, 37 }
};
List<Account> accts = new List<Account>();
Integer num = 1;
for (String n : plan.keySet()) {
    accts.add(new Account(RecordTypeId = accountType, Name = n, AccountNumber = 'FS-DEMO-' + String.valueOf(num++).leftPad(2, '0'),
        Type = 'Customer - Direct', Description = 'Fictional customer of the fictional company Harborline Supply.'));
}
insert accts;
Map<String, Id> byName = new Map<String, Id>();
for (Account a : accts) byName.put(a.Name, a.Id);

Date firstWeek = Date.today().toStartOfWeek().addDays(-7 * 16);
List<Order_Summary__c> rows = new List<Order_Summary__c>();
Integer seed = 11;
for (Account a : accts) {
    List<Integer> p = plan.get(a.Name);
    Integer pattern = p[0], base = p[1], rate = p[2];
    for (Integer w = 0; w < 16; w++) {
        seed = Math.mod(seed * 31 + 17, 97);
        Decimal noise = 1 + (seed - 48) / 1200.0;            // about +/-4%
        Decimal f = 1;
        if (pattern == 1 && w >= 11) f = 0.58;
        if (pattern == 2 && w >= 9)  f = 1 - 0.07 * (w - 8);
        if (pattern == 3 && w >= 14) f = 0.72;
        if (pattern == 4)            f = 1 + 0.012 * w;
        if (pattern == 5 && w >= 13) f = 0.68;
        Decimal vol = (base * f * noise).setScale(0);
        rows.add(new Order_Summary__c(Account__c = a.Id, Week_Start__c = firstWeek.addDays(7 * w),
            Volume__c = vol, Revenue__c = vol * rate));
    }
}
insert rows;

// Context for the briefs
insert new List<Case>{
    new Case(RecordTypeId = caseType, AccountId = byName.get('Alder Creek Builders'), Subject = 'Safety gear backordered three weeks in a row', Status = 'New', Origin = 'Phone', Priority = 'High'),
    new Case(RecordTypeId = caseType, AccountId = byName.get('Tidewater Cafe Group'), Subject = 'Disputed small-order fees on two invoices', Status = 'Working', Origin = 'Email', Priority = 'Medium'),
    new Case(RecordTypeId = caseType, AccountId = byName.get('Marlowe Street Hotels'), Subject = 'Wrong linens delivered to two locations', Status = 'New', Origin = 'Web', Priority = 'High')
};
insert new List<Opportunity>{
    new Opportunity(RecordTypeId = dealType, AccountId = byName.get('Alder Creek Builders'), Name = 'Annual supply agreement renewal', StageName = 'Negotiation/Review', Amount = 420000, CloseDate = Date.today().addDays(45)),
    new Opportunity(RecordTypeId = dealType, AccountId = byName.get('Marlowe Street Hotels'), Name = 'New property opening order', StageName = 'Proposal/Price Quote', Amount = 185000, CloseDate = Date.today().addDays(30)),
    new Opportunity(RecordTypeId = dealType, AccountId = byName.get('Fennel and Rye Kitchens'), Name = 'Spring menu equipment', StageName = 'Prospecting', Amount = 60000, CloseDate = Date.today().addDays(60))
};
insert new Task(WhatId = byName.get('Tidewater Cafe Group'), Subject = 'Quarterly check-in', Status = 'Completed', ActivityDate = Date.today().addDays(-66));

// Earlier signals that sellers already worked (feeds the scorecard).
// name, days ago detected, days ago contacted (-1 = never), status, annual revenue at risk
List<List<Object>> history = new List<List<Object>>{
    new List<Object>{ 'Juniper Row Clinics',       38, 35, 'Stabilized', 212000 },
    new List<Object>{ 'Old Mill Learning Centers', 31, 27, 'Stabilized',  74000 },
    new List<Object>{ 'Stonebridge Office Parks',  24, 22, 'Stabilized', 118000 },
    new List<Object>{ 'Larkspur Dental Partners',  47, 36, 'Stabilized',  89000 },
    new List<Object>{ 'Sandbar Fitness Studios',   28, -1, 'Dismissed',   51000 }
};
List<Fade_Signal__c> past = new List<Fade_Signal__c>();
Set<Id> pastAccts = new Set<Id>();
for (List<Object> h : history) {
    Integer det = (Integer) h[1], con = (Integer) h[2];
    Id accId = byName.get((String) h[0]);
    pastAccts.add(accId);
    past.add(new Fade_Signal__c(Account__c = accId, Status__c = (String) h[3],
        Detected_On__c = Date.today().addDays(-det),
        Contacted_On__c = con < 0 ? null : Date.today().addDays(-con),
        Revenue_At_Risk__c = (Integer) h[4], Weeks_Declining__c = 3,
        Reason__c = (String) h[3] == 'Dismissed' ? 'Seasonal dip; seller confirmed a normal ordering pattern.' : 'Volume was 20%+ below normal for 3 weeks; seller reached out and it recovered.'));
}
insert past;
// The Flow gave owners tasks for these past signals; replace them with completed calls.
delete [SELECT Id FROM Task WHERE WhatId IN :pastAccts AND Subject LIKE 'FadeSignal:%'];
List<Task> calls = new List<Task>();
for (Fade_Signal__c d : past) {
    if (d.Contacted_On__c != null) calls.add(new Task(WhatId = d.Account__c, Subject = 'Call: order check-in', Status = 'Completed', ActivityDate = d.Contacted_On__c));
}
insert calls;

Integer n = FadeDetector.evaluate(new Map<Id, Account>(accts).keySet());
System.debug('FADESIGNAL: ' + accts.size() + ' accounts, ' + rows.size() + ' weekly rows, ' + n + ' signals.');
