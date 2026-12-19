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

--DROP TABLE IF EXISTS Reporting.datamart.ActvsBudgetbyCustomers;

TRUNCATE TABLE Reporting.datamart.ActvsBudgetbyCustomers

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
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND];


WITH

Calendar AS (
SELECT DISTINCT
    [FYEAR] AS [Year],
    [FPERIOD] AS [Period],
	CAST([FYEAR] * 100 + [FPERIOD] AS CHAR(6)) AS YearPeriod
FROM Reporting.snapshots.fiscalweek
WHERE FYEAR BETWEEN @year - 1 AND @year
),

CostVarPct AS (
SELECT
    c.[Customer Account], cg.CostVarGrp, cv.CostVarPct
FROM [Reporting].[datamart].[Customers] c
CROSS APPLY (
		SELECT
			CASE
				WHEN c.[Banner] = 'LOBLAW' THEN 'LOBLAW'
				WHEN c.[Banner] = 'WALMART' THEN 'WALMART'
				WHEN c.[Banner] = 'SYSCO' THEN 'SYSCO'
				WHEN c.[Banner] = 'GFS' THEN 'GFS'
				WHEN c.[Banner] = 'GOODFOOD' THEN 'GOODFOOD'
				WHEN c.[Banner] = 'SOJA' THEN 'SOJA'
				WHEN c.[Banner] = 'PARKLAND' THEN 'PARKLAND'
				WHEN c.[Banner] = 'FANTUAN' THEN 'FANTUAN'
				WHEN c.[Type] = 'Seafood' THEN 'Seafood'
				WHEN c.[Type] = 'Food Service' THEN 'Food Service'
				WHEN c.[Banner] = 'TNT' AND c.[Type] <> 'Food Service' THEN 'AM - TnT'
				WHEN c.[Market] = 'Asian' AND c.[Banner] <> 'TNT' THEN 'AM - Others'
				WHEN c.[Market] = 'Mainstream' THEN 'Mainstream'
				WHEN c.[Line Of Business ID] = 'LB035'
						OR c.[Industry] IN ('Staff', 'Nonprofit')
						OR c.[Salesperson] IN ('Calvin Lau', 'Derek Chan', 'Admin Thl', 'Admin THL')
						THEN 'NonProfit'
			END AS CostVarGrp
		) cg
LEFT JOIN (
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
		) cv (CostVarGrp, CostVarPct)
    ON cg.CostVarGrp = cv.CostVarGrp

),

Sales AS (
SELECT 
	YearPeriod, s.[Customer Account], [Division], 
	COUNT(DISTINCT [Item]) AS [Sku], SUM([Gross Sales] - [Rebates]) AS [Sales],
	SUM([Gross Sales] - [Rebates] - [Cost]) - SUM(([Gross Sales] - [Rebates]) * ISNULL(cv.[CostVarPct], 0)) AS [Profit]
FROM Reporting.datamart.SalesHistory s
LEFT JOIN CostVarPct cv
	ON s.[Customer Account] = cv.[Customer Account]
WHERE [Clearance Loc] != 1 AND LEFT(YearPeriod,4) IN (@year - 1, @year)
GROUP BY YearPeriod, s.[Customer Account], [Division]
),


BudBase AS (
SELECT 
	[Division], [Customer Account], [Year], [Period],
	ISNULL([Net Sales], 0) AS [Budget Sales],
	ISNULL([Net Profit], 0) AS [Budget Profit]
FROM (
    SELECT
		[year] AS [Year], 
		CAST([period] AS SMALLINT) AS [Period],
		[site] AS [Division],
		[searchname] AS [Customer Account],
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
    WHERE [type] = 'S' AND [code] = 'BUD' AND [year] = @year 
) AS B4BUDGET 
PIVOT (SUM([Amount]) FOR [Attribute] IN ([Net Sales], [Net Profit])) AS PIVBUDGET
),

Bud AS (
SELECT
	[Period] AS [Period], [Division], b.[Customer Account],
	SUM([Budget Sales]) AS [Budget Sales],
	SUM([Budget Profit]) AS [Budget Profit]
FROM BudBase b
GROUP BY [Period], [Division], b.[Customer Account]
),

CustBase AS (
SELECT DISTINCT [Division], [Customer Account], YearPeriod
FROM (
	SELECT DISTINCT [Division], [Customer Account] FROM Bud
	UNION ALL 
	SELECT DISTINCT [Division], [Customer Account] FROM Sales
	)src
CROSS APPLY Calendar
),

CustSalesHist AS (
SELECT 
	c.[Division], c.[Customer Account], f.[Period],
	(CASE WHEN f.[Year] = @year THEN 'CY' ELSE 'LY' END) AS [YR],
	CAST( ISNULL([Sku], 0) AS DECIMAL(19,3) ) AS [Sku], 
	CAST( ISNULL([Sales], 0) AS DECIMAL(19,3) ) AS [Sales], 
	CAST( ISNULL([Profit], 0) AS DECIMAL(19,3) ) AS [Profit]
FROM CustBase c
LEFT JOIN Sales s
	ON c.YearPeriod = s.YearPeriod
	AND c.[Division] = s.[Division]
	AND c.[Customer Account] = s.[Customer Account]
LEFT JOIN Calendar f
	ON c.YearPeriod = f.YearPeriod
)


INSERT INTO Reporting.datamart.ActvsBudgetbyCustomers
SELECT
	piv.[Division], piv.[Customer Account], c.[Customer Name], 
	c.[Industry], c.[Type], c.[Market], c.[Banner], 
	c.[Segment], c.[Sub-Segment], piv.[Period], 
	(CASE 
		WHEN COALESCE(employeeresponsible, 'TBD') = 'TBD' THEN 'TBD' 
		ELSE COALESCE([Sales Manager], [Manager]) 
	END) AS [Sales Manager],
	COALESCE(employeeresponsible, 'TBD') AS Salesperson,
	[LY Sku], [LY Sales], [LY Profit], [CY Sku], [CY Sales], [CY Profit],
	ISNULL([Budget Sales], 0) AS [Budget Sales],
	ISNULL([Budget Profit], 0) AS [Budget Profit],
	c.[Sales District ID], c.[Sales District], c.[Line Of Business ID], c.[Line Of Business]
--INTO Reporting.datamart.ActvsBudgetbyCustomers
FROM (
	SELECT
		[Division], [Customer Account], [Period],
		[Value], CONCAT([YR],' ',Attribute) AS [Merged]
	FROM (
		SELECT 
			[Division], [Customer Account], [Period], 
			[YR], [Sku], [Sales], [Profit]
		FROM CustSalesHist) src
		UNPIVOT ([Value] FOR Attribute IN ([Sku], [Sales], [Profit])) AS A) unpiv
		PIVOT (SUM([Value]) FOR [Merged] IN ([LY Sku], [LY Sales], [LY Profit], [CY Sku], [CY Sales], [CY Profit])
	) AS piv
LEFT JOIN Bud b
	ON piv.[Period] = b.[Period]
	AND piv.[Division] = b.[Division]
	AND piv.[Customer Account] = b.[Customer Account]
LEFT JOIN Reporting.snapshots.customershist ch
	ON LEFT([yearperiod], 4) = @year
	AND piv.[Period] = CAST(RIGHT(ch.[yearperiod], 2) AS SMALLINT)
	AND piv.[Customer Account] = ch.accountnum
LEFT JOIN Reporting.datamart.Customers c
	ON piv.[Customer Account] = c.[Customer Account]
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr ON piv.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = ch.employeeresponsible
WHERE [Industry] != 'Staff'



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }
