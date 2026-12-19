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

--DROP TABLE IF EXISTS Reporting.datamart.[2QSales];

TRUNCATE TABLE Reporting.datamart.[2QSales];

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearperiod CHAR(6), 
    @year CHAR(4), @period SMALLINT, @week SMALLINT,
    @quarter SMALLINT, @range SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)


SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
	@week = [PERIODWEEK],
	@quarter = [FQUARTER]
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
    [WEEKSTART] AS [weekstart], [WEEKEND] AS [weekend],
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [key]
FROM (
		SELECT
			*, 
			MAX(CASE WHEN (CASE WHEN [FYEAR] = @year AND [FQUARTER] = @quarter THEN 1 ELSE 0 END) = 1 THEN [quarterseq] END) OVER () AS [quarteranchor],
			MAX(CASE WHEN (CASE WHEN [FYEAR] = @year AND [FPERIOD] = @period THEN 1 ELSE 0 END) = 1 THEN [periodseq] END) OVER () AS [periodanchor]
		FROM (
				SELECT
					*,
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FQUARTER]) AS [quarterseq],
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FPERIOD]) AS [periodseq]
				FROM Reporting.snapshots.fiscalweek
		) sr1 
	)sr2
WHERE [periodseq] <= [periodanchor] AND ([quarteranchor] - 1) <= [quarterseq] AND [quarterseq] <= [quarteranchor]

),

CostVarPct AS (
    SELECT * FROM (
        VALUES
            ('SYSCO', 0.015),
            ('LOBLAW', 0.015),
            ('GFS', 0.06),
            ('PARKLAND', 0.005),
            ('Food Service', 0.02),
            ('Seafood', 0.015),
            ('AM - Others', 0.02),
            ('SOJA', 0.025),
            ('FANTUAN', 0.01),
            ('Mainstream', 0.025),
            ('AM - TnT', 0.01),
            ('WALMART', 0.025),
            ('GOODFOOD', 0.01),
			('NonProfit', 0)
    ) AS tbl ([CostVarGrp], [CostVarPct])
),

Cust AS (
SELECT 
	[Region], [Customer Account], [Sage Customer], 
	[Customer Name], [Type], [Market], [Segment], 
	[Sub-Segment], [Banner], [Industry], [Line Of Business ID],
	(CASE
		WHEN [Banner] = 'LOBLAW' THEN 'LOBLAW'
		WHEN [Banner] = 'WALMART' THEN 'WALMART'
		WHEN [Banner] = 'SYSCO' THEN 'SYSCO'
		WHEN [Banner] = 'GFS' THEN 'GFS'
		WHEN [Banner] = 'GOODFOOD' THEN 'GOODFOOD'
		WHEN [Banner] = 'SOJA' THEN 'SOJA'
		WHEN [Banner] = 'PARKLAND' THEN 'PARKLAND'
		WHEN [Banner] = 'FANTUAN' THEN 'FANTUAN'
		WHEN [Type] = 'Seafood' THEN 'Seafood'
		WHEN [Type] = 'Food Service' THEN 'Food Service'
		WHEN [Banner] = 'TNT' AND [Type] <> 'Food Service' THEN 'AM - TnT'
		WHEN [Market] = 'Asian' AND [Banner] <> 'TNT' THEN 'AM - Others'
		WHEN [Market] = 'Mainstream' THEN 'Mainstream'
		WHEN [Line Of Business ID] = 'LB035' OR [Industry] IN ('Staff', 'Nonprofit') OR [Salesperson] IN ('Calvin Lau', 'Derek Chan', 'Admin Thl', 'Admin THL') THEN 'NonProfit'
	END) AS [CostVarGrp]
FROM [Reporting].[datamart].[Customers]
),

Manager AS (
SELECT  
	[Customer Account], [Manager]
FROM Reporting.datamart.CustManagers
WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
),

CustInv AS (
SELECT
	[key], [fisperiod], [inventtransid], [custaccount], [invoiceaccount], 
	(CASE 
		WHEN [salesresponsible] IS NULL THEN [employeeresponsible] 
		ELSE [salesresponsible] 
	END) AS [salesresponsible], 
	[salestype], [Line].[invoicenumber], Line.[itemid], 
	[unitprice], Line.[salesunit], [iscwproduct], [lineamount],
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
INNER JOIN FISCALWEEK
    ON CAST(Line.[invoicedate] AS DATE) BETWEEN [weekstart] AND [weekend]
LEFT JOIN [Reporting].[snapshots].customershist ch
	ON [custaccount] = ch.accountnum
	AND [year] + [period] = [yearperiod]
),

InventStmBase AS (
SELECT  
    CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [glperiod],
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
INNER JOIN (SELECT DISTINCT fiscalperiod, voucher FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions]
                WHERE LEFT(ledgeraccount, 6) IN ('210000') AND vouchertype = 'Adjustment vouchers') gl
	ON gl.voucher = s.voucher
GROUP BY 
    [costamountadjustment], [inventtransid], CAST(RIGHT(fiscalperiod, 2) AS SMALLINT)
),


InventStmGL AS (
SELECT
	[glperiod], [inventtransid],
	SUM([costamountadjustment]) AS [costamountadjustment]
FROM InventStmBase
GROUP BY [glperiod], [inventtransid]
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
	[Region] AS [Division], [fisperiod], [key], 
	CustInv.[custaccount], [invoiceaccount], 
	[invoicenumber], [salesresponsible], [CostVarGrp],
	(CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager], 
	[Type], [Market], [CustInv].[itemid], [lineamount], 
	(CASE
		WHEN [iscwproduct] = 1 THEN -1 * [cwqty] 
		ELSE [qty]
	END) AS [qty], 
	(CASE
		WHEN [Industry] = 'Nonprofit' AND [Line Of Business ID] = 'LB035' THEN 0 
		ELSE ISNULL([costamountposted], 0) + ISNULL([costamountadjustment], 0)
	END) AS [cost],
	(CASE
		WHEN [inventlocationid] IN ('B01C', 'T01C', 'C01C') THEN 1
		ELSE 0
	END) AS [clearanceloc]
FROM CustInv
LEFT JOIN InventTrans
	ON InventTrans.[lotid] = CustInv.[inventtransid]
LEFT JOIN InventStmGL
	ON InventStmGL.[inventtransid] = CustInv.[inventtransid]
	AND InventStmGL.[glperiod] = CustInv.[fisperiod]
LEFT JOIN Cust
	ON Cust.[Customer Account] = CustInv.[custaccount]
LEFT JOIN Manager m
	ON CustInv.[custaccount] = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams
	ON [Salesperson] <> 'Eunice Tsang'
	AND [salesresponsible] = [Salesperson]
),


Agg AS (
SELECT
	[key], [Division], [Type], [Market], [Sales Manager], 
	(CASE
		WHEN [salesresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco'
		WHEN [salesresponsible] LIKE 'Natalie%' THEN 'Natalie Choi'
		ELSE [salesresponsible]
	END) AS [salesresponsible],
	[custaccount], [invoiceaccount], 
	[invoicenumber], [itemid], [clearanceloc],
	ISNULL([CostVarPct], 0) AS [CostVarPct],
    SUM([lineamount]) AS [lineamount],
	SUM([qty]) AS [qty],
	-1 * SUM([cost]) AS [cost]
FROM Joined j
LEFT JOIN CostVarPct c
	ON c.[CostVarGrp] = j.[CostVarGrp]
GROUP BY 
	[key], [Division], [Type], [Market], [Sales Manager], 
	[salesresponsible], [custaccount], [invoiceaccount], 
	[invoicenumber], [itemid], [clearanceloc], [CostVarPct]
)


INSERT INTO Reporting.datamart.[2QSales]
SELECT
	[key] AS [Key], a.[Division],
	(CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END) AS Team,
	a.[Sales Manager], [salesresponsible] AS [Salesperson], 
	[Type], [Market], [clearanceloc] AS [Clearance Loc],
    SUM([lineamount]) AS [Gross Sales],
	SUM( ISNULL([rebateamount], 0) ) AS [Rebates],
	SUM([qty]) AS [Qty Sold],
	SUM([cost]) AS [Cost],
	SUM( ([lineamount] - ISNULL([rebateamount], 0) ) * [CostVarPct] ) AS [Cost Var]
--INTO Reporting.datamart.[2QSales]
FROM Agg a
LEFT JOIN RbDeal r
	ON [invoicenumber] = [rebaterefid]
	AND [invoiceaccount] = [rebaterefsoldtoaccount]
	AND a.[itemid] = r.[itemid]
LEFT JOIN Reporting.datamart.SalesManagers sm
	ON sm.[Sales Manager] = a.[Sales Manager]
GROUP BY 
	[key], a.[Division], [Type], [Market], 
	a.[Sales Manager], [salesresponsible], [clearanceloc],
	(CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END)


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
    @end DATE, @start DATE, @yearperiod CHAR(6), 
    @year CHAR(4), @period SMALLINT, @week SMALLINT,
    @quarter SMALLINT, @range SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)


SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
	@week = [PERIODWEEK],
	@quarter = [FQUARTER]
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
    [WEEKSTART] AS [weekstart], [WEEKEND] AS [weekend],
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [key]
FROM (
		SELECT
			*, 
			MAX(CASE WHEN (CASE WHEN [FYEAR] = @year AND [FQUARTER] = @quarter THEN 1 ELSE 0 END) = 1 THEN [quarterseq] END) OVER () AS [quarteranchor],
			MAX(CASE WHEN (CASE WHEN [FYEAR] = @year AND [FPERIOD] = @period THEN 1 ELSE 0 END) = 1 THEN [periodseq] END) OVER () AS [periodanchor]
		FROM (
				SELECT
					*,
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FQUARTER]) AS [quarterseq],
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FPERIOD]) AS [periodseq]
				FROM Reporting.snapshots.fiscalweek
		) sr1 
	)sr2
WHERE 
	[periodseq] <= [periodanchor]
	--AND ([quarteranchor] - 2) <= [quarterseq] AND [quarterseq] <= [quarteranchor]
	AND ([quarteranchor] - 3) <= [quarterseq] AND [quarterseq] <= [quarteranchor]
)

DELETE FROM Reporting.datamart.[2QSales]
WHERE [Key] NOT IN (SELECT [key] FROM FISCALWEEK)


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
    @year CHAR(4), @period SMALLINT, @week SMALLINT,
    @quarter SMALLINT, @range SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)


SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
	@week = [PERIODWEEK],
	@quarter = [FQUARTER]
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
    [WEEKSTART] AS [weekstart], [WEEKEND] AS [weekend],
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [key]
FROM (
		SELECT
			*, 
			MAX(CASE WHEN (CASE WHEN [FYEAR] = @year AND [FQUARTER] = @quarter THEN 1 ELSE 0 END) = 1 THEN [quarterseq] END) OVER () AS [quarteranchor],
			MAX(CASE WHEN (CASE WHEN [FYEAR] = @year AND [FPERIOD] = @period THEN 1 ELSE 0 END) = 1 THEN [periodseq] END) OVER () AS [periodanchor]
		FROM (
				SELECT
					*,
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FQUARTER]) AS [quarterseq],
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FPERIOD]) AS [periodseq]
				FROM Reporting.snapshots.fiscalweek
		) sr1 
	)sr2
WHERE [periodseq] = [periodanchor] - 1
),

CostVarPct AS (
    SELECT * FROM (
        VALUES
            ('SYSCO', 0.015),
            ('LOBLAW', 0.015),
            ('GFS', 0.06),
            ('PARKLAND', 0.005),
            ('Food Service', 0.02),
            ('Seafood', 0.015),
            ('AM - Others', 0.02),
            ('SOJA', 0.025),
            ('FANTUAN', 0.01),
            ('Mainstream', 0.025),
            ('AM - TnT', 0.01),
            ('WALMART', 0.025),
            ('GOODFOOD', 0.01),
			('NonProfit', 0)
    ) AS tbl ([CostVarGrp], [CostVarPct])
),


Cust AS (
SELECT 
	[Region], [Customer Account], [Sage Customer], 
	[Customer Name], [Type], [Market], [Segment], 
	[Sub-Segment], [Banner], [Industry], [Line Of Business ID],
	(CASE
		WHEN [Banner] = 'LOBLAW' THEN 'LOBLAW'
		WHEN [Banner] = 'WALMART' THEN 'WALMART'
		WHEN [Banner] = 'SYSCO' THEN 'SYSCO'
		WHEN [Banner] = 'GFS' THEN 'GFS'
		WHEN [Banner] = 'GOODFOOD' THEN 'GOODFOOD'
		WHEN [Banner] = 'SOJA' THEN 'SOJA'
		WHEN [Banner] = 'PARKLAND' THEN 'PARKLAND'
		WHEN [Banner] = 'FANTUAN' THEN 'FANTUAN'
		WHEN [Type] = 'Seafood' THEN 'Seafood'
		WHEN [Type] = 'Food Service' THEN 'Food Service'
		WHEN [Banner] = 'TNT' AND [Type] <> 'Food Service' THEN 'AM - TnT'
		WHEN [Market] = 'Asian' AND [Banner] <> 'TNT' THEN 'AM - Others'
		WHEN [Market] = 'Mainstream' THEN 'Mainstream'
		WHEN [Line Of Business ID] = 'LB035' OR [Industry] IN ('Staff', 'Nonprofit') OR [Salesperson] IN ('Calvin Lau', 'Derek Chan', 'Admin Thl', 'Admin THL') THEN 'NonProfit'
	END) AS [CostVarGrp]
FROM [Reporting].[datamart].[Customers]
),

Manager AS (
SELECT  
	[Customer Account], [Manager]
FROM Reporting.datamart.CustManagers
WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
),

CustInv AS (
SELECT
    [key], [fisperiod], [inventtransid], [custaccount], [invoiceaccount], 
	(CASE 
		WHEN [salesresponsible] IS NULL THEN [employeeresponsible] 
		ELSE [salesresponsible] 
	END) AS [salesresponsible], 
	[salestype], [Line].[invoicenumber], Line.[itemid], 
	[unitprice], Line.[salesunit], [iscwproduct], [lineamount],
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
INNER JOIN FISCALWEEK
    ON CAST(Line.[invoicedate] AS DATE) BETWEEN [weekstart] AND [weekend]
LEFT JOIN [Reporting].[snapshots].customershist ch
	ON [custaccount] = ch.accountnum
	AND [year] + [period] = [yearperiod]
),

InventStmBase AS (
SELECT  
    CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [glperiod],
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
INNER JOIN (SELECT DISTINCT fiscalperiod, voucher FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions]
                WHERE LEFT(ledgeraccount, 6) IN ('210000') AND vouchertype = 'Adjustment vouchers') gl
	ON gl.voucher = s.voucher
GROUP BY 
    [costamountadjustment], [inventtransid], CAST(RIGHT(fiscalperiod, 2) AS SMALLINT)
),


InventStmGL AS (
SELECT
	[glperiod], [inventtransid],
	SUM([costamountadjustment]) AS [costamountadjustment]
FROM InventStmBase
GROUP BY [glperiod], [inventtransid]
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
	[Region] AS [Division], [fisperiod], [key], 
	CustInv.[custaccount], [invoiceaccount], 
	[invoicenumber], [salesresponsible], [CostVarGrp],
	(CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager], 
	[Type], [Market], [CustInv].[itemid], [lineamount], 
	(CASE
		WHEN [iscwproduct] = 1 THEN -1 * [cwqty] 
		ELSE [qty]
	END) AS [qty], 
	(CASE
		WHEN [Industry] = 'Nonprofit' AND [Line Of Business ID] = 'LB035' THEN 0 
		ELSE ISNULL([costamountposted], 0) + ISNULL([costamountadjustment], 0)
	END) AS [cost],
	(CASE
		WHEN [inventlocationid] IN ('B01C', 'T01C', 'C01C') THEN 1
		ELSE 0
	END) AS [clearanceloc]
FROM CustInv
LEFT JOIN InventTrans
	ON InventTrans.[lotid] = CustInv.[inventtransid]
LEFT JOIN InventStmGL
	ON InventStmGL.[inventtransid] = CustInv.[inventtransid]
	AND InventStmGL.[glperiod] = CustInv.[fisperiod]
LEFT JOIN Cust
	ON Cust.[Customer Account] = CustInv.[custaccount]
LEFT JOIN Manager m
	ON CustInv.[custaccount] = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams
	ON [Salesperson] <> 'Eunice Tsang'
	AND [salesresponsible] = [Salesperson]
),


Agg AS (
SELECT
	[key], [Division], [Type], [Market], [Sales Manager], 
	(CASE
		WHEN [salesresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco'
		WHEN [salesresponsible] LIKE 'Natalie%' THEN 'Natalie Choi'
		ELSE [salesresponsible]
	END) AS [salesresponsible],
	[custaccount], [invoiceaccount], 
	[invoicenumber], [itemid], [clearanceloc],
	ISNULL([CostVarPct], 0) AS [CostVarPct],
    SUM([lineamount]) AS [lineamount],
	SUM([qty]) AS [qty],
	-1 * SUM([cost]) AS [cost]
FROM Joined j
LEFT JOIN CostVarPct c
	ON c.[CostVarGrp] = j.[CostVarGrp]
GROUP BY 
	[key], [Division], [Type], [Market], [Sales Manager], 
	[salesresponsible], [custaccount], [invoiceaccount], 
	[invoicenumber], [itemid], [clearanceloc], [CostVarPct]
),

FinalData AS (
SELECT
	[key] AS [Key], a.[Division],
	(CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END) AS Team,
	a.[Sales Manager], [salesresponsible] AS [Salesperson], 
	[Type], [Market], [clearanceloc] AS [Clearance Loc],
    SUM([lineamount]) AS [Gross Sales],
	SUM( ISNULL([rebateamount], 0) ) AS [Rebates],
	SUM([qty]) AS [Qty Sold],
	SUM([cost]) AS [Cost],
	SUM( ([lineamount] - ISNULL([rebateamount], 0) ) * [CostVarPct] ) AS [Cost Var]
FROM Agg a
LEFT JOIN RbDeal r
	ON [invoicenumber] = [rebaterefid]
	AND [invoiceaccount] = [rebaterefsoldtoaccount]
	AND a.[itemid] = r.[itemid]
LEFT JOIN Reporting.datamart.SalesManagers sm
	ON sm.[Sales Manager] = a.[Sales Manager]
GROUP BY 
	[key], a.[Division], [Type], [Market], 
	a.[Sales Manager], [salesresponsible], [clearanceloc],
	(CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END)
)


INSERT INTO Reporting.datamart.[2QSales]
SELECT 
    f.[Key], f.[Division], f.[Team],
	f.[Sales Manager], f.[Salesperson], 
	f.[Type], f.[Market], f.[Clearance Loc],
	f.[Gross Sales], f.[Rebates], f.[Qty Sold], f.[Cost], f.[Cost Var]
FROM FinalData f
WHERE NOT EXISTS (
    SELECT 1 
    FROM Reporting.datamart.[2QSales] existing
    WHERE 
		existing.[Key] = f.[Key]
		AND coalesce(existing.[Team],'') = coalesce(f.[Team],'')
		AND coalesce(existing.[Salesperson],'') = coalesce(f.[Salesperson],'')
		AND coalesce(existing.[Division],'') = coalesce(f.[Division],'')
		AND coalesce(existing.[Type],'') = coalesce(f.[Type],'')
		AND coalesce(existing.[Market],'') = coalesce(f.[Market],'')
		AND coalesce(existing.[Clearance Loc],'') = coalesce(f.[Clearance Loc],'')
)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }
