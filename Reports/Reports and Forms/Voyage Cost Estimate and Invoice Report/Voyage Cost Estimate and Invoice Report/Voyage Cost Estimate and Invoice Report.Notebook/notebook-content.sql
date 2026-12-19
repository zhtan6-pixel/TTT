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

--DROP TABLE IF EXISTS Reporting.master.VoyageCostEstimateInvoiceJournal;
DELETE FROM Reporting.master.VoyageCostEstimateInvoiceJournal;
WITH VoyageCost AS(
	
	SELECT c.costarea AS CostArea,
	c.ordernumber AS OrderNumber,
	c.voyagenumber AS VoyageNumber,
	c.costtypecode AS CostType,
	c.category AS Category,
	c.costvalue AS CostValue,
	c.estimatedcost AS EstCost,
	c.estimatedcurrency AS EstCurrency,
	c.actualcost AS ActualCost,
	c.currency AS Currency,
	CASE WHEN c.costarea='Voyage' THEN v.CreatedBy
		WHEN c.costarea='Purchase order' THEN p.orderer
		WHEN c.costarea='Transfer order' THEN t.createdby
		ELSE NULL END AS CreatedBy,
	CONCAT(c.ordernumber,'-',c.costtypecode) AS [Key],
    c.recid
	FROM master.purchase_orders_additional_cost c
	LEFT JOIN (
		SELECT vl.voyageid,vl.transtype,vl.transrefid,
		ROW_NUMBER()OVER(PARTITION BY vl.voyageid ORDER BY vl.recid) AS pick,
		ISNULL(p.orderer,t.createdby) AS CreatedBy
		FROM master.voyages_line vl
		LEFT JOIN master.purchase_orders_header p ON p.ordernumber=vl.transrefid AND vl.transtype='Purchase order'
		LEFT JOIN master.transfer_orders_header t ON t.transferid=vl.transrefid AND vl.transtype='Transfer order receive'
	) v ON v.voyageid=c.voyagenumber AND v.pick=1
	LEFT JOIN master.purchase_orders_header p ON p.ordernumber=c.ordernumber AND c.costarea='Purchase order'
	LEFT JOIN master.transfer_orders_header t ON t.transferid=c.ordernumber AND c.costarea='Transfer order'
	
)
INSERT INTO Reporting.master.VoyageCostEstimateInvoiceJournal(
    JournalNum,Posted,PostedDateTime,InvoicedBy,JournalName,Date,Voucher,AccountType,
    Account,AccountName,InvoiceDate,Invoice,Debit,Credit,Currency,Description,PONumber,
    CostType,CostArea,InvCost,EstCost,EstCurrency,EstBy,OffsetAccountType,OffsetAccount,recid
)
SELECT * 
--INTO Reporting.master.VoyageCostEstimateInvoiceJournal
FROM (
    SELECT h.journalnum AS JournalNum,
    h.posted AS Posted,
    h.posteddatetime AS PostedDateTime,
    h.modifiedby AS InvoicedBy,
    h.journalname AS JournalName,
    l.transdate AS Date,
    l.voucher AS Voucher,
    l.accounttype AS AccountType,
    l.account AS Account,l.accountname AS AccountName,
    l.documentdate AS InvoiceDate,l.invoice AS Invoice,
    l.amountcurdebit AS Debit,l.amountcurcredit AS Credit,l.currencycode AS Currency,
    l.description AS Description,
    CASE WHEN CHARINDEX('-', REVERSE(l.description))>0 THEN 
    LEFT(l.description, LEN(l.description) - CHARINDEX('-', REVERSE(l.description))) 
    ELSE NULL END AS PONumber,
    CASE WHEN CHARINDEX('-', REVERSE(l.description))>1 
        THEN RIGHT(l.description, CHARINDEX('-', REVERSE(l.description)) - 1) 
        ELSE NULL END AS CostType,
    c.CostArea,
    NULL AS InvCost,
    c.EstCost,c.Currency AS EstCurrency,c.CreatedBy AS EstBy,
    l.offsetaccounttype AS OffsetAccountType,l.offsetaccount AS OffsetAccount,
    l.recid
    
    FROM master.general_ledger_header h
    INNER JOIN master.general_ledger_line l ON h.journalnum=l.journalnum
    LEFT JOIN (
        SELECT CostArea,OrderNumber,CostType,SUM(EstCost) AS EstCost,Currency,CreatedBy,[Key]
        FROM VoyageCost
        GROUP BY OrderNumber,CostType,Currency,CreatedBy,CostArea,[Key]
    ) c ON RTRIM(l.description) =c.[Key]
    WHERE h.journaltype='Vendor invoice recording'
    AND h.posted=0 
    AND journalname='APInv-WF'
    
    UNION ALL

    SELECT h.journalnum AS JournalNum,
    h.posted AS Posted,
    h.posteddatetime AS PostedDateTime,
    h.modifiedby AS InvoicedBy,
    h.journalname AS JournalName,
    l.transdate AS Date,
    l.voucher AS Voucher,
    l.accounttype AS AccountType,
    l.account AS Account,l.accountname AS AccountName,
    l.documentdate AS InvoiceDate,l.invoice AS Invoice,
    l.amountcurdebit AS Debit,l.amountcurcredit AS Credit,l.currencycode AS Currency,
    l.description AS Description,
    c.OrderNumber AS PONumber,
    c.CostType,
    c.CostArea,
    i.invoiceamount AS InvCost,
    c.EstCost,
    c.Currency AS EstCurrency,
    c.CreatedBy AS EstBy,
    l.offsetaccounttype AS OffsetAccountType,l.offsetaccount AS OffsetAccount,
    l.recid
    FROM master.general_ledger_header h
    INNER JOIN master.general_ledger_line l ON h.journalnum=l.journalnum
    INNER JOIN master.purchase_orders_additional_cost_invoice i ON i.voucher=l.voucher
    LEFT JOIN VoyageCost c ON c.recid=i.costrecid
    WHERE h.journaltype='Vendor invoice recording'
    AND h.posted=1
) AS Temp

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.VoyageCostEstimateInvoiceVoyageCost;
DELETE FROM Reporting.master.VoyageCostEstimateInvoiceVoyageCost;

With OrderVoyage AS (
	SELECT transrefid,STRING_AGG(voyageid,', ') AS voyageid
	FROM(
	SELECT DISTINCT transrefid,voyageid
	FROM master.voyages_line
	) AS tmp
	GROUP BY transrefid
),
VoyageOrder AS (
	

	SELECT voyageid,STRING_AGG(transrefid,', ') AS transrefid,shipdescription
	FROM(
	SELECT DISTINCT l.transrefid,h.voyageid,h.shipdescription
	FROM master.voyages_header h
	LEFT JOIN master.voyages_line l ON h.voyageid=l.voyageid
	) AS tmp
	
	GROUP BY voyageid,shipdescription
)

INSERT INTO Reporting.master.VoyageCostEstimateInvoiceVoyageCost(

	CostArea,OrderNumber,VoyageNumber,CostType,Description,Category,CostValue,EstCost,EstCurrency,ActualCost,Currency,EstimatedBy,
	Invoice,InvCost,JournNum,Voucher,IsInvoiced

)

SELECT c.costarea AS CostArea,
ISNULL(ISNULL(vo.transrefid,vo.shipdescription),c.ordernumber) AS OrderNumber,
ISNULL(c.voyagenumber,vy.voyageid) AS VoyageNumber,
c.costtypecode AS CostType,
CONCAT(ISNULL(ISNULL(vo.transrefid,vo.shipdescription),c.ordernumber),'-',c.costtypecode) AS Description,
c.category AS Category,
c.costvalue AS CostValue,	
c.estimatedcost AS EstCost,
c.estimatedcurrency AS EstCurrency,
c.actualcost AS ActualCost,
c.currency AS Currency,
CASE WHEN c.costarea='Voyage' THEN v.CreatedBy
	WHEN c.costarea='Purchase order' THEN p.orderer
	WHEN c.costarea='Transfer order' THEN t.createdby
	ELSE NULL END AS EstimatedBy,
i.invoice  AS Invoice,
i.invoiceamount AS InvCost,
i.journalnum AS JournNum,
i.voucher AS Voucher,
CASE WHEN i.invoice is null THEN 'No' ELSE 'Yes' END AS IsInvoiced
--INTO Reporting.master.VoyageCostEstimateInvoiceVoyageCost
FROM master.purchase_orders_additional_cost c
LEFT JOIN (
	SELECT vl.voyageid,vl.transtype,vl.transrefid,
	ROW_NUMBER()OVER(PARTITION BY vl.voyageid ORDER BY vl.recid) AS pick,
	ISNULL(p.orderer,t.createdby) AS CreatedBy
	FROM master.voyages_line vl
	LEFT JOIN master.purchase_orders_header p ON p.ordernumber=vl.transrefid AND vl.transtype='Purchase order'
	LEFT JOIN master.transfer_orders_header t ON t.transferid=vl.transrefid AND vl.transtype='Transfer order receive'
) v ON v.voyageid=c.voyagenumber AND v.pick=1
LEFT JOIN master.purchase_orders_header p ON p.ordernumber=c.ordernumber AND c.costarea='Purchase order'
LEFT JOIN master.transfer_orders_header t ON t.transferid=c.ordernumber AND c.costarea='Transfer order'
LEFT JOIN (
	SELECT i.costrecid,STRING_AGG(i.invoice,', ') WITHIN GROUP (ORDER BY i.recid ASC) AS invoice,
	STRING_AGG(CAST(i.invoicedate AS DATE),', ') WITHIN GROUP (ORDER BY i.recid ASC) AS invoicedate,
	STRING_AGG(l.journalnum,', ') WITHIN GROUP (ORDER BY i.recid ASC) AS journalnum,
	STRING_AGG(l.voucher,', ') WITHIN GROUP (ORDER BY i.recid ASC) AS voucher,
	SUM(i.invoiceamount) AS invoiceamount
	FROM  master.purchase_orders_additional_cost_invoice i 
	LEFT JOIN master.general_ledger_line l ON i.voucher=l.voucher AND accounttype='Vendor'
	GROUP BY i.costrecid
) i ON i.costrecid=c.recid
LEFT JOIN OrderVoyage vy ON vy.transrefid=c.ordernumber
LEFT JOIN VoyageOrder vo ON vo.voyageid=c.voyagenumber

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
