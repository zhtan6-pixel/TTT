-- Fabric notebook source

-- METADATA ********************

-- META {
-- META   "kernel_info": {
-- META     "name": "sqldatawarehouse"
-- META   },
-- META   "dependencies": {
-- META     "lakehouse": {
-- META       "default_lakehouse_name": "",
-- META       "default_lakehouse_workspace_id": "",
-- META       "known_lakehouses": []
-- META     },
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

-- # **Budget (P8-P13)**

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.YearlySalesBudget_Budget

--TRUNCATE TABLE Reporting.datamart.YearlySalesBudget_Budget

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT, @periodstart SMALLINT, @periodend SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 28, WEEKEND);

SET @periodstart = 8;
SET @periodend = 13;

WITH

FISCALWEEK AS (
    SELECT DISTINCT
        FYEAR * 100 + FPERIOD AS yearperiod,
        RIGHT('0' + CAST(FPERIOD AS VARCHAR(2)), 2) AS period
    FROM Reporting.snapshots.fiscalweek
    WHERE FYEAR = @year
      AND FPERIOD BETWEEN @periodstart AND @periodend
),
--------------------------------------------------------------------------
--------------------------------------------------------------------------
--------------------------------------------------------------------------

Cust AS (
SELECT 
	[Business Unit], [Customer Account],[Type], [Banner],[Market],
	[Line Of Business ID] AS lineofbusinessid,
	[Industry] AS industry,
	[Segment] AS segmentid,
	[Sub-Segment] AS subsegment
FROM [Reporting].[datamart].[Customers]
),

Manager AS (                                  
SELECT  
	[Customer Account], [Manager] AS [Sales Manager]
FROM Reporting.datamart.CustManagers
--WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')                        ---for Eunice Tsange's 
),         

--------------------------------------------------------------------------
--------------------------------------------------------------------------
--------------------------------------------------------------------------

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

-----------------------------------------------------------------------
-----------------------------------------------------------------------
-----------------------------------------------------------------------

Enriched AS (      
SELECT  
	[Period],
	b.[Customer Account], 
	[Business Unit],
	[Type],
	[Banner],
	c.Market,
	c.lineofbusinessid,
	c.industry,
	c.segmentid,
	c.subsegment,
	[Salesperson], 
	[Sales Manager], 
/*
	(CASE
		WHEN [lineofbusinessid] = 'LB035' OR [industry] IN ('Staff', 'Nonprofit') OR [Salesperson] IN ('Calvin Lau', 'Derek Chan', 'Admin Thl', 'Admin THL') THEN 'NonProfit'
		WHEN [Type] = 'Food Service' AND [Market] = 'Mainstream' THEN 'FS - Mainstream'
        WHEN [Banner]='SOJA' THEN 'Costco'
		WHEN [Banner] = 'GOODFOOD' OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [segmentid] <> 'LOBLAW') THEN 'NA - Others'
		WHEN [segmentid] = 'LOBLAW' AND [Banner] = 'TNT' AND [subsegment] LIKE '%SUSHI' THEN 'FS - TnT' 
		WHEN [segmentid] = 'LOBLAW' AND [Banner] = 'TNT' AND [subsegment] NOT LIKE '%SUSHI' THEN 'LCL - TnT'
		WHEN [segmentid] = 'LOBLAW' AND [Banner] = 'SDM' THEN 'LCL - SDM'
		WHEN [segmentid] = 'LOBLAW' THEN 'LCL - LOBLAW'
		WHEN [Banner] = 'FANTUAN' THEN 'AM - Others'
		WHEN [Type] = 'Food Service' THEN 'FS - Others'
		WHEN [Type] = 'Grocery' AND [Market] = 'Mainstream' AND [segmentid] <> 'LOBLAW' THEN 'WM - Others'
		WHEN [Type] = 'Grocery' AND [Market] = 'Asian' AND [segmentid] <> 'LOBLAW' THEN 'AM - Others'	
		WHEN [Type] = 'Seafood' AND [Market] = 'Asian' THEN 'AM - Others'
		WHEN [Type] = 'Seafood' AND [Market] = 'Mainstream' THEN 'WM - Others'
	END) AS [dptbreakdown],  ---FROM BudgetFinBYdEPT
*/
--------------------------------------------------------------------------------------------------------------------------
	CASE
		WHEN [Type] = 'Food Service'
		 AND [segmentid] <> 'LOBLAW'
		THEN 'FS'

		WHEN [Type] IN ('Grocery', 'Seafood')
		 AND [segmentid] <> 'LOBLAW'
		 THEN 'Retail - Others'

		WHEN [segmentid] = 'LOBLAW'
		THEN 'LCL'
	
	END AS [DepartmentV2],

--------------------------------------------------------------------------------------------------------------------------
	CASE
    -- 1. Food Service
    	WHEN [Type] = 'Food Service'
         AND [Banner] = 'TNT'
    	THEN 'FS - TnT'

    	WHEN [Type] = 'Food Service'
         AND [Market] = 'Mainstream'
         AND [Banner] <> 'TNT'
         AND [segmentid] <> 'LOBLAW'
    	THEN 'FS - Mainstream'

    	WHEN [Type] = 'Food Service'
         AND [Market] = 'Asian'
         AND [Banner] <> 'TNT'
         AND [segmentid] <> 'LOBLAW'
    	THEN 'FS - Others'


    -- 2. LCL

    	WHEN [segmentid] = 'LOBLAW'
         AND [Banner] = 'SDM'
    	THEN 'LCL - SDM'

    	WHEN [segmentid] = 'LOBLAW'
         AND [Banner] = 'TNT'
         AND [Type] <> 'Food Service'
    	THEN 'LCL - TnT'

    	WHEN [segmentid] = 'LOBLAW'
         AND [Banner] NOT IN ('SDM','TNT')
    	THEN 'LCL - LOBLAW'


    -- 3. Retail & Seafood   no seafood type

    	WHEN [Type] IN ('Grocery','Seafood')   --may need to use grocery rather than retail
         AND [Market] = 'Asian'
         AND [segmentid] <> 'LCL'
    	THEN 'AM - Others'

    	WHEN [Type] IN ('Grocery','Seafood')      --  no seafood type
         AND [Market] = 'Mainstream'
         AND [Banner] IN ('WALMART','COSTCO')
         AND [segmentid] <> 'LCL'
    	THEN 'NA - Others'

    	WHEN [Type] IN ('Grocery','Seafood')
         AND [Market] = 'Mainstream'
         AND [segmentid] <> 'LCL'
         AND [Banner] NOT IN ('WALMART','COSTCO')
    	THEN 'WM - Others'


    /* 4. Others */

    	--WHEN [Type] = 'Other'        ----no 'Other' in customer table
		WHEN [Type] IS NULL
    	THEN 'Total'

	END AS [dptbreakdownV2],
--------------------------------------------------------------------------------------------------------------
	(CASE
		WHEN [Sales Manager] IN ('Kenneth Look','Joey Zhao', 'Eunhee Jung','Yan Liu') THEN 'Kenneth Look' 
		WHEN [Sales Manager] IN ('Anne Hui','Justin Hui','Kishore Kutty','Calvin Liu') THEN 'Anne Hui'
		WHEN [Sales Manager] IN ('Eric Yuen','Lucy Hu', 'Jonathan Kwan','Sophia Kang','Hanieh Haghi', 'Edmond Peng') THEN 'Eric Yuen'
		ELSE 'Others'
	END) AS Director,
    [Budget Sales],
    [Budget Profit]

	--SUM([Budget Sales]) AS [Budget Sales],
    --SUM([Budget Profit]) AS [Budget Profit]
FROM Bud b
LEFT JOIN Cust c
	ON b.[Customer Account] = c.[Customer Account]
LEFT JOIN Manager m
	ON b.[Customer Account] = m.[Customer Account]
/*WHERE b.[Customer Account] 
	NOT IN (SELECT DISTINCT
				b.searchname
			FROM Reporting.snapshots.customershist c
			LEFT JOIN [Reporting].snapshots.[budgetori] b
				ON b.searchname = c.accountnum
--				AND yearperiod = '202603'
			--WHERE [year] = '2026' AND 
			WHERE employeeresponsible LIKE '%Admin%')*/

GROUP BY 
	[Period], [Business Unit], b.[Customer Account], b.[Salesperson], 
	[Sales Manager], [Type], [Banner], c.Market, c.lineofbusinessid,c.[industry],c.[segmentid],c.[subsegment],[Budget Sales],[Budget Profit]
)



--INSERT INTO Reporting.datamart.YearlySalesBudget_Budget 

SELECT 
	[Customer Account] AS accountnum,
    [Business Unit], 
    [Banner], 
	Market,
	lineofbusinessid,
	industry,
	segmentid,
	subsegment,
    [Type],
    [Salesperson], 
    [Sales Manager], 
    --dptbreakdown,
	DepartmentV2,
	dptbreakdownV2,
    Director,
    [Period],
    SUM([Budget Sales]) AS [Budget Sales],
    SUM([Budget Profit]) AS [Budget Profit]
INTO Reporting.datamart.YearlySalesBudget_Budget
FROM Enriched
GROUP BY 
	[Customer Account],
	[Business Unit], [Banner],Market, [Type],lineofbusinessid,industry,segmentid,subsegment,
	[Salesperson], [Sales Manager],DepartmentV2, dptbreakdownV2, Director, [Period]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- # Sales(P1-P7)

-- MARKDOWN ********************

-- GL Sales Deduction

-- MARKDOWN ********************

-- Sales

-- CELL ********************



DROP TABLE IF EXISTS Reporting.datamart.[YearlySalesBudget_Basealignmentissue]

--TRUNCATE TABLE Reporting.datamart.[YearlySalesBudget_Basealignmentissue];
  

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT, @periodstart SMALLINT, @periodend SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 28, WEEKEND);

/*
SELECT
	@periodstart = MIN(FPERIOD),
	@periodend = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;
*/


SET @periodstart = 9;
SET @periodend = 9;

WITH
--------------------------------------------------------------------------
--------------------------------------------------------------------------
--------------------------------------------------------------------------
FiscCalendar AS (
    SELECT
        FYEAR AS [Year],
        FPERIOD AS [Period],
        CAST(FYEAR * 10000 + FPERIOD * 100 + PERIODWEEK AS CHAR(8)) AS [Key]
    FROM Reporting.snapshots.fiscalweek
    WHERE FYEAR = @year
      AND FPERIOD BETWEEN @periodstart AND @periodend
),

-------------------------------------------------------------------------
-------------------------------------------------------------------------
-------------------------------------------------------------------------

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
---------------------------------------------------------------------------
---------------------------------------------------------------------------
---------------------------------------------------------------------------
D365 AS (
	SELECT
		[Year], [Period], [Business Unit], [Item], s.[Customer Account], c.Market, c.Industry AS industry,c.[Line Of Business ID] AS lineofbusinessid, c.Segment AS segmentid,
		c.[Sub-Segment] AS subsegment,
		(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END) AS [Salesperson], 
		mgr.Manager AS [Sales Manager], 
		[Type], 
		[Banner],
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
		) mgr
		ON s.[Customer Account] = mgr.[Customer Account]
	LEFT JOIN CostVarGrp cv
		ON cv.[Customer Account] = s.[Customer Account]
	--WHERE 
		--[Location] NOT IN ('C01C','B01C','T01C') -- take out clearence location
		--AND s.[Salesperson] NOT LIKE 'Admin%' AND s.[Salesperson] NOT LIKE 'staffsales%'
	GROUP BY 
		[Year], [Period], s.[Salesperson], c.[Region], c.Segment, c.[Sub-Segment],[Item], [Banner], mgr.[Manager], 
		s.[Customer Account], [employeeresponsible], [Type], [Business Unit],c.Market,c.Industry,c.[Line Of Business ID]
),


Sales AS (
SELECT
	[Customer Account] AS accountnum,
    [Year], 
	[Period], 
	/*(CASE 
		WHEN [Sales Manager] IN ('Yan Liu', 'Eunhee Jung') THEN 'BC' 
		WHEN [Sales Manager] IN ('Kenneth Look', 'Joey Zhao') THEN 'ON'   --may need to add Joey Zhao 6.5
		ELSE [Business Unit]
	END) AS*/
	[Business Unit], 
	/*(CASE 
		WHEN [Sales Manager] IN ('Yan Liu', 'Eunhee Jung', 'Kenneth Look','Joey Zhao') THEN 'OTHER' --Change KL to JZ or add JZ 6.5
		ELSE [Banner]
	END) AS */
	[Banner],
	/*(CASE 
		WHEN [Sales Manager] IN ('Yan Liu', 'Eunhee Jung', 'Kenneth Look','Joey Zhao') THEN 'Food Service' -- June 5: may need to add Joey Zhao 6.5
		ELSE [Type]
	END) AS */
	Market,
	industry,
	lineofbusinessid,
	segmentid,
	subsegment,
	[Type], 
	[Salesperson],
	[Sales Manager],
    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
    SUM([Cost]) AS [Cost],
	SUM([Cost Variance]) AS [Cost Variance]
FROM D365
GROUP BY [Customer Account],[Year], [Period], [Business Unit], [Salesperson], [Type], [Banner],[Market],industry, lineofbusinessid,segmentid,subsegment,[Sales Manager]
),


SalesperBase AS (
SELECT DISTINCT 
	[Business Unit], accountnum, [Banner],Market,industry,lineofbusinessid,segmentid,subsegment, [Type],
	[Salesperson], [Sales Manager], [Year], [Period]
FROM (
	SELECT DISTINCT 
		[Business Unit], accountnum, [Banner], Market,industry,lineofbusinessid,segmentid,subsegment,
		[Type], [Salesperson], [Sales Manager] 
	FROM Sales

	UNION ALL

	SELECT DISTINCT
		[Business Unit], accountnum, [Banner], market,industry,lineofbusinessid,segmentid,subsegment,
		[Type], [Salesperson], [Sales Manager] 
	FROM Reporting.datamart.YearlySalesBudget_GLSalesDeduction

	/*UNION ALL

	SELECT DISTINCT
		[Business Unit], [Banner], [Type],
		[Salesperson], [Sales Manager]
	FROM Reporting.datamart.QuarterlySalesBonus_Budget*/
	) src
	CROSS APPLY (SELECT DISTINCT [Year], [Period] FROM FiscCalendar) Calendar
),


SalesPiv AS (
SELECT
	accountnum,
	[Business Unit], [Banner],Market,industry,lineofbusinessid,segmentid,subsegment, [Type], 
	[Sales Manager], [Salesperson], [Period],
	ISNULL([Gross Sales], 0) AS [Gross Sales], 
	ISNULL([Rebates], 0) AS [Rebates], 
	ISNULL([Cost], 0) AS [Cost],
	ISNULL([Cost Variance], 0) AS [Cost Variance]
FROM (
	SELECT 
		accountnum,
		[Business Unit], [Banner], Market,industry,lineofbusinessid,segmentid,subsegment,[Type], [Sales Manager], 
		[Salesperson], [Period], [Value], [Attribute]
	FROM (
		SELECT 
			p.accountnum,
			p.[Year], p.[Period], p.[Business Unit], p.[Banner], 
			p.Market,p.industry,p.lineofbusinessid,p.segmentid,p.subsegment,
			p.[Type], p.[Sales Manager], p.[Salesperson],
			CAST( ISNULL([Gross Sales], 0) AS DECIMAL(19,3) ) AS [Gross Sales],
			CAST( ISNULL([Rebates], 0) AS DECIMAL(19,3) ) AS [Rebates],
			CAST( ISNULL([Cost], 0) AS DECIMAL(19,3) ) AS [Cost], 
			CAST( ISNULL([Cost Variance], 0) AS DECIMAL(19,3) ) AS [Cost Variance]
		FROM SalesperBase p
		LEFT JOIN Sales s
			ON  p.accountnum=s.accountnum
			AND p.[Year] = s.[Year] AND p.[Period] = s.[Period]
			AND p.[Business Unit] = s.[Business Unit] 
			AND p.[Banner] = s.[Banner] AND p.[Type] = s.[Type] 
			AND p.[Sales Manager] = s.[Sales Manager] AND p.[Salesperson] = s.[Salesperson]
			AND p.Market = s.Market
			AND p.industry=s.industry
			AND p.lineofbusinessid=s.lineofbusinessid
			AND p.segmentid=s.segmentid
			AND p.subsegment=s.subsegment
		) src1 
	UNPIVOT ([Value] FOR [Attribute] IN ([Gross Sales], [Rebates], [Cost], [Cost Variance])) unpiv
	) src2
PIVOT (SUM([Value]) FOR [Attribute] 
		   IN ([Cust Count], [Sku], [Gross Sales], [Rebates], [Cost], [Cost Variance])) piv
)

--INSERT INTO Reporting.datamart.[YearlySalesBudget_Basealignmentissue]
SELECT
	sp.accountnum,
	sp.[Business Unit], sp.[Banner],sp.Market,sp.industry,sp.lineofbusinessid,sp.segmentid, sp.subsegment,sp.[Type], 
	sp.[Sales Manager], sp.[Salesperson], sp.[Period],
    [Gross Sales], [Rebates], [Cost], [Cost Variance],
	ISNULL([Add Rebates], 0) AS [Add Rebates],
	ISNULL([Sales Misc], 0) AS [Sales Misc],
	ISNULL([Sales Disc], 0) AS [Sales Disc],
	ISNULL([Deal Sheet], 0) AS [Deal Sheet]
--	ISNULL([Budget Sales],0) AS [Budget Sales],
--	ISNULL([Budget Profit], 0) AS [Budget Profit]

INTO Reporting.datamart.[YearlySalesBudget_Basealignmentissue]
FROM SalesPiv sp
LEFT JOIN Reporting.datamart.YearlySalesBudget_GLSalesDeductionalignmentissue g
	ON 	sp.accountnum=g.accountnum
	AND sp.[Period] = g.[Period] 
	AND sp.[Business Unit] = g.[Business Unit]
	AND sp.[Banner] = g.[Banner] 
	AND sp.Market=g.market
	AND sp.industry=g.industry
	AND sp.lineofbusinessid=g.lineofbusinessid
	AND sp.segmentid=g.segmentid
	AND sp.subsegment=g.subsegment
	AND sp.[Type] = g.[Type]
	AND sp.[Sales Manager] = g.[Sales Manager] 
	AND sp.[Salesperson] = g.[Salesperson]
/*
LEFT JOIN Reporting.datamart.YearlySalesBudget_Budgetalignmentissue b
	ON sp.[Period] = b.[Period] AND sp.[Business Unit] = b.[Business Unit]
	AND sp.[Banner] = b.[Banner] AND sp.[Type] = b.[Type]
	AND sp.[Sales Manager] = b.[Manager] AND sp.[Salesperson] = b.[Salesperson]
*/

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- # SalesPerson

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.YearlySalesBudget_Salespersonalignmentissue;

--TRUNCATE TABLE Reporting.datamart.YearlySalesBudget_Salespersonalignmentissue;

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT, @periodstart SMALLINT, @periodend SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 28, WEEKEND);

/*
SELECT
	@periodstart = MIN(FPERIOD),
	@periodend = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;
*/


SET @periodstart = 9;
SET @periodend = 9;

------------------------------------------------------------------
------------------------------------------------------------------
------------------------------------------------------------------


WITH


Calendar AS (
    SELECT
        FYEAR AS [Year],
        FPERIOD AS [Period],
        CAST(FYEAR * 10000 + FPERIOD * 100 + PERIODWEEK AS CHAR(8)) AS [Key]
    FROM Reporting.snapshots.fiscalweek
    WHERE FYEAR = @year
      AND FPERIOD BETWEEN @periodstart AND @periodend
),
--------------------------------------------------------------------------
--------------------------------------------------------------------------
--------------------------------------------------------------------------
SalesBase AS (

SELECT
	accountnum,
	[Business Unit], [Banner],Market,industry, lineofbusinessid,segmentid,subsegment,[Type], 
	s.[Sales Manager],
	[Salesperson], 
	Period,
	SUM([Gross Sales]) AS [Gross Sales],
	SUM([Cost]+[Cost Variance]) AS [Net Cost],
	SUM([Rebates]+[Add Rebates]) AS [Net Rebates],
	SUM([Sales Misc]+[Sales Disc]+[Deal Sheet]) AS [SalesDeduciton-GL]
FROM Reporting.datamart.YearlySalesBudget_Base s
--LEFT JOIN Reporting.datamart.SalesManagers m
	--ON s.[Sales Manager] = m.[Sales Manager]
GROUP BY 
	accountnum,
	[Business Unit], [Banner],Market,industry,lineofbusinessid, segmentid,subsegment,[Type],
	 s.[Sales Manager],
	[Salesperson], [Period]

),

Sales AS (

SELECT
	accountnum,
	[Business Unit], [Banner],Market,industry,lineofbusinessid,segmentid, subsegment,[Type],
	[Sales Manager], b.[Salesperson], b.[Period],                                        -----7.23update
/*
	(CASE
		WHEN [lineofbusinessid] = 'LB035' OR [industry] IN ('Staff', 'Nonprofit') OR [Salesperson] IN ('Calvin Lau', 'Derek Chan', 'Admin Thl', 'Admin THL') THEN 'NonProfit'
		WHEN [Type] = 'Food Service' AND [Market] = 'Mainstream' THEN 'FS - Mainstream'
		WHEN [Banner]='SOJA' THEN 'Costco'
		WHEN [Banner] = 'GOODFOOD' OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [segmentid] <> 'LOBLAW') THEN 'NA - Others'
		WHEN [segmentid] = 'LOBLAW' AND [Banner] = 'TNT' AND [subsegment] LIKE '%SUSHI' THEN 'FS - TnT' 
		WHEN [segmentid] = 'LOBLAW' AND [Banner] = 'TNT' AND [subsegment] NOT LIKE '%SUSHI' THEN 'LCL - TnT'
		WHEN [segmentid] = 'LOBLAW' AND [Banner] = 'SDM' THEN 'LCL - SDM'
		WHEN [segmentid] = 'LOBLAW' THEN 'LCL - LOBLAW'
		WHEN [Banner] = 'FANTUAN' THEN 'AM - Others'
		WHEN [Type] = 'Food Service' THEN 'FS - Others'
		WHEN [Type] = 'Grocery' AND [Market] = 'Mainstream' AND [segmentid] <> 'LOBLAW' THEN 'WM - Others'
		WHEN [Type] = 'Grocery' AND [Market] = 'Asian' AND [segmentid] <> 'LOBLAW' THEN 'AM - Others'	
		WHEN [Type] = 'Seafood' AND [Market] = 'Asian' THEN 'AM - Others'
		WHEN [Type] = 'Seafood' AND [Market] = 'Mainstream' THEN 'WM - Others'
	END) AS [dptbreakdown],  ---FROM BudgetFinBYdEPT
*/
---------------------------------------------------------------------------------------------------
CASE
		WHEN [Type] = 'Food Service'
		 AND [segmentid] <> 'LOBLAW'
		THEN 'FS'

		WHEN [Type] IN ('Grocery', 'Seafood')
		 AND [segmentid] <> 'LOBLAW'
		 THEN 'Retail - Others'

		WHEN [segmentid] = 'LOBLAW'
		THEN 'LCL'
	
	END AS [DepartmentV2],

--------------------------------------------------------------------------------------------------------------------------
	CASE
    -- 1. Food Service
    	WHEN [Type] = 'Food Service'
         AND [Banner] = 'TNT'
    	THEN 'FS - TnT'

    	WHEN [Type] = 'Food Service'
         AND [Market] = 'Mainstream'
         AND [Banner] <> 'TNT'
         AND [segmentid] <> 'LOBLAW'
    	THEN 'FS - Mainstream'

    	WHEN [Type] = 'Food Service'
         AND [Market] = 'Asian'
         AND [Banner] <> 'TNT'
         AND [segmentid] <> 'LOBLAW'
    	THEN 'FS - Others'


    -- 2. LCL

    	WHEN [segmentid] = 'LOBLAW'
         AND [Banner] = 'SDM'
    	THEN 'LCL - SDM'

    	WHEN [segmentid] = 'LOBLAW'
         AND [Banner] = 'TNT'
         AND [Type] <> 'Food Service'
    	THEN 'LCL - TnT'

    	WHEN [segmentid] = 'LOBLAW'
         AND [Banner] NOT IN ('SDM','TNT')
    	THEN 'LCL - LOBLAW'


    -- 3. Retail & Seafood   no seafood type

    	WHEN [Type] IN ('Grocery','Seafood')   --may need to use grocery rather than retail
         AND [Market] = 'Asian'
         AND [segmentid] <> 'LCL'
    	THEN 'AM - Others'

    	WHEN [Type] IN ('Grocery','Seafood')      
         AND [Market] = 'Mainstream'
         AND [Banner] IN ('WALMART','SOJA')
         AND [segmentid] <> 'LCL'
    	THEN 'NA - Others'

    	WHEN [Type] IN ('Grocery','Seafood')
         AND [Market] = 'Mainstream'
         AND [segmentid] <> 'LCL'
         AND [Banner] NOT IN ('WALMART','SOJA')
    	THEN 'WM - Others'


    /* 4. Others */

    	--WHEN [Type] = 'Other'        ----no 'Other' in customer table
		WHEN [Type] IS NULL
    	THEN 'Total'

	END AS [dptbreakdownV2],
------------------------------------------------------------------------------------------------------------------------------------------

	(CASE
		WHEN [Sales Manager] IN ('Kenneth Look','Joey Zhao', 'Eunhee Jung','Yan Liu') THEN 'Kenneth Look' 
		WHEN [Sales Manager] IN ('Anne Hui','Justin Hui','Kishore Kutty','Calvin Liu') THEN 'Anne Hui'
		WHEN [Sales Manager] IN ('Eric Yuen','Lucy Hu', 'Jonathan Kwan','Sophia Kang','Hanieh Haghi', 'Edmond Peng') THEN 'Eric Yuen'
		ELSE 'Others'
	END) AS Director,

	[Gross Sales]-[Net Rebates]-[SalesDeduciton-GL] AS [Net Sales], 
	([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]-[Net Cost])AS [Net Profit]
	
FROM SalesBase b

)


--INSERT INTO Reporting.datamart.YearlySalesBudget_Salespersonalignmentissue
SELECT	
	accountnum,
	[Business Unit],
	[Banner],
	Market,
	--industry,
	--segmentid,
	--subsegment,
	Type,
	[Sales Manager], 
	[Salesperson], 
	[Period],
	Director,
	--dptbreakdown,
	[DepartmentV2],
	[dptbreakdownV2],
	[Net Sales],
	[Net Profit]

INTO Reporting.datamart.YearlySalesBudget_Salespersonalignmentissue
FROM(
	SELECT 
	accountnum,
	[Business Unit],
	[Banner],
	Market,
	Type,
	[Sales Manager], 
	[Salesperson], 
	[Period],
	Director,
	--dptbreakdown,
	[DepartmentV2],
	[dptbreakdownV2],
	[Net Sales],
	[Net Profit]
	FROM Sales b
	) s
ORDER BY [Salesperson], [Period]                 

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- # Combined

-- MARKDOWN ********************

-- **Net Sales:**

-- CELL ********************

WITH Combined AS (

    -- Actuals P1-P7
    SELECT
        accountnum,
        [Business Unit],
        [Banner],
        Market,
        Type,
        [dptbreakdown],
        [Director],
        [Sales Manager],
        [Salesperson],
        [Period],
        [Net Sales] AS Amount
    FROM Reporting.datamart.YearlySalesBudget_Salesperson

    UNION ALL

    -- Budget P8-P13
    SELECT
        accountnum,
        [Business Unit],
        [Banner],
        Market,
        Type,
        [dptbreakdown],
        [Director],
        [Sales Manager],
        [Salesperson],
        [Period],
        [Budget Sales] AS Amount
    FROM Reporting.datamart.YearlySalesBudget_Budget
)

SELECT
    accountnum,
    [Business Unit],
    [Banner],
    Market,
    Type,
    [dptbreakdown],
    [Director],
    [Sales Manager],
    [Salesperson],

    SUM(CASE WHEN Period = 1  THEN Amount ELSE 0 END) AS [P1],
    SUM(CASE WHEN Period = 2  THEN Amount ELSE 0 END) AS [P2],
    SUM(CASE WHEN Period = 3  THEN Amount ELSE 0 END) AS [P3],
    SUM(CASE WHEN Period = 4  THEN Amount ELSE 0 END) AS [P4],
    SUM(CASE WHEN Period = 5  THEN Amount ELSE 0 END) AS [P5],
    SUM(CASE WHEN Period = 6  THEN Amount ELSE 0 END) AS [P6],
    SUM(CASE WHEN Period = 7  THEN Amount ELSE 0 END) AS [P7],

    SUM(CASE WHEN Period = 8  THEN Amount ELSE 0 END) AS [P8 (2026 Budget)],
    SUM(CASE WHEN Period = 9  THEN Amount ELSE 0 END) AS [P9 (2026 Budget)],
    SUM(CASE WHEN Period = 10 THEN Amount ELSE 0 END) AS [P10 (2026 Budget)],
    SUM(CASE WHEN Period = 11 THEN Amount ELSE 0 END) AS [P11 (2026 Budget)],
    SUM(CASE WHEN Period = 12 THEN Amount ELSE 0 END) AS [P12 (2026 Budget)],
    SUM(CASE WHEN Period = 13 THEN Amount ELSE 0 END) AS [P13 (2026 Budget)],

    SUM(Amount) AS [Grand Total]

FROM Combined c
GROUP BY
    accountnum,
    [Business Unit],
    [Banner],
    Market,
    Type,
    [dptbreakdown],
    [Director],
    [Sales Manager],
    [Salesperson]
ORDER BY
    [Business Unit],
    [Banner],
    [Sales Manager],
    [Salesperson];

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- Net Sales with customer name (only for custmanager checking)

-- CELL ********************

WITH Combined AS (

    -- Actuals P1-P7
    SELECT
        accountnum,
        [Business Unit],
        [Banner],
        Market,
        Type,
        --[dptbreakdown],
        DepartmentV2,
        dptbreakdownV2,
        [Director],
        [Sales Manager],
        [Salesperson],
        [Period],
        [Net Sales] AS Amount
    FROM Reporting.datamart.YearlySalesBudget_Salesperson

    UNION ALL

    -- Budget P8-P13
    SELECT
        accountnum,
        [Business Unit],
        [Banner],
        Market,
        Type,
        --[dptbreakdown],
        [DepartmentV2],
        dptbreakdownV2,
        [Director],
        [Sales Manager],
        [Salesperson],
        [Period],
        [Budget Sales] AS Amount
    FROM Reporting.datamart.YearlySalesBudget_Budget
)

SELECT
    c.accountnum,
    cu.custname,
    [Business Unit],
    [Banner],
    Market,
    Type,
   -- [dptbreakdown],
    [DepartmentV2],
    [dptbreakdownV2],
    [Director],
    [Sales Manager],
    [Salesperson],

    SUM(CASE WHEN Period = 1  THEN Amount ELSE 0 END) AS [P1],
    SUM(CASE WHEN Period = 2  THEN Amount ELSE 0 END) AS [P2],
    SUM(CASE WHEN Period = 3  THEN Amount ELSE 0 END) AS [P3],
    SUM(CASE WHEN Period = 4  THEN Amount ELSE 0 END) AS [P4],
    SUM(CASE WHEN Period = 5  THEN Amount ELSE 0 END) AS [P5],
    SUM(CASE WHEN Period = 6  THEN Amount ELSE 0 END) AS [P6],
    SUM(CASE WHEN Period = 7  THEN Amount ELSE 0 END) AS [P7],

    SUM(CASE WHEN Period = 8  THEN Amount ELSE 0 END) AS [P8 (2026 Budget)],
    SUM(CASE WHEN Period = 9  THEN Amount ELSE 0 END) AS [P9 (2026 Budget)],
    SUM(CASE WHEN Period = 10 THEN Amount ELSE 0 END) AS [P10 (2026 Budget)],
    SUM(CASE WHEN Period = 11 THEN Amount ELSE 0 END) AS [P11 (2026 Budget)],
    SUM(CASE WHEN Period = 12 THEN Amount ELSE 0 END) AS [P12 (2026 Budget)],
    SUM(CASE WHEN Period = 13 THEN Amount ELSE 0 END) AS [P13 (2026 Budget)],

    SUM(Amount) AS [Grand Total]

FROM Combined c
LEFT JOIN LH_CSF_D365_Insights.master.customers cu
ON c.accountnum=cu.accountnum
GROUP BY
    c.accountnum,
    cu.custname,
    [Business Unit],
    [Banner],
    Market,
    Type,
   -- [dptbreakdown],
    [DepartmentV2],
    [dptbreakdownV2],
    [Director],
    [Sales Manager],
    [Salesperson]
ORDER BY
    c.accountnum,
    cu.custname,
    [Business Unit],
    [Banner],
    [Sales Manager],
    [Salesperson];

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- **Net Profit**

-- CELL ********************

WITH Combined AS (

    -- Actuals P1-P7
    SELECT
        accountnum,
        [Business Unit],
        [Banner],
        Market,
        Type,
       -- [dptbreakdown],
       DepartmentV2,
       dptbreakdownV2,
        [Director],
        [Sales Manager],
        [Salesperson],
        [Period],
        [Net Profit] AS Amount
    FROM Reporting.datamart.YearlySalesBudget_Salesperson

    UNION ALL

    -- Budget P8-P13
    SELECT
        accountnum,
        [Business Unit],
        [Banner],
        Market,
        Type,
        --[dptbreakdown],
        DepartmentV2,
        dptbreakdownV2,
        Director,
        [Sales Manager],
        [Salesperson],
        [Period],
        [Budget Profit] AS Amount
    FROM Reporting.datamart.YearlySalesBudget_Budget
)

SELECT
    c.accountnum,
    cu.custname,
    [Business Unit],
    [Banner],
    Market,
    Type,
    --[dptbreakdown],
    [DepartmentV2],
    [dptbreakdownV2],
    [Director],
    [Sales Manager],
    [Salesperson],

    SUM(CASE WHEN Period = 1  THEN Amount ELSE 0 END) AS [P1],
    SUM(CASE WHEN Period = 2  THEN Amount ELSE 0 END) AS [P2],
    SUM(CASE WHEN Period = 3  THEN Amount ELSE 0 END) AS [P3],
    SUM(CASE WHEN Period = 4  THEN Amount ELSE 0 END) AS [P4],
    SUM(CASE WHEN Period = 5  THEN Amount ELSE 0 END) AS [P5],
    SUM(CASE WHEN Period = 6  THEN Amount ELSE 0 END) AS [P6],
    SUM(CASE WHEN Period = 7  THEN Amount ELSE 0 END) AS [P7],

    SUM(CASE WHEN Period = 8  THEN Amount ELSE 0 END) AS [P8 (2026 Budget)],
    SUM(CASE WHEN Period = 9  THEN Amount ELSE 0 END) AS [P9 (2026 Budget)],
    SUM(CASE WHEN Period = 10 THEN Amount ELSE 0 END) AS [P10 (2026 Budget)],
    SUM(CASE WHEN Period = 11 THEN Amount ELSE 0 END) AS [P11 (2026 Budget)],
    SUM(CASE WHEN Period = 12 THEN Amount ELSE 0 END) AS [P12 (2026 Budget)],
    SUM(CASE WHEN Period = 13 THEN Amount ELSE 0 END) AS [P13 (2026 Budget)],

    SUM(Amount) AS [Grand Total]

FROM Combined c
LEFT JOIN LH_CSF_D365_Insights.master.customers cu
ON c.accountnum=cu.accountnum
GROUP BY
    c.accountnum,
    cu.custname,
    [Business Unit],
    [Banner],
    Market,
    Type,
    --[dptbreakdown],
    [DepartmentV2],
    [dptbreakdownV2],
    [Director],
    [Sales Manager],
    [Salesperson]
ORDER BY
    c.accountnum,
    cu.custname,
    [Business Unit],
    [Banner],
    [Sales Manager],
    [Salesperson];

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
