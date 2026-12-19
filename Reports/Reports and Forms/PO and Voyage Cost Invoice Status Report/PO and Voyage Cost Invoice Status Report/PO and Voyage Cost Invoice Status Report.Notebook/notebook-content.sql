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

-- MARKDOWN ********************

-- ###### PO Invoice

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.POVoyageCostInvoiceReportPOInvoice;
DELETE FROM Reporting.master.POVoyageCostInvoiceReportPOInvoice;

INSERT INTO Reporting.master.POVoyageCostInvoiceReportPOInvoice(
    OrderNum,InvoiceNum,InvDate,Voucher,InvAmount,Currency,InvAmountCAD,InvoiceBy
)

SELECT purchid AS OrderNum,
invoiceid AS InvoiceNum,
CAST(invoicedate AS Date) AS InvDate,
voucher AS Voucher,
invoiceamount AS InvAmount,
currencycode AS Currency,
invoiceamount*exchrate/100 AS InvAmountCAD,
createdby AS InvoiceBy
--INTO Reporting.master.POVoyageCostInvoiceReportPOInvoice
FROM master.vendor_invoice_header
WHERE purchid is not null

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Voyage Cost

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.POVoyageCostInvoiceReportVoyageCost;
DELETE FROM Reporting.master.POVoyageCostInvoiceReportVoyageCost;

WITH VoyageInvoice AS (
	SELECT ordernumber,shipcosttypeid,currencycode,
	STRING_AGG(CONCAT(invoice,' [',invoicedate,']'),', ') WITHIN GROUP (ORDER BY invoicedate,voucher) AS invoice,
	STRING_AGG(voucher,', ') WITHIN GROUP (ORDER BY invoicedate,voucher) AS voucher
	FROM (
	SELECT distinct ordernumber,shipcosttypeid,currencycode,invoice,CAST(invoicedate AS DATE) AS invoicedate,voucher
		FROM master.purchase_orders_additional_cost_allocation
		WHERE costtype='Actual' ANd ordertype='Purchase order'
	
	) AS Temp
	GROUP BY ordernumber,shipcosttypeid,currencycode
)
INSERT INTO Reporting.master.POVoyageCostInvoiceReportVoyageCost(

	OrderNum,CostType,Currency,Estimate,Actual,EstimateCAD,ActualCAD,Invoice,Voucher

)
SELECT a.ordernumber AS OrderNum,
a.shipcosttypeid AS CostType,
a.currencycode AS Currency,
SUM(CASE WHEN a.costtype='Estimate' THEN a.allocatedamount ELSE 0 END) AS Estimate,
SUM(CASE WHEN a.costtype='Actual' THEN a.allocatedamount ELSE NULL END) AS Actual,
SUM(CASE WHEN a.costtype='Estimate' THEN a.allocatedamount*a.exchrate/100 ELSE 0 END) AS EstimateCAD,
SUM(CASE WHEN a.costtype='Actual' THEN a.allocatedamount*a.exchrate/100 ELSE NULL END) AS ActualCAD,
MIN(b.invoice) AS Invoice,
MIN(b.voucher) AS Voucher
--INTO Reporting.master.POVoyageCostInvoiceReportVoyageCost
FROM master.purchase_orders_additional_cost_allocation a
LEFT JOIN VoyageInvoice b ON b.ordernumber=a.ordernumber ANd a.shipcosttypeid=b.shipcosttypeid AND a.currencycode=b.currencycode
WHERE a.ordertype='Purchase order' 
AND (a.shipcosttypeid is not null OR (a.shipcosttypeid is null ANd ABS(a.allocatedamount)>0))
GROUP BY a.ordernumber,a.shipcosttypeid,a.currencycode
ORDER BY a.ordernumber,a.shipcosttypeid

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Purchase Orders

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.POVoyageCostInvoiceReportPO;
DELETE FROM Reporting.master.POVoyageCostInvoiceReportPO;

WITH POInvoice AS (
    SELECT OrderNum,
    STRING_AGG(CONCAT(InvoiceNum,' [',InvDate,']'),', ')WITHIN GROUP(ORDER BY InvDate,Voucher) AS Invoice,
    STRING_AGG(Voucher,', ')WITHIN GROUP(ORDER BY InvDate,Voucher) AS Voucher,
    STRING_AGG(InvoiceBy,', ')WITHIN GROUP(ORDER BY InvDate,Voucher) AS InvoiceBy,
    MIN(Currency) AS Currency,
    SUM(InvAmount) AS InvAmount,
    SUM(InvAmountCAD) AS InvAmountCAD
    FROM Reporting.master.POVoyageCostInvoiceReportPOInvoice
    GROUP BY OrderNum
),
POReceiveDate AS (
      
   
    SELECT OrderNumber,MIN(ReceivedDate) AS ReceivedDate,
    SUM(Inventory00) AS Inventory00,
    SUM(Inventory60) AS Inventory60,
    SUM(CostPhysical) AS CostPhysical 
    FROM (
        SELECT t.referenceid AS OrderNumber,
        MIN(t.datephysical) AS ReceivedDate,
        v.inventory00 AS Inventory00,
        v.inventory60 AS Inventory60,
        SUM(costamountposted) AS CostPhysical
        FROM master.inventory_transactions t
        LEFT JOIN (
            SELECT voucher,
            sum(CASE WHEN ledgeraccount like '070060%' AND iscredit=1 THEN accountingcurrencyamount*-1 ELSE 0 END) AS inventory60,
            sum(CASE WHEN ledgeraccount like '070000%' AND iscredit=0 THEN accountingcurrencyamount ELSE 0 END) AS inventory00
            FROM master.ledger_voucher_transactions 
            WHERE ledgeraccount like '070060%'
            OR ledgeraccount like '070000%'
            GROUP BY voucher
        ) v ON v.voucher=t.voucherphysical
        WHERE t.type='Purchase order'
        AND t.datephysical!='1900-01-01' AND t.receipt is not null
        GROUP BY t.referenceid,v.inventory00,v.inventory60
) AS Temp
GROUP BY OrderNumber

),
VoyageInvoice AS (
    SELECT OrderNum,
    --STRING_AGG(CONCAT(CostType,'::',ISNULL(Invoice,'No invoice')),', ')WITHIN GROUP (ORDER BY CostType,Voucher) AS VoyInvoice,
    --STRING_AGG(CONCAT(CostType,'::',ISNULL(Voucher,'No invoice')),', ')WITHIN GROUP (ORDER BY CostType,Voucher) AS VoyVoucher,
    SUM(EstimateCAD) AS EstimateCAD,
    SUM(CASE WHEN ActualCAD is not null THEN EstimateCAD ELSE NULL END) AS InvEstimateCAD,
    SUM(ActualCAD) AS ActualCAD,
    SUM(CASE WHEN ActualCAD is null THEN EstimateCAD ELSE NULL END) AS NotInvEstimateCAD,
    STRING_AGG(CASE WHEN ActualCAD is null THEN CostType ELSE NULL END,', ')WITHIN GROUP (ORDER BY CostType,Voucher) aS CostNotInvoiced
    FROM Reporting.master.POVoyageCostInvoiceReportVoyageCost
    GROUP BY OrderNum
)
INSERT INTO Reporting.master.POVoyageCostInvoiceReportPO(
    [OrderNum],[PurchaseType],[PurchaseStatus],[ApprovalStatus],[DocStatus],[Vendor],[VendGroup],
    [Reference],[OrderDate],[Orderer],[WFType],[DeliveryTerm],[Site],[PaymTerm],[PaymMethod],
    [ReceivedDate],[ReceivedAmountCAD],[ETADate],[Currency],[PurchaseAmount],[TaxAmount],[POTotalAmount],
    [POReceived],[DaysSinceReceived],[POInvoiced],[Invoice],[InvAmount],[InvAmountCAD],[EstimateCAD],[InvEstimateCAD],
    [ActualCAD],[NotInvEstimateCAD],[CostNotInvoiced]
)
SELECT t.*,
CASE WHEN t.ReceivedDate is null then 'No' ELSE 'Yes' END AS POReceived,
CASE WHEN DATEDIFF(day,t.ReceivedDate,GETDATE())<=60 THEN '0-60 Days'
    WHEN DATEDIFF(day,t.ReceivedDate,GETDATE())<=120 THEN '61-120 Days'
    WHEN DATEDIFF(day,t.ReceivedDate,GETDATE())>120 THEN 'More than 120 Days'
    ELSE NULL END AS DaysSinceReceived,
CASE WHEN i.Invoice is not null or t.DocStatus='Invoice' then 'Yes' ELSE 'No' ENd AS POInvoiced,
i.Invoice AS Invoice,
i.InvAmount AS InvAmount,
i.InvAmountCAD AS InvAmountCAD,
vi.EstimateCAD AS EstimateCAD,
vi.InvEstimateCAD AS InvEstimateCAD,
vi.ActualCAD AS ActualCAD,
vi.NotInvEstimateCAD AS NotInvEstimateCAD,
vi.CostNotInvoiced AS CostNotInvoiced 
--INTO Reporting.master.POVoyageCostInvoiceReportPO
FROM (
    SELECT h.ordernumber AS OrderNum,
    h.purchtype AS PurchaseType,
    h.purchstatus AS PurchaseStatus,
    h.approvalstatus AS ApprovalStatus,
    h.documentstatus AS DocStatus,
    CONCAT(h.orderaccount,' - ',h.purchname) AS Vendor,
    h.vendgroup AS VendGroup,
    h.customerref AS Reference,
    CAST(h.createddatetime AS DATE) AS OrderDate,
    h.orderer AS Orderer,
    h.workflowtype AS WFType,
    h.dlvterm AS DeliveryTerm,
    h.inventsiteid AS Site,
    h.payment AS PaymTerm,
    h.paymmode AS PaymMethod,
    rd.ReceivedDate,
    CASE WHEN rd.Inventory60=0 THEN rd.Inventory00 ELSE rd.Inventory60 END AS ReceivedAmountCAD,
    CAST(h.requestedreceiptdate AS Date) AS ETADate,
    h.currencycode AS Currency,
    sum(l.lineamount) AS PurchaseAmount,
    sum(l.confirmedtaxamount) AS TaxAmount,
    sum(l.lineamount+l.confirmedtaxamount) AS POTotalAmount
    FROM master.purchase_orders_header h
    LEFT JOIN master.purchase_orders_line l ON h.ordernumber=l.ordernumber
    LEFT JOIN POInvoice i ON i.OrderNum=h.ordernumber
    LEFT JOIN VoyageInvoice vi ON vi.OrderNum=h.ordernumber
    LEFT JOIN POReceiveDate rd ON rd.OrderNumber=h.ordernumber
    WHERE h.approvalstatus NOT IN ('Draft','In review','Rejected')
    GROUP BY h.ordernumber,h.purchtype,h.purchstatus,h.approvalstatus,h.documentstatus,
    h.orderaccount,h.purchname,h.vendgroup,
    h.customerref,h.currencycode,
    h.createddatetime,h.orderer,h.workflowtype,
    h.dlvterm,h.inventsiteid,h.payment,h.paymmode,h.requestedreceiptdate,rd.ReceivedDate,rd.CostPhysical,
    CASE WHEN rd.Inventory60=0 THEN rd.Inventory00 ELSE rd.Inventory60 END
) AS t
LEFT JOIN POInvoice i ON i.OrderNum=t.OrderNum
LEFT JOIN VoyageInvoice vi ON vi.OrderNum=t.OrderNum


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
