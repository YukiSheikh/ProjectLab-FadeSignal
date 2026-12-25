/**
 * Agentforce action: grounded facts about one declining account.
 * Accepts an account name (what a seller types) or an account ID.
 * Runs with sharing: the agent only sees what the seller can see.
 */
public with sharing class GetAccountBriefAction {

    public class Request {
        @InvocableVariable(label='Account Name' description='Name or part of the name of the account the seller is asking about, e.g. Alder Creek')
        public String accountName;
        @InvocableVariable(label='Account ID' description='Salesforce ID of the account, if known')
        public String accountId;
    }
    public class Response {
        @InvocableVariable(label='Brief' description='Facts for the seller: volume trend vs. normal, revenue at risk, open cases, open opportunities and last touch')
        public String brief;
    }

    @InvocableMethod(
        label='Get Account Decline Brief'
        description='Look up why an account is declining. Returns the order volume trend vs. its normal level, revenue at risk, open service cases, open opportunities and the last logged seller touch. Use the facts it returns; do not invent any.'
        category='FadeSignal')
    public static List<Response> run(List<Request> requests) {
        List<Response> out = new List<Response>();
        for (Request r : requests) {
            Response res = new Response();
            Id accId = resolve(r);
            res.brief = accId == null
                ? 'I could not find an account you have access to matching "' + r.accountName + '". Ask the seller for the exact account name.'
                : FadeSignalService.buildBrief(accId);
            out.add(res);
        }
        return out;
    }

    private static Id resolve(Request r) {
        if (String.isNotBlank(r.accountId)) {
            try {
                Id wanted = Id.valueOf(r.accountId.trim());
                List<Account> known = [SELECT Id FROM Account WHERE Id = :wanted AND Id IN (SELECT Account__c FROM Order_Summary__c) WITH USER_MODE];
                return known.isEmpty() ? null : known[0].Id;
            } catch (Exception e) { /* fall back to name */ }
        }
        if (String.isBlank(r.accountName)) return null;
        String term = '%' + r.accountName.trim() + '%';
        List<Account> hits = [
            SELECT Id FROM Account WHERE Name LIKE :term AND Id IN (SELECT Account__c FROM Order_Summary__c) WITH USER_MODE
            ORDER BY LastModifiedDate DESC LIMIT 1
        ];
        return hits.isEmpty() ? null : hits[0].Id;
    }
}