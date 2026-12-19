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

--DROP TABLE IF EXISTS Reporting.datamart.SalesHistory;

TRUNCATE TABLE Reporting.datamart.SalesHistory;

WITH

FISCALWEEK AS (
SELECT
    [FYEAR] AS [year],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
	CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
    [WEEKSTART] AS [weekstart],
    [WEEKEND] AS [weekend]
FROM Reporting.snapshots.fiscalweek
),

SalesHist AS (
SELECT 
	LEFT([key], 6) AS [YearPeriod], s.[site] AS [Division], 
	(CASE WHEN [customeraccount] IS NULL THEN 'N/A' ELSE [customeraccount] END) AS [Customer Account],
	(CASE WHEN [salesperson] = 'Office' THEN 'Calvin Liu' ELSE t.[Sales Manager] END) AS [Sales Manager], 
	[salesperson] AS [Salesperson], [item] AS [Item],
	(CASE WHEN [location] IN ('B01C', 'T01C', 'C01C') THEN 1 ELSE 0 END) AS [Clearance Loc],
	SUM([sales]) AS [Gross Sales],
	SUM([rebateamount]) AS [Rebates],
	SUM([qty]) AS [Qty Sold],
	SUM([cost]) AS [Cost]
FROM Reporting.snapshots.sagesalesinvoices s
LEFT JOIN Reporting.snapshots.salespersonmapping pm
	ON pm.[site] = s.[site]
	AND pm.[salespersoncode] = s.[salespersoncode]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] != 'Eunice Tsang'
	AND t.[Salesperson] = [salesperson]
GROUP BY	
	[key], s.[site], [item], [salesperson], t.[Sales Manager], [customeraccount],
	(CASE WHEN [location] IN ('B01C', 'T01C', 'C01C') THEN 1 ELSE 0 END)


UNION ALL

SELECT
	LEFT([Key], 6) AS [YearPeriod], [Region] AS [Division], s.[Customer Account], 
	(CASE
		WHEN s.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager], 
	(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END) AS [Salesperson], [Item],
	(CASE WHEN [Location] IN ('B01C', 'T01C', 'C01C') THEN 1 ELSE 0 END) AS [Clearance Loc],
    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Qty Sold]) AS [Qty Sold],
	SUM([Cost]) AS [Cost]
FROM [Reporting].[datamart].[SalesInvoices-StatCost] s
LEFT JOIN [LH_CSF_D365_Insights].[master].products i 
	ON [Item] = [itemnumber]
LEFT JOIN [Reporting].[snapshots].customershist ch
	ON s.[Customer Account] = ch.accountnum
	AND s.[Key] LIKE [yearperiod] + '%'
LEFT JOIN Reporting.datamart.Customers c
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
GROUP BY 
	LEFT([Key], 6) , [Region], [Item], s.[Customer Account],
	(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END),
	(CASE WHEN [Location] IN ('B01C', 'T01C', 'C01C') THEN 1 ELSE 0 END),
	(CASE
		WHEN s.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) 
)



INSERT INTO Reporting.datamart.SalesHistory
SELECT
	[YearPeriod], [Customer Account], s.[Division],
	(CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END) AS Team,
	s.[Sales Manager], [Salesperson], [Item], [Clearance Loc], 
    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Qty Sold]) AS [Qty Sold],
    SUM([Cost]) AS [Cost]
--INTO Reporting.datamart.SalesHistory
FROM SalesHist s
LEFT JOIN Reporting.datamart.SalesManagers sm
	ON sm.[Sales Manager] = s.[Sales Manager]
GROUP BY 
	[YearPeriod], [Customer Account], s.[Division],
	s.[Sales Manager], [Salesperson], [Item], [Clearance Loc],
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
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2      -- if today is monday set @end as saturday
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate) -- else set as yesterday

SELECT
    @year = [FYEAR],
	@period = RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2),
	@yearperiod = [FYEAR] + RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2)
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND]

DELETE FROM [Reporting].[datamart].SalesHistory
WHERE [YearPeriod] = @yearperiod

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, 
	@keystart CHAR(8), @keyend CHAR(8),
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SELECT
    @year = [FYEAR],
	@period = [FPERIOD]
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND]


SELECT 
	@keystart = [FYEAR] *10000 + [FPERIOD]*100 + MIN([PERIODWEEK]) OVER (ORDER BY [FYEAR], [FPERIOD]),
	@keyend = [FYEAR] *10000 + [FPERIOD]*100 + MAX([PERIODWEEK]) OVER (ORDER BY [FYEAR], [FPERIOD])
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FPERIOD] = @period;


WITH
SalesHist AS (
SELECT
	LEFT([Key], 6) AS [YearPeriod], [Region] AS [Division], s.[Customer Account], 
	(CASE
		WHEN s.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager], 
	(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END) AS [Salesperson], [Item],
	(CASE WHEN [Location] IN ('B01C', 'T01C', 'C01C') THEN 1 ELSE 0 END) AS [Clearance Loc],
    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Qty Sold]) AS [Qty Sold],
	SUM([Cost]) AS [Cost]
FROM [Reporting].[datamart].[SalesInvoices-StatCost] s
LEFT JOIN [LH_CSF_D365_Insights].[master].products i 
	ON [Item] = [itemnumber]
LEFT JOIN [Reporting].[snapshots].customershist ch
	ON s.[Customer Account] = ch.accountnum
	AND s.[Key] LIKE [yearperiod] + '%'
LEFT JOIN Reporting.datamart.Customers c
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
WHERE [Key] BETWEEN @keystart AND @keyend
GROUP BY 
	LEFT([Key], 6) , [Region], [Item], s.[Customer Account],
	(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END),
	(CASE WHEN [Location] IN ('B01C', 'T01C', 'C01C') THEN 1 ELSE 0 END),
	(CASE
		WHEN s.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) 
)



INSERT INTO Reporting.datamart.SalesHistory
SELECT
	[YearPeriod], [Customer Account], s.[Division],
	(CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END) AS Team,
	s.[Sales Manager], [Salesperson], [Item], [Clearance Loc], 
    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Qty Sold]) AS [Qty Sold],
    SUM([Cost]) AS [Cost]
FROM SalesHist s
LEFT JOIN Reporting.datamart.SalesManagers sm
	ON sm.[Sales Manager] = s.[Sales Manager]
GROUP BY 
	[YearPeriod], [Customer Account], s.[Division],
	s.[Sales Manager], [Salesperson], [Item], [Clearance Loc],
	(CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END)


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
