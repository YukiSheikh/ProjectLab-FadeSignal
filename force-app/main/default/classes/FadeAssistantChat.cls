/**
 * The chat inside the FadeSignal app. It talks to the FadeSignal Assistant agent
 * and no other. The agent runs as the seller, so it sees only what the seller sees.
 */
public with sharing class FadeAssistantChat {
    /** Sends one message to the agent. Tests replace this. */
    public virtual class Line {
        public virtual Map<String, Object> send(String message, String session) {
            Invocable.Action a = Invocable.Action.createCustomAction('generateAiAgentResponse', 'FadeSignal_Assistant');
            a.setInvocationParameter('userMessage', message);
            if (session != null) a.setInvocationParameter('sessionId', session);
            Invocable.Action.Result r = a.invoke()[0];
            return r.isSuccess() ? r.getOutputParameters() : null;
        }
    }
    @TestVisible static Line agent = new Line();
    public class Reply {
        @AuraEnabled public String text;
        @AuraEnabled public String session;
    }

    @AuraEnabled
    public static Reply ask(String message, String session, Id accountId) {
        if (String.isBlank(message)) throw problem('Type a question first.');
        String text = message.trim().left(1000);
        if (accountId != null) {
            List<Account> a = [SELECT Name FROM Account WHERE Id = :accountId WITH USER_MODE];
            if (!a.isEmpty()) text = 'I am looking at the account ' + a[0].Name + '. ' + text;
        }
        Map<String, Object> out;
        try {
            out = agent.send(text, String.isBlank(session) ? null : session);
        } catch (Exception e) {
            out = null;
        }
        Reply r = new Reply();
        r.text = out == null ? null : words(String.valueOf(out.get('agentResponse')));
        if (String.isBlank(r.text)) throw problem('The assistant can\'t answer right now. Try again in a few minutes. Your account list still works.');
        r.session = String.valueOf(out.get('sessionId'));
        return r;
    }

    private static String words(String raw) {
        try {
            Object v = ((Map<String, Object>) JSON.deserializeUntyped(raw)).get('value');
            return v == null ? null : String.valueOf(v);
        } catch (Exception e) {
            return raw == 'null' ? null : raw;
        }
    }
    private static AuraHandledException problem(String m) {
        AuraHandledException e = new AuraHandledException(m);
        e.setMessage(m);
        return e;
    }
}
