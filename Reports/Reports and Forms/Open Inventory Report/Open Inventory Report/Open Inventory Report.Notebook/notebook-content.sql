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

--DROP TABLE Reporting.master.OpenInventoryTemp;

DELETE FROM Reporting.master.OpenInventoryTemp;
INSERT INTO Reporting.master.OpenInventoryTemp (
	Site,Item,ItemName,LotId,BatchId,Reference,OrderNum,ItemArrival,Voyage,DlvTerm,DlvMode,Orderer,OrderStatus,IssueStatus,ReceiptStatus,StatusDate,InventDate,Received,
	PhysicalInvDate,Invoiced,InvoiceDate,InvoiceNum,Qty,Unit,OpenQty,NotInvoicedQty,RecvNotInvoicedQty
)

SELECT t.[inventsiteid] AS [Site],
	t.[itemid] AS Item,
	CONCAT(t.[itemid],' - ',p.[name]) AS ItemName,
	t.[lotid] AS LotId,
	t.batchid AS BatchId,
	t.[type] AS Reference,
	t.[referenceid] AS OrderNum,
	ISNULL(ar.journalid,ar2.journalid) AS ItemArrival,
	vl.voyageid AS Voyage,
	po.dlvterm AS DlvTerm,
	ISNULL(po.dlvmode,tr.dlvmodeid) AS DlvMode,
	ISNULL(po.orderer,tr.createdby) AS Orderer,
	ISNULL(po.purchstatus,tr.transferstatus) AS OrderStatus,
	t.issue AS IssueStatus,
	t.receipt AS ReceiptStatus,	
	t.[dateexpected] AS StatusDate,
	CASE WHEN t.[dateinvent]!='1900-01-01' THEN t.[dateinvent] ELSE NULL END AS InventDate,
	CASE WHEN datephysical!='1900-01-01' THEN 'Yes' ELSE 'No' END AS Received,
	CASE WHEN t.[datephysical]!='1900-01-01' THEN t.[datephysical] ELSE NULL END AS PhysicalInvDate,
	CASE WHEN t.[invoiceid] is not null THEN 'Yes' ELSE 'No' END AS Invoiced,
	ISNULL(CAST(vi.invoicedate AS DATE),CAST(ci.invoicedate AS DATE)) AS InvoiceDate,	
	t.[invoiceid] AS InvoiceNum,
	t.[qty] AS Qty,
	t.[unit] AS Unit,
	CASE WHEN t.type IN ('Inventory adjustment','Counting','Transfer','BOM','Production','BOM line','Transaction')
    OR (t.[datephysical] !='1900-01-01' AND t.invoiceid is not null) 
	OR (t.type IN ('Transfer order receive','Goods in transit') AND t.receipt IN ('Purchased')) 
	OR (t.type IN ('Transfer order shipment','Goods in transit') AND t.issue IN ('Sold')) THEN t.[qty] ELSE 0 END AS OpenQty,
    CASE WHEN (t.receipt NOT IN ('Purchased') AND type IN ('Transfer order receive','Goods in transit','Purchase order'))
    THEN t.[qty] ELSE 0 END AS NotInvoicedQty,
	CASE WHEN (t.receipt NOT IN ('Purchased') AND type IN ('Transfer order receive','Goods in transit','Purchase order')) AND datephysical!='1900-01-01'
	THEN t.[qty] ELSE 0 END AS RecvNotInvoicedQty
--INTO Reporting.master.OpenInventoryTemp
FROM [LH_CSF_D365_Insights].[master].[inventory_transactions] t
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] p ON p.itemnumber=t.itemid
LEFT JOIN [LH_CSF_D365_Insights].[master].[purchase_orders_header] po ON po.ordernumber=t.referenceid AND t.type='Purchase order'
LEFT JOIN [LH_CSF_D365_Insights].[master].[transfer_orders_header] tr ON tr.transferid=t.referenceid AND t.type like 'Transfer order%'
LEFT JOIN [LH_CSF_D365_Insights].[master].[vendor_invoice_header] vi ON vi.purchid=t.referenceid AND vi.invoiceid=t.invoiceid AND t.type='Purchase order'
LEFT JOIN [LH_CSF_D365_Insights].[master].[customer_invoice_header] ci ON ci.ordernumber=t.referenceid AND ci.invoicenumber=t.invoiceid AND t.type='Sales order'
LEFT JOIN [LH_CSF_D365_Insights].[master].[item_arrival_line] ar ON ar.itemid=t.itemid AND ar.inventtransid=t.[lotid]
LEFT JOIN [LH_CSF_D365_Insights].[master].[item_arrival_line] ar2 ON ar2.itemid=t.itemid AND ar2.inventtransid=t.[referencelotid]
LEFT JOIN [LH_CSF_D365_Insights].[master].[voyages_line] vl ON vl.itemid=t.itemid AND vl.inventtransid=t.lotid
WHERE p.itemgroupname!='Service Fee' AND p.itemgroupname!='PACKAGE MATERIAL'


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.OpenInventorySite;
DELETE FROM Reporting.master.OpenInventorySite;

INSERT INTO Reporting.master.OpenInventorySite (
	Site,Item,ItemName,OpenQty,NotInvoicedQty,RecvNotInvoicedQty,Unit
)

SELECT Site,Item,ItemName,
SUM(OpenQty) AS OpenQty,
SUM(NotInvoicedQty) AS NotInvoicedQty,
SUM(RecvNotInvoicedQty) AS RecvNotInvoicedQty,
Unit
--INTO Reporting.master.OpenInventorySite
FROM Reporting.master.OpenInventoryTemp
GROUP BY Site,Item,ItemName,Unit
HAVING SUM(OpenQty)<0

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.OpenInventoryBatch;
DELETE FROM Reporting.master.OpenInventoryBatch;

INSERT INTO Reporting.master.OpenInventoryBatch (
	Site,Item,ItemName,BatchId,OpenQty,NotInvoicedQty,RecvNotInvoicedQty,RecvOrderNum,Unit,DateAsOf,[Key]
)

SELECT Site,Item,ItemName,BatchId,
SUM(OpenQty) AS OpenQty,
SUM(NotInvoicedQty) AS NotInvoicedQty,
SUM(RecvNotInvoicedQty) AS RecvNotInvoicedQty,
STRING_AGG(CAST(CASE WHEN  RecvNotInvoicedQty>0 THEN CONCAT(OrderNum,' [',Orderer,']') ELSE NULL END AS VARCHAR(MAX)),', ') AS RecvOrderNum,
Unit,
MAX(PhysicalInvDate) AS DateAsOf,
CONCAT(Site,'-',Item,'-',BatchId) AS [Key]
--INTO Reporting.master.OpenInventoryBatch
FROM Reporting.master.OpenInventoryTemp 
GROUP BY Site,Item,ItemName,BatchId,Unit
HAVING SUM(OpenQty)<0

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.OpenInventory;
DELETE FROM Reporting.master.OpenInventory;

INSERT INTO Reporting.master.OpenInventory (
	Site,Item,ItemName,OpenQty,StatusDate,OrderNum,DlvTerm,Voyage,ItemArrival,LotId,BatchId,Receipt,RecvDate,
    NotInvoicedQty,Orderer,Received,RecvNotInvoicedQty,[Key]
)

SELECT r.Site,r.Item,r.ItemName,b.OpenQty,r.StatusDate,r.OrderNum,r.DlvTerm,r.Voyage,r.ItemArrival,
LotId,r.BatchId,ReceiptStatus AS Receipt,PhysicalInvDate AS RecvDate,r.NotInvoicedQty,Orderer,Received,r.RecvNotInvoicedQty,
CONCAT(r.Site,'-',r.Item,'-',r.BatchId) AS [Key]
--INTO Reporting.master.OpenInventory
FROM Reporting.master.OpenInventoryTemp r
LEFT JOIN Reporting.master.OpenInventoryBatch b ON r.Site=b.Site AND r.Item=b.Item AND r.BatchId=b.BatchId
WHERE CONCAT(r.Site,'-',r.Item,'-',r.BatchId) IN (
	SELECT CONCAT(Site,'-',Item,'-',BatchId) 
	FROM Reporting.master.OpenInventoryBatch
)
AND r.NotInvoicedQty>0

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
