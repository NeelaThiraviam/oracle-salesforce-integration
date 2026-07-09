const express = require('express');
const oracledb = require('oracledb');
require('dotenv').config();

const app = express();
const PORT = process.env.PORT || 3000;

app.use(express.json({ limit: '50mb' }));
app.use(express.urlencoded({ extended: true }));

// Oracle client init
try {
  oracledb.initOracleClient({ libDir: 'C:\\oracle\\instantclient_21_12' });
  console.log('Oracle client initialized successfully');
} catch (err) {
  console.error('Oracle client initialization failed:', err);
}

// ================= MERGE SQL =================
const mergeSql = `
MERGE INTO xxxx_custom.CT03_SFA_QUOTE_ITEM_COST_0358 tgt
USING (
  SELECT 
    :enquiryLineId AS SFA_ENQUIRY_LINE_ID,
    :quoteId AS SFA_QUOTATION_ID
  FROM dual
) src
ON (
  tgt.SFA_ENQUIRY_LINE_ID = src.SFA_ENQUIRY_LINE_ID
  AND tgt.SFA_QUOTATION_ID = src.SFA_QUOTATION_ID
)
WHEN MATCHED THEN
UPDATE SET
  ENQUIRY_NO = :enquiryNo,
  ENQUIRY_LINE_NO = :enquiryLineNo,
  ENQUIRY_STATE = :enquiryStatus,
  ENQUIRY_DATE = :enquiryCreatedDate,
  CUSTOMER_NAME = :customerName,
  ACTIVE_INACTIVE = :customerStatus,
  SFA_CREATED_BY = :enquiryCreatedById,
  SFA_LAST_UPDATED_BY = :enquiryLastModifyById,
  ITEM_DESCRIPTION = :itemDesc,
  QUANTITY = :quantity,
  UOM = :uom,
  CREATION_DATE = :itemCreatedDate,
  LAST_UPDATE_DATE = :itemLastModifiedDate,
  QUOTE_STATE = :quoteStatus,
  QUOTE_DATE = :quoteCreatedDate,
  QUOTE_REVISION = :quoteRevision,
  MARKETING_QUOTE_PRICE = :salesPrice,
  BRANCH_QUOTE_PRICE = :itemPrice,
  QUOTE_CONT_PERCENT = :productDiscount,
  SFA_QUOTATION_LINE_ID = :quoteLineId,
  SFA_COST_SHEET_ID = :costSheetId,
  SFA_COST_SHEET_NO = :costingNumber,
  COSTING_APPROVED_PRICE = :costingApprovedPrice,
  COSTING_FINAL_PRICE = :costingTotalPrice,
  ITEM_TYPE = :costingType,
  SFA_COST_SHEET_ITEM_ID = :costSheetItemId,
  PROCESS_COST = :processCost,
  BO_COST = :boughtOutCost,
  RM_COST = :rmCost,
  SFA_OPPORTUNITY_STREAM = :enquiryStream,
  SFA_OPPORTUNITY_SUB_STREAM = :enquirySubstream,
  SFA_PRODUCT_VERTICAL = :quoteLineVerticle
WHEN NOT MATCHED THEN
INSERT (
  SFA_ENQUIRY_ID, SFA_ENQUIRY_LINE_ID, ENQUIRY_NO, ENQUIRY_LINE_NO,
  ENQUIRY_STATE, ENQUIRY_DATE, CUSTOMER_NAME, ACTIVE_INACTIVE,
  SFA_CREATED_BY, SFA_LAST_UPDATED_BY, ITEM_DESCRIPTION, QUANTITY,
  UOM, CREATION_DATE, LAST_UPDATE_DATE, SFA_QUOTATION_ID,
  QUOTE_STATE, QUOTE_DATE, QUOTE_REVISION, MARKETING_QUOTE_PRICE,
  BRANCH_QUOTE_PRICE, QUOTE_CONT_PERCENT, SFA_QUOTATION_LINE_ID,
  SFA_COST_SHEET_ID, SFA_COST_SHEET_NO, COSTING_APPROVED_PRICE,
  COSTING_FINAL_PRICE, ITEM_TYPE, SFA_COST_SHEET_ITEM_ID,
  PROCESS_COST, BO_COST, RM_COST, SFA_OPPORTUNITY_STREAM, SFA_OPPORTUNITY_SUB_STREAM, SFA_PRODUCT_VERTICAL
) VALUES (
  :enquiryId, :enquiryLineId, :enquiryNo, :enquiryLineNo,
  :enquiryStatus, :enquiryCreatedDate, :customerName, :customerStatus,
  :enquiryCreatedById, :enquiryLastModifyById, :itemDesc, :quantity,
  :uom, :itemCreatedDate, :itemLastModifiedDate, :quoteId,
  :quoteStatus, :quoteCreatedDate, :quoteRevision, :salesPrice,
  :itemPrice, :productDiscount, :quoteLineId,
  :costSheetId, :costingNumber, :costingApprovedPrice,
  :costingTotalPrice, :costingType, :costSheetItemId,
  :processCost, :boughtOutCost, :rmCost, :enquiryStream, :enquirySubstream, :quoteLineVerticle
)
`;

// ================= POST API =================
app.post('/api/data', async (req, res) => {
  let connection;

  try {
    const opportunities = req.body?.Opportunities || [];

    if (!opportunities.length) {
      return res.status(400).json({ error: 'Invalid payload' });
    }

    connection = await oracledb.getConnection({
      user: process.env.ORACLE_USER,
      password: process.env.ORACLE_PASSWORD,
      connectionString: process.env.ORACLE_CONNECTION_STRING,
    });

    const batchSize = 500;
    let buffer = [];

    for (const opp of opportunities) {
      const opportunityLineItems = opp.OpportunityLineItems || [];
      const quotes = opp.Quotes || [];

      const customerName = opp.Account?.Name || '';
      const customerStatus = opp.Account?.CustomerStatus || '';

      const costMap = new Map();
      for (const cs of opp.CostSheets || []) {
        for (const item of cs.CostSheetItems || []) {
          costMap.set(item.Id, {
            costSheetId: cs.Id,
            costSheetItemId: item.Id,
            costingNumber: cs.CostingNumber,
            costingApprovedPrice: cs.CostingPrice || 0,
            costingTotalPrice: cs.TotalPrice || 0,
            costingType: item.CostingType,
            processCost: item.OtherVariableCost || 0,
            boughtOutCost: item.BoughtOutCost || 0,
            rmCost: item.RMCost || 0
          });
        }
      }

      for (let qIndex = 0; qIndex < quotes.length; qIndex++) {
  const quote = quotes[qIndex];

  const quoteRevision = qIndex + 1;

  const qliMap = new Map(
    (quote.QuoteLineItems || []).map(q => [q.OpportunityLineItemId, q])
  );

  for (let i = 0; i < opportunityLineItems.length; i++) {
    const oli = opportunityLineItems[i];
    const qli = qliMap.get(oli.Id);

    if (!qli) continue;

    const costItem = [...costMap.values()][i] || {};

    buffer.push({
      enquiryId: opp.Id,
      enquiryLineId: oli.Id,
      enquiryNo: /^\d+$/.test(opp.OpportunityNumber) ? Number(opp.OpportunityNumber) : null,
      enquiryLineNo: i + 1,
      enquiryStatus: opp.StageName || null,
      enquiryCreatedDate: opp.CreatedDate ? new Date(opp.CreatedDate) : null,
      customerName,
      customerStatus,
      enquiryCreatedById: opp.CreatedBy?.Id || null,
      enquiryLastModifyById: opp.LastModifiedBy?.Id || null,
      enquiryStream: opp.OpportunityStream || null,
      enquirySubstream: opp.OpportunitySubStream || null,

      itemDesc: oli.ItemDescription || '',
      quantity: oli.Quantity || 0,
      uom: 1,
      itemCreatedDate: oli.CreatedDate ? new Date(oli.CreatedDate) : null,
      itemLastModifiedDate: oli.LastModifiedDate ? new Date(oli.LastModifiedDate) : null,

      quoteId: quote.Id,
      quoteStatus: quote.Status,
      quoteCreatedDate: quote.CreatedDate ? new Date(quote.CreatedDate) : null,

      // ✅ FIXED HERE
      quoteRevision: quoteRevision,

      salesPrice: qli.SalesPrice || 0,
      itemPrice: qli.UnitPrice || 0,
      productDiscount: qli.Discount || 0,
      quoteLineVerticle: qli.ProductVertical || null,
      quoteLineId: qli.Id,

      costSheetId: costItem.costSheetId || null,
      costingNumber: costItem.costingNumber || null,
      costingApprovedPrice: costItem.costingApprovedPrice || 0,
      costingTotalPrice: costItem.costingTotalPrice || 0,
      costingType: costItem.costingType || null,
      costSheetItemId: costItem.costSheetItemId || null,
      processCost: costItem.processCost || 0,
      boughtOutCost: costItem.boughtOutCost || 0,
      rmCost: costItem.rmCost || 0
    });

    if (buffer.length >= batchSize) {
      await connection.executeMany(mergeSql, buffer, { autoCommit: false });
      buffer = [];
    }
  }
}
  }

    if (buffer.length > 0) {
      await connection.executeMany(mergeSql, buffer, { autoCommit: false });
    }

    await connection.commit();

    res.json({
      message: 'Streaming bulk processing completed',
      processed: opportunities.length
    });

  } catch (err) {
    console.error(err);
    res.status(500).json({ error: err.message });
  } finally {
    if (connection) {
      try {
        await connection.close();
      } catch (e) {
        console.error(e);
      }
    }
  }
});

// ================= GET =================
app.get('/api/data', async (req, res) => {
  let connection;
  try {
    connection = await oracledb.getConnection({
      user: process.env.ORACLE_USER,
      password: process.env.ORACLE_PASSWORD,
      connectionString: process.env.ORACLE_CONNECTION_STRING,
    });

    const result = await connection.execute(
      `SELECT * FROM xxxx_custom.CT03_SFA_QUOTE_ITEM_COST_0358 FETCH FIRST 10 ROWS ONLY`
    );

    res.json(result.rows);
  } catch (err) {
    res.status(500).json({ error: err.message });
  } finally {
    if (connection) await connection.close();
  }
});

app.listen(PORT, () => {
  console.log(`Server running on http://localhost:${PORT}`);
});