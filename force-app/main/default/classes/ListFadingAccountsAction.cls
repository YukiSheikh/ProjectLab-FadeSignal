/**
 * Agentforce action: the seller's accounts to call this week, ranked by revenue at risk.
 * Runs with sharing.
 */
public with sharing class ListFadingAccountsAction {

    public class Request {
        @InvocableVariable(label='Max Accounts' description='How many accounts to return (default 5)')
        public Integer maxAccounts;
    }
    public class Response {
        @InvocableVariable(label='Accounts' description='Ranked list of declining accounts with decline %, weeks below normal, revenue at risk and status')
        public String accounts;
    }

    @InvocableMethod(
        label='List My Declining Accounts'
        description='Returns the seller\'s open fade signals ranked by annual revenue at risk: account name, % below normal, weeks declining, revenue at risk and status.'
        category='FadeSignal')
    public static List<Response> run(List<Request> requests) {
        Integer n = 5;
        if (requests != null && !requests.isEmpty() && requests[0] != null && requests[0].maxAccounts != null && requests[0].maxAccounts > 0) {
            n = requests[0].maxAccounts;
        }
        List<String> lines = new List<String>();
        Integer i = 1;
        for (FadeSignalService.SignalView v : FadeSignalService.getOpenSignals(n)) {
            lines.add(i++ + '. ' + v.accountName + ': down ' + v.declinePct.setScale(0) + '% for '
                + v.weeksDeclining + ' weeks, about $' + v.revenueAtRisk.setScale(0).format()
                + ' a year at risk (' + v.status + ')');
        }
        Response res = new Response();
        res.accounts = lines.isEmpty() ? 'No declining accounts right now.' : String.join(lines, '\n');
        List<Response> out = new List<Response>();
        for (Integer k = 0; k < (requests == null ? 1 : requests.size()); k++) out.add(res);
        return out;
    }
}