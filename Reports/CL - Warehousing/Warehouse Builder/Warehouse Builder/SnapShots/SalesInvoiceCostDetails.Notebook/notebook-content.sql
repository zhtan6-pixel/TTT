-- Fabric notebook source

-- METADATA ********************

-- META {
-- META   "kernel_info": {
-- META     "name": "sqldatawarehouse"
-- META   },
-- META   "dependencies": {
-- META     "lakehouse": {
-- META       "default_lakehouse": "29b8ff37-9540-4e15-ab51-ee7e8c34620b",
-- META       "default_lakehouse_name": "LH_CSF_D365_Insights",
-- META       "default_lakehouse_workspace_id": "40954703-5d4a-4ba0-a4b5-284c8857d90f",
-- META       "known_lakehouses": [
-- META         {
-- META           "id": "29b8ff37-9540-4e15-ab51-ee7e8c34620b"
-- META         }
-- META       ]
-- META     },
-- META     "warehouse": {
-- META       "default_warehouse": "ebce9a5a-4772-88cf-4219-d1795d4bcc61",
-- META       "known_warehouses": [
-- META         {
-- META           "id": "ebce9a5a-4772-88cf-4219-d1795d4bcc61",
-- META           "type": "Datawarehouse"
-- META         }
-- META       ]
-- META     }
-- META   }
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.snapshots.SalesInvoiceCostDetails;

TRUNCATE TABLE Reporting.snapshots.SalesInvoiceCostDetails;

DECLARE 
    @asofdate DATE, @start DATE,
    @curr_periodstart DATE, @curr_periodend DATE,
    @prev_periodstart DATE, @prev_periodend DATE

SET @asofdate = CAST(GETDATE() AS DATE)

SET @start = DATEADD(DAY, -54, @asofdate)
 

SELECT
    @curr_periodstart = fp.startdate,
    @curr_periodend = fp.enddate,
    @prev_periodstart = DATEADD(DAY, -28, fp.startdate),
    @prev_periodend = DATEADD(DAY, -28, fp.enddate)
FROM LH_CSF_D365_Insights.[master].fiscal_period fp
WHERE @asofdate BETWEEN fp.startdate AND fp.enddate;

WITH 

FISCALWEEK AS (
SELECT
    [FYEAR] AS [year],
	[FPERIOD] AS [fisperiod],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
	CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
    [WEEKSTART] AS [weekstart],
    [WEEKEND] AS [weekend]
FROM Reporting.snapshots.fiscalweek
),

Manager AS (
SELECT  
	[Customer Account], [Manager]
FROM Reporting.datamart.CustManagers
WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
),

InventStmBase AS (
SELECT  
    fiscalyear AS [glyear], CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [glperiod], 
	[itemid], inventtransid, ISNULL([costamountadjustment], 0) AS [costamountadjustment]
FROM (
	SELECT 
		s.voucher, s.inventtransid, itemid,
		SUM([costamountadjustment]) AS [costamountadjustment]
	FROM [LH_CSF_D365_Insights].[master].[inventory_settlement] s
	WHERE 
		reference = 'Sales order' 
		AND s.posted = 1 AND cancelled = 0
	GROUP BY voucher, s.inventtransid, itemid
) s
INNER JOIN (SELECT DISTINCT fiscalyear, fiscalperiod, voucher FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions]
                WHERE LEFT(ledgeraccount, 6) IN ('210000') AND vouchertype = 'Adjustment vouchers') gl
	ON gl.voucher = s.voucher
GROUP BY 
    [costamountadjustment], [inventtransid], [itemid], fiscalyear, CAST(RIGHT(fiscalperiod, 2) AS SMALLINT)
),

InventStmGL AS (
SELECT
	[glyear], [glperiod], [inventtransid], itemid,
	SUM([costamountadjustment]) AS [costamountadjustment]
FROM InventStmBase
GROUP BY [glyear], [glperiod], [inventtransid], itemid
),


SOReturned AS (
SELECT 
	ordernumber, originsalesorder
FROM  LH_CSF_D365_Insights.[master].sales_orders_header
WHERE salestype = 'Returned order'

),

InventTrans AS (
SELECT
	[lotid], [referenceid], it.itemid, 
	SUM([qty]) AS [qty],
	(CASE 
		WHEN SUM([costamountposted]) = 0 THEN 0
		ELSE SUM([costamountposted]) / NULLIF(SUM([qty]), 0)
	END) AS [unitcost]
FROM [LH_CSF_D365_Insights].[master].[inventory_transactions] it
WHERE 
	[type] = 'Sales order' 
	AND ([issue]  = 'Sold' OR [receipt] = 'Purchased')
GROUP BY [lotid], referenceid, it.itemid
),


Dataset AS (

SELECT
	[year] + '-P' + [period] + '-W' + [periodweek] AS [fiscalendar], h.[voucher],
    CAST(l.[invoicedate] AS DATE) AS [invoicedate], [salesorder], l.[invoicenumber], 
	[custaccount], h.invoiceaccount, [salestype], it.[inventlocationid], it.[inventsiteid],
	(CASE 
		WHEN [salesresponsible] LIKE 'Natalie%' THEN 'Natalie Choi'
		WHEN [salesresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco' 
		WHEN [salesresponsible] = 'Cco' THEN 'CalvinLiu - Cco' 
		ELSE [salesresponsible] 
	END) AS [salesresponsible], 
	l.[itemid], i.[searchname], i.[name], [iscwproduct],	
	-1 * ( ISNULL(it.[qty], 0) / ISNULL(uom.[factor], 1) ) AS [qty], 
	(CASE
		WHEN [iscwproduct] = 1 THEN -1 * ISNULL(it.[cwqty], 0)
		ELSE 0
	END) AS [cwqty], 
	it.[cwunit], [unitprice], l.[salesunit], 
	(CASE
		WHEN c.[emprespnumber] = '000251' AND c.[type] =  'Organization' AND c.[lineofbusinessid] = 'LB035' THEN 0 
		WHEN [iscwproduct] = 1 THEN ISNULL(t.[unitcost], 0) + (ISNULL(ism.[costamountadjustment], 0)/NULLIF(ISNULL(t.[qty], 0),0))
		ELSE (ISNULL(t.[unitcost], 0) + (ISNULL(ism.[costamountadjustment], 0)/ NULLIF(ISNULL(t.[qty], 0), 0))) * ISNULL(uom.[factor], 1)
	END) AS [unitcost]
FROM [LH_CSF_D365_Insights].[master].customer_invoice_line l
INNER JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header h
    ON h.[invoicenumber] = l.[invoicenumber]
	AND ([salestype] = 'Sales order' OR [salestype] = 'Returned order')
LEFT JOIN FISCALWEEK
    ON CAST(l.[invoicedate] AS DATE) BETWEEN [weekstart] AND [weekend]
LEFT JOIN InventTrans t
	ON t.[lotid] = l.[inventtransid]
	AND t.[itemid] = l.[itemid]
LEFT JOIN InventStmGL ism
	ON ism.[inventtransid] = l.[inventtransid]
	AND ism.[itemid] = l.[itemid]
	AND ism.[glyear] = [year]
	AND ism.[glperiod] = [fisperiod]
LEFT JOIN [LH_CSF_D365_Insights].[master].[inventory_transactions] it
	ON it.[lotid] = l.[inventtransid]
	AND it.[itemid] = l.[itemid]
	AND [type] = 'Sales order' 
	AND ([issue]  = 'Sold' OR [receipt] = 'Purchased')
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i
    ON l.[itemid] = i.[itemnumber]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom
    ON l.[itemid] = uom.[itemid]
    AND uom.[tounit] = it.unit
	AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)
LEFT JOIN [LH_CSF_D365_Insights].[master].[customers] c
    ON [custaccount] = c.[accountnum]
WHERE @curr_periodstart <= l.[invoicedate] AND l.[invoicedate]<= @curr_periodend 
)

INSERT INTO Reporting.snapshots.SalesInvoiceCostDetails
SELECT
	[fiscalendar] AS [Fiscal], [invoicedate] AS [Invoice Date], 
	[invoicenumber] AS [Invoice Num], [salesorder] AS [Order Num], [inventlocationid] AS [Location], 
	[inventsiteid] AS [Site], [custaccount] AS [Customer Account], [invoiceaccount] AS [Inv Account], 
	[salestype] AS [Sales Type], [salesresponsible] AS [Salesperson], [itemid] AS [Item], 
	[iscwproduct] AS [Cw Item], [qty] AS [Quantity], [cwqty] AS [Cw Quantity], [unitcost] AS [Unit Cost]
--INTO Reporting.snapshots.SalesInvoiceCostDetails
FROM Dataset


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }
