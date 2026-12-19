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

--DROP TABLE IF EXISTS [Reporting].[datamart].[SalesRebateDetails]

TRUNCATE TABLE [Reporting].[datamart].[SalesRebateDetails];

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

Manager AS (
SELECT  
	[Customer Account], [Manager]
FROM Reporting.datamart.CustManagers
WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
),



CustInv AS (
SELECT
	[year] + '-P' + [period] + '-W' + [periodweek] AS [fiscalendar],
	CAST(Line.[invoicedate] AS DATE) AS [invoicedate],
    [inventtransid], [custaccount], [invoiceaccount],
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
    ON CAST(Line.[invoicedate] AS DATE) BETWEEN [weekstart] AND [weekend]
WHERE 
	CAST(Line.[invoicedate] AS DATE) <= @end 
),

InventTrans AS (
SELECT DISTINCT
	[lotid], [inventsiteid], [inventlocationid]
FROM [LH_CSF_D365_Insights].[master].[inventory_transactions]
WHERE 
	[type] = 'Sales order' 
	AND ([issue]  = 'Sold' OR [receipt] = 'Purchased')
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


Agg AS (
SELECT
	[fiscalendar], [invoicedate], CustInv.[custaccount], 
	[invoiceaccount], [salesresponsible], [inventsiteid], 
	[ordernumber], [invoicenumber], CustInv.[itemid],
	(CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager],
	SUM([lineamount]) AS [lineamount]
FROM CustInv
LEFT JOIN InventTrans
	ON InventTrans.[lotid] = CustInv.[inventtransid]
LEFT JOIN Customers	Cust
	ON Cust.[accountnum] = CustInv.[custaccount]
LEFT JOIN Manager m
	ON [custaccount] = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = [salesresponsible]
GROUP BY 
	[fiscalendar], [invoicedate], CustInv.[custaccount], 
	[invoiceaccount], [salesresponsible], [inventsiteid], 
	[ordernumber], [invoicenumber], CustInv.[itemid],
	(CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END)
)


INSERT INTO [Reporting].[datamart].[SalesRebateDetails]
SELECT
	[fiscalendar] AS [Fiscal], [invoicedate] AS [Invoice Date],
	[ordernumber] AS [Order Num], [invoicenumber] AS [Invoice Num], 
	[invoiceaccount]  AS [Invoice Account], [custaccount] AS [Customer Account], 
	a.[Sales Manager], (CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END) AS Team,
	(CASE
		WHEN [salesresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco'
		WHEN [salesresponsible] LIKE 'Natalie%' THEN 'Natalie Choi'
		ELSE [salesresponsible]
	END) AS [Salesperson],
    [inventsiteid] AS [Site], a.[itemid] AS [Item],
    SUM([lineamount]) AS [Gross Sales],
	SUM( ISNULL([rebateamount], 0) ) AS [Rebates]
--INTO [Reporting].[datamart].[SalesRebateDetails]
FROM Agg a
LEFT JOIN RbDeal r
	ON [invoicenumber] = [rebaterefid]
	AND [invoiceaccount] = [rebaterefsoldtoaccount]
	AND a.[itemid] = r.[itemid]
LEFT JOIN Reporting.datamart.SalesManagers sm
	ON sm.[Sales Manager] = a.[Sales Manager]
GROUP BY 
	[fiscalendar], [invoicedate], [custaccount],
	[salesresponsible], [invoicenumber], [invoiceaccount], 
	a.[itemid], a.[Sales Manager], [ordernumber], [inventsiteid],
	(CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(Team, '-', sm.Division) END)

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

DELETE FROM [Reporting].[datamart].SalesRebateDetails
WHERE @start <= [Invoice Date] AND [Invoice Date] <= @end 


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

Manager AS (
SELECT  
	[Customer Account], [Manager]
FROM Reporting.datamart.CustManagers
WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
),



CustInv AS (
SELECT
	[year] + '-P' + [period] + '-W' + [periodweek] AS [fiscalendar],
	CAST(Line.[invoicedate] AS DATE) AS [invoicedate],
    [inventtransid], [custaccount], [invoiceaccount],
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
    ON CAST(Line.[invoicedate] AS DATE) BETWEEN [weekstart] AND [weekend]
WHERE 
	--CAST(Line.[invoicedate] AS DATE) = @end --removed on Nov 17, 2026
	@start <= Line.[invoicedate] AND Line.[invoicedate] <= @end  -- added on Nov 17, 2026
),

InventTrans AS (
SELECT DISTINCT
	[lotid], [inventsiteid], [inventlocationid]
FROM [LH_CSF_D365_Insights].[master].[inventory_transactions]
WHERE 
	[type] = 'Sales order' 
	AND ([issue]  = 'Sold' OR [receipt] = 'Purchased')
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


Agg AS (
SELECT
	[fiscalendar], [invoicedate], CustInv.[custaccount], 
	[invoiceaccount], [salesresponsible], [inventsiteid], 
	[ordernumber], [invoicenumber], CustInv.[itemid],
	(CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager],
	SUM([lineamount]) AS [lineamount]
FROM CustInv
LEFT JOIN InventTrans
	ON InventTrans.[lotid] = CustInv.[inventtransid]
LEFT JOIN Customers	Cust
	ON Cust.[accountnum] = CustInv.[custaccount]
LEFT JOIN Manager m
	ON [custaccount] = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = [salesresponsible]
GROUP BY 
	[fiscalendar], [invoicedate], CustInv.[custaccount], 
	[invoiceaccount], [salesresponsible], [inventsiteid], 
	[ordernumber], [invoicenumber], CustInv.[itemid],
	(CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END)
)


INSERT INTO [Reporting].[datamart].[SalesRebateDetails]
SELECT
	[fiscalendar] AS [Fiscal], [invoicedate] AS [Invoice Date],
	[ordernumber] AS [Order Num], [invoicenumber] AS [Invoice Num], 
	[invoiceaccount]  AS [Invoice Account], [custaccount] AS [Customer Account], 
	a.[Sales Manager], (CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END) AS Team,
	(CASE
		WHEN [salesresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco'
		WHEN [salesresponsible] LIKE 'Natalie%' THEN 'Natalie Choi'
		ELSE [salesresponsible]
	END) AS [Salesperson],
    [inventsiteid] AS [Site], a.[itemid] AS [Item],
    SUM([lineamount]) AS [Gross Sales],
	SUM( ISNULL([rebateamount], 0) ) AS [Rebates]
FROM Agg a
LEFT JOIN RbDeal r
	ON [invoicenumber] = [rebaterefid]
	AND [invoiceaccount] = [rebaterefsoldtoaccount]
	AND a.[itemid] = r.[itemid]
LEFT JOIN Reporting.datamart.SalesManagers sm
	ON sm.[Sales Manager] = a.[Sales Manager]
GROUP BY 
	[fiscalendar], [invoicedate], [custaccount],
	[salesresponsible], [invoicenumber], [invoiceaccount], 
	a.[itemid], a.[Sales Manager], [ordernumber], [inventsiteid],
	(CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END)


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }
