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

--DROP TABLE IF EXISTS Reporting.datamart.[BudgetFinByDept];

TRUNCATE TABLE Reporting.datamart.[BudgetFinByDept];

DECLARE 
    @asofdate DATE = CAST(GETDATE() AS DATE), 
	@end DATE, @curryear CHAR(4), @currquater SMALLINT, 
	@currperiod SMALLINT, @currweek SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)


SELECT
    @curryear = [FYEAR],
	@currperiod = [FPERIOD],
	@currweek = [PERIODWEEK],
    @currquater = [FQUARTER]
FROM Reporting.snapshots.fiscalweek
WHERE @asofdate BETWEEN [WEEKSTART] AND [WEEKEND];


WITH
FISCALWEEK AS (
SELECT
    [FYEAR] * 100 + [FPERIOD] AS [YearPeriod],
    CAST([FYEAR] * 10000 + [FPERIOD] * 100 + PERIODWEEK AS CHAR(8)) AS [Key],
	COUNT(PERIODWEEK) OVER (PARTITION BY [FYEAR] * 100 + [FPERIOD] ORDER BY [FPERIOD]) AS [WeekNum]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @curryear
),


CustMap AS (
SELECT 
	[Customer Account], [Region],
	(CASE
		WHEN [Line Of Business ID] = 'LB035' OR [Industry] IN ('Staff', 'Nonprofit') OR [Salesperson] IN ('Calvin Lau', 'Derek Chan', 'Admin Thl', 'Admin THL') THEN 'NonProfit'
		WHEN [Banner] IN ('LOBLAW', 'SOJA', 'WALMART', 'GFS', 'SYSCO', 'FANTUAN', 'SDM', 'PARKLAND', 'GOODFOOD') THEN [Banner]
		WHEN [Banner] IN ('TNT') AND [Sub-Segment] = 'T&T-SUSHI' THEN 'T&T-SUSHI'
		WHEN [Banner] IN ('TNT') AND [Sub-Segment] <> 'T&T-SUSHI' THEN 'T&T'
		ELSE 'OTHERS'
	END) AS [Banner],
	(CASE
		WHEN [Line Of Business ID] = 'LB035' OR [Industry] IN ('Staff', 'Nonprofit') OR [Salesperson] IN ('Calvin Lau', 'Derek Chan', 'Admin Thl', 'Admin THL') THEN 'NonProfit'
		WHEN [Salesperson] IN ('Anne Hui', 'Calvin Liu',  'Kishore Kutty', 'Justin Hui') THEN 'Anne Hui'
		WHEN [Region] = 'BC' AND [Banner] = 'TNT' THEN 'Eric Yuen'
		WHEN [Region] = 'ON' AND [Banner] = 'TNT' AND [Sub-Segment] <> 'T&T-SUSHI' THEN 'Lucy Hu'
		WHEN [Region] = 'ON' AND [Banner] = 'TNT' AND [Sub-Segment] = 'T&T-SUSHI' THEN 'Kenneth Look'
		WHEN [Sales Manager] IN ('Hanieh Haghi', 'Edmond Peng', 'Eunhee Jung', 'Yan Liu', 'Kenneth Look', 'Eric Yuen') THEN [Sales Manager]
		WHEN [Sales Manager] IN ('Jonathan Kwan', 'Sophia Kang') THEN 'Lucy Hu'
		ELSE [Sales Manager]
	END) AS [Sales Manager],
	(CASE
		WHEN [Line Of Business ID] = 'LB035' OR [Industry] IN ('Staff', 'Nonprofit') OR [Salesperson] IN ('Calvin Lau', 'Derek Chan', 'Admin Thl', 'Admin THL') THEN 'NonProfit'
		WHEN [Segment] = 'LOBLAW' AND [Banner] = 'TNT' AND [Sub-Segment] LIKE '%SUSHI' THEN 'FS' 
		WHEN [Segment] = 'LOBLAW' THEN 'LCL'
		WHEN [Banner] = 'GOODFOOD' OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [Segment] <> 'LOBLAW') THEN 'Retail Others'
		WHEN [Type] = 'Food Service' THEN 'FS'
		ELSE 'Retail Others' 
	END) AS [department],
	(CASE
		WHEN [Line Of Business ID] = 'LB035' OR [Industry] IN ('Staff', 'Nonprofit') OR [Salesperson] IN ('Calvin Lau', 'Derek Chan', 'Admin Thl', 'Admin THL') THEN 'NonProfit'
		WHEN [Banner] = 'GOODFOOD' OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [Segment] <> 'LOBLAW') THEN 'NA - Others'
		WHEN [Segment] = 'LOBLAW' AND [Banner] = 'TNT' AND [Sub-Segment] LIKE '%SUSHI' THEN 'FS - TnT' 
		WHEN [Segment] = 'LOBLAW' AND [Banner] = 'TNT' AND [Sub-Segment] NOT LIKE '%SUSHI' THEN 'LCL - TnT'
		WHEN [Segment] = 'LOBLAW' AND [Banner] = 'SDM' THEN 'LCL - SDM'
		WHEN [Segment] = 'LOBLAW' THEN 'LCL - LOBLAW'
		WHEN [Banner] = 'FANTUAN' THEN 'AM - Others'
		WHEN [Type] = 'Food Service' THEN 'FS - Others'
		WHEN [Type] = 'Grocery' AND [Market] = 'Mainstream' AND [Segment] <> 'LOBLAW' THEN 'WM - Others'
		WHEN [Type] = 'Grocery' AND [Market] = 'Asian' AND [Segment] <> 'LOBLAW' THEN 'AM - Others'	
		WHEN [Type] = 'Seafood' AND [Market] = 'Asian' THEN 'AM - Others'
		WHEN [Type] = 'Seafood' AND [Market] = 'Mainstream' THEN 'WM - Others'
	END) AS [dptbreakdown],

	(CASE
		WHEN [Line Of Business ID] = 'LB035' OR [Industry] IN ('Staff', 'Nonprofit') OR [Salesperson] IN ('Calvin Lau', 'Derek Chan', 'Admin Thl', 'Admin THL') THEN 'NonProfit'
		WHEN [Type] = 'Food Service' AND [Market] = 'Mainstream' THEN 'FS'
		WHEN [Segment] = 'LOBLAW' AND [Banner] = 'TNT' AND [Sub-Segment] LIKE '%SUSHI' THEN 'FS' 
		WHEN [Segment] = 'LOBLAW' THEN 'LCL'
		WHEN [Banner] = 'GOODFOOD' OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [Segment] <> 'LOBLAW') THEN 'Retail Others'
		WHEN [Type] = 'Food Service' THEN 'FS'
		ELSE 'Retail Others' 
	END) AS [departmentv2],
	(CASE
		WHEN [Line Of Business ID] = 'LB035' OR [Industry] IN ('Staff', 'Nonprofit') OR [Salesperson] IN ('Calvin Lau', 'Derek Chan', 'Admin Thl', 'Admin THL') THEN 'NonProfit'
		WHEN [Type] = 'Food Service' AND [Market] = 'Mainstream' THEN 'FS - Mainstream'

		WHEN [Banner] = 'GOODFOOD' OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [Segment] <> 'LOBLAW') THEN 'NA - Others'
		WHEN [Segment] = 'LOBLAW' AND [Banner] = 'TNT' AND [Sub-Segment] LIKE '%SUSHI' THEN 'FS - TnT' 
		WHEN [Segment] = 'LOBLAW' AND [Banner] = 'TNT' AND [Sub-Segment] NOT LIKE '%SUSHI' THEN 'LCL - TnT'
		WHEN [Segment] = 'LOBLAW' AND [Banner] = 'SDM' THEN 'LCL - SDM'
		WHEN [Segment] = 'LOBLAW' THEN 'LCL - LOBLAW'
		WHEN [Banner] = 'FANTUAN' THEN 'AM - Others'

		WHEN [Type] = 'Food Service' THEN 'FS - Others'
		WHEN [Type] = 'Grocery' AND [Market] = 'Mainstream' AND [Segment] <> 'LOBLAW' THEN 'WM - Others'
		WHEN [Type] = 'Grocery' AND [Market] = 'Asian' AND [Segment] <> 'LOBLAW' THEN 'AM - Others'	
		WHEN [Type] = 'Seafood' AND [Market] = 'Asian' THEN 'AM - Others'
		WHEN [Type] = 'Seafood' AND [Market] = 'Mainstream' THEN 'WM - Others'
	END) AS [dptbreakdownv2],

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
FROM (
	SELECT 
		[Region], [Business Unit], [Industry], [Market], [Type], [Banner], 
		[Segment], [Sub-Segment], c.[Customer Account], c.[Salesperson], [Line Of Business ID],
		COALESCE([Sales Manager], [Manager]) AS [Sales Manager]
	FROM [Reporting].datamart.Customers c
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
	) Sr
)

INSERT INTO Reporting.datamart.[BudgetFinByDept] ([Key],	Division,Banner,	[Sales Manager],	Department,	[Department Breakdown],	[Department v2],	[Department Breakdown v2],	[Budget Sales],	[Budget Profit],	[Director v3],	[Department Breakdown v3])
SELECT 
	[Key], [Division], [Banner], [Sales Manager], 
	[department] AS [Department], [dptbreakdown] AS [Department Breakdown], 
	[departmentv2] AS [Department v2], [dptbreakdownv2] AS [Department Breakdown v2],
    SUM(ISNULL([Net Sales], 0)/[WeekNum]) AS [Budget Sales],
    SUM(ISNULL([Net Profit], 0)/[WeekNum]) AS [Budget Profit]
	
	-- added on July 13, 2026; per Peter's request
	, 'Director v3' = case when [dptbreakdownv2] in ('FS - Others', 'FS - TnT') then 'Kenneth Look'
					when [dptbreakdownv2] in ('LCL - LOBLAW', 'FS - Mainstream', 'NA - Others') then 'Anne Hui'
					when [dptbreakdownv2] in ('AM - Others','LCL - TnT','WM - Others','LCL - SDM') then 'Eric Yuen'
					when [dptbreakdownv2] is null then null
					else 'Others' end

	
	-- added on July 13, 2026; per Peter's request
	, 'Department Breakdown v3' = 
			case when [dptbreakdownv2] in ('FS - Others', 'FS - TnT','LCL - LOBLAW', 'FS - Mainstream', 'NA - Others', 'AM - Others','LCL - TnT','WM - Others','LCL - SDM' ) 
						then [dptbreakdownv2]
				when [dptbreakdownv2] is null then null 
				else 'Others' end

--INTO Reporting.datamart.[BudgetFinByDept]
FROM (
	SELECT
		[year]*100 + [period] AS [YearPeriod], 
		[site] AS [Division], 
		[searchname] AS [Customer Account], 
		[attribute], [amount]
	FROM [Reporting].snapshots.[budgetori]
	CROSS APPLY (
		VALUES
			(1, owner01, owner01name, netperd01),
			(2, owner02, owner02name, netperd02),
			(3, owner03, owner03name, netperd03),
			(4, owner04, owner04name, netperd04),
			(5, owner05, owner05name, netperd05),
			(6, owner06, owner06name, netperd06),
			(7, owner07, owner07name, netperd07),
			(8, owner08, owner08name, netperd08),
			(9, owner09, owner09name, netperd09),
			(10, owner10, owner10name, netperd10),
			(11, owner11, owner11name, netperd11),
			(12, owner12, owner12name, netperd12),
			(13, owner13, owner13name, netperd13)
		) AS tbl ([period], [salespersoncode], [salesperson], [amount])
	WHERE [type] = 'F' AND [code] = 'BUD' AND [year] = @curryear
	) AS src PIVOT (SUM([amount]) FOR [attribute] IN ([Net Sales], [Net Profit])
) AS piv
LEFT JOIN CustMap m
	ON [Region] = [Division]
	AND piv.[Customer Account] = m.[Customer Account]
LEFT JOIN FISCALWEEK f
	ON piv.[YearPeriod] = f.[YearPeriod]
GROUP BY 
	[Key], [Division], [Banner], [Sales Manager], 
	[department], [departmentv2], [dptbreakdown], [dptbreakdownv2]



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }
