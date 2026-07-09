trigger OpportunityTrigger on Opportunity (after update) {

    System.debug('===== Opportunity Trigger Started =====');

    Set<Id> eligibleOppIds = new Set<Id>();

    for (Opportunity newOpp : Trigger.new) {

        Opportunity oldOpp = Trigger.oldMap.get(newOpp.Id);

        System.debug('Opportunity Id : ' + newOpp.Id);
        System.debug('Old Stage      : ' + oldOpp.StageName);
        System.debug('New Stage      : ' + newOpp.StageName);

        System.debug('Stage Changed? : ' +
            (oldOpp.StageName != newOpp.StageName));

        System.debug('Is Target Stage? : ' +
            OpportunityOracleIntegrationHandler.TARGET_STAGES.contains(newOpp.StageName));

        if (oldOpp.StageName != newOpp.StageName &&
            OpportunityOracleIntegrationHandler.TARGET_STAGES.contains(newOpp.StageName)) {

            System.debug('>>> Opportunity Added <<<');

            eligibleOppIds.add(newOpp.Id);
        }
    }

    System.debug('Eligible Opportunity Ids : ' + eligibleOppIds);
    System.debug('Eligible Count : ' + eligibleOppIds.size());

    if (!eligibleOppIds.isEmpty()) {

        System.debug('Calling processEligibleOpportunities()');

        OpportunityOracleIntegrationHandler.processEligibleOpportunities(
            eligibleOppIds
        );

        System.debug('Returned from processEligibleOpportunities()');
    }
    else {

        System.debug('No eligible opportunities found.');
    }

    System.debug('===== Opportunity Trigger End =====');
}