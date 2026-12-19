-- Fabric notebook source

-- METADATA ********************

-- META {
-- META   "kernel_info": {
-- META     "name": "sqldatawarehouse"
-- META   },
-- META   "dependencies": {
-- META     "warehouse": {
-- META       "default_warehouse": "bab79c5a-9e28-4d56-9143-a3a8d74d6c49",
-- META       "known_warehouses": [
-- META         {
-- META           "id": "bab79c5a-9e28-4d56-9143-a3a8d74d6c49",
-- META           "type": "Lakewarehouse"
-- META         }
-- META       ]
-- META     }
-- META   }
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.POPaymentStatusCost;
DELETE FROM Reporting.master.POPaymentStatusCost;

WITH Voyage AS (
    
    SELECT vl.voyageid,vl.shipstatusid,
    STRING_AGG(vl.transrefid,', ') WITHIN GROUP (ORDER BY vl.transrefid) AS transrefid,
    max(orderer) as orderer,max(site) AS site,max(createddate) as createddate
    FROM (
        SELECT distinct v.voyageid,v.shipstatusid,
        CASE WHEN l.transrefid is not null THEN l.transrefid
            WHEN v.bookingref is not null THEN v.bookingref
            ELSE v.shipdescription END AS transrefid,
        CASE WHEN p.orderer is null THEN t.createdby ELSE p.orderer END AS orderer,
        CASE WHEN p.inventsiteid is null THEN t.tosite ELSE p.inventsiteid END AS site,
        CASE WHEN p.createddatetime is null THEN t.createddatetime ELSE p.createddatetime END AS createddate
        FROM  [LH_CSF_D365_Insights].[master].[voyages_header] v 
        LEFT JOIN [LH_CSF_D365_Insights].[master].[voyages_line] l ON v.voyageid=l.voyageid
        LEFT JOIN [LH_CSF_D365_Insights].[master].[purchase_orders_header] p 
            ON p.ordernumber=CASE WHEN l.transrefid is not null THEN l.transrefid
            WHEN v.bookingref is not null THEN v.bookingref
            ELSE LEFT(UPPER(v.shipdescription),9) END
        LEFT JOIN [LH_CSF_D365_Insights].[master].[transfer_orders_header] t 
            ON t.transferid = CASE WHEN l.transrefid is not null THEN l.transrefid
            WHEN v.bookingref is not null THEN v.bookingref
            ELSE LEFT(UPPER(v.shipdescription),9) END
        ) AS vl
    GROUP BY vl.voyageid,vl.shipstatusid

)

INSERT INTO Reporting.master.POPaymentStatusCost(
    
    CostArea,Orderer,Site,POCreatedDate,PONumber,POVendor,POStatus,POApprovalStatus,VoyageNumber,CostType,CostCategory,CostValue,
    EstimatedCost,ActualCost,CostCurrency,EstimateVoucher,EstimateAdjDate,EstimateAdjAmount,InvoiceNumber,costrecid
)
SELECT costarea AS CostArea,
CASE WHEN costarea='Voyage' THEN v.orderer
    WHEN costarea='Transfer order' THEN t.createdby
    ELSE p.orderer END AS Orderer,
CASE WHEN costarea='Voyage' THEN v.site 
    WHEN costarea='Transfer order' THEN t.tosite
    ELSE p.inventsiteid END AS Site,
CASE WHEN costarea='Voyage' THEN v.createddate 
    WHEN costarea='Transfer order' THEN t.createddatetime
    ELSE p.createddatetime END AS POCreatedDate,
CASE WHEN costarea='Voyage' THEN v.transrefid
    ELSE c.ordernumber END AS PONumber,
CASE WHEN costarea='Voyage' THEN NULL
    WHEN costarea='Transfer order' THEN t.fromsite
    ELSE CONCAT(p.orderaccount,'-',p.purchname) END AS POVendor,
CASE WHEN costarea='Voyage' THEN v.shipstatusid 
    WHEN costarea='Transfer order' THEN t.transferstatus
    ELSE p.purchstatus END AS POStatus,
p.approvalstatus AS POApprovalStatus,
CASE WHEN costarea IN ('Purchase order','Transfer order') THEN vl.voyageid
    ELSE c.voyagenumber END AS VoyageNumber,
costtypecode AS CostType,
category AS CostCategory,
costvalue AS CostValue,
estimatedcost AS EstimatedCost,
actualcost AS ActualCost,
c.currency AS CostCurrency,
e.EstimateVoucher,
e.EstimateAdjDate,
e.EstimateAdjAmount,
i.InvoiceNumber,
c.recid AS costrecid
--INTO Reporting.master.POPaymentStatusCost
FROM [LH_CSF_D365_Insights].[master].[purchase_orders_additional_cost] c
LEFT JOIN (SELECT distinct voyageid, transrefid,transtype FROM [LH_CSF_D365_Insights].[master].[voyages_line]) vl ON vl.transtype=c.costarea AND vl.transrefid=c.ordernumber
LEFT JOIN [LH_CSF_D365_Insights].[master].[purchase_orders_header] p ON c.ordernumber=p.ordernumber AND c.costarea='Purchase order'
LEFT JOIN [LH_CSF_D365_Insights].[master].[transfer_orders_header] t ON c.ordernumber=t.transferid AND c.costarea='Transfer order'
LEFT JOIN Voyage v ON v.voyageid=c.voyagenumber AND c.costarea='Voyage'
LEFT JOIN (
    SELECT ordernumber,itmcosttypeid,voucher AS EstimateVoucher,MAX(transdate)AS EstimateAdjDate,sum(costamountadjustment) AS EstimateAdjAmount
    FROM [LH_CSF_D365_Insights].[master].[purchase_orders_additional_cost_allocation_adjustment]
    WHERE left(voucher,3)='IVR' 
    GROUP BY ordernumber,itmcosttypeid,voucher
) e ON e.ordernumber=c.ordernumber AND e.itmcosttypeid=c.costtypecode
LEFT JOIN (
    SELECT costrecid,STRING_AGG(invoice,', ') WITHIN GROUP (ORDER BY invoicedate,invoice) AS InvoiceNumber
    FROM [LH_CSF_D365_Insights].[master].[purchase_orders_additional_cost_invoice]
    GROUP BY  costrecid
) i ON i.costrecid=c.recid




-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.POPaymentStatusCostInvoice;
DELETE FROM Reporting.master.POPaymentStatusCostInvoice;

WITH CostInvoice AS (

    SELECT vi.voucher AS InvoiceVoucher,
    g.journalnum AS InvoiceJournalNum,
    gh.posteddatetime AS InvoicePostedDate,
    vi.createdby AS InvoiceBy,
    CONCAT(vi.vendaccount,'-',v.vendname) AS CostVendor,
    vi.duedate AS InvoiceDueDate,
    g.amountcurcredit AS InvoiceAmount,
    g.currencycode AS InvoiceCurrency,
    g.description AS InvoiceDesc
    FROM [LH_CSF_D365_Insights].[master].[vendor_invoice_header] vi 
    LEFT JOIN [LH_CSF_D365_Insights].[master].[vendors] v ON v.vendnumber=vi.vendaccount
    LEFT JOIN (SELECT * FROM [LH_CSF_D365_Insights].[master].[general_ledger_line] WHERE amountcurcredit!=0) g ON g.voucher=vi.voucher
    LEFT JOIN [LH_CSF_D365_Insights].[master].[general_ledger_header] gh ON gh.journalnum=g.journalnum

)

INSERT INTO Reporting.master.POPaymentStatusCostInvoice(
    
    costrecid,InvoiceVoucher,InvoiceJournalNum,InvoicePostedDate,InvoiceNumber,InvoiceDate,InvoiceBy,
    CostVendor,InvoiceDueDate,InvoiceCost,InvoiceAmount,InvoiceCurrency,InvoiceDesc,[Key],recid
)
SELECT distinct i.costrecid,
vi.InvoiceVoucher,
vi.InvoiceJournalNum,
vi.InvoicePostedDate,
i.invoice AS InvoiceNumber,
i.invoicedate AS InvoiceDate,
vi.InvoiceBy,
vi.CostVendor,
vi.InvoiceDueDate,
i.invoiceamount AS InvoiceCost,
vi.InvoiceAmount,
i.currencycode AS InvoiceCurrency,
vi.InvoiceDesc,
CONCAT(i.costrecid,'-',vi.InvoiceVoucher) AS [Key],
i.recid
--INTO Reporting.master.POPaymentStatusCostInvoice
FROM [LH_CSF_D365_Insights].[master].[purchase_orders_additional_cost_invoice] i
LEFT JOIN CostInvoice vi ON vi.InvoiceVoucher=i.voucher


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.POPaymentStatusCostPayment;
DELETE FROM Reporting.master.POPaymentStatusCostPayment;

WITH CostInvoice AS (

    SELECT vi.voucher AS InvoiceVoucher,
    g.journalnum AS InvoiceJournalNum,
    gh.posteddatetime AS InvoicePostedDate,
    vi.createdby AS InvoiceBy,
    CONCAT(vi.vendaccount,'-',v.vendname) AS CostVendor,
    vi.duedate AS InvoiceDueDate,
    g.amountcurcredit AS InvoiceAmount,
    g.currencycode AS InvoiceCurrency,
    g.description AS InvoiceDesc
    FROM [LH_CSF_D365_Insights].[master].[vendor_invoice_header] vi 
    LEFT JOIN [LH_CSF_D365_Insights].[master].[vendors] v ON v.vendnumber=vi.vendaccount
    LEFT JOIN (SELECT * FROM [LH_CSF_D365_Insights].[master].[general_ledger_line] WHERE amountcurcredit!=0) g ON g.voucher=vi.voucher
    LEFT JOIN [LH_CSF_D365_Insights].[master].[general_ledger_header] gh ON gh.journalnum=g.journalnum

),
CostPayment AS (

    SELECT inv.offsettransvoucher AS InvoiceVoucher,
    pay.offsettransvoucher AS PaymentVoucher,
    gl.journalnum AS PaymentJournalNum,
    gh.posteddatetime AS PaymentPostedDate,
    gl.offsetaccount AS PaymentOffset,
    gl.amountcurdebit AS PaymentAmount,
    gl.currencycode AS PaymentCurrency,
    paymmode AS PaymentMethod,
    payment AS PaymentTerms,
    gl.approver AS PaymentApprover
    FROM (SELECT * From [LH_CSF_D365_Insights].[master].[vendor_settlement] WHERE offsettransvoucher like 'PAYV%') inv
    LEFT JOIN (SELECT distinct settlementgroup,offsettransvoucher FROM [LH_CSF_D365_Insights].[master].[vendor_settlement] WHERE offsettransvoucher like 'APV%') pay ON inv.settlementgroup=pay.settlementgroup
    LEFT JOIN [LH_CSF_D365_Insights].[master].[general_ledger_line]  gl ON gl.voucher=pay.offsettransvoucher
    LEFT JOIN [LH_CSF_D365_Insights].[master].[general_ledger_header]  gh ON gh.journalnum=gl.journalnum

)

INSERT INTO Reporting.master.POPaymentStatusCostPayment(
    
    costrecid,InvoiceVoucher,InvoiceNumber,InvoiceDate,
    PaymentVoucher,PaymentJournalNum,PaymentPostedDate,PaymentApprover,PaymentAmount,PaymentCurrency,
    PaymentTerms,PaymentMethod,[Key]
)
SELECT i.costrecid,
vi.InvoiceVoucher,
i.invoice AS InvoiceNumber,
i.invoicedate AS InvoiceDate,
vp.PaymentVoucher,
vp.PaymentJournalNum,
vp.PaymentPostedDate,
vp.PaymentApprover,
vp.PaymentAmount,
vp.PaymentCurrency,
vp.PaymentTerms,
vp.PaymentMethod,
CONCAT(i.costrecid,'-',vi.InvoiceVoucher) AS [Key]
--INTO Reporting.master.POPaymentStatusCostPayment
FROM [LH_CSF_D365_Insights].[master].[purchase_orders_additional_cost_invoice] i
LEFT JOIN CostInvoice vi ON vi.InvoiceVoucher=i.voucher
LEFT JOIN CostPayment vp ON vp.InvoiceVoucher=vi.InvoiceVoucher


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
