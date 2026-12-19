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

DELETE FROM Reporting.snapshots.budgetori
WHERE [year] ='2026' AND [site] <> 'ON'


INSERT INTO Reporting.snapshots.budgetori
SELECT * FROM Reporting.snapshots.budgetori1
WHERE [year] ='2026' AND [site] <> 'ON'

INSERT INTO Reporting.snapshots.budgetori
SELECT b.* FROM  Reporting.snapshots.budgetoribackup b
INNER JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = [owner01name]
	AND [Sales Manager] IN ('Yan Liu', 'Eunhee Jung')
WHERE [year] ='2026' AND [site] <> 'ON'


SELECT * FROM [Reporting].snapshots.budgetori
WHERE owner01name = 'Eunice Tsang'

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS  Reporting.snapshots.budgetori1;

DROP TABLE IF EXISTS  Reporting.snapshots.budgetori1;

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


CustRanked AS (

SELECT 
	[Region], [Sage Customer], [Customer Account], [Customer Name],
    RANK() OVER (PARTITION BY [Sage Customer] 
                    ORDER BY [Customer Account], 
                             (CASE WHEN [Customer Since] IS NOT NULL THEN 1 ELSE 2 END), 
                             [Customer Since], [Site]
                ) AS [rn],  [Customer Since]
FROM [Reporting].[datamart].[Customers]
WHERE 
    [Region] <> 'ON' 
    AND [Sage Customer] IS NOT NULL 
),


CustStr AS (
SELECT 
    rn1.[Region], rn1.[Customer Account], 
    rn2.[Customer Account] AS [Clones Account]
FROM CustRanked rn1
INNER JOIN CustRanked rn2
    ON rn1.[Sage Customer] = rn2.[Sage Customer]
    AND rn1.[rn] = 1
    AND rn2.[rn] = 2
	AND rn1.[Region] <> 'BC'
),


CustBase AS (
SELECT DISTINCT
	[Division], 
	[Banner], [Sales Manager], 
	[Customer Account], [Period]
FROM (
	
	SELECT
		[Region] AS [Division], 
		(CASE
			WHEN [Banner] IN ('LOBLAW', 'SOJA', 'WALMART', 'GFS', 'SYSCO', 'FANTUAN', 'SDM', 'PARKLAND', 'GOODFOOD') THEN [Banner]
			WHEN [Banner] IN ('TNT') AND [Sub-Segment] = 'T&T-SUSHI' THEN 'T&T-SUSHI'
			WHEN [Banner] IN ('TNT') AND [Sub-Segment] <> 'T&T-SUSHI' THEN 'T&T'
			WHEN [Banner] IN ('TNT') AND [Sub-Segment] <> 'T&T-SUSHI' THEN 'T&T'
			ELSE 'OTHERS'
		END) AS [Banner], 
		(CASE
			WHEN [Salesperson] IN ('Anne Hui', 'Calvin Liu',  'Kishore Kutty', 'Justin Hui') THEN 'Anne Hui'
			WHEN [Region] = 'BC' AND [Banner] = 'TNT' THEN 'Eric Yuen'
			WHEN [Region] = 'ON' AND [Banner] = 'TNT' AND [Sub-Segment] <> 'T&T-SUSHI' THEN 'Lucy Hu'
			WHEN [Region] = 'ON' AND [Banner] = 'TNT' AND [Sub-Segment] = 'T&T-SUSHI' THEN 'Kenneth Look'
			WHEN [Sales Manager] IN ('Hanieh Haghi', 'Edmond Peng', 'Eunhee Jung', 'Yan Liu', 'Kenneth Look', 'Eric Yuen') THEN [Sales Manager]
			WHEN [Sales Manager] IN ('Jonathan Kwan', 'Sophia Kang') THEN 'Lucy Hu'
			ELSE [Sales Manager]
		END) AS [Sales Manager], 
		[Customer Account], 
		(CASE
			WHEN [Sales Manager] = 'Eunhee Jung' AND [Region] = 'AB' AND [Salesperson] = 'Joel Pak' THEN 'Ernest Chan'
			WHEN [Region] = 'ON' AND [Banner] = 'TNT' AND [Sub-Segment] = 'T&T-SUSHI' THEN 'Jonathan Lee'
			ELSE [Salesperson]
		END) AS [Salesperson]
	FROM (
			SELECT 
				[Region], [Banner], [Sub-Segment], c.[Customer Account], c.[Salesperson],
				(CASE
					WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
				END) AS [Sales Manager]
			FROM Reporting.datamart.Customers c
			LEFT JOIN (
				SELECT  
					[Customer Account], [Manager]
				FROM Reporting.datamart.CustManagers
				WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
				) m
			ON c.[Customer Account] = m.[Customer Account]
			LEFT JOIN Reporting.datamart.SalesTeams t
				ON t.[Salesperson] <> 'Eunice Tsang'
				AND c.[Salesperson] = t.[Salesperson]
			LEFT JOIN (SELECT DISTINCT [Customer Account] FROM Reporting.datamart.[SalesInvoices-StatCost]) s
				ON c.[Customer Account] = s.[Customer Account]
			WHERE 
				c.[Salesperson] NOT LIKE 'staffsales%' 
				AND c.[Salesperson] NOT IN ('Office', 'Admin THL')
			) Base

	) Source
	CROSS APPLY (SELECT DISTINCT [FPERIOD] AS [Period] FROM Reporting.snapshots.fiscalweek) fw
),


CurrSalesper AS (
SELECT 
	[accountnum], [employeeresponsible]
FROM [LH_CSF_D365_Insights].[master].customers

),

SalesHistBase AS (

SELECT 
	SUBSTRING([key], 5, 2) AS [Period],
    s.[site] AS [Division], s.[customeraccount] AS [Customer Account], 
	(CASE WHEN [salesperson] = 'Office' THEN 'Calvin Liu' ELSE t.[Sales Manager] END) AS [Sales Manager], 
	SUM([sales]) AS [Gross Sales],
	SUM([rebateamount]) AS [Rebates],
    SUM([cost]) AS [Cost]
FROM [Reporting].[snapshots].[sagesalesinvoices] s
LEFT JOIN Reporting.snapshots.salespersonmapping pm
	ON pm.[site] = s.[site]
	AND pm.[salespersoncode] = s.[salespersoncode]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] != 'Eunice Tsang'
	AND t.[Salesperson] = [salesperson]
WHERE [key] LIKE '2025%' 
GROUP BY 
	s.[site], SUBSTRING([key], 5, 2), s.[customeraccount],
	(CASE WHEN [salesperson] = 'Office' THEN 'Calvin Liu' ELSE t.[Sales Manager] END)


UNION ALL

SELECT
	SUBSTRING([Key], 5, 2) AS [Period],
	c.[Region] AS [Division], 	s.[Customer Account],
	COALESCE([Sales Manager], [Manager]) AS [Sales Manager],
	SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Cost]) AS [Cost]
FROM Reporting.datamart.[SalesInvoices-StatCost] s
LEFT JOIN [Reporting].[datamart].[Customers] c
	ON c.[Customer Account] = s.[Customer Account]
LEFT JOIN (
		SELECT  
			[Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
		) m
	ON s.[Customer Account] = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND c.[Salesperson] = t.[Salesperson]
WHERE [Key] LIKE '2025%' 
GROUP BY 
	SUBSTRING([Key], 5, 2), s.[Salesperson], c.[Region], 
	s.[Customer Account], COALESCE([Sales Manager], [Manager]) 

),


SalesHist AS (
SELECT 
	[Period], [Customer Account], [Sales Manager],
	SUM([Gross Sales] - [Rebates]) AS [Act NetSales],
    SUM([Gross Sales] - [Rebates] - [Cost]) AS [Act NetProfit]
FROM SalesHistBase
WHERE [Sales Manager] IS NOT NULL
GROUP BY [Period], [Customer Account], [Sales Manager]

),

ActualBase AS (
SELECT 
	c.[Division], c.[Banner], 
	c.[Sales Manager], c.[Customer Account], c.[Period],
	ABS(SUM(ISNULL([Act NetSales], 0)))  AS [Act NetSales],
	ABS(SUM(ISNULL([Act NetProfit], 0))) AS [Act NetProfit]
FROM CustBase c
LEFT JOIN SalesHist s
	ON s.[Customer Account] = c.[Customer Account] 
GROUP BY 
	c.[Division], c.[Banner], 
	c.[Sales Manager], c.[Customer Account], c.[Period]
),


ActualAgg AS (
SELECT 
	[Division], [Banner],  [Sales Manager], [Period],
	SUM([Act NetSales]) AS [Act NetSales],
	SUM([Act NetProfit]) AS [Act NetProfit]
FROM ActualBase
GROUP BY [Division], [Banner],  [Sales Manager], [Period]
),

Bud AS (
SELECT 
	[Division], [Banner], 
	[Sales Manager], [Period],
	SUM([Net Sales]) AS [Bud NetSales], 
	SUM([Net Profit]) AS [Bud NetProfit]
FROM Reporting.snapshots.budgetsummary
WHERE [Type] = 'F' 
GROUP BY 
	[Division], [Banner], 
	[Sales Manager], [Period]
),



Merged AS (

SELECT 
	b.[Division], b.[Banner],
	b.[Sales Manager], b.[Period],
	[Bud NetSales], [Bud NetProfit],
	-- Actual 
	(CASE 
		WHEN [Act NetSales] IS NULL OR [Act NetSales] = 0 THEN [Bud NetSales] 
		ELSE [Act NetSales] 
	END) AS [Act NetSales],
	(CASE 
		WHEN [Act NetProfit] IS NULL OR [Act NetProfit] = 0 THEN [Bud NetProfit] 
		ELSE [Act NetProfit]
	END) AS [Act NetProfit]
FROM Bud b
LEFT JOIN ActualAgg a
	ON b.[Division] = a.[Division]
	AND b.[Banner] = a.[Banner]
	AND b.[Period] = a.[Period]
	AND b.[Sales Manager] = a.[Sales Manager]
),


GR AS (

SELECT 
	[Division], [Banner],
	[Sales Manager], [Period],
	--[Bud NetSales], [Bud NetProfit],
	--[Act NetSales], [Act NetProfit],
	-- GR
	(CASE
		WHEN [Bud NetSales] = 0 OR [Act NetSales] = 0 THEN 0
		ELSE ([Bud NetSales] / [Act NetSales])
	END) AS [GR NetSales],
	(CASE
		WHEN [Bud NetProfit] = 0 OR [Act NetProfit] = 0 THEN 0
		ELSE ([Bud NetProfit] / [Act NetProfit])
	END) AS [GR NetProfit]
FROM Merged
),


Unpvt AS (
SELECT 
	[Division], [Customer Account], 
	[Period], [Attribute], 
	ISNULL([Value], 0) AS [Value]
FROM (
	SELECT 
		a.[Division],
		(CASE 
			WHEN c.[Clones Account] IS NOT NULL THEN c.[Customer Account]
			ELSE a.[Customer Account]
		END) AS [Customer Account], a.[Period],
		a.[Act NetSales] * ISNULL([GR NetSales], 0) AS [Net Sales], 
		a.[Act NetProfit] * ISNULL([GR NetProfit], 0) AS [Net Profit]
	FROM ActualBase a 
		LEFT JOIN CustStr c
		ON a.[Customer Account] = c.[Clones Account]
	LEFT JOIN GR g
		ON a.[Division] = g.[Division]
		AND a.[Banner] = g.[Banner]
		AND a.[Period] = g.[Period]
		AND a.[Sales Manager] = g.[Sales Manager]
	) Source
	UNPIVOT ([Value] FOR [Attribute] IN ([Net Sales], [Net Profit])) AS unpvt

),


Dataset AS (


SELECT 
    [Division] AS [site],
    [Customer Account] AS [searchname], 
	'2026' AS [year], 'F' AS [type], 'Net Sales' AS [attribute], 'BUD' AS [code],
    ISNULL([1], 0) AS [netperd01], ISNULL([2], 0) AS [netperd02], ISNULL([3], 0) AS [netperd03],
    ISNULL([4], 0) AS [netperd04], ISNULL([5], 0) AS [netperd05], ISNULL([6], 0) AS [netperd06],
    ISNULL([7], 0) AS [netperd07], ISNULL([8], 0) AS [netperd08], ISNULL([9], 0) AS [netperd09],
    ISNULL([10], 0) AS [netperd10], ISNULL([11], 0) AS [netperd11], ISNULL([12], 0) AS [netperd12], ISNULL([13], 0) AS [netperd13]
FROM (
	SELECT  
		[Division], [Customer Account], 
		[Period], [Attribute], [Value]
	FROM Unpvt
	WHERE [Attribute] = 'Net Sales'
	) Source
	PIVOT (SUM([Value])
				FOR [Period] IN ([1], [2], [3], [4], [5], [6], [7], [8], [9], [10], [11], [12], [13])
		   ) PivotTable

UNION ALL

SELECT 
    [Division] AS [site],
    [Customer Account] AS [searchname], 
	'2026' AS [year], 'F' AS [type], 'Net Profit' AS [attribute], 'BUD' AS [code],
    ISNULL([1], 0) AS [netperd01], ISNULL([2], 0) AS [netperd02], ISNULL([3], 0) AS [netperd03],
    ISNULL([4], 0) AS [netperd04], ISNULL([5], 0) AS [netperd05], ISNULL([6], 0) AS [netperd06],
    ISNULL([7], 0) AS [netperd07], ISNULL([8], 0) AS [netperd08], ISNULL([9], 0) AS [netperd09],
    ISNULL([10], 0) AS [netperd10], ISNULL([11], 0) AS [netperd11], ISNULL([12], 0) AS [netperd12], ISNULL([13], 0) AS [netperd13]
FROM (
	SELECT  
		[Division], [Customer Account], 
		[Period], [Attribute], [Value]
	FROM Unpvt
	WHERE [Attribute] = 'Net Profit'
	) Source
	PIVOT (SUM([Value])
				FOR [Period] IN ([1], [2], [3], [4], [5], [6], [7], [8], [9], [10], [11], [12], [13])
		   ) PivotTable
)


SELECT 
	*,
	'NA' [owner01], 'NA' [owner02], 'NA' [owner03],
	'NA' [owner04], 'NA' [owner05], 'NA' [owner06],
	'NA' [owner07], 'NA' [owner08], 'NA' [owner09],
	'NA' [owner10], 'NA' [owner11], 'NA' [owner12], 'NA' [owner13],
	'TBD' [owner01name], 'TBD' [owner02name], 'TBD' [owner03name],
	'TBD' [owner04name], 'TBD' [owner05name], 'TBD' [owner06name],
	'TBD' [owner07name], 'TBD' [owner08name], 'TBD' [owner09name],
	'TBD' [owner10name], 'TBD' [owner11name], 'TBD' [owner12name], 'TBD' [owner13name]
INTO Reporting.snapshots.budgetori1
FROM Dataset
WHERE
   (netperd01 + netperd02 + netperd03 + netperd04 +
	netperd05 + netperd06 + netperd07 + netperd08 +
	netperd09 + netperd10 + netperd11 + netperd12 + netperd13) != 0
ORDER BY [site] ASC, [searchname] ASC, [attribute] DESC



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************

-- ON

DROP TABLE IF EXISTS Reporting.snapshots.budgetori1;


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


CustRanked AS (

SELECT 
	[Region], [Sage Customer], [Customer Account], [Customer Name],
    RANK() OVER (PARTITION BY [Sage Customer] 
                    ORDER BY [Customer Account], 
                             (CASE WHEN [Customer Since] IS NOT NULL THEN 1 ELSE 2 END), 
                             [Customer Since], [Site]
                ) AS [rn],  [Customer Since]
FROM [Reporting].[datamart].[Customers]
WHERE 
    [Region] <> 'ON' 
    AND [Sage Customer] IS NOT NULL 
),


CustStr AS (
SELECT 
    rn1.[Region], rn1.[Customer Account], 
    rn2.[Customer Account] AS [Clones Account]
FROM CustRanked rn1
INNER JOIN CustRanked rn2
    ON rn1.[Sage Customer] = rn2.[Sage Customer]
    AND rn1.[rn] = 1
    AND rn2.[rn] = 2
),


CustBase AS (
SELECT DISTINCT
	[Division], 
	[Banner], [Sales Manager], 
	[Customer Account], [Salesperson], [Period]
FROM (
	SELECT
		[Region] as [Division], 
		(CASE
			WHEN [Banner] IN ('LOBLAW', 'SOJA', 'WALMART', 'GFS', 'SYSCO', 'FANTUAN', 'SDM', 'PARKLAND', 'GOODFOOD') THEN [Banner]
			WHEN [Banner] IN ('TNT') AND [Sub-Segment] = 'T&T-SUSHI' THEN 'T&T-SUSHI'
			WHEN [Banner] IN ('TNT') AND [Sub-Segment] <> 'T&T-SUSHI' THEN 'T&T'
			WHEN [Banner] IN ('TNT') AND [Sub-Segment] <> 'T&T-SUSHI' THEN 'T&T'
			ELSE 'OTHERS'
		END) AS [Banner], 
		(CASE
			WHEN c.[Salesperson] IN ('Anne Hui', 'Calvin Liu',  'Kishore Kutty', 'Justin Hui') THEN 'Anne Hui'
			WHEN [Region] = 'BC' AND [Banner] = 'TNT' THEN 'Eric Yuen'
			WHEN [Region] = 'ON' AND [Banner] = 'TNT' AND [Sub-Segment] <> 'T&T-SUSHI' THEN 'Lucy Hu'
			WHEN [Region] = 'ON' AND [Banner] = 'TNT' AND [Sub-Segment] = 'T&T-SUSHI' THEN 'Kenneth Look'
			WHEN [Sales Manager] IN ('Hanieh Haghi', 'Edmond Peng', 'Eunhee Jung', 'Yan Liu', 'Kenneth Look', 'Eric Yuen') THEN [Sales Manager]
			WHEN [Sales Manager] IN ('Jonathan Kwan', 'Sophia Kang') THEN 'Lucy Hu'
			ELSE [Sales Manager]
		END) AS [Sales Manager], 
		[Customer Account], 
		(CASE
			WHEN [Region] = 'ON' AND [Banner] = 'TNT' AND [Sub-Segment] = 'T&T-SUSHI' THEN 'Jonathan Lee'
			ELSE [employeeresponsible]
		END) AS [Salesperson]
	FROM Reporting.datamart.Customers c
	LEFT JOIN Reporting.snapshots.customershist h
		ON [yearperiod] = '202513'
		--AND 
		AND [accountnum] = [Customer Account] 
	LEFT JOIN Reporting.datamart.Salespersons p
		ON c.[Salesperson] = p.[Salesperson]

	WHERE 
		c.[Salesperson] NOT LIKE 'staffsales%'
		AND c.[Salesperson] NOT IN ('Office', 'Admin THL')
		AND [Sales Manager] IS NOT NULL
		AND [Status] <> 'Inactive'

	UNION ALL

	SELECT
		'ON' [Division], 
		'OTHERS' [Banner], 
		'Kenneth Look' [Sales Manager], 
		'NEW.KaiChen' [Customer Account], 
		'Kai Chen' [Salesperson]
	) Source
	CROSS APPLY (SELECT DISTINCT [FPERIOD] AS [Period] FROM Reporting.snapshots.fiscalweek) fw

),


CurrSalesper AS (
SELECT 
	[accountnum], [employeeresponsible]
FROM [LH_CSF_D365_Insights].[master].customers

),

Sage AS (

SELECT 
	SUBSTRING([key], 5, 2) AS [Period],
    s.[site] AS [Division], 
	s.[customeraccount] AS [Customer Account], 
	SUM([sales]) AS [Gross Sales],
	SUM([rebateamount]) AS [Rebates],
    SUM([cost]) AS [Cost]
FROM [Reporting].[snapshots].[sagesalesinvoices] s
WHERE [key] LIKE '2025%' 
GROUP BY 
	s.[site], SUBSTRING([key], 5, 2), s.[customeraccount]
),



D365 AS (

SELECT
	SUBSTRING([Key], 5, 2) AS [Period],
	c.[Region] AS [Division], 
	s.[Customer Account],
	SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Cost]) AS [Cost]
FROM Reporting.datamart.[SalesInvoices-StatCost] s
LEFT JOIN [Reporting].[datamart].[Customers] c
	ON c.[Customer Account] = s.[Customer Account]
WHERE [Key] LIKE '2025%'
GROUP BY 
	SUBSTRING([Key], 5, 2), s.[Salesperson], 
	c.[Region], s.[Customer Account]
),


SalesHist AS (
SELECT 
	[Period], [Customer Account], 
	SUM([Gross Sales] - [Rebates]) AS [Act NetSales],
    SUM([Gross Sales] - [Rebates] - [Cost]) AS [Act NetProfit]
FROM Sage
GROUP BY 
	[Period], [Customer Account]

UNION ALL

SELECT 
	[Period], [Customer Account], 
	SUM([Gross Sales] - [Rebates]) AS [Act NetSales],
	SUM([Gross Sales] - [Rebates] - [Cost]) AS [Act NetProfit]
FROM D365
GROUP BY 
	[Period], [Customer Account]
),

Bud AS (
SELECT 
	[Division], [Banner], 
	[Sales Manager], [Salesperson], [Period],
	SUM([Net Sales]) AS [Bud NetSales], 
	SUM([Net Profit]) AS [Bud NetProfit]
FROM Reporting.snapshots.budgetsummary
WHERE [Type] = 'S'
GROUP BY 
	[Division], [Banner], 
	[Sales Manager], [Salesperson], [Period]
),


ActualBase AS (
SELECT 
	c.[Division], c.[Banner], c.[Sales Manager], 
	c.[Customer Account], c.[Salesperson], c.[Period],
	(CASE 
		WHEN c.[Customer Account] = 'C005283' THEN '100000'
		WHEN c.[Customer Account] LIKE 'NEW%' THEN '100000'
		ELSE ABS(SUM(ISNULL([Act NetSales], 0)))
	END) AS [Act NetSales],
	(CASE 
		WHEN c.[Customer Account]= 'C005283' THEN '100000'
		WHEN c.[Customer Account] LIKE 'NEW%' THEN '10000'
		ELSE ABS(SUM(ISNULL([Act NetProfit], 0)))
	END) AS [Act NetProfit]
FROM CustBase c
LEFT JOIN SalesHist s
	ON s.[Customer Account] = c.[Customer Account] 

GROUP BY 
	c.[Division], c.[Banner], c.[Sales Manager], 
	c.[Customer Account], c.[Salesperson], c.[Period]
),


ActualAgg AS (
SELECT 
	[Division], [Banner], 
	[Sales Manager], [Salesperson], [Period],
	SUM([Act NetSales]) AS [Act NetSales],
	SUM([Act NetProfit]) AS [Act NetProfit]
FROM ActualBase
GROUP BY 
	[Division], [Banner], 
	[Sales Manager], [Salesperson], [Period]
),



Merged AS (

SELECT 
	b.[Division], b.[Banner],
	b.[Sales Manager], b.[Salesperson], b.[Period],
	[Bud NetSales], [Bud NetProfit],
	-- Actual 
	(CASE 
		WHEN [Act NetSales] IS NULL OR [Act NetSales] = 0 THEN [Bud NetSales] 
		ELSE [Act NetSales] 
	END) AS [Act NetSales],
	(CASE 
		WHEN [Act NetProfit] IS NULL OR [Act NetProfit] = 0 THEN [Bud NetProfit] 
		ELSE [Act NetProfit]
	END) AS [Act NetProfit]
FROM Bud b
LEFT JOIN ActualAgg a
	ON b.[Division] = a.[Division]
	AND b.[Banner] = a.[Banner]
	AND b.[Period] = a.[Period]
	AND b.[Salesperson] = a.[Salesperson]
	AND b.[Sales Manager] = a.[Sales Manager]

),

GR AS (


SELECT 
	[Division], [Banner],
	[Sales Manager], [Salesperson], [Period],
	[Bud NetSales], [Bud NetProfit],
	[Act NetSales], [Act NetProfit],
	-- GR
	(CASE
		WHEN [Bud NetSales] = 0 OR [Act NetSales] = 0 THEN 0
		ELSE ([Bud NetSales] / [Act NetSales])
	END) AS [GR NetSales],
	(CASE
		WHEN [Bud NetProfit] = 0 OR [Act NetProfit] = 0 THEN 0
		ELSE ([Bud NetProfit] / [Act NetProfit])
	END) AS [GR NetProfit]
FROM Merged

),



Unpvt AS (
SELECT 
	[Division], [Customer Account], 
	[Period], [Attribute], 
	ISNULL([Value], 0) AS [Value]
FROM (
	SELECT 
		a.[Division],
		(CASE 
			WHEN c.[Clones Account] IS NOT NULL THEN c.[Customer Account]
			ELSE a.[Customer Account]
		END) AS [Customer Account], a.[Period],
		a.[Act NetSales] * ISNULL([GR NetSales], 0) AS [Net Sales], 
		a.[Act NetProfit] * ISNULL([GR NetProfit], 0) AS [Net Profit]
	FROM ActualBase a 
		LEFT JOIN CustStr c
		ON a.[Customer Account] = c.[Clones Account]
	LEFT JOIN GR g
		ON a.[Division] = g.[Division]
		AND a.[Banner] = g.[Banner]
		AND a.[Period] = g.[Period]
		AND a.[Salesperson] = g.[Salesperson]
		AND a.[Sales Manager] = g.[Sales Manager]
	) Source
	UNPIVOT ([Value] FOR [Attribute] IN ([Net Sales], [Net Profit])) AS unpvt

),


Dataset AS (


SELECT 
    [Division] AS [site],
    [Customer Account] AS [searchname], 
	'2026' AS [year], 'S' AS [type], 'Net Sales' AS [attribute], 'BUD' AS [code],
    ISNULL([1], 0) AS [netperd01], ISNULL([2], 0) AS [netperd02], ISNULL([3], 0) AS [netperd03],
    ISNULL([4], 0) AS [netperd04], ISNULL([5], 0) AS [netperd05], ISNULL([6], 0) AS [netperd06],
    ISNULL([7], 0) AS [netperd07], ISNULL([8], 0) AS [netperd08], ISNULL([9], 0) AS [netperd09],
    ISNULL([10], 0) AS [netperd10], ISNULL([11], 0) AS [netperd11], ISNULL([12], 0) AS [netperd12], ISNULL([13], 0) AS [netperd13]
FROM (
	SELECT  
		[Division], [Customer Account], 
		[Period], [Attribute], [Value]
	FROM Unpvt
	WHERE 
		[Division] = 'ON'
		AND [Attribute] = 'Net Sales'
	) Source
	PIVOT (SUM([Value])
				FOR [Period] IN ([1], [2], [3], [4], [5], [6], [7], [8], [9], [10], [11], [12], [13])
		   ) PivotTable

UNION ALL

SELECT 
    [Division] AS [site],
    [Customer Account] AS [searchname], 
	'2026' AS [year], 'S' AS [type], 'Net Profit' AS [attribute], 'BUD' AS [code],
    ISNULL([1], 0) AS [netperd01], ISNULL([2], 0) AS [netperd02], ISNULL([3], 0) AS [netperd03],
    ISNULL([4], 0) AS [netperd04], ISNULL([5], 0) AS [netperd05], ISNULL([6], 0) AS [netperd06],
    ISNULL([7], 0) AS [netperd07], ISNULL([8], 0) AS [netperd08], ISNULL([9], 0) AS [netperd09],
    ISNULL([10], 0) AS [netperd10], ISNULL([11], 0) AS [netperd11], ISNULL([12], 0) AS [netperd12], ISNULL([13], 0) AS [netperd13]
FROM (
	SELECT  
		[Division], [Customer Account], 
		[Period], [Attribute], [Value]
	FROM Unpvt
	WHERE 
		[Division] = 'ON'
		AND [Attribute] = 'Net Profit'
	) Source
	PIVOT (SUM([Value])
				FOR [Period] IN ([1], [2], [3], [4], [5], [6], [7], [8], [9], [10], [11], [12], [13])
		   ) PivotTable
)

SELECT 
	*,
	'NA' [owner01], 'NA' [owner02], 'NA' [owner03],
	'NA' [owner04], 'NA' [owner05], 'NA' [owner06],
	'NA' [owner07], 'NA' [owner08], 'NA' [owner09],
	'NA' [owner10], 'NA' [owner11], 'NA' [owner12], 'NA' [owner13],
	'TBD' [owner01name], 'TBD' [owner02name], 'TBD' [owner03name],
	'TBD' [owner04name], 'TBD' [owner05name], 'TBD' [owner06name],
	'TBD' [owner07name], 'TBD' [owner08name], 'TBD' [owner09name],
	'TBD' [owner10name], 'TBD' [owner11name], 'TBD' [owner12name], 'TBD' [owner13name]
INTO Reporting.snapshots.budgetori1
FROM Dataset
ORDER BY [site] ASC, [searchname] ASC, [attribute] DESC

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }
