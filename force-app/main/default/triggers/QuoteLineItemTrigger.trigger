/* Created by  : IVW Developer
 * Created Date: 16/04/2024
 * Class Name  : QuoteLineItemTrigger
 * Description : This class is used for to trigger QuoteLineItem object.
________________________________________________Change Log_____________________________________________________________________________________________________
   Modifiedby              Case-Log             Version           Change Date              Description
________________________________________________________________________________________________________________________________________________________________
*/ 
trigger QuoteLineItemTrigger on QuoteLineItem (before insert, after insert, after delete) {

    switch on Trigger.OperationType {

        when BEFORE_INSERT {
            System.debug(Trigger.OperationType + ' - Before Insert');
        }

        when AFTER_INSERT {

            System.debug(Trigger.OperationType + ' - After Insert');

            // Existing Logic
            QuoteLineItemTriggerHandler.afterInsert(Trigger.new);

            // Oracle Integration Logic
            Set<Id> quoteIds = new Set<Id>();

            for (QuoteLineItem qli : Trigger.new) {
                if (qli.QuoteId != null) {
                    quoteIds.add(qli.QuoteId);
                }
            }

            if (!quoteIds.isEmpty()) {

                Set<Id> opportunityIds = new Set<Id>();

                for (Quote q : [
                    SELECT Id, OpportunityId, Opportunity.StageName
                    FROM Quote
                    WHERE Id IN :quoteIds
                ]) {

                    if (q.OpportunityId != null &&
                        q.Opportunity.StageName == 'Ready to Quote') {

                        opportunityIds.add(q.OpportunityId);
                    }
                }

                if (!opportunityIds.isEmpty()) {
                    OpportunityOracleIntegrationHandler.processEligibleOpportunities(opportunityIds);
                }
            }
        }

        when AFTER_DELETE {

            System.debug(Trigger.OperationType + ' - After Delete');

            QuoteLineItemTriggerHandler.afterDelete(Trigger.old);
        }
    }
}