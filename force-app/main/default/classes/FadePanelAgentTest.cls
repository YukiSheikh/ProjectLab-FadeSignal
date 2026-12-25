@IsTest
private class FadePanelAgentTest {
    @IsTest static void findsThisAppsAgent() {
        Id found = FadePanelAgent.agentId();
        for (BotDefinition b : [SELECT DeveloperName FROM BotDefinition WHERE Id = :found]) Assert.areEqual('FadeSignal_Assistant', b.DeveloperName);
    }
}
