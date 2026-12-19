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

-- MARKDOWN ********************

-- QuarterlySalesBonus_Budget

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.QuarterlySalesBonus_Budget

TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_Budget

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 14, WEEKEND);


WITH

FISCALWEEK AS (
SELECT DISTINCT
	[FYEAR] * 100 + [FPERIOD] AS [yearperiod],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FQUARTER] = @quarter
), 

Cust AS (
SELECT 
	[Business Unit], [Customer Account],[Type], [Banner]
FROM [Reporting].[datamart].[Customers]
),

Manager AS (
SELECT  
	[Customer Account], [Manager]
FROM Reporting.datamart.CustManagers
WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
),


Bud AS (
	SELECT 
		CAST([period] AS SMALLINT) AS [Period], [Site], 
		[Customer Account], [Salesperson],
		ISNULL([Net Sales], 0) AS [Budget Sales],
		ISNULL([Net Profit], 0) AS [Budget Profit]
	FROM (
		SELECT
			[year] * 100 + [period] AS [YearPeriod], 
			[site] AS [Site],
			[searchname] AS [Customer Account],
			[salesperson] AS [Salesperson], 
			[type] AS [Type],
			[attribute] AS [Attribute],
			[amount] AS [Amount]
		FROM [Reporting].snapshots.[budgetori]
		CROSS APPLY (
			VALUES
				('01', owner01name, netperd01),
				('02', owner02name, netperd02),
				('03', owner03name, netperd03),
				('04', owner04name, netperd04),
				('05', owner05name, netperd05),
				('06', owner06name, netperd06),
				('07', owner07name, netperd07),
				('08', owner08name, netperd08),
				('09', owner09name, netperd09),
				('10', owner10name, netperd10),
				('11', owner11name, netperd11),
				('12', owner12name, netperd12),
				('13', owner13name, netperd13)
		) AS T0 ([period], [salesperson], [amount])
		WHERE 
			[type] = 'S' AND [code] = 'BUD' AND [year] = @year 
	) AS B4BUDGET 
	PIVOT ( SUM([Amount]) FOR [Attribute] IN ([Net Sales], [Net Profit]) ) AS PIVBUDGET
	INNER JOIN FISCALWEEK ON [YearPeriod] = [yearperiod]
),

Enriched AS (      
SELECT  
	[Period], b.[Customer Account], 
	(CASE WHEN b.[Salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE b.[Salesperson] END) AS [Salesperson], 
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'ON'
		ELSE [Business Unit]		
	END) AS [Business Unit],
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'Food Service'
		ELSE [Type]		
	END) AS [Type],
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'OTHER'
		ELSE [Banner]
	END) AS [Banner],
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'Kenneth Look'
		WHEN b.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager], 
	SUM([Budget Sales]) AS [Budget Sales],
    SUM([Budget Profit]) AS [Budget Profit]
FROM Bud b
LEFT JOIN Cust c
	ON b.[Customer Account] = c.[Customer Account]
LEFT JOIN Manager m
	ON b.[Customer Account] = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = (CASE WHEN b.[Salesperson] = 'Cco' THEN 'Calvin Liu' ELSE b.[Salesperson] END)
--WHERE b.[Customer Account] 
--	NOT IN (SELECT DISTINCT
--				b.searchname
--			FROM Reporting.snapshots.customershist c
--			LEFT JOIN [Reporting].snapshots.[budgetori] b
--				ON b.searchname = c.accountnum
--				AND yearperiod = '202603'
--			WHERE [year] = '2026' AND employeeresponsible LIKE 'Admin%')

GROUP BY 
	[Period], [Business Unit], b.[Customer Account], b.[Salesperson], 
	[Manager], [Type], [Banner], [Sales Manager]
)




INSERT INTO Reporting.datamart.QuarterlySalesBonus_Budget
SELECT 
	[Business Unit], [Banner], [Type],
	[Salesperson], [Sales Manager], [Period],
	SUM([Budget Sales]) AS [Budget Sales],
    SUM([Budget Profit]) AS [Budget Profit]
--INTO Reporting.datamart.QuarterlySalesBonus_Budget
FROM Enriched
GROUP BY 
	[Business Unit], [Banner], [Type],
	[Salesperson], [Sales Manager], [Period]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- QuarterlySalesBonus_GLSalesDeduction

-- CELL ********************

--SALES - GL ACCOUNT

--DROP TABLE IF EXISTS Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction;

TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT, @periodstart SMALLINT, @periodend SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 14, WEEKEND);

SELECT
	@periodstart = MIN(FPERIOD),
	@periodend = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;

WITH 

Salesper AS (
SELECT DISTINCT 
	(CASE WHEN c.employeeresponsible = 'Calvin Liu' THEN 'CalvinLiu - Cco' ELSE c.employeeresponsible END) AS employeeresponsible, 
	d.[banner], d.[businessunit], d.[types], (CASE WHEN [Manager] IS NULL THEN t.[Sales Manager] ELSE [Manager] END) AS [manager]
FROM [LH_CSF_D365_Insights].[master].customers c
LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d
	ON dimensionid = defaultdimension
LEFT JOIN Reporting.datamart.CustManagers m
    ON [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	AND accountnum = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] != 'Eunice Tsang'
	AND t.[Salesperson] = (CASE WHEN c.employeeresponsible = 'Calvin Liu' THEN 'CalvinLiu - Cco' ELSE c.employeeresponsible END)
WHERE c.employeeresponsible IS NOT NULL AND custclassification != 'Staff'
),

DealSheet AS (
SELECT 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], 
	[Period], [Salesperson], [Sales Manager], Amount/SalesperCnt AS Amount
FROM (
SELECT 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], 
	[Period], employeeresponsible AS [Salesperson], [manager] AS [Sales Manager],
	COUNT(employeeresponsible) OVER (PARTITION BY [Business Unit], [Banner], [Period]) AS [SalesperCnt],
	SUM([Amount]) AS [Amount]
FROM (
	SELECT	
		(CASE 
			WHEN l.[banner] IN 
					(SELECT DISTINCT d.[banner] FROM [LH_CSF_D365_Insights].[master].customers c
					 LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d ON dimensionid = defaultdimension
					 WHERE d.[businessunit] = 'National') THEN 'National'
			ELSE l.[businessunit]
		END) AS [Business Unit], 
		[banner] AS [Banner], [types] AS [Type],
		LEFT(ledgeraccount, 6) AS [GL Account],
		'Deal Sheet' AS [GL Account Name],
		CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period], 
		accountingcurrencyamount AS [Amount]
	FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
	LEFT JOIN [LH_CSF_D365_Insights].[master].[ledger_dimension] l
		ON l.ledgerdimensionid = v.ledgerdimension
	WHERE 
		LEFT(ledgeraccount, 6) IN ('200240', '200260') AND fiscalyear = @year
		AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) BETWEEN @periodstart AND @periodend
	) a
	LEFT JOIN Salesper s
		ON a.[Business Unit] = s.[businessunit]
		AND a.[Banner] = s.[banner] AND a.[Type] = s.[types]
	GROUP BY 
		[Business Unit], [Banner], employeeresponsible, [Type],
		[GL Account], [GL Account Name], [Period], [manager]
) b
),


SalesDisc AS (
SELECT
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], [Period], src.[Salesperson], 
	(CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END) AS [Sales Manager], 
	SUM([Amount]) AS [Amount]
FROM (
SELECT 
    (CASE 
		WHEN d.[banner] IN 
				(SELECT DISTINCT d.[banner] FROM [LH_CSF_D365_Insights].[master].customers c
				 LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d ON dimensionid = defaultdimension
				 WHERE d.[businessunit] = 'National') THEN 'National'
		ELSE d.[businessunit]
	END) AS [Business Unit], d.[banner] AS [Banner], d.[types] AS [Type], ct.accountnum AS [Customer Account],
	(CASE
		WHEN (CASE WHEN ih.salesresponsible IS NULL THEN ch.[employeeresponsible] ELSE ih.salesresponsible END) ='Calvin Liu'
			THEN 'CalvinLiu - Cco' ELSE (CASE WHEN ih.salesresponsible IS NULL THEN ch.[employeeresponsible] ELSE ih.salesresponsible END)
	END) AS Salesperson, 
    LEFT([ledgeraccount], 6) AS [GL Account], 'Sales Disc' AS [GL Account Name],
	CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period], accountingcurrencyamount AS [Amount]
FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
LEFT JOIN [LH_CSF_D365_Insights].[master].[customer_transactions] ct
    ON v.[voucher] = ct.[voucher]
LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d
	ON dimensionid = ct.defaultdimension
LEFT JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header ih
    ON transtype = 'Sales order'
    AND ct.invoice  = ih.invoicenumber
LEFT JOIN [Reporting].snapshots.customershist ch
    ON transtype != 'Sales order'
	AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) = CAST(RIGHT([yearperiod], 2) AS SMALLINT)
    AND ct.accountnum  = ch.accountnum
WHERE 
    LEFT(ledgeraccount, 6) IN ('200160', '200180') AND fiscalyear = @year
    AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) BETWEEN @periodstart AND @periodend
) src
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON src.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = src.[Salesperson]
GROUP BY 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], [Period], src.[Salesperson], 
	(CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END)
),

SalesMisc AS (
SELECT
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], [Period], src.[Salesperson], 
	(CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END) AS [Sales Manager], 
	SUM([Amount]) AS [Amount]
FROM (
SELECT 
    (CASE 
		WHEN d.[banner] IN 
				(SELECT DISTINCT d.[banner] FROM [LH_CSF_D365_Insights].[master].customers c
				 LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d ON dimensionid = defaultdimension
				 WHERE d.[businessunit] = 'National') THEN 'National'
		ELSE d.[businessunit]
	END) AS [Business Unit], d.[banner] AS [Banner], d.[types] AS [Type], ct.accountnum AS [Customer Account],
	(CASE
		WHEN (CASE WHEN ih.salesresponsible IS NULL THEN ch.[employeeresponsible] ELSE ih.salesresponsible END) ='Calvin Liu'
			THEN 'CalvinLiu - Cco' ELSE (CASE WHEN ih.salesresponsible IS NULL THEN ch.[employeeresponsible] ELSE ih.salesresponsible END)
	END) AS Salesperson, 
    LEFT([ledgeraccount], 6) AS [GL Account], 'Sales Misc' AS [GL Account Name],
	CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period], accountingcurrencyamount AS [Amount]
FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
LEFT JOIN [LH_CSF_D365_Insights].[master].[customer_transactions] ct
    ON v.[voucher] = ct.[voucher]
LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d
	ON dimensionid = ct.defaultdimension
LEFT JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header ih
    ON transtype = 'Sales order'
    AND ct.invoice  = ih.invoicenumber
LEFT JOIN [Reporting].snapshots.customershist ch
    ON transtype != 'Sales order'
	AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) = CAST(RIGHT([yearperiod], 2) AS SMALLINT)
    AND ct.accountnum  = ch.accountnum
WHERE 
    LEFT(ledgeraccount, 6) IN ('200120') AND fiscalyear = @year
    AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) BETWEEN @periodstart AND @periodend
) src
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON src.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = src.[Salesperson]
GROUP BY 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], [Period], src.[Salesperson], 
	(CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END)
),

AddRebates AS (
SELECT 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], 
	[Period], [Salesperson], [Sales Manager], Amount/SalesperCnt AS Amount
FROM (
SELECT 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], 
	[Period], employeeresponsible AS [Salesperson], [manager] AS [Sales Manager],
	COUNT(employeeresponsible) OVER (PARTITION BY [Business Unit], [Banner], [Period]) AS [SalesperCnt],
	SUM([Amount]) AS [Amount]
FROM (
		SELECT	
			(CASE 
				WHEN l.[banner] IN 
						(SELECT DISTINCT d.[banner] FROM [LH_CSF_D365_Insights].[master].customers c
						 LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d ON dimensionid = defaultdimension
						 WHERE d.[businessunit] = 'National') THEN 'National'
				WHEN l.[banner] = 'RCWC' THEN 'BC' ELSE l.[businessunit]
			END) AS [Business Unit], 
			[banner] AS [Banner], [types] AS [Type],
			LEFT(ledgeraccount, 6) AS [GL Account],
			'Add Rebates' AS [GL Account Name],
			CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period], 
			accountingcurrencyamount AS [Amount]
		FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
		LEFT JOIN [LH_CSF_D365_Insights].[master].[ledger_dimension] l
			ON l.ledgerdimensionid = v.ledgerdimension
		WHERE 
			LEFT(ledgeraccount, 6) IN ('200200') AND transactiontype IS NOT NULL AND fiscalyear = @year 
			AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) BETWEEN @periodstart AND @periodend
	) a
	LEFT JOIN Salesper s
		ON a.[Business Unit] = s.[businessunit]
		AND a.[Banner] = s.[banner] AND a.[Type] = s.[types]
	GROUP BY 
		[Business Unit], [Banner], employeeresponsible, [Type],
		[GL Account], [GL Account Name], [Period], [manager]
) b

),

Combined AS (

SELECT * FROM AddRebates

UNION ALL

SELECT * FROM SalesDisc

UNION ALL

SELECT * FROM SalesMisc

UNION ALL

SELECT * FROM DealSheet
)

INSERT INTO Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction
SELECT 
	[Business Unit], [Banner], [Type], 
	[Salesperson], [Sales Manager], [Period],
	ISNULL([Add Rebates], 0) AS [Add Rebates],
	ISNULL([Sales Misc], 0) AS [Sales Misc],
    ISNULL([Sales Disc], 0) AS [Sales Disc],
    ISNULL([Deal Sheet], 0) AS [Deal Sheet]
--INTO Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction
FROM (
	SELECT
		[Business Unit], [Banner], [Type], [GL Account Name], 
		[Salesperson], [Sales Manager], [Period],
		SUM([Amount]) AS [Amount]
	FROM Combined
	GROUP BY 
		[Business Unit], [Banner], [Type], [GL Account Name], 
		[Salesperson], [Sales Manager], [Period]
	) AS src
PIVOT ( SUM([Amount]) FOR [GL Account Name] IN ([Sales Misc], [Sales Disc], [Deal Sheet], [Add Rebates])) AS pv



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- QuarterlySalesBonus_Base

-- CELL ********************

--SALES BONUS DATA BASE

--DROP TABLE IF EXISTS Reporting.datamart.[QuarterlySalesBonus_Base]

TRUNCATE TABLE Reporting.datamart.[QuarterlySalesBonus_Base];

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT, @startperiod SMALLINT, @endperiod SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 14, WEEKEND);

SELECT
	@startperiod = MIN(FPERIOD),
	@endperiod = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;

WITH

FiscCalendar AS (

SELECT 
    [FYEAR] AS [Year], [FPERIOD] AS [Period],
    CAST(FYEAR*10000 + FPERIOD*100 + [PERIODWEEK] AS CHAR(8)) AS [Key]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND @quarter = [FQUARTER] 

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

CostVarGrp AS (
SELECT  
	c.[Customer Account], c.[CostVarGrp], CostVarPct
FROM 
	(
	SELECT 
		[Customer Account],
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
		END) AS [CostVarGrp]
	FROM [Reporting].datamart.Customers
	) c
LEFT JOIN CostVarPct v
	ON c.[CostVarGrp] = v.[CostVarGrp]
),

D365 AS (
SELECT
	[Year], [Period], [Business Unit], [Item], s.[Customer Account], 
	(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END) AS [Salesperson], 
	(CASE
		WHEN s.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager], 
	[Type], [Banner],
	SUM(([Gross Sales]-[Rebates]) * ISNULL([CostVarPct], 0)) AS [Cost Variance],
	SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Cost]) AS [Cost]
FROM Reporting.datamart.[SalesInvoices-StatCost] s
INNER JOIN FiscCalendar f 
	ON s.[Key] = f.[Key]
LEFT JOIN [Reporting].[snapshots].customershist ch
	ON s.[Customer Account] = ch.accountnum
	AND s.[Key] LIKE [yearperiod] + '%'
LEFT JOIN [Reporting].[datamart].[Customers] c
	ON c.[Customer Account] = s.[Customer Account]
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON s.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = (CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END)
LEFT JOIN CostVarGrp cv
	ON cv.[Customer Account] = s.[Customer Account]
WHERE 
	[Location] NOT IN ('C01C','B01C','T01C')
	AND s.[Salesperson] NOT LIKE 'Admin%' AND s.[Salesperson] NOT LIKE 'staffsales%'
GROUP BY 
	[Year], [Period], s.[Salesperson], c.[Region], [Item], [Banner], [Sales Manager], 
	s.[Customer Account], [employeeresponsible], [Type], [Business Unit], [Manager]
),


Sales AS (
SELECT
    [Year], [Period], 
	(CASE 
		WHEN [Sales Manager] IN ('Yan Liu', 'Eunhee Jung') THEN 'BC' 
		WHEN [Sales Manager] IN ('Kenneth Look') THEN 'ON' 
		ELSE [Business Unit]
	END) AS [Business Unit], 
	(CASE 
		WHEN [Sales Manager] IN ('Yan Liu', 'Eunhee Jung', 'Kenneth Look') THEN 'OTHER' 
		ELSE [Banner]
	END) AS [Banner],
	(CASE 
		WHEN [Sales Manager] IN ('Yan Liu', 'Eunhee Jung', 'Kenneth Look') THEN 'Food Service' 
		ELSE [Type]
	END) AS [Type], [Salesperson], [Sales Manager],
    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
    SUM([Cost]) AS [Cost],
	SUM([Cost Variance]) AS [Cost Variance]
FROM D365
GROUP BY [Year], [Period], [Business Unit], [Salesperson], [Type], [Banner], [Sales Manager]
),


SalesperBase AS (
SELECT DISTINCT 
	[Business Unit], [Banner], [Type],
	[Salesperson], [Sales Manager], [Year], [Period]
FROM (
	SELECT DISTINCT 
		[Business Unit], [Banner], 
		[Type], [Salesperson], [Sales Manager] 
	FROM Sales

	UNION ALL

	SELECT DISTINCT
		[Business Unit], [Banner], 
		[Type], [Salesperson], [Sales Manager] 
	FROM Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction

	UNION ALL

	SELECT DISTINCT
		[Business Unit], [Banner], [Type],
		[Salesperson], [Sales Manager]
	FROM Reporting.datamart.QuarterlySalesBonus_Budget
	) src
	CROSS APPLY (SELECT DISTINCT [Year], [Period] FROM FiscCalendar) Calendar
),



SalesPiv AS (
SELECT
	[Business Unit], [Banner], [Type], 
	[Sales Manager], [Salesperson], [Period],
	ISNULL([Gross Sales], 0) AS [Gross Sales], 
	ISNULL([Rebates], 0) AS [Rebates], ISNULL([Cost], 0) AS [Cost],
	ISNULL([Cost Variance], 0) AS [Cost Variance]
FROM (
	SELECT 
		[Business Unit], [Banner], [Type], [Sales Manager], 
		[Salesperson], [Period], [Value], [Attribute]
	FROM (
		SELECT 
			p.[Year], p.[Period], p.[Business Unit], p.[Banner], 
			p.[Type], p.[Sales Manager], p.[Salesperson],
			CAST( ISNULL([Gross Sales], 0) AS DECIMAL(19,3) ) AS [Gross Sales],
			CAST( ISNULL([Rebates], 0) AS DECIMAL(19,3) ) AS [Rebates],
			CAST( ISNULL([Cost], 0) AS DECIMAL(19,3) ) AS [Cost], 
			CAST( ISNULL([Cost Variance], 0) AS DECIMAL(19,3) ) AS [Cost Variance]
		FROM SalesperBase p
		LEFT JOIN Sales s
			ON p.[Year] = s.[Year] AND p.[Period] = s.[Period]
			AND p.[Business Unit] = s.[Business Unit] 
			AND p.[Banner] = s.[Banner] AND p.[Type] = s.[Type] 
			AND p.[Sales Manager] = s.[Sales Manager] AND p.[Salesperson] = s.[Salesperson]
		) src1 
	UNPIVOT ([Value] FOR [Attribute] IN ([Gross Sales], [Rebates], [Cost], [Cost Variance])) unpiv
	) src2
PIVOT (SUM([Value]) FOR [Attribute] 
		   IN ([Cust Count], [Sku], [Gross Sales], [Rebates], [Cost], [Cost Variance])) piv
)

INSERT INTO Reporting.datamart.[QuarterlySalesBonus_Base]
SELECT
	sp.[Business Unit], sp.[Banner], sp.[Type], 
	sp.[Sales Manager], sp.[Salesperson], sp.[Period],
    [Gross Sales], [Rebates], [Cost], [Cost Variance],
	ISNULL([Add Rebates], 0) AS [Add Rebates],
	ISNULL([Sales Misc], 0) AS [Sales Misc],
	ISNULL([Sales Disc], 0) AS [Sales Disc],
	ISNULL([Deal Sheet], 0) AS [Deal Sheet],
	ISNULL([Budget Sales], 0) AS [Budget Sales],
	ISNULL([Budget Profit], 0) AS [Budget Profit]
--INTO Reporting.datamart.[QuarterlySalesBonus_Base]
FROM SalesPiv sp
LEFT JOIN Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction g
	ON sp.[Period] = g.[Period] AND sp.[Business Unit] = g.[Business Unit]
	AND sp.[Banner] = g.[Banner] AND sp.[Type] = g.[Type]
	AND sp.[Sales Manager] = g.[Sales Manager] AND sp.[Salesperson] = g.[Salesperson]
LEFT JOIN Reporting.datamart.QuarterlySalesBonus_Budget b
	ON sp.[Period] = b.[Period] AND sp.[Business Unit] = b.[Business Unit]
	AND sp.[Banner] = b.[Banner] AND sp.[Type] = b.[Type]
	AND sp.[Sales Manager] = b.[Sales Manager] AND sp.[Salesperson] = b.[Salesperson]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- QuarterlySalesBonus_SalespersonAvgDaysToPay

-- CELL ********************

TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_SalespersonAvgDaysToPay;


DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE), @startdate DATE, @enddate DATE,
    @year SMALLINT, @quarter SMALLINT, @startperiod SMALLINT, @endperiod SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 14, WEEKEND);

SELECT
    @startdate = MIN(WEEKSTART),
    @enddate = MAX(WEEKEND),
	@startperiod = MIN(FPERIOD),
	@endperiod = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;


WITH 


Cust AS (
SELECT DISTINCT
	[Region], [Sage Customer],
	[Type], [Market], [Segment], 
	[Sub-Segment], [Banner]
FROM [Reporting].[datamart].[Customers]
),

LY_Base AS (
SELECT
	CAST(ar.CNTPERD AS SMALLINT) AS [Period], 
	(CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) AS [Salesperson],
    t.[Sales Manager], ar.AVGDAYSPAY AS [AvgDaysPay],
	(CASE WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') ELSE CONCAT(Division,'-',Team) END) AS Team,
	(CASE WHEN Team = 'FS' THEN 'FS' WHEN Team = 'NA' THEN 'NA' ELSE 'Retails' END) AS [Flag]
FROM LH_CSF_D365_Insights.cannew.ARCSM ar 
LEFT JOIN LH_CSF_D365_Insights.candasnapshots.ARCUS_HIST ah
	ON ar.CNTYR = FYEAR AND ar.CNTPERD = FPERIOD
	AND ar.IDCUST = ah.IDCUST
LEFT JOIN LH_CSF_D365_Insights.cannew.ARCUSO ao
	ON ar.IDCUST = ao.IDCUST
	AND OPTFIELD = 'CLIENT'
LEFT JOIN Reporting.snapshots.salespersonmapping m
	ON RTRIM([VALUE]) = m.[site]
	AND ah.CODESLSP1 = m.[salespersoncode]
INNER JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang' 
	AND t.[Salesperson] = (CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) 
LEFT JOIN Reporting.datamart.[SalesManagers] mgr
	ON mgr.[Sales Manager] = t.[Sales Manager]
WHERE 
    ar.CNTYR = @year - 1 AND salesperson NOT IN ('Staff Purchase', 'Office')
    AND CAST(RTRIM(ar.CNTPERD) AS SMALLINT) BETWEEN @startperiod AND @endperiod

UNION ALL

SELECT
	CAST(ar.CNTPERD AS SMALLINT) AS [Period], 
	(CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) AS [Salesperson],
    t.[Sales Manager], ar.AVGDAYSPAY AS [AvgDaysPay],
	(CASE WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') ELSE CONCAT(Division,'-',Team) END) AS Team, 
	(CASE WHEN Team = 'FS' THEN 'FS' WHEN Team = 'NA' THEN 'NA' ELSE 'Retails' END) AS [Flag]
FROM LH_CSF_D365_Insights.sixnew.ARCSM ar 
LEFT JOIN LH_CSF_D365_Insights.sixsnapshots.ARCUS_HIST ah
	ON ar.CNTYR = FYEAR AND ar.CNTPERD = FPERIOD
	AND ar.IDCUST = ah.IDCUST
LEFT JOIN LH_CSF_D365_Insights.sixnew.ARCUSO ao
	ON ar.IDCUST = ao.IDCUST
	AND OPTFIELD = 'CLIENT'
LEFT JOIN Reporting.snapshots.salespersonmapping m
	ON 'ON' = m.[site]
	AND ah.CODESLSP1 = m.[salespersoncode]
INNER JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang' 
	AND t.[Salesperson] = (CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) 
LEFT JOIN Reporting.datamart.[SalesManagers] mgr
	ON mgr.[Sales Manager] = t.[Sales Manager]
WHERE 
    ar.CNTYR = @year - 1 AND salesperson NOT IN ('Staff Purchase', 'Office')
    AND CAST(RTRIM(ar.CNTPERD) AS SMALLINT) BETWEEN @startperiod AND @endperiod
),

CY_Base AS (
SELECT 
    fiscalmonth AS [Period], 
    (CASE WHEN [salesresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco' ELSE [salesresponsible] END) AS [Salesperson],
    (CASE WHEN [Manager] IS NULL THEN t.[Sales Manager] ELSE [Manager] END) AS [Sales Manager], 
    DATEDIFF( DAY, CAST([invoicedate] AS DATE), CAST([transdate] AS DATE)) AS [AvgDaysPay],
	(CASE WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') ELSE CONCAT(Division,'-',Team) END) AS Team, 
	(CASE WHEN Team = 'FS' THEN 'FS' WHEN Team = 'NA' THEN 'NA' ELSE 'Retails' END) AS [Flag]
FROM [LH_CSF_D365_Insights].[master].[customer_invoice_header]
INNER JOIN [LH_CSF_D365_Insights].[master].fiscal_period
	ON invoicedate BETWEEN startdate AND enddate
	AND fiscalyear = @year AND fiscalmonth BETWEEN @startperiod AND @endperiod
LEFT JOIN [LH_CSF_D365_Insights].[master].[customer_settlement] cs
    ON [voucher] = offsettransvoucher
    AND [custaccount] = cs.accountnum
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON [custaccount] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang' 
	AND t.[Salesperson] = (CASE WHEN [salesresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco' ELSE [salesresponsible] END)
LEFT JOIN Reporting.datamart.[SalesManagers] m
	ON m.[Sales Manager] = (CASE WHEN [Manager] IS NULL THEN t.[Sales Manager] ELSE [Manager] END)
WHERE 
    paymterm NOT IN ('COD','CBD') AND Team != 'OFF'
	AND invoiceamount+settleamountmst = 0 AND invoiceamount <> 0 
    AND ([salestype] = 'Sales order' OR [salestype] = 'Returned order')
),

LY AS (
SELECT    
    (CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Anne Hui (LCL)' ELSE [Salesperson] END) AS [Salesperson], 
    [Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM LY_Base
GROUP BY [Period], [Salesperson]

UNION ALL

SELECT
	'Jennifer Juan' AS [Salesperson],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM LY_Base
WHERE [Flag] = 'NA'
GROUP BY [Period]

),

CY AS (

SELECT    
    (CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Anne Hui (LCL)' ELSE [Salesperson] END) AS [Salesperson], 
    [Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM CY_Base
GROUP BY [Period], [Salesperson]

UNION ALL

SELECT
	'Jennifer Juan' AS [Salesperson],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM CY_Base
WHERE [Flag] = 'NA'
GROUP BY [Period]

)


INSERT INTO Reporting.datamart.QuarterlySalesBonus_SalespersonAvgDaysToPay
SELECT
	c.[Salesperson], c.[Period],
    ISNULL(l.[AvgDaysPay], 0) AS [LY AvgDaysToPay],
    c.[AvgDaysPay] AS [CY AvgDaysToPay]
FROM CY c
LEFT JOIN LY l
    ON c.[Period] = l.[Period]
    AND c.[Salesperson] = l.[Salesperson]
ORDER BY c.[Salesperson], c.[Period]
 

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- QuarterlySalesBonus_ManagerAvgDaysToPay

-- CELL ********************

TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_ManagerAvgDaysToPay;


DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE), @startdate DATE, @enddate DATE,
    @year SMALLINT, @quarter SMALLINT, @startperiod SMALLINT, @endperiod SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 14, WEEKEND);

SELECT
    @startdate = MIN(WEEKSTART),
    @enddate = MAX(WEEKEND),
	@startperiod = MIN(FPERIOD),
	@endperiod = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;


WITH 


Cust AS (
SELECT DISTINCT
	[Region], [Sage Customer],
	[Type], [Market], [Segment], 
	[Sub-Segment], [Banner]
FROM [Reporting].[datamart].[Customers]
),

LY_Base AS (
SELECT
	CAST(ar.CNTPERD AS SMALLINT) AS [Period], 
	(CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) AS [Salesperson],
    t.[Sales Manager], ar.AVGDAYSPAY AS [AvgDaysPay],
	(CASE WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') ELSE CONCAT(Division,'-',Team) END) AS Team,  
	(CASE WHEN Team = 'FS' THEN 'FS' WHEN Team = 'NA' THEN 'NA' ELSE 'Retails' END) AS [Flag]
FROM LH_CSF_D365_Insights.cannew.ARCSM ar 
LEFT JOIN LH_CSF_D365_Insights.candasnapshots.ARCUS_HIST ah
	ON ar.CNTYR = FYEAR AND ar.CNTPERD = FPERIOD
	AND ar.IDCUST = ah.IDCUST
LEFT JOIN LH_CSF_D365_Insights.cannew.ARCUSO ao
	ON ar.IDCUST = ao.IDCUST
	AND OPTFIELD = 'CLIENT'
LEFT JOIN Reporting.snapshots.salespersonmapping m
	ON RTRIM([VALUE]) = m.[site]
	AND ah.CODESLSP1 = m.[salespersoncode]
INNER JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang' 
	AND t.[Salesperson] = (CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) 
LEFT JOIN Reporting.datamart.[SalesManagers] mgr
	ON mgr.[Sales Manager] = t.[Sales Manager]
WHERE 
    ar.CNTYR = @year - 1 AND salesperson NOT IN ('Staff Purchase', 'Office')
    AND CAST(RTRIM(ar.CNTPERD) AS SMALLINT) BETWEEN @startperiod AND @endperiod

UNION ALL

SELECT
	CAST(ar.CNTPERD AS SMALLINT) AS [Period], 
	(CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) AS [Salesperson],
    t.[Sales Manager], ar.AVGDAYSPAY AS [AvgDaysPay],
	(CASE WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') ELSE CONCAT(Division,'-',Team) END) AS Team, 
	(CASE WHEN Team = 'FS' THEN 'FS' WHEN Team = 'NA' THEN 'NA' ELSE 'Retails' END) AS [Flag]
FROM LH_CSF_D365_Insights.sixnew.ARCSM ar 
LEFT JOIN LH_CSF_D365_Insights.sixsnapshots.ARCUS_HIST ah
	ON ar.CNTYR = FYEAR AND ar.CNTPERD = FPERIOD
	AND ar.IDCUST = ah.IDCUST
LEFT JOIN LH_CSF_D365_Insights.sixnew.ARCUSO ao
	ON ar.IDCUST = ao.IDCUST
	AND OPTFIELD = 'CLIENT'
LEFT JOIN Reporting.snapshots.salespersonmapping m
	ON 'ON' = m.[site]
	AND ah.CODESLSP1 = m.[salespersoncode]
INNER JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang' 
	AND t.[Salesperson] = (CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) 
LEFT JOIN Reporting.datamart.[SalesManagers] mgr
	ON mgr.[Sales Manager] = t.[Sales Manager]
WHERE 
    ar.CNTYR = @year - 1 AND salesperson NOT IN ('Staff Purchase', 'Office')
    AND CAST(RTRIM(ar.CNTPERD) AS SMALLINT) BETWEEN @startperiod AND @endperiod
),

CY_Base AS (
SELECT 
    fiscalmonth AS [Period], 
    (CASE WHEN [salesresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco' ELSE [salesresponsible] END) AS [Salesperson],
    (CASE WHEN [Manager] IS NULL THEN t.[Sales Manager] ELSE [Manager] END) AS [Sales Manager], 
    DATEDIFF( DAY, CAST([invoicedate] AS DATE), CAST([transdate] AS DATE)) AS [AvgDaysPay],
	(CASE WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') ELSE CONCAT(Division,'-',Team) END) AS Team, 
	(CASE WHEN Team = 'FS' THEN 'FS' WHEN Team = 'NA' THEN 'NA' ELSE 'Retails' END) AS [Flag]
FROM [LH_CSF_D365_Insights].[master].[customer_invoice_header]
INNER JOIN [LH_CSF_D365_Insights].[master].fiscal_period
	ON invoicedate BETWEEN startdate AND enddate
	AND fiscalyear = @year AND fiscalmonth BETWEEN @startperiod AND @endperiod
LEFT JOIN [LH_CSF_D365_Insights].[master].[customer_settlement] cs
    ON [voucher] = offsettransvoucher
    AND [custaccount] = cs.accountnum
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON [custaccount] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang' 
	AND t.[Salesperson] = (CASE WHEN [salesresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco' ELSE [salesresponsible] END)
LEFT JOIN Reporting.datamart.[SalesManagers] m
	ON m.[Sales Manager] = (CASE WHEN [Manager] IS NULL THEN t.[Sales Manager] ELSE [Manager] END)
WHERE 
    paymterm NOT IN ('COD','CBD') AND Team != 'OFF'
	AND invoiceamount+settleamountmst = 0 AND invoiceamount <> 0 
    AND ([salestype] = 'Sales order' OR [salestype] = 'Returned order')
),

LY AS (
SELECT
	(CASE WHEN [Flag] = 'Retails' THEN 'Eric Yuen' WHEN [Flag] = 'NA' THEN 'Anne Hui (NA)' END) AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM LY_Base
WHERE [Flag] != 'FS'
GROUP BY [Period], (CASE WHEN [Flag] = 'Retails' THEN 'Eric Yuen' WHEN [Flag] = 'NA' THEN 'Anne Hui (NA)' END)

UNION ALL


SELECT -- NA Team
	(CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Anne Hui (LCL)' ELSE [Salesperson] END) AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM LY_Base
WHERE [Flag] = 'NA' AND [Salesperson] != 'CalvinLiu - Cco'
GROUP BY [Period], (CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Anne Hui (LCL)' ELSE [Salesperson] END)


UNION ALL

SELECT --Lucy Hu & Others
	(CASE WHEN Team = 'East-AM' THEN 'Lucy Hu' ELSE [Sales Manager] END) AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM LY_Base
WHERE [Flag] != 'NA' AND [Sales Manager] NOT IN ('Eric Yuen')
GROUP BY [Period], (CASE WHEN Team = 'East-AM' THEN 'Lucy Hu' ELSE [Sales Manager] END)


UNION ALL

SELECT --Jonathan Kwan
	'Jonathan Kwan' AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM LY_Base
WHERE Team = 'East-AM'
GROUP BY [Period]

UNION ALL

SELECT --Sophia Kang
	'Sophia Kang' AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM LY_Base
WHERE [Sales Manager] = 'Sophia Kang'
GROUP BY [Period]
),

CY AS (

SELECT
	(CASE WHEN [Flag] = 'Retails' THEN 'Eric Yuen' WHEN [Flag] = 'NA' THEN 'Anne Hui (NA)' END) AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM CY_Base
WHERE [Flag] != 'FS'
GROUP BY [Period], (CASE WHEN [Flag] = 'Retails' THEN 'Eric Yuen' WHEN [Flag] = 'NA' THEN 'Anne Hui (NA)' END)

UNION ALL


SELECT -- NA Team
	(CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Anne Hui (LCL)' ELSE [Salesperson] END) AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM CY_Base
WHERE [Flag] = 'NA' AND [Salesperson] != 'CalvinLiu - Cco'
GROUP BY [Period], (CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Anne Hui (LCL)' ELSE [Salesperson] END)


UNION ALL

SELECT --Lucy Hu & Kenneth Look & Others
	 (CASE WHEN Team = 'East-AM' THEN 'Lucy Hu' WHEN Team = 'East-FS' THEN 'Kenneth Look' ELSE [Sales Manager] END) AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM CY_Base
WHERE [Flag] != 'NA' AND [Sales Manager] NOT IN ('Eric Yuen')
GROUP BY [Period], (CASE WHEN Team = 'East-AM' THEN 'Lucy Hu' WHEN Team = 'East-FS' THEN 'Kenneth Look' ELSE [Sales Manager] END)



UNION ALL

SELECT --Jonathan Kwan
	'Jonathan Kwan' AS [Sales Manager], [Period], 
	CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM CY_Base
WHERE Team = 'East-AM'
GROUP BY [Period]

UNION ALL

SELECT --Sophia Kang
	[Sales Manager], [Period], 
	CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM CY_Base
WHERE [Sales Manager] IN ('Joey Zhao', 'Sophia Kang')
GROUP BY [Sales Manager], [Period]

)


INSERT INTO Reporting.datamart.QuarterlySalesBonus_ManagerAvgDaysToPay
SELECT
	c.[Sales Manager], c.[Period],
    ISNULL(l.[AvgDaysPay], 0) AS [LY AvgDaysToPay],
    c.[AvgDaysPay] AS [CY AvgDaysToPay]
FROM CY c
LEFT JOIN LY l
    ON c.[Period] = l.[Period]
    AND c.[Sales Manager] = l.[Sales Manager]
ORDER BY c.[Sales Manager], c.[Period]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- QuarterlySalesBonus_Salesperson

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.QuarterlySalesBonus_Salesperson;

TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_Salesperson;

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT, @startperiod SMALLINT, @endperiod SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 14, WEEKEND);

SELECT
	@startperiod = MIN(FPERIOD),
	@endperiod = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;


WITH

Calendar AS (
SELECT DISTINCT
    [FYEAR] AS [Year], [FPERIOD] AS [Period],
	FYEAR*10000 + FPERIOD*100 + [PERIODWEEK] AS [Key]
FROM Reporting.snapshots.fiscalweek
WHERE
	[FYEAR] IN (@year - 1, @year)
    AND @startperiod <= [FPERIOD] AND [FPERIOD] <= @endperiod
),


SkuBase AS (

SELECT 
	[Year], [Period], [salesperson] AS [Salesperson],
	(CASE 
		WHEN [salesperson] = 'Office' THEN 'Calvin Liu'
		WHEN t.[Sales Manager] IS NULL AND c.[Customer Account] IS NULL THEN t.[Sales Manager]
		ELSE t.[Sales Manager] 
	END) AS [Sales Manager],
	[item] AS [Item]
FROM Reporting.snapshots.sagesalesinvoices s
INNER JOIN Calendar f
	ON f.[Key] = s.[key]
LEFT JOIN Reporting.snapshots.salespersonmapping pm
	ON pm.[site] = s.[site]
	AND pm.[salespersoncode] = s.[salespersoncode]
LEFT JOIN [Reporting].[datamart].[Customers] c
	ON c.[Customer Account] = [customeraccount]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = [salesperson]
WHERE [location] NOT IN ('C01C','B01C','T01C')

UNION ALL

SELECT
	[Year], [Period],
	(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END) AS [Salesperson], 
	(CASE
		WHEN s.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager], [Item]
	
FROM Reporting.datamart.[SalesInvoices-StatCost] s
INNER JOIN Calendar f
	ON f.[Key] = s.[Key]
LEFT JOIN [Reporting].[snapshots].customershist ch
	ON s.[Customer Account] = ch.accountnum
	AND s.[Key] LIKE [yearperiod] + '%'
LEFT JOIN [Reporting].[datamart].[Customers] c
	ON c.[Customer Account] = s.[Customer Account]
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON s.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = (CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END)
WHERE [Location] NOT IN ('C01C','B01C','T01C')
),

Sku AS (

SELECT
    (CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Anne Hui (LCL)' ELSE [Salesperson] END) AS [Salesperson], [Period],
	CAST(ISNULL([LY Sku], 0) AS SMALLINT) AS [LY Sku], CAST(ISNULL([CY Sku], 0) AS SMALLINT) AS [CY Sku]
FROM (
	SELECT 
		[Salesperson], [Period], [Value], 
		CONCAT([YR],' ', Attribute) AS [Merge]
	FROM (
		SELECT 
			(CASE WHEN [Year] = @year THEN 'CY' ELSE 'LY' END) AS [YR], 
			[Period], [Salesperson], COUNT(DISTINCT [Item]) AS [Sku]
		FROM SkuBase
		WHERE [Salesperson] NOT LIKE 'staff%'
		GROUP BY [Year], [Period], [Salesperson]
		) Src UNPIVOT ([Value] FOR Attribute IN ([Sku])) AS A /*UNPIVOT*/) UNPIV
PIVOT (SUM([Value]) FOR [Merge] IN ([LY Sku], [CY Sku])) AS PivotResult
),

BonusBase AS (

SELECT
	[Business Unit], [Banner], [Type], s.[Sales Manager], [Salesperson], 
	(CASE WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') ELSE CONCAT(Division,'-',Team) END) AS Team, 
	[Period], [Gross Sales], [Rebates], [Cost], 
	[Cost Variance], [Add Rebates], [Sales Misc], [Sales Disc],
	[Deal Sheet], [Budget Sales], [Budget Profit],
	[Cost]+[Cost Variance] AS [Net Cost],
	[Rebates]+[Add Rebates] AS [Net Rebates],
	[Sales Misc]+[Sales Disc]+[Deal Sheet] AS [SalesDeduciton-GL]
FROM Reporting.datamart.QuarterlySalesBonus_Base s
LEFT JOIN Reporting.datamart.SalesManagers m
	ON s.[Sales Manager] = m.[Sales Manager]
WHERE [Salesperson] NOT LIKE 'staff%'
)


INSERT INTO Reporting.datamart.QuarterlySalesBonus_Salesperson
SELECT	
	[Team], [Sales Manager], s.[Salesperson], s.[Period],
	[Net Sales], [Net Profit], [Budget Sales], [Budget Profit],
	ISNULL([LY Sku], 0) AS [LY Sku], ISNULL([CY Sku], 0) AS [CY Sku],
	ISNULL([LY AvgDaysToPay], 0) AS [LY AvgDaysToPay], ISNULL([CY AvgDaysToPay], 0) AS [CY AvgDaysToPay]
--INTO Reporting.datamart.QuarterlySalesBonus_Salesperson
FROM(
	SELECT 
		(CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Anne Hui (LCL)' ELSE [Salesperson] END) AS [Salesperson], 
		[Sales Manager], [Team], [Period],
		SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) AS [Net Sales],
		SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]-[Net Cost]) AS [Net Profit],
		SUM([Budget Sales]) AS [Budget Sales], SUM([Budget Profit]) AS [Budget Profit]
	FROM BonusBase b
	GROUP BY [Salesperson], [Period], [Team], [Sales Manager]

	UNION ALL

	SELECT 
		'Jennifer Juan' AS [Salesperson], 'Anne Hui' AS [Sales Manager], 'NA-Retails' AS [Team], [Period],
		SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) AS [Net Sales],
		SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]-[Net Cost]) AS [Net Profit],
		SUM([Budget Sales]) AS [Budget Sales], SUM([Budget Profit]) AS [Budget Profit]
	FROM BonusBase b
	WHERE [Salesperson] = 'Anne Hui'
	GROUP BY [Salesperson], [Period]
) s
LEFT JOIN Sku k
	ON [Team] NOT LIKE '%FS'
	AND s.[Period] = k.[Period]
	AND s.[Salesperson] = k.[Salesperson]
LEFT JOIN Reporting.datamart.QuarterlySalesBonus_SalespersonAvgDaysToPay ar
	ON [Team] NOT LIKE  '%FS'
	AND s.[Period] = ar.[Period]
	AND s.[Salesperson] = ar.[Salesperson]
ORDER BY s.[Salesperson], s.[Period]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- QuarterlySalesBonus_Managers

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.QuarterlySalesBonus_Managers;

TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_Managers;

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT, @startperiod SMALLINT, @endperiod SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 14, WEEKEND);

SELECT
	@startperiod = MIN(FPERIOD),
	@endperiod = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;

WITH

Calendar AS (
SELECT DISTINCT
    [FYEAR] AS [Year], [FPERIOD] AS [Period],
	FYEAR*10000 + FPERIOD*100 + [PERIODWEEK] AS [Key]
FROM Reporting.snapshots.fiscalweek
WHERE
	[FYEAR] IN (@year - 1, @year)
    AND @startperiod <= [FPERIOD] AND [FPERIOD] <= @endperiod
),


BonusBase AS (
SELECT
	[Business Unit], [Banner], [Type], s.[Sales Manager], s.[Salesperson], 
	(CASE WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') ELSE CONCAT(Division,'-',Team) END) AS Team, 
	(CASE WHEN Team = 'FS' THEN 'FS' WHEN Team = 'NA' THEN 'NA' ELSE 'Retails' END) AS [Flag],
	[Period], [Gross Sales], [Rebates], [Cost], [Cost Variance], [Add Rebates], 
	[Sales Misc], [Sales Disc], [Deal Sheet], [Budget Sales], [Budget Profit],
	[Cost]+[Cost Variance] AS [Net Cost],
	[Rebates]+[Add Rebates] AS [Net Rebates],
	[Sales Misc]+[Sales Disc]+[Deal Sheet] AS [SalesDeduciton-GL],
	(CASE WHEN s.[Sales Manager] IN ('Jonathan Kwan','Lucy Hu','Sophia Kang') THEN 'Lucy Hu' END) AS [flag1],
	(CASE WHEN s.[Sales Manager] IN ('Sophia Kang') THEN 'Sophia Kang' END) AS [flag2]
FROM Reporting.datamart.[QuarterlySalesBonus_Base] s
LEFT JOIN Reporting.datamart.[SalesManagers] m
	ON s.[Sales Manager] = m.[Sales Manager]
WHERE [Salesperson] NOT LIKE 'staff%'
),


Bonus AS (
SELECT --Top Mgr
	[Period], Team, 
	(CASE WHEN [Flag] = 'Retails' THEN 'Eric Yuen' WHEN [Flag] = 'NA' THEN 'Anne Hui (NA)' END) AS [Sales Manager], 
	SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) AS [Net Sales],
	SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]-[Net Cost]) AS [Net Profit],
	(CASE 
		WHEN SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) = 0 THEN 0
		ELSE SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]-[Net Cost])/SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) 
	END) AS [Net Margin%],
	SUM([Budget Sales]) AS [Budget Sales], SUM([Budget Profit]) AS [Budget Profit]
FROM BonusBase b
WHERE [Flag] != 'FS'
GROUP BY [Period], Team, (CASE WHEN [Flag] = 'Retails' THEN 'Eric Yuen' WHEN [Flag] = 'NA' THEN 'Anne Hui (NA)' END)

UNION ALL


SELECT -- NA Team
	[Period], Team, 
	(CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Anne Hui (LCL)' ELSE [Salesperson] END) AS [Sales Manager],
	SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) AS [Net Sales],
	SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]-[Net Cost]) AS [Net Profit],
	(CASE 
		WHEN SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) = 0 THEN 0
		ELSE SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]-[Net Cost])/SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) 
	END) AS [Net Margin%],
	SUM([Budget Sales]) AS [Budget Sales], SUM([Budget Profit]) AS [Budget Profit]
FROM BonusBase b
WHERE [Flag] = 'NA' AND [Salesperson] != 'CalvinLiu - Cco'
GROUP BY [Salesperson], [Period], Team

UNION ALL

SELECT --Lucy Hu & Kenneth Look & Others
	[Period], Team,
	(CASE WHEN Team = 'East-AM' THEN 'Lucy Hu' WHEN Team = 'East-FS' THEN 'Kenneth Look' ELSE [Sales Manager] END) AS [Sales Manager],
	SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) AS [Net Sales],
	SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]-[Net Cost]) AS [Net Profit],
	(CASE 
		WHEN SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) = 0 THEN 0
		ELSE SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]-[Net Cost])/SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) 
	END) AS [Net Margin%],
	SUM([Budget Sales]) AS [Budget Sales], SUM([Budget Profit]) AS [Budget Profit]
FROM BonusBase b
WHERE [Flag] != 'NA' AND [Sales Manager] NOT IN ('Eric Yuen')
GROUP BY Team, [Period], (CASE WHEN Team = 'East-AM' THEN 'Lucy Hu' WHEN Team = 'East-FS' THEN 'Kenneth Look' ELSE [Sales Manager] END)


UNION ALL

SELECT --Jonathan Kwan
	[Period], Team, 'Jonathan Kwan' AS [Sales Manager],
	SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) AS [Net Sales],
	SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]-[Net Cost]) AS [Net Profit],
	(CASE 
		WHEN SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) = 0 THEN 0
		ELSE SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]-[Net Cost])/SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) 
	END) AS [Net Margin%],
	SUM([Budget Sales]) AS [Budget Sales], SUM([Budget Profit]) AS [Budget Profit]
FROM BonusBase b
WHERE Team = 'East-AM'
GROUP BY Team, [Period]

UNION ALL

SELECT --Sophia Kang & Joey Zhao
	[Period], Team, [Sales Manager],
	SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) AS [Net Sales],
	SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]-[Net Cost]) AS [Net Profit],
	(CASE 
		WHEN SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) = 0 THEN 0
		ELSE SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]-[Net Cost])/SUM([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]) 
	END) AS [Net Margin%],
	SUM([Budget Sales]) AS [Budget Sales], SUM([Budget Profit]) AS [Budget Profit]
FROM BonusBase b
WHERE [Sales Manager] IN ('Joey Zhao', 'Sophia Kang')
GROUP BY Team, [Period], [Sales Manager]
)

INSERT INTO Reporting.datamart.QuarterlySalesBonus_Managers 
SELECT
	Team, b.[Sales Manager], b.[Period],
	[Net Sales], [Net Profit], [Budget Sales], [Budget Profit], 
	ISNULL([LY Sku], 0) AS [LY Sku], ISNULL([CY Sku], 0) AS [CY Sku],
	ISNULL([LY AvgDaysToPay], 0) AS [LY AvgDaysToPay], ISNULL([CY AvgDaysToPay], 0) AS [CY AvgDaysToPay]
--INTO Reporting.datamart.QuarterlySalesBonus_Managers
FROM Bonus b
LEFT JOIN (
		SELECT 
			[Salesperson], [Period], [LY Sku], [CY Sku]
		FROM Reporting.datamart.QuarterlySalesBonus_Salesperson 
		WHERE [Salesperson] IN ('Anne Hui (LCL)', 'Kishore Kutty')
	)k
	ON b.[Period] = k.[Period]
	AND b.[Sales Manager] = k.[Salesperson]
LEFT JOIN Reporting.datamart.QuarterlySalesBonus_ManagerAvgDaysToPay ar
	ON b.[Period] = ar.[Period]
	AND b.[Sales Manager] = ar.[Sales Manager]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- CLEARANCE

-- CELL ********************

-- CLEARANCE

--DROP TABLE IF EXISTS Reporting.datamart.QuarterlySalesBonus_ClearancePerformance;

TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_ClearancePerformance;

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT, @startperiod SMALLINT, @endperiod SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 14, WEEKEND);

SELECT
	@startperiod = MIN(FPERIOD),
	@endperiod = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;


WITH 

FISCALWEEK AS (
SELECT
	[FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS [keyseq],
	[WEEKSTART] AS [weekstart], [WEEKEND] AS [weekend],
	MAX([WEEKEND]) OVER (PARTITION BY [FYEAR], [FQUARTER]) AS anchor
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FQUARTER] = @quarter
),

ClearanceLocCost AS (

SELECT 
    [inventsiteid] AS [Site], 
    SUM(qty) AS [Total_Qty],
    SUM(costamountphysical) AS [Total_PhyCogs]
FROM (
    SELECT 
	    h.journalid, [keyseq], l.itemid, l.inventsiteid, l.inventlocationid, costamountphysical, 
	    (CASE WHEN l.cwqty = 0 THEN l.qty/COALESCE([factor], 1) ELSE l.cwqty/COALESCE([factor], 1) END) AS qty
    FROM [LH_CSF_D365_Insights].[master].inventory_journal_header h
    INNER JOIN [LH_CSF_D365_Insights].[master].inventory_journal_line l
	    ON journalnameid = 'SM' AND h.journalid = l.journalid
	    AND l.inventlocationid IN ('C01C', 'T01C', 'B01C')
    INNER JOIN FISCALWEEK
	    ON [weekstart] <= transdate AND transdate <= [weekend]
    LEFT JOIN [LH_CSF_D365_Insights].[master].inventory_transactions t
        ON l.lotid = t.lotid
    LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i
        ON l.[itemid] = i.[itemnumber]
    LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom
        ON l.[itemid] = uom.[itemid]
        AND uom.[tounit] = i.inventoryunit
	    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)
    ) src
GROUP BY inventsiteid
),

Sales AS (
SELECT
    it.[inventsiteid] AS [Site], [salesresponsible] AS [Salesperson], 
    (CASE 
		WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') 
		ELSE CONCAT(sm.Division,'-', CASE WHEN [salesresponsible] = 'Eunice Tsang' THEN 'AM' ELSE Team END) 
	END) AS Team, 
	COALESCE(t.[Sales Manager], CASE WHEN [Manager] = 'Hanieh Haghi' THEN 'Eric Yuen' ELSE [Manager] END) AS [Sales Manager], 
    SUM(CASE 
            WHEN (CASE WHEN [iscwproduct] = 1 THEN -1*ISNULL(it.[cwqty], 1) ELSE 0 END) <> 0 
                THEN (CASE WHEN [iscwproduct] = 1 THEN -1*ISNULL(it.[cwqty], 1) ELSE 0 END) 
            ELSE -1*(ISNULL(it.[qty], 0)/ISNULL(uom.[factor], 1)) 
        END) AS [Qty Sold], 
    -1*SUM(costamountphysical) AS [Sales_PhyCogs]
FROM [LH_CSF_D365_Insights].[master].customer_invoice_line l
INNER JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header h
    ON h.[ordernumber] = l.[salesorder]
    AND [salestype] IN ('Sales order', 'Returned order')
INNER JOIN FISCALWEEK
    ON CAST(l.[invoicedate] AS DATE) BETWEEN [weekstart] AND [weekend]
LEFT JOIN [LH_CSF_D365_Insights].[master].[inventory_transactions] it
    ON it.[lotid] = l.[inventtransid]
    AND it.[itemid] = l.[itemid]
    AND it.[type] = 'Sales order'
    AND (it.[issue] = 'Sold' OR it.[receipt] = 'Purchased')
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i
    ON l.[itemid] = i.[itemnumber]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom
    ON l.[itemid] = uom.[itemid]
    AND uom.[tounit] = it.[unit]
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)
LEFT JOIN [LH_CSF_D365_Insights].[master].[customers] c
    ON h.[custaccount] = c.[accountnum]
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON h.[custaccount] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = [salesresponsible]
INNER JOIN Reporting.datamart.SalesManagers sm
	ON Team IN ('AM', 'MM')
	AND sm.[Sales Manager] = COALESCE(t.[Sales Manager], [Manager])
WHERE   
    it.[inventlocationid] IN ('B01C', 'T01C', 'C01C') AND [salesresponsible] != sm.[Sales Manager]
GROUP BY 
    it.[inventsiteid], [salesresponsible],
    (CASE 
        WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') 
	    ELSE CONCAT(sm.Division,'-', CASE WHEN [salesresponsible] = 'Eunice Tsang' THEN 'AM' ELSE Team END) 
    END),
    COALESCE(t.[Sales Manager], CASE WHEN [Manager] = 'Hanieh Haghi' THEN 'Eric Yuen' ELSE [Manager] END)

)

INSERT INTO Reporting.datamart.QuarterlySalesBonus_ClearancePerformance
SELECT
    Team, [Sales Manager], [Salesperson], [Qty Sold], [Total_Qty], [Sales_PhyCogs], [Total_PhyCogs],
    1.0*[Sales_PhyCogs]/ NULLIF([Total_PhyCogs], 0) AS PhyCost_PctOfTotal
--INTO Reporting.datamart.QuarterlySalesBonus_ClearancePerformance
FROM (
    SELECT 
        Team, [Salesperson], [Sales Manager],
        SUM([Qty Sold]) AS [Qty Sold],
        SUM(COALESCE([Total_Qty], 0)) AS [Total_Qty],
        SUM([Sales_PhyCogs]) AS [Sales_PhyCogs],
        SUM(COALESCE([Total_PhyCogs], 0)) AS [Total_PhyCogs]
    FROM Sales s
    LEFT JOIN ClearanceLocCost c
        ON s.[Site] = c.[Site]
    GROUP BY Team, [Salesperson], [Sales Manager]
) src

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- BRAND PENETRATION

-- CELL ********************

--BRAND PENETRATION
--DROP TABLE IF EXISTS Reporting.datamart.QuarterlySalesBonus_BrandPenetrationPerformance

TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_BrandPenetrationPerformance

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT, @startperiod SMALLINT, @endperiod SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 14, WEEKEND);

SELECT
	@startperiod = MIN(FPERIOD),
	@endperiod = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;


WITH

FiscCalendar AS (

SELECT 
    [FYEAR] AS [Year], [FPERIOD] AS [Period], 
	[FYEAR] * 100 + FPERIOD AS [YearPeriod],
    FYEAR*10000 + FPERIOD*100 + [PERIODWEEK] AS [Key]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND @quarter = [FQUARTER] 
),


Base AS (
SELECT  
	(CASE WHEN [Business Unit] != 'ON' THEN 'West' ELSE 'East' END) AS [Division], 
	COALESCE(maincustomeraccount, s.[Customer Account]) AS [Customer Account], 
	(CASE 
		WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') 
		ELSE CONCAT(sm.Division,'-', CASE WHEN s.Salesperson = 'Eunice Tsang' THEN 'AM' ELSE Team END) 
	END) AS Team, 
	COALESCE(t.[Sales Manager], CASE WHEN [Manager] = 'Hanieh Haghi' THEN 'Eric Yuen' ELSE [Manager] END) AS [Sales Manager], 
	s.[Item], s.Salesperson, (CASE WHEN i.Item IS NULL THEN 0 ELSE 1 END) AS [Flag]
FROM Reporting.datamart.[SalesInvoices-StatCost] s
INNER JOIN FiscCalendar f 
	ON s.[Key] = f.[Key]
LEFT JOIN [Reporting].[datamart].[Customers] c
	ON c.[Customer Account] = s.[Customer Account]
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON s.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = s.Salesperson
INNER JOIN Reporting.datamart.SalesManagers sm
	ON Team IN ('AM', 'MM')
	AND sm.[Sales Manager] = COALESCE(t.[Sales Manager], [Manager])
LEFT JOIN [Reporting].[snapshots].[CustomerMainAccountClone] cl
	ON s.[Customer Account] = customeraccount
LEFT JOIN Reporting.snapshots.ItemListForPenetrationProgram i
    ON (CASE WHEN [Business Unit] != 'ON' THEN 'West' ELSE 'East' END) = i.Division
   AND s.Item = i.Item
WHERE [Location] NOT IN ('C01C','B01C','T01C') AND [Banner] != 'TNT'
),


SalespersonBase AS (
SELECT DISTINCT
    Division, Team, [Sales Manager], Salesperson
FROM Base
),

ProgramTotalItem AS (
SELECT
	Division, COUNT(DISTINCT Item) AS [TotalItemCount]
FROM Reporting.snapshots.ItemListForPenetrationProgram
GROUP BY Division
),

CustSalesItemCount AS (
SELECT
    Division, Salesperson, [Customer Account],
    COUNT(DISTINCT CASE WHEN [Flag] = 1 THEN Item END) AS ItemCount
FROM Base
GROUP BY Division, Salesperson, [Customer Account]
),

CustItemBucketSummary AS (
SELECT
    Division, Salesperson,
    SUM(CASE WHEN ItemCount BETWEEN 1 AND 5  THEN 1 ELSE 0 END) AS NumCust_1_5_Items,
    SUM(CASE WHEN ItemCount BETWEEN 6 AND 10 THEN 1 ELSE 0 END) AS NumCust_6_10_Items,
	SUM(CASE WHEN ItemCount BETWEEN 11 AND 15 THEN 1 ELSE 0 END) AS NumCust_11_15_Items,
    SUM(CASE WHEN ItemCount BETWEEN 16 AND 20 THEN 1 ELSE 0 END) AS NumCust_16_20_Items
FROM CustSalesItemCount
GROUP BY Division, Salesperson
),

TotalTransCustCount AS (
SELECT
    Division, Salesperson,
    COUNT(DISTINCT [Customer Account]) AS [TotalTransCustCount]
FROM Base
GROUP BY  Division, Salesperson
)


INSERT INTO Reporting.datamart.QuarterlySalesBonus_BrandPenetrationPerformance
SELECT
    s.Division, s.Team, s.[Sales Manager], s.Salesperson, t.[TotalItemCount], tc.[TotalTransCustCount], 
	NumCust_1_5_Items, NumCust_6_10_Items, NumCust_11_15_Items, NumCust_16_20_Items
--INTO Reporting.datamart.QuarterlySalesBonus_BrandPenetrationPerformance
FROM SalespersonBase s
INNER JOIN (
		SELECT
			Division, COUNT(DISTINCT Item) AS [TotalItemCount]
		FROM Reporting.snapshots.ItemListForPenetrationProgram
		GROUP BY Division
	) t
    ON s.Division = t.Division
LEFT JOIN TotalTransCustCount tc
    ON s.Division = tc.Division 
	AND s.Salesperson = tc.Salesperson
LEFT JOIN CustItemBucketSummary cb
    ON s.Division = cb.Division
   AND s.Salesperson = cb.Salesperson



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }
