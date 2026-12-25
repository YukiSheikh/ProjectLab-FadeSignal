/** Finds this app's own agent, so Salesforce's Agentforce panel opens with FadeSignal Assistant. */
public with sharing class FadePanelAgent {
    @AuraEnabled(cacheable=true)
    public static Id agentId() {
        List<BotDefinition> b = [SELECT Id FROM BotDefinition WHERE DeveloperName = 'FadeSignal_Assistant' WITH SYSTEM_MODE LIMIT 1];
        return b.isEmpty() ? null : b[0].Id;
    }
}
