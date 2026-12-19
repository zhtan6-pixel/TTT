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

--DROP TABLE IF EXISTS [Reporting].[datamart].[SalesInvoices-StatCost]

TRUNCATE TABLE [Reporting].[datamart].[SalesInvoices-StatCost];

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearstartdate DATE,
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
	@yearstartdate = [WEEKSTART]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year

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

Customers AS (
SELECT
	[accountnum], [searchname], [custname],
	[emprespnumber], [type], [lineofbusinessid]
FROM [LH_CSF_D365_Insights].[master].customers
),

CustInv AS (
SELECT
	[year] + [period] + '0' + [periodweek] AS [key],
    [year], [fisperiod], [inventtransid], [custaccount], [invoiceaccount],
	[salestype], [salesresponsible], [ordernumber], [Line].[invoicenumber], 
	Line.[itemid], [unitprice], Line.[salesunit], [iscwproduct], [lineamount],
	( [qty]/ ISNULL([factor], 1) ) AS [qty],
	ItemsUOM.fromunit AS UOM
FROM [LH_CSF_D365_Insights].[master].customer_invoice_line Line
INNER JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header Header
    ON Header.[invoicenumber] = Line.[invoicenumber]
	AND ([salestype] = 'Sales order' OR [salestype] = 'Returned order')
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] Items
    ON Line.[itemid] = Items.[itemnumber]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] ItemsUOM
    ON Line.[itemid] = ItemsUOM.[itemid]
	AND Line.[salesunit] = ItemsUOM.[tounit]
    AND ItemsUOM.[fromunit] = RIGHT(Items.[uomseqgroupid],2)
LEFT JOIN FISCALWEEK
    ON Line.[invoicedate] BETWEEN [weekstart] AND [weekend]
WHERE Line.[invoicedate] <= @end 
),


InventStmBase AS (
SELECT  
    fiscalyear AS [glyear], CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [glperiod],
    inventtransid, ISNULL([costamountadjustment], 0) AS [costamountadjustment]
FROM (
	SELECT 
		s.voucher, s.inventtransid,
		SUM([costamountadjustment]) AS [costamountadjustment]
	FROM [LH_CSF_D365_Insights].[master].[inventory_settlement] s
	WHERE 
		reference = 'Sales order' 
		AND s.posted = 1 AND cancelled = 0
	GROUP BY voucher, s.inventtransid
) s
INNER JOIN (SELECT DISTINCT fiscalyear, fiscalperiod, voucher FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions]
                WHERE LEFT(ledgeraccount, 6) IN ('210000') AND vouchertype = 'Adjustment vouchers') gl
	ON gl.voucher = s.voucher
),

InventStmGL AS (
SELECT
	[glyear], [glperiod], [inventtransid],
	SUM([costamountadjustment]) AS [costamountadjustment]
FROM InventStmBase
GROUP BY [glyear], [glperiod], [inventtransid]
),

InventTrans AS (
SELECT
	[lotid], [inventsiteid], [inventlocationid], 
	SUM([cwqty]) AS [cwqty], 
	SUM([costamountposted]) AS [costamountposted]
FROM [LH_CSF_D365_Insights].[master].[inventory_transactions]
WHERE 
	[type] = 'Sales order' 
	AND ([issue]  = 'Sold' OR [receipt] = 'Purchased')
GROUP BY 
	[lotid], [inventsiteid], [inventlocationid]
),

RbDeal AS (
SELECT  
    [rebaterefid], 
	[rebaterefsoldtoaccount], [itemid], 
    SUM(rebateamount) AS [rebateamount]
FROM [LH_CSF_D365_Insights].[master].customers_rebate_deals_details_transactions rb
INNER JOIN (SELECT DISTINCT documentnum FROM [LH_CSF_D365_Insights].[master].general_ledger_line) gl
   ON gl.documentnum = rb.rebatetransid
GROUP BY
    [rebaterefid], [rebaterefsoldtoaccount], [itemid]
),


Joined AS (
SELECT
	CustInv.[custaccount], [key], [searchname], [invoiceaccount], 
	[salesresponsible], [inventsiteid], [ordernumber], 
	[inventlocationid], [CustInv].[itemid], [invoicenumber],
	(CASE
		WHEN [iscwproduct] = 1 THEN -1 * [cwqty] 
		ELSE [qty]
	END) AS [qty], 
	UOM,
	[lineamount],
	(CASE
		WHEN [emprespnumber] = '000251' AND [type] =  'Organization' AND [lineofbusinessid] = 'LB035' THEN 0 
		ELSE ISNULL([costamountposted], 0) + ISNULL([costamountadjustment], 0)
	END) AS [cost]
FROM CustInv
LEFT JOIN InventTrans
	ON InventTrans.[lotid] = CustInv.[inventtransid]
LEFT JOIN InventStmGL
	ON InventStmGL.[inventtransid] = CustInv.[inventtransid]
	AND InventStmGL.[glyear] = CustInv.[year]
	AND InventStmGL.[glperiod] = CustInv.[fisperiod]
LEFT JOIN Customers	Cust
	ON Cust.[accountnum] = CustInv.[custaccount]
),

Agg AS (
SELECT
	[key], [custaccount], [searchname],
	[invoiceaccount], [invoicenumber],
	[salesresponsible], [itemid], 
	[inventsiteid], [inventlocationid],
    SUM([lineamount]) AS [lineamount],
	SUM([qty]) AS [qty],
	UOM,
	-1 * SUM([cost]) AS [cost]
FROM Joined
GROUP BY 
	[key], [itemid], [custaccount], [searchname], [invoiceaccount], 
	[invoicenumber], [salesresponsible], [inventsiteid], [inventlocationid],UOM
)


INSERT INTO [Reporting].[datamart].[SalesInvoices-StatCost]
SELECT
	[key] AS [Key], 
	[custaccount] AS [Customer Account],
	[searchname] AS [Sage Customer],
	(CASE
		WHEN [salesresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco'
		WHEN [salesresponsible] LIKE 'Natalie%' THEN 'Natalie Choi'
		ELSE [salesresponsible]
	END) AS [Salesperson],
    a.[itemid] AS [Item], 
	[inventsiteid] AS [Site],
	[inventlocationid] AS [Location],
    SUM([lineamount]) AS [Gross Sales],
	SUM( ISNULL([rebateamount], 0) ) AS [Rebates],
	SUM([qty]) AS [Qty Sold],
	UOM,
	SUM([cost]) AS [Cost]
--INTO [Reporting].[datamart].[SalesInvoices-StatCost]
FROM Agg a
LEFT JOIN RbDeal r
	ON [invoicenumber] = [rebaterefid]
	AND [invoiceaccount] = [rebaterefsoldtoaccount]
	AND a.[itemid] = r.[itemid]
GROUP BY 
	[key], [custaccount], [searchname], [salesresponsible], 
	a.[itemid], [inventsiteid], [inventlocationid]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- CELL ********************


DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearperiod CHAR(6),
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SELECT
    @year = [FYEAR],
	@period = RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2),
	@yearperiod = [FYEAR] + RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2)
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND]
	
DELETE FROM [Reporting].[datamart].[SalesInvoices-StatCost]
WHERE [Key] LIKE @yearperiod + '%'


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************



DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearstartdate DATE,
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
	@yearstartdate = [WEEKSTART]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year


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

Customers AS (
SELECT
	[accountnum], [searchname], [custname],
	[emprespnumber], [type], [lineofbusinessid]
FROM [LH_CSF_D365_Insights].[master].customers
),

CustInv AS (
SELECT
	[year] + [period] + '0' + [periodweek] AS [key],
    [year], [fisperiod], [inventtransid], [custaccount], [invoiceaccount],
	[salestype], [salesresponsible], [ordernumber], [Line].[invoicenumber], 
	Line.[itemid], [unitprice], Line.[salesunit], [iscwproduct], [lineamount],
	( [qty]/ ISNULL([factor], 1) ) AS [qty]
FROM [LH_CSF_D365_Insights].[master].customer_invoice_line Line
INNER JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header Header
    ON Header.[invoicenumber] = Line.[invoicenumber]
	AND ([salestype] = 'Sales order' OR [salestype] = 'Returned order')
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] Items
    ON Line.[itemid] = Items.[itemnumber]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] ItemsUOM
    ON Line.[itemid] = ItemsUOM.[itemid]
	AND Line.[salesunit] = ItemsUOM.[tounit]
    AND ItemsUOM.[fromunit] = RIGHT(Items.[uomseqgroupid],2)
LEFT JOIN FISCALWEEK
    ON Line.[invoicedate] BETWEEN [weekstart] AND [weekend]
WHERE Line.[invoicedate] BETWEEN @start AND @end
),

InventStmBase AS (
SELECT  
    fiscalyear AS [glyear], CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [glperiod],
    inventtransid, ISNULL([costamountadjustment], 0) AS [costamountadjustment]
FROM (
	SELECT 
		s.voucher, s.inventtransid,
		SUM([costamountadjustment]) AS [costamountadjustment]
	FROM [LH_CSF_D365_Insights].[master].[inventory_settlement] s
	WHERE 
		reference = 'Sales order' 
		AND s.posted = 1 AND cancelled = 0
	GROUP BY voucher, s.inventtransid
) s
INNER JOIN (SELECT DISTINCT fiscalyear, fiscalperiod, voucher 
			FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions]
                WHERE LEFT(ledgeraccount, 6) IN ('210000') AND vouchertype = 'Adjustment vouchers') gl
	ON gl.voucher = s.voucher
),

InventStmGL AS (
SELECT
	[glyear], [glperiod], [inventtransid],
	SUM([costamountadjustment]) AS [costamountadjustment]
FROM InventStmBase
GROUP BY [glyear], [glperiod], [inventtransid]
),


InventTrans AS (
SELECT
	[lotid], [inventsiteid], [inventlocationid], 
	SUM([cwqty]) AS [cwqty], 
	SUM([costamountposted]) AS [costamountposted]
FROM [LH_CSF_D365_Insights].[master].[inventory_transactions]
WHERE 
	[type] = 'Sales order' 
	AND ([issue]  = 'Sold' OR [receipt] = 'Purchased')
GROUP BY 
	[lotid], [inventsiteid], [inventlocationid]
),

RbDeal AS (
SELECT  
    [rebaterefid], 
	[rebaterefsoldtoaccount], [itemid], 
    SUM(rebateamount) AS [rebateamount]
FROM [LH_CSF_D365_Insights].[master].customers_rebate_deals_details_transactions rb
INNER JOIN (SELECT DISTINCT documentnum FROM [LH_CSF_D365_Insights].[master].general_ledger_line) gl
   ON gl.documentnum = rb.rebatetransid
GROUP BY
    [rebaterefid], [rebaterefsoldtoaccount], [itemid]
),


Joined AS (
SELECT
	CustInv.[custaccount], [key], [searchname], [invoiceaccount], 
	[salesresponsible], [inventsiteid], [ordernumber],
	[inventlocationid], [CustInv].[itemid], [invoicenumber],
	(CASE
		WHEN [iscwproduct] = 1 THEN -1 * [cwqty] 
		ELSE [qty]
	END) AS [qty], [lineamount],
	(CASE
		WHEN [emprespnumber] = '000251' AND [type] =  'Organization' AND [lineofbusinessid] = 'LB035' THEN 0  
		ELSE ISNULL([costamountposted], 0) + ISNULL([costamountadjustment], 0)
	END) AS [cost]
FROM CustInv
LEFT JOIN InventTrans
	ON InventTrans.[lotid] = CustInv.[inventtransid]
LEFT JOIN InventStmGL
	ON InventStmGL.[inventtransid] = CustInv.[inventtransid]
	AND InventStmGL.[glyear] = CustInv.[year]
	AND InventStmGL.[glperiod] = CustInv.[fisperiod]
LEFT JOIN Customers	Cust
	ON Cust.[accountnum] = CustInv.[custaccount]
),

Agg AS (
SELECT
	[key], [custaccount], [searchname],
	[invoiceaccount], [invoicenumber],
	[salesresponsible], [itemid], 
	[inventsiteid], [inventlocationid],
    SUM([lineamount]) AS [lineamount],
	SUM([qty]) AS [qty],
	-1 * SUM([cost]) AS [cost]
FROM Joined
GROUP BY 
	[key], [itemid], [custaccount], [searchname], [invoiceaccount], 
	[invoicenumber], [salesresponsible], [inventsiteid], [inventlocationid]
)


INSERT INTO Reporting.[datamart].[SalesInvoices-StatCost]
SELECT
	[key] AS [Key], 
	[custaccount] AS [Customer Account],
	[searchname] AS [Sage Customer],
	(CASE
		WHEN [salesresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco'
		WHEN [salesresponsible] LIKE 'Natalie%' THEN 'Natalie Choi'
		ELSE [salesresponsible]
	END) AS [Salesperson],
    a.[itemid] AS [Item], 
	[inventsiteid] AS [Site],
	[inventlocationid] AS [Location],
    SUM([lineamount]) AS [Gross Sales],
	SUM( ISNULL([rebateamount], 0) ) AS [Rebates],
	SUM([qty]) AS [Qty Sold],
	SUM([cost]) AS [Cost]
FROM Agg a
LEFT JOIN RbDeal r
	ON [invoicenumber] = [rebaterefid]
	AND [invoiceaccount] = [rebaterefsoldtoaccount]
	AND a.[itemid] = r.[itemid]
GROUP BY 
	[key], [custaccount], [searchname], [salesresponsible], 
	a.[itemid], [inventsiteid], [inventlocationid]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
