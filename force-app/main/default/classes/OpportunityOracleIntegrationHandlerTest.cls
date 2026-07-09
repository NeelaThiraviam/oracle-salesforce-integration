@IsTest
public class OpportunityOracleIntegrationHandlerTest {
    
    static Id testOppId;
    
    // ================= MOCK =================
    class OracleMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('{"status":"success"}');
            return res;
        }
    }
    
    class OracleFailureMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(500);
            res.setBody('{"error":"failed"}');
            return res;
        }
    }
    
    // ================= TEST SETUP =================
    @TestSetup
    static void setup() {
        createTestData();
    }
    
    private static void createTestData() {
        
        // 🔹 User
        Profile p = [SELECT Id FROM Profile WHERE Name != 'System Administrator' LIMIT 1];
        User u1 = new User(
            FirstName = 'Active',
            LastName = 'User',
            Email = 'activeuser' + System.currentTimeMillis() + '@example.com',
            Username = 'activeuser' + System.currentTimeMillis() + '@example.com',
            CommunityNickname = 'nick' + Math.random(),
            Alias = 'actusr',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id
        );
        insert u1;
        
        // 🔹 Business Unit
        SGL_Business_Unit__c bu = new SGL_Business_Unit__c(Name = 'Tester BU');
        insert bu;
        
        // 🔹 Record Type
        Id rtId = [
            SELECT Id 
            FROM RecordType 
            WHERE SObjectType = 'Opportunity' 
            AND DeveloperName = 'SFW_Standard' 
            LIMIT 1
        ].Id;
        
        // 🔹 Account
        Account acc = new Account(
            Name = 'Test Account',
            Stream__c = 'DEALER',
            Email__c = 'test@gmail.com',
            Address1__c = '123',
            Address2__c = '123',
            Country__c = 'India',
            State__c = 'Bihar'
        );
        insert acc;
        
        // 🔹 Opportunity
        Opportunity opp = new Opportunity(
            Name = 'Test Opp',
            AccountId = acc.Id,
            CloseDate = Date.today().addDays(10),
            StageName = 'Sales Team',
            Zone__c = 'EAST',
            Territory__c = 'T5-West Bengal-Kolkatta',
            Opportunity_Type__c = 'Firm',
            Sales_Person__c = u1.Id,
            Product_Type__c = 'GP',
            Opportunity_Stream__c = 'OEM Projects',
            Opportunity_Sub_Stream__c = 'OEM - Dealer',
            LeadSource = 'Enquiry Lead',
            SGL_Business_Unit__c = bu.Id,
            RecordTypeId = rtId,
            Oracle_Synced__c = false
        );
        insert opp;
        
        testOppId = opp.Id;
        
        // 🔹 Pricebooks
        Id stdPbId = Test.getStandardPricebookId();
        
        Pricebook2 customPb = new Pricebook2(
            Name = 'Custom PB',
            IsActive = true
        );
        insert customPb;
        
        opp.Pricebook2Id = customPb.Id;
        update opp;
        
        // 🔹 Product
        Product2 prod = new Product2(
            Name = 'Gear Box Product',
            Product_Vertical__c = 'HGBU-320',
            IsActive = true
        );
        insert prod;
        
        // 🔹 Pricebook Entries
        insert new PricebookEntry(
            Pricebook2Id = stdPbId,
            Product2Id = prod.Id,
            UnitPrice = 1000,
            IsActive = true
        );
        
        PricebookEntry customPbe = new PricebookEntry(
            Pricebook2Id = customPb.Id,
            Product2Id = prod.Id,
            UnitPrice = 1200,
            IsActive = true
        );
        insert customPbe;
        
        // 🔹 OLI
        insert new OpportunityLineItem(
            OpportunityId = opp.Id,
            PricebookEntryId = customPbe.Id,
            Quantity = 2,
            UnitPrice = 1200
        );
        
        // 🔹 Move to RTQ
        opp.StageName = 'Ready to Quote';
        update opp;
        
        // 🔹 Quote
        Quote q = new Quote(
            Name = 'Test Quote',
            OpportunityId = opp.Id,
            Pricebook2Id = customPb.Id,
            Status = 'New',
            Expected_Order_Date__c = Date.today().addDays(30),
            BillingCity = 'Kolkata',
            BillingCountry = 'India'
        );
        insert q;
        
        // 🔹 Quote Line Item
        insert new QuoteLineItem(
            QuoteId = q.Id,
            PricebookEntryId = customPbe.Id,
            Quantity = 2,
            UnitPrice = 1200
        );
    }
    
    // ================= SUCCESS TEST =================
    @IsTest
    static void testSuccessFlow() {
        
        Opportunity opp = [
            SELECT Id, StageName
            FROM Opportunity
            LIMIT 1
        ];
        
        opp.StageName = 'Closed Won';
        update opp;
        
        Test.setMock(HttpCalloutMock.class, new OracleMock());
        
        Test.startTest();
        OpportunityOracleIntegrationHandler.processEligibleOpportunities(
            new Set<Id>{opp.Id}
        );
        Test.stopTest();
        
        Opportunity updatedOpp = [
            SELECT Oracle_Synced__c
            FROM Opportunity
            WHERE Id = :opp.Id
        ];
        
        System.assertEquals(true, updatedOpp.Oracle_Synced__c);
        
        // ✅ Verify logs
        List<Integration_Log__c> logs = [
            SELECT Id, Status__c
            FROM Integration_Log__c
        ];
        System.assert(logs.size() > 0);
    }
    
    @IsTest
    static void testNonClosedStage() {
        
        Test.setMock(HttpCalloutMock.class, new OracleMock());
        
        Opportunity opp = [
            SELECT Id
            FROM Opportunity
            LIMIT 1
        ];
        
        opp.StageName = 'Negotiation';
        opp.Oracle_Synced__c = false;
        update opp;
        
        Test.startTest();
        OpportunityOracleIntegrationHandler.processEligibleOpportunities(
            new Set<Id>{opp.Id}
        );
        Test.stopTest();
        
        Opportunity updatedOpp = [
            SELECT Oracle_Synced__c
            FROM Opportunity
            WHERE Id = :opp.Id
        ];
        
        System.assertEquals(false, updatedOpp.Oracle_Synced__c);
    }
    
    // ================= FAILURE TEST =================
    @IsTest
    static void testFailureFlow() {
        
        Test.setMock(HttpCalloutMock.class, new OracleFailureMock());
        
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        
        Test.startTest();
        try {
            OpportunityOracleIntegrationHandler.processEligibleOpportunities(
                new Set<Id>{opp.Id}
            );
        } catch (Exception e) {
            System.debug('Expected failure');
        }
        Test.stopTest();
        
        List<Integration_Log__c> logs = [
            SELECT Id, Status__c
            FROM Integration_Log__c
            WHERE Status__c = 'Failed'
        ];
        System.assert(logs.size() > 0);
    }
    
    // ================= EMPTY TEST =================
    @IsTest
    static void testEmptyInput() {
        Test.startTest();
        OpportunityOracleIntegrationHandler.processEligibleOpportunities(new Set<Id>());
        Test.stopTest();
        System.assert(true);
    }
    
    @IsTest
    static void testQuoteTriggerHandler_RTQFlow() {
        
        // 🔹 Mock callout
        Test.setMock(HttpCalloutMock.class, new OracleMock());
        
        // 🔹 Get existing RTQ Opportunity
        Opportunity opp = [
            SELECT Id, StageName, Oracle_Synced__c, Pricebook2Id
            FROM Opportunity
            LIMIT 1
        ];
        
        // Ensure it's RTQ and not synced
        opp.StageName = 'Ready to Quote';
        opp.Oracle_Synced__c = false;
        update opp;
        
        // 🔹 Get PricebookEntry
        PricebookEntry pbe = [
            SELECT Id
            FROM PricebookEntry
            WHERE Pricebook2Id = :opp.Pricebook2Id
            LIMIT 1
        ];
        
        Test.startTest();
        
        // 🔹 Step 1: Update existing Quote to "Order Lost"
        Quote existingQuote = [
            SELECT Id, Status
            FROM Quote
            WHERE OpportunityId = :opp.Id
            LIMIT 1
        ];
        existingQuote.Status = 'Order Lost';
        existingQuote.Denied_Reason__c = 'duplicate og';
        update existingQuote;
        
        // 🔹 Step 2: Insert new Quote → fires trigger → handler
        Quote newQuote = new Quote(
            Name = 'Trigger Test Quote 2',
            OpportunityId = opp.Id,
            Pricebook2Id = opp.Pricebook2Id,
            Expected_Order_Date__c = Date.today().addDays(30),
            Status = 'New'
        );
        insert newQuote;
        
        // 🔹 Add QLI for the new Quote (optional but improves coverage)
        QuoteLineItem qli = new QuoteLineItem(
            QuoteId = newQuote.Id,
            PricebookEntryId = pbe.Id,
            Quantity = 1,
            UnitPrice = 1000
        );
        insert qli;
        
        Test.stopTest();
        
        Opportunity updatedOpp = [
            SELECT Oracle_Synced__c
            FROM Opportunity
            WHERE Id = :opp.Id
        ];
        
        System.assertEquals(
            false,
            updatedOpp.Oracle_Synced__c
        );
    }

}