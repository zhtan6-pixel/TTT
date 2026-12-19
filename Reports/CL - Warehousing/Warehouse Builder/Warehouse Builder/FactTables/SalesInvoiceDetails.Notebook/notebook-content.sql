-- Fabric notebook source

-- METADATA ********************

-- META {
-- META   "kernel_info": {
-- META     "name": "sqldatawarehouse"
-- META   },
-- META   "dependencies": {
-- META     "warehouse": {
-- META       "default_warehouse": "ebce9a5a-4772-88cf-4219-d1795d4bcc61",
-- META       "known_warehouses": [
-- META         {
-- META           "id": "ebce9a5a-4772-88cf-4219-d1795d4bcc61",
-- META           "type": "Datawarehouse"
-- META         },
-- META         {
-- META           "id": "bab79c5a-9e28-4d56-9143-a3a8d74d6c49",
-- META           "type": "Lakewarehouse"
-- META         }
-- META       ]
-- META     }
-- META   }
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.SalesInvoiceDetails;

TRUNCATE TABLE Reporting.datamart.SalesInvoiceDetails

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE,
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
	@week = [PERIODWEEK]
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND]


SELECT TOP 1
    @start = [WEEKSTART]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FPERIOD] = @period
ORDER BY [FYEAR], [FPERIOD];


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
		ELSE SUM([costamountposted]) / SUM([qty])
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
	[packingslipid], [rmanumber], [originsalesorder], [custaccount], h.invoiceaccount, 
	[salestype], it.[wmslocationid], it.[inventlocationid], it.[inventsiteid],
	(CASE 
		WHEN [salesresponsible] LIKE 'Natalie%' THEN 'Natalie Choi'
		WHEN [salesresponsible] IN ('Calvin Liu', 'Cco') THEN 'CalvinLiu - Cco'
		ELSE [salesresponsible] 
	END) AS [salesresponsible], 
	l.[itemid], i.[searchname], i.[name], [iscwproduct],	
	-1 * ( ISNULL(it.[qty], 0) / ISNULL(uom.[factor], 1) ) AS [qty], 
	(CASE
		WHEN [iscwproduct] = 1 THEN -1 * ISNULL(it.[cwqty], 0)
		ELSE 0
	END) AS [cwqty], 
	it.[cwunit], [unitprice], ISNULL(p.[bottomprice], 0) AS [bottomprice], 
	(CASE 
		WHEN [iscwproduct] = 1 THEN ISNULL(p.[bottomprice], 0)
		ELSE ISNULL(p.[bottomprice], 0) / NULLIF(ISNULL(puom.[factor], 1), 0) 
	END) AS [linebottomprice], l.[salesunit], 
	(CASE
		WHEN c.[emprespnumber] = '000251' AND c.[type] =  'Organization' AND c.[lineofbusinessid] = 'LB035' THEN 0 
		ELSE ISNULL(t.[unitcost], 0) + ( ISNULL(ism.[costamountadjustment], 0) / ISNULL(t.[qty], 0) )
	END) * ISNULL(uom.[factor], 1) AS [unitcost],
	[totaltax], [totalcharge], [batchid], [lineamount],
	CAST([expdate] AS DATE) AS [expdate], CAST([bestbeforedate] AS DATE) AS [bestbeforedate]
FROM [LH_CSF_D365_Insights].[master].customer_invoice_line l
INNER JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header h
    ON h.[invoicenumber] = l.[invoicenumber]
	AND ([salestype] = 'Sales order' OR [salestype] = 'Returned order')
LEFT JOIN SOReturned so
	ON so.ordernumber = h.ordernumber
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
	AND l.[salesunit] = uom.[fromunit]
    AND uom.[tounit] = it.unit
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] puom
    ON l.[itemid] = puom.[itemid]
	AND l.[salesunit] = puom.[tounit]
    AND puom.[fromunit] = RIGHT(i.[uomseqgroupid],2)
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_order_setting] p
	ON p.itemnumber = l.itemid 
	AND p.[site] = it.inventsiteid
LEFT JOIN [LH_CSF_D365_Insights].[master].[customers] c
    ON [custaccount] = c.[accountnum]
WHERE l.[invoicedate] <= @end 
)



INSERT INTO Reporting.datamart.SalesInvoiceDetails
SELECT
	[fiscalendar] AS [Fiscal], [invoicedate] AS [Invoice Date], 
	[invoicenumber] AS [Invoice Num], [salesorder] AS [Order Num], [packingslipid] AS [Packing Slip],
	[rmanumber] AS [RMA Num], [originsalesorder] AS [Ori Order Num], [wmslocationid] AS [Wms Location], 
	[inventlocationid] AS [Location], [inventsiteid] AS [Site], [custaccount] AS [Customer Account], 
	[invoiceaccount] AS [Inv Account], [salestype] AS [Sales Type],
	(CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND t.[Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager]
	END) AS [Sales Manager], (CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END) AS Team,
	[salesresponsible] AS [Salesperson], [itemid] AS [Item], [iscwproduct] AS [Cw Item], [salesunit] AS [Sales Unit], 
	[qty] AS [Quantity], [cwqty] AS [Cw Quantity], [cwunit] AS [Cw Unit], [unitcost] * [qty] AS [Cost], 
	[unitcost]*SIGN([qty]) AS [Unit Cost], [batchid] AS [Batch], [bestbeforedate] AS [Best Before Date], 
	[expdate] AS [Expired Date], [unitprice] AS [Unit Price], [bottomprice] AS [Bottom Price], 
	[linebottomprice] AS [Bottom Price Amount], (CASE WHEN lineamount = 0 THEN 0 ELSE [unitprice]*[qty] END) AS [Amount]
--INTO Reporting.datamart.SalesInvoiceDetails
FROM Dataset
LEFT JOIN Manager m
	ON [custaccount] = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = [salesresponsible]
LEFT JOIN Reporting.datamart.SalesManagers sm
	ON sm.[Sales Manager] =
	(CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND t.[Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager]
	END)


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE,
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
	@week = [PERIODWEEK]
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND]


SELECT TOP 1
    @start = [WEEKSTART]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FPERIOD] = @period
ORDER BY [FYEAR], [FPERIOD];

DELETE FROM [Reporting].[datamart].[SalesInvoiceDetails]
WHERE @start <= [Invoice Date] AND [Invoice Date] <= @end 


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.SalesInvoiceDetails;
DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE,
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
	@week = [PERIODWEEK]
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND]


SELECT TOP 1
    @start = [WEEKSTART]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FPERIOD] = @period
ORDER BY [FYEAR], [FPERIOD];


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
		ELSE SUM([costamountposted]) / SUM([qty])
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
	[packingslipid], [rmanumber], [originsalesorder], [custaccount], h.invoiceaccount, 
	[salestype], it.[wmslocationid], it.[inventlocationid], it.[inventsiteid],
	(CASE 
		WHEN [salesresponsible] LIKE 'Natalie%' THEN 'Natalie Choi'
		WHEN [salesresponsible] IN ('Calvin Liu', 'Cco') THEN 'CalvinLiu - Cco'
		ELSE [salesresponsible] 
	END) AS [salesresponsible], 
	l.[itemid], i.[searchname], i.[name], [iscwproduct],	
	-1 * ( ISNULL(it.[qty], 0) / ISNULL(uom.[factor], 1) ) AS [qty], 
	(CASE
		WHEN [iscwproduct] = 1 THEN -1 * ISNULL(it.[cwqty], 0)
		ELSE 0
	END) AS [cwqty], 
	it.[cwunit], [unitprice], ISNULL(p.[bottomprice], 0) AS [bottomprice],
	(CASE 
		WHEN [iscwproduct] = 1 THEN ISNULL(p.[bottomprice], 0)
		ELSE ISNULL(p.[bottomprice], 0) / NULLIF(ISNULL(puom.[factor], 1), 0) 
	END) AS [linebottomprice], l.[salesunit], 
	(CASE
		WHEN c.[emprespnumber] = '000251' AND c.[type] =  'Organization' AND c.[lineofbusinessid] = 'LB035' THEN 0 
		ELSE ISNULL(t.[unitcost], 0) + ( ISNULL(ism.[costamountadjustment], 0) / ISNULL(t.[qty], 0) )
	END) * ISNULL(uom.[factor], 1) AS [unitcost],
	[totaltax], [totalcharge], [batchid], [lineamount],
	CAST([expdate] AS DATE) AS [expdate], CAST([bestbeforedate] AS DATE) AS [bestbeforedate]
FROM [LH_CSF_D365_Insights].[master].customer_invoice_line l
INNER JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header h
    ON h.[invoicenumber] = l.[invoicenumber]
	AND ([salestype] = 'Sales order' OR [salestype] = 'Returned order')
LEFT JOIN SOReturned so
	ON so.ordernumber = h.ordernumber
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
	AND l.[salesunit] = uom.[fromunit]
    AND uom.[tounit] = it.unit
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] puom
    ON l.[itemid] = puom.[itemid]
	AND l.[salesunit] = puom.[tounit]
    AND puom.[fromunit] = RIGHT(i.[uomseqgroupid],2)
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_order_setting] p
	ON p.itemnumber = l.itemid 
	AND p.[site] = it.inventsiteid
LEFT JOIN [LH_CSF_D365_Insights].[master].[customers] c
    ON [custaccount] = c.[accountnum]
WHERE l.[invoicedate] BETWEEN @start AND @end 
)



INSERT INTO Reporting.datamart.SalesInvoiceDetails
SELECT
	[fiscalendar] AS [Fiscal], [invoicedate] AS [Invoice Date], 
	[invoicenumber] AS [Invoice Num], [salesorder] AS [Order Num], [packingslipid] AS [Packing Slip],
	[rmanumber] AS [RMA Num], [originsalesorder] AS [Ori Order Num], [wmslocationid] AS [Wms Location], 
	[inventlocationid] AS [Location], [inventsiteid] AS [Site], [custaccount] AS [Customer Account], 
	[invoiceaccount] AS [Inv Account], [salestype] AS [Sales Type],
	(CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND t.[Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager]
	END) AS [Sales Manager], (CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END) AS Team,
	[salesresponsible] AS [Salesperson], [itemid] AS [Item], [iscwproduct] AS [Cw Item], [salesunit] AS [Sales Unit], 
	[qty] AS [Quantity], [cwqty] AS [Cw Quantity], [cwunit] AS [Cw Unit], [unitcost] * [qty] AS [Cost], 
	[unitcost]*SIGN([qty]) AS [Unit Cost], [batchid] AS [Batch], [bestbeforedate] AS [Best Before Date], 
	[expdate] AS [Expired Date], [unitprice] AS [Unit Price], [bottomprice] AS [Bottom Price], 
	[linebottomprice] AS [Bottom Price Amount], (CASE WHEN lineamount = 0 THEN 0 ELSE [unitprice]*[qty] END) AS [Amount]
FROM Dataset
LEFT JOIN Manager m
	ON [custaccount] = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = [salesresponsible]
LEFT JOIN Reporting.datamart.SalesManagers sm
	ON sm.[Sales Manager] =
	(CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND t.[Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager]
	END)


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }
