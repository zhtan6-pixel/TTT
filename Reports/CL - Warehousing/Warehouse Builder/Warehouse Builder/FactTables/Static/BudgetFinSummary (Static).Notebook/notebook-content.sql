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

--DROP TABLE IF EXISTS Reporting.datamart.BudgetFinSummary;

TRUNCATE TABLE Reporting.datamart.BudgetFinSummary;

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
	[Customer Account], [Period]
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
			WHEN c.[Salesperson] IN ('Anne Hui', 'CalvinLiu - Cco',  'Kishore Kutty', 'Justin Hui') THEN 'Anne Hui'
			WHEN [Region] = 'BC' AND [Banner] = 'TNT' THEN 'Eric Yuen'
			WHEN [Region] = 'ON' AND [Banner] = 'TNT' AND [Sub-Segment] <> 'T&T-SUSHI' THEN 'Lucy Hu'
			WHEN [Region] = 'ON' AND [Banner] = 'TNT' AND [Sub-Segment] = 'T&T-SUSHI' THEN 'Kenneth Look'
			WHEN [Sales Manager] IN ('Hanieh Haghi', 'Edmond Peng', 'Eunhee Jung', 'Yan Liu', 'Kenneth Look', 'Eric Yuen') THEN [Sales Manager]
			WHEN [Sales Manager] IN ('Jonathan Kwan', 'Sophia Kang') THEN 'Lucy Hu'
			ELSE [Sales Manager]
		END) AS [Sales Manager], [Customer Account]
	FROM Reporting.datamart.Customers c
	LEFT JOIN Reporting.datamart.SalesTeams p
		ON c.[Salesperson] = p.[Salesperson]
	WHERE 
		c.[Salesperson] NOT LIKE 'staffsales%'
		AND c.[Salesperson] NOT IN ('Office', 'Admin THL')
		AND [Sales Manager] IS NOT NULL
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
	[Division], [Banner], 
	[Sales Manager], [Period],
	SUM([Act NetSales]) AS [Act NetSales],
	SUM([Act NetProfit]) AS [Act NetProfit]
FROM ActualBase
GROUP BY 
	[Division], [Banner], 
	[Sales Manager], [Period]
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

RbtGr AS(
SELECT  
    g.[accountnum],
    (CASE
        WHEN [rebategroupid] LIKE '%PSFFS' 
            THEN LEFT([rebategroupid], 2) + 'PSFSF'
        ELSE [rebategroupid]
    END) AS [rebategroupid]
FROM [LH_CSF_D365_Insights].[master].[customers_rebate_group] g
LEFT JOIN [LH_CSF_D365_Insights].[master].[customers] c
    ON g.[accountnum] = c.[accountnum]
),

RbDeal AS (
SELECT 
    d.[description], [accountrelation],  
    (CASE
        WHEN LEFT([accountrelation], 1) = 'W' THEN 'BC'
        ELSE 'ON'
    END) AS [site],
    l.[rebateamount] AS [rebatepercentage] 

FROM [LH_CSF_D365_Insights].[master].[customers_rebate_deals_header] h
LEFT JOIN [LH_CSF_D365_Insights].[master].[customers_rebate_deals_details] d
    ON h.[deal] = d.[dealid]
LEFT JOIN [LH_CSF_D365_Insights].[master].[customers_rebate_deals_details_line] l
    ON d.[rebateid] = l.[rebateid]
WHERE active = 1 AND h.[description] LIKE '2026%'

UNION ALL

SELECT 
    d.[description], [accountrelation],  
    'AB' AS [site], l.[rebateamount] AS [rebatepercentage]
FROM [LH_CSF_D365_Insights].[master].[customers_rebate_deals_header] h
LEFT JOIN [LH_CSF_D365_Insights].[master].[customers_rebate_deals_details] d
    ON h.[deal] = d.[dealid]
LEFT JOIN [LH_CSF_D365_Insights].[master].[customers_rebate_deals_details_line] l
    ON d.[rebateid] = l.[rebateid]
WHERE active = 1 AND h.[description] LIKE '2026%' AND LEFT([accountrelation], 1) = 'W'
),

RebatesPct AS (

SELECT 
    [accountnum], [site],
    ISNULL([rebatepercentage], 0) / 100 AS [RebatesPct]
FROM RbtGr
LEFT JOIN RbDeal
    ON [rebategroupid] = [accountrelation]

),


Dataset AS (
SELECT 
	a.[Division],
	(CASE 
		WHEN c.[Clones Account] IS NOT NULL THEN c.[Customer Account]
		ELSE a.[Customer Account]
	END) AS [Customer Account], 
	a.[Banner], a.[Sales Manager], a.[Period], 
	ISNULL([RebatesPct], 0) AS [RebatesPct],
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
LEFT JOIN RebatesPct rp
	ON rp.[site] = a.[Division]
	AND rp.[accountnum] = a.[Customer Account]
)



INSERT INTO Reporting.datamart.BudgetFinSummary
SELECT 
	[Division], [Sales Manager], 
	[Banner], [Period], 
	SUM([Net Sales]) AS [Net Sales], 
	SUM([Net Profit]) AS [Net Profit],
	SUM([Net Sales] * [RebatesPct]) AS [Rebates]
--INTO Reporting.datamart.BudgetFinSummary
FROM Dataset
GROUP BY 
	[Division], [Sales Manager], [Banner], [Period]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }
