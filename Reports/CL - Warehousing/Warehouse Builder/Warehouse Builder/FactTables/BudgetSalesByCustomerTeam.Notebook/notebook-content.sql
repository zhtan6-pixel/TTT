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

--DROP TABLE IF EXISTS Reporting.datamart.BudgetSalesByCustomerTeam;

TRUNCATE TABLE Reporting.datamart.BudgetSalesByCustomerTeam;
 
DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearperiod CHAR(6),
    @lastyear CHAR(4), @year CHAR(4), 
	@period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SELECT
    @year = [FYEAR],
	@lastyear = [FYEAR] - 1,
	@period = [FPERIOD]
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND];

WITH

FISCALWEEK AS (
SELECT
    [FYEAR] AS [year],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [key],
    [WEEKSTART] AS [weekstart], [WEEKEND] AS [weekend],
	COUNT([PERIODWEEK]) OVER (PARTITION BY [FYEAR], [FPERIOD]) AS [weeknum]
FROM Reporting.snapshots.fiscalweek

),



BudBase AS (
SELECT 
	[Division], [Customer Account], 
	[Salesperson], [Year], [Period], 
	ISNULL([Net Sales], 0) AS [Budget Sales],
	ISNULL([Net Profit], 0) AS [Budget Profit]
FROM (
    SELECT
		[year] AS [Year], 
		CAST([period] AS SMALLINT) AS [Period],
		[site] AS [Division],
		[searchname] AS [Customer Account],
		[salesperson] AS [Salesperson],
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
		[type] = 'S' AND [code] = 'BUD'
		AND [year] = @year AND [period] <= @period
) AS B4BUDGET 
PIVOT (SUM([Amount]) FOR [Attribute] IN ([Net Sales], [Net Profit])) AS PIVBUDGET
)


INSERT INTO Reporting.datamart.BudgetSalesByCustomerTeam
SELECT 
	[key] AS [Key], [Division], b.[Customer Account], b.[Salesperson],
	(CASE 
		WHEN b.[Customer Account] LIKE 'NEW%' THEN 'Kenneth Look' 
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager],
	SUM([Budget Sales])/[weeknum] AS [Budget Sales],
	SUM([Budget Profit])/[weeknum] AS [Budget Profit]
--INTO Reporting.datamart.BudgetSalesByCustomerTeam
FROM BudBase b
LEFT JOIN FISCALWEEK
	ON [Year] = [year]
	AND [Period] = [period]
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr ON b.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = b.[Salesperson]
GROUP BY 
	[key], [Division], b.[Salesperson], b.[Customer Account], [weeknum],
	(CASE WHEN b.[Customer Account] LIKE 'NEW%' THEN 'Kenneth Look' WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager] END)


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
    @lastyear CHAR(4), @year CHAR(4), 
	@period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SELECT
    @year = [FYEAR],
	@lastyear = [FYEAR] - 1,
	@period = [FPERIOD]
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND];

WITH

FISCALWEEK AS (
SELECT
    [FYEAR] AS [year],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [key],
    [WEEKSTART] AS [weekstart], [WEEKEND] AS [weekend],
	COUNT([PERIODWEEK]) OVER (PARTITION BY [FYEAR], [FPERIOD]) AS [weeknum]
FROM Reporting.snapshots.fiscalweek
),



BudBase AS (
SELECT 
	[Division], [Customer Account], 
	[Salesperson], [Year], [Period], 
	ISNULL([Net Sales], 0) AS [Budget Sales],
	ISNULL([Net Profit], 0) AS [Budget Profit]
FROM (
    SELECT
		[year] AS [Year], 
		CAST([period] AS SMALLINT) AS [Period],
		[site] AS [Division],
		[searchname] AS [Customer Account],
		[salesperson] AS [Salesperson],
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
		[type] = 'S' AND [code] = 'BUD'
		AND [year] = @year AND [period] <= @period
) AS B4BUDGET 
PIVOT (SUM([Amount]) FOR [Attribute] IN ([Net Sales], [Net Profit])) AS PIVBUDGET
),

FinalData AS (
SELECT 
	[key] AS [Key], [Division], b.[Customer Account], 
	
	coalesce(b.[Salesperson], 'Calvin Liu') as [Salesperson],
	(CASE 
		WHEN b.[Customer Account] = 'NEW.KaiChen' THEN 'Kenneth Look' 
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager],


	SUM([Budget Sales])/[weeknum] AS [Budget Sales],
	SUM([Budget Profit])/[weeknum] AS [Budget Profit]
--INTO Reporting.datamart.BudgetSalesByCustomerTeam
FROM BudBase b
LEFT JOIN FISCALWEEK
	ON [Year] = [year]
	AND [Period] = [period]
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr ON b.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = b.[Salesperson]
GROUP BY 
	[key], [Division], b.[Salesperson], b.[Customer Account], [weeknum],
	(CASE WHEN b.[Customer Account] = 'NEW.KaiChen' THEN 'Kenneth Look' WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager] END)
)


INSERT INTO Reporting.datamart.[BudgetSalesByCustomerTeam]
SELECT 
    f.[Key], f.[Division], f.[Customer Account],
	f.[Salesperson], 
	case when f.[Salesperson] like '%Cco' then 'Calvin Liu'
	when f.[Sales Manager] is null then 'Calvin Liu' 
	else f.[Sales Manager]
	end as [Sales Manager], 

	f.[Budget Sales], f.[Budget Profit]
FROM FinalData f
WHERE NOT EXISTS (
    SELECT 1 
    FROM Reporting.datamart.[BudgetSalesByCustomerTeam] existing
    WHERE 
		existing.[Key] = f.[Key]
		AND existing.[Division] = f.[Division]
		AND existing.[Customer Account] = f.[Customer Account]
		--AND existing.[Salesperson] = f.[Salesperson]
		--AND existing.[Sales Manager] = f.[Sales Manager]
)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
