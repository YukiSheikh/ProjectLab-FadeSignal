@IsTest
private class FadeAssistantChatTests {
    class Phone extends FadeAssistantChat.Line {
        String heard;
        String session;
        String answer = '{"type":"Text","value":"Four accounts need a call."}';
        public override Map<String, Object> send(String m, String s) {
            heard = m;
            session = s;
            return answer == null ? null : new Map<String, Object>{ 'agentResponse' => answer, 'sessionId' => 's1' };
        }
    }

    @IsTest
    static void passesTheQuestionAndTheAccountOnScreen() {
        Account a = new Account(Name = 'Alder Test Builders');
        insert a;
        Phone p = new Phone();
        FadeAssistantChat.agent = p;
        FadeAssistantChat.Reply r = FadeAssistantChat.ask('Why is it declining?', '', a.Id);
        System.assertEquals('Four accounts need a call.', r.text);
        System.assertEquals(null, p.session);
        System.assert(p.heard.contains('Alder Test Builders'), p.heard);
        FadeAssistantChat.ask('And the next one?', r.session, null);
        System.assertEquals('s1', p.session);
        System.assertEquals('And the next one?', p.heard);
    }

    @IsTest
    static void saysSoWhenTheAgentIsBusy() {
        Phone p = new Phone();
        p.answer = null;
        FadeAssistantChat.agent = p;
        for (String q : new List<String>{ 'hello', ' ' }) {
            try {
                FadeAssistantChat.ask(q, null, null);
                System.assert(false, 'must stop');
            } catch (AuraHandledException e) {
                System.assert(e.getMessage().contains('right now') || e.getMessage().contains('Type a question'), e.getMessage());
            }
        }
    }
}
