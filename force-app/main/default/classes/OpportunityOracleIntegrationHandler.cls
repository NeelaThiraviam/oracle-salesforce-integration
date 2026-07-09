public class OpportunityOracleIntegrationHandler {
    
    // ---------- RECORD TYPE GROUPS ----------
    public static final Set<String> NON_STANDARD_RECORD_TYPES =
        new Set<String>{ 'GGB_Non_Standard', 'SFW_Non_Standard' };
            
            public static final Set<String> STANDARD_RECORD_TYPES =
            new Set<String>{ 'Standard', 'GGB_Standard', 'SFW_Standard' };
                
                public static final Set<String> TARGET_STAGES =
                new Set<String>{ 'Quoted', 'Negotiation', 'Deferred', 'Closed Won', 'Closed Lost' };
                    @future(callout=true)
                    public static void processEligibleOpportunities(Set<Id> opportunityIds) {
                        try {
                            
                            List<Opportunity> opps = [
                                SELECT
                                Id, Opportunity_Number__c, StageName, CreatedDate,
                                RecordType.DeveloperName,
                                Account.Name, Account.Customer_Status__c,
                                CreatedById, LastModifiedById, Opportunity_Stream__c, Opportunity_Sub_Stream__c,
                                
                                (SELECT Id, Item_Description__c, Quantity,
                                 CreatedDate, LastModifiedDate
                                 FROM OpportunityLineItems),
                                
                                (SELECT Id, Status, CreatedDate,
                                 (SELECT Id, Item_Price__c, UnitPrice, Discount, Product_Vertical__c, OpportunityLineItemId FROM QuoteLineItems)
                                 FROM Quotes),
                                
                                (SELECT Id, Name, Costing_Price__c,
                                 Total_Price__c, Cost_Sheet_Type__c,
                                 (SELECT Id, Product_Vertical__c, Other_Variable_Cost__c,
                                  Bought_Out_Cost__c, RM_Cost__c
                                  FROM Cost_Sheet_Items__r)
                                 FROM Cost_Sheets__r WHERE IsRevision__c = FALSE)
                                
                                FROM Opportunity
                                WHERE Id IN :opportunityIds
                            ];
                            
                            if (opps.isEmpty()) return;
                            
                            OracleIntegrationPayload payload = buildPayload(opps);
                            sendToOracle(payload);
                            
                        } catch (Exception e) {
                            logError(opportunityIds, e.getMessage());
                        }
                    }
    
    // ================= PAYLOAD BUILDER =================
    private static OracleIntegrationPayload buildPayload(List<Opportunity> opps) {
        OracleIntegrationPayload payload = new OracleIntegrationPayload();
        
        for (Opportunity opp : opps) {
            
            OpportunityData oppData = new OpportunityData(opp);
            
            // -------- Opportunity Line Items --------
            for (OpportunityLineItem oli : opp.OpportunityLineItems) {
                oppData.OpportunityLineItems.add(
                    new OpportunityLineItemData(oli)
                );
            }
            
            // -------- Quotes + Quote Line Items --------
            for (Quote q : opp.Quotes) {
                QuoteData qd = new QuoteData(q);
                for (QuoteLineItem qli : q.QuoteLineItems) {
                    qd.QuoteLineItems.add(new QuoteLineItemData(qli));
                }
                oppData.Quotes.add(qd);
            }
            
            // -------- Cost Sheets (ONLY NON-STANDARD) --------
            if (NON_STANDARD_RECORD_TYPES.contains(
                opp.RecordType.DeveloperName)) {
                    
                    for (Cost_Sheet__c cs : opp.Cost_Sheets__r) {
                        CostSheetData csd = new CostSheetData(cs);
                        for (Cost_Sheet_Item__c csi : cs.Cost_Sheet_Items__r) {
                            csd.CostSheetItems.add(
                                new CostSheetItemData(csi)
                            );
                        }
                        oppData.CostSheets.add(csd);
                    }
                }
            
            payload.Opportunities.add(oppData);
        }
        return payload;
    }
    
    // ================= CALLOUT =================
    private static void sendToOracle(OracleIntegrationPayload payload) {
        
        HttpRequest req = new HttpRequest();
        req.setEndpoint('https://sglsfa.shanthigears.com/api/data');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(120000);
        req.setBody(JSON.serialize(payload));
        
        HttpResponse res;
        Boolean isSuccess = false;
        
        try {
            res = new Http().send(req);
            isSuccess = res.getStatusCode() == 200;
        } catch (Exception e) {
            logIntegration(payload, false, e.getMessage());
            throw e;
        }
        
        logIntegration(payload, isSuccess, res.getBody());
        
        if (!isSuccess) {
            throw new CalloutException('Oracle callout failed: ' + res.getStatus());
        }
        
        // ✅ Mark Opportunities as Synced
        List<Opportunity> updates = new List<Opportunity>();
        
        for (OpportunityData opp : payload.Opportunities) {
            
            if (opp.StageName == 'Closed Won' ||
                opp.StageName == 'Closed Lost') {
                    
                    updates.add(new Opportunity(
                        Id = opp.Id,
                        Oracle_Synced__c = true
                    ));
                }
        }
        
        if (!updates.isEmpty()) {
            // 🔥 Use Database.update instead of update
            Database.SaveResult[] results = Database.update(updates, false);
            
            for (Integer i = 0; i < results.size(); i++) {
                if (!results[i].isSuccess()) {
                    
                    for (Database.Error err : results[i].getErrors()) {
                        System.debug('❌ Failed for Opp Id: ' + updates[i].Id);
                        System.debug('Error: ' + err.getMessage());
                        
                        // Optional: log failure
                        logIntegration(
                            payload,
                            false,
                            'Opportunity Update Failed: ' + updates[i].Id + ' - ' + err.getMessage()
                        );
                    }
                }
            }
        }
    }
    
    // ================= LOGGING =================
    private static void logIntegration(
        OracleIntegrationPayload payload,
        Boolean success,
        String response
    ) {
        List<Integration_Log__c> logs = new List<Integration_Log__c>();
        for (OpportunityData opp : payload.Opportunities) {
            logs.add(new Integration_Log__c(
                Opportunity__c = opp.Id,
                Status__c = success ? 'Success' : 'Failed',
                Payload__c = JSON.serialize(opp),
                Response__c = response,
                Integration_Type__c = 'Oracle',
                Timestamp__c = System.now()
            ));
        }
        insert logs;
    }
    
    private static void logError(Set<Id> oppIds, String error) {
        List<Integration_Log__c> logs = new List<Integration_Log__c>();
        for (Id idVal : oppIds) {
            logs.add(new Integration_Log__c(
                Opportunity__c = idVal,
                Status__c = 'Failed',
                Error_Message__c = error,
                Integration_Type__c = 'Oracle',
                Timestamp__c = System.now()
            ));
        }
        insert logs;
    }
    
    // ================= WRAPPERS =================
    
    public class OracleIntegrationPayload {
        public List<OpportunityData> Opportunities = new List<OpportunityData>();
    }
    
    public class OpportunityData {
        public String Id;
        public String OpportunityNumber;
        public String StageName;
        public String CreatedDate;
        
        public AccountData Account;
        public UserRef CreatedBy;
        public UserRef LastModifiedBy;
        public String OpportunityStream;
        public String OpportunitySubStream;
        
        public List<OpportunityLineItemData> OpportunityLineItems = new List<OpportunityLineItemData>();
        public List<QuoteData> Quotes = new List<QuoteData>();
        public List<CostSheetData> CostSheets = new List<CostSheetData>();
        
        public OpportunityData(Opportunity o) {
            Id = o.Id;
            OpportunityNumber = o.Opportunity_Number__c;
            StageName = o.StageName;
            CreatedDate = String.valueOf(o.CreatedDate);
            
            Account = o.Account != null ? new AccountData(o.Account) : null;
            CreatedBy = new UserRef(o.CreatedById);
            LastModifiedBy = new UserRef(o.LastModifiedById);
            OpportunityStream = o.Opportunity_Stream__c;
            OpportunitySubStream = o.Opportunity_Sub_Stream__c;
        }
    }
    
    public class AccountData {
        public String Name;
        public String CustomerStatus;
        
        public AccountData(Account a) {
            Name = a.Name;
            CustomerStatus = a.Customer_Status__c;
        }
    }
    
    public class UserRef {
        public String Id;
        
        public UserRef(Id uid) {
            Id = String.valueOf(uid);
        }
    }
    
    public class OpportunityLineItemData {
        public String Id;
        public String ItemDescription;
        public Decimal Quantity;
        public String CreatedDate;
        public String LastModifiedDate;
        
        public OpportunityLineItemData(OpportunityLineItem o) {
            Id = o.Id;
            ItemDescription = o.Item_Description__c;
            Quantity = o.Quantity;
            CreatedDate = String.valueOf(o.CreatedDate);
            LastModifiedDate = String.valueOf(o.LastModifiedDate);
        }
    }
    
    public class QuoteData {
        public String Id;
        public String Status;
        public String CreatedDate;
        public List<QuoteLineItemData> QuoteLineItems = new List<QuoteLineItemData>();
        
        public QuoteData(Quote q) {
            Id = q.Id;
            Status = q.Status;
            CreatedDate = String.valueOf(q.CreatedDate);
        }
    }
    
    public class QuoteLineItemData {
        public String Id;
        public Decimal SalesPrice;
        public Decimal UnitPrice;
        public Decimal Discount;
        public string ProductVertical;
        public String OpportunityLineItemId;
        
        public QuoteLineItemData(QuoteLineItem qli) {
            Id = qli.Id;
            SalesPrice = qli.Item_Price__c;
            UnitPrice = qli.UnitPrice;
            Discount = qli.Discount;
            ProductVertical = qli.Product_Vertical__c;
            OpportunityLineItemId = qli.OpportunityLineItemId;
        }
    }
    
    public class CostSheetData {
        public String Id;
        public String CostingNumber;
        public Decimal CostingPrice;
        public Decimal TotalPrice;
        
        public List<CostSheetItemData> CostSheetItems = new List<CostSheetItemData>();
        
        public CostSheetData(Cost_Sheet__c cs) {
            Id = cs.Id;
            CostingNumber = cs.Name;
            CostingPrice = cs.Costing_Price__c;
            TotalPrice = cs.Total_Price__c;
        }
    }
    
    public class CostSheetItemData {
        public String Id;
        public String CostingType;
        public Decimal OtherVariableCost;
        public Decimal BoughtOutCost;
        public Decimal RMCost;
        
        public CostSheetItemData(Cost_Sheet_Item__c csi) {
            Id = csi.Id;
            CostingType = csi.Product_Vertical__c;
            OtherVariableCost = csi.Other_Variable_Cost__c;
            BoughtOutCost = csi.Bought_Out_Cost__c;
            RMCost = csi.RM_Cost__c;
        }
    }
}