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

--DROP TABLE IF EXISTS Reporting.datamart.SalesByDeptCat;

TRUNCATE TABLE Reporting.datamart.SalesByDeptCat;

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
	@period = RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2),
	@yearperiod = [FYEAR] + RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2)
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND];


WITH 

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

Exceptional AS (
SELECT 
    [Region], [Sage Customer],
    MAX(CASE WHEN rn = 1 THEN [Customer Account] END) AS Cust1,
    MAX(CASE WHEN rn = 2 THEN [Customer Account] END) AS Cust2
FROM (
    SELECT 
        c.[Region], c.[Sage Customer], [Customer Account], [Customer Since],
        ROW_NUMBER() OVER (PARTITION BY c.[Region], c.[Sage Customer] ORDER BY [Customer Since]) AS rn
    FROM [Reporting].[datamart].[Customers] c
    INNER JOIN (
            SELECT
	            [Region], [Sage Customer]
            FROM [Reporting].[datamart].[Customers]
            GROUP BY [Region], [Sage Customer]
            HAVING COUNT(DISTINCT [Banner]) > 1 AND [Sage Customer] IS NOT NULL
        ) o
        ON c.[Region] = o.[Region]
        AND c.[Sage Customer] = o.[Sage Customer]
    ) Sr
GROUP BY [Region], [Sage Customer]

),


SageCustBase AS (
SELECT 
	RTRIM([VALUE]) AS [Region], 
	RTRIM(a.IDCUST) AS [Sage Customer]
FROM [LH_CSF_D365_Insights].cannew.ARCUS a
LEFT JOIN [LH_CSF_D365_Insights].cannew.ARCUSO ao
	ON a.IDCUST = ao.IDCUST
	AND OPTFIELD = 'CLIENT'
WHERE SWACTV = 1

UNION ALL

SELECT 
	'ON' AS [Region], 
	RTRIM(a.IDCUST) AS [Sage Customer]
FROM [LH_CSF_D365_Insights].sixnew.ARCUS a
WHERE SWACTV = 1
        
 ),

CustBase AS (
SELECT
	c.[Region], [Site], c.[Sage Customer], 
	[Customer Account], [Industry],
	(CASE 
		WHEN [Customer Name] LIKE '%SEAFOOD DEPT%' OR [Customer Name] LIKE '%SEAFOOD DEPT' THEN REPLACE([Customer Name], '  ', ' ')
		ELSE [Customer Name]
	END) AS [Customer Name], [Customer Since], 
    (CASE
        WHEN s.[Sage Customer] IS NULL AND (RTRIM([Customer Name]) LIKE '% - [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '% - [A-Z]') THEN LEN('% - X')
		WHEN s.[Sage Customer] IS NULL AND (RTRIM([Customer Name]) LIKE '%.- [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%.- [A-Z]') THEN LEN('.- X')
        WHEN s.[Sage Customer] IS NULL AND (RTRIM([Customer Name]) LIKE '%- [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%- [A-Z]') THEN LEN('- X')
		WHEN s.[Sage Customer] IS NULL AND (RTRIM([Customer Name]) LIKE '%.-[A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%.-[A-Z]') THEN LEN('.-X')
        WHEN s.[Sage Customer] IS NULL AND (RTRIM([Customer Name]) LIKE '%-[A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%-[A-Z]') THEN LEN('%-X')  
		WHEN s.[Sage Customer] IS NULL AND RIGHT(RTRIM([Customer Name]), 2) IN ('AB','ON','BC') THEN 2
        WHEN s.[Sage Customer] IS NULL THEN 1
		WHEN s.[Sage Customer] IS NOT NULL THEN 0
    END) AS [flag]
FROM [Reporting].[datamart].[Customers] c
LEFT JOIN SageCustBase s
    ON c.[Region] = s.[Region]
    AND c.[Sage Customer] = s.[Sage Customer]
),

CustEnriched AS (

SELECT 
    [Region], [Site], [Sage Customer], [Customer Account], [Customer Since]
FROM (
    SELECT
        c.[Region], [Site], c.[Customer Account] AS [Sage Customer], 
		[Customer Account], [Customer Since]
    FROM CustBase c
    INNER JOIN Exceptional ex
	    ON c.[Region] = ex.[Region]
	    AND c.[Sage Customer] = ex.[Sage Customer]

    UNION ALL

    SELECT DISTINCT
        c.[Region], [Site],
        (CASE
            WHEN [flag] = 1 OR [Industry] = 'Staff' THEN c.[Customer Account]
			WHEN [flag] = 0 THEN c.[Sage Customer]
            ELSE LEFT(RTRIM([Customer Name]), LEN(RTRIM([Customer Name])) - [flag])
        END) AS [Sage Customer], [Customer Account], [Customer Since]
    FROM CustBase c
    LEFT JOIN Exceptional ex
	    ON c.[Region] = ex.[Region]
	    AND c.[Sage Customer] = ex.[Sage Customer]
    WHERE ex.[Sage Customer] IS NULL
	)sr
),

CustRanked AS (
SELECT 
    [Customer Account], 
    COUNT(*) OVER (PARTITION BY [Sage Customer], (CASE WHEN [Site] <> 'ON' THEN 1 ELSE 2 END)) AS [cnt],
    RANK() OVER (PARTITION BY [Sage Customer], (CASE WHEN [Site] <> 'ON' THEN 1 ELSE 2 END) 
                    ORDER BY [Customer Account], 
                             (CASE WHEN [Customer Since] IS NOT NULL THEN 1 ELSE 2 END), 
                             [Customer Since], (CASE WHEN [Site] <> 'ON' THEN 1 ELSE 2 END)
                ) AS [rn]
FROM CustEnriched
),


Items AS (

SELECT 
	[itemnumber], [searchname],
	SUBSTRING( [subcategory], CHARINDEX(' ', [subcategory]) + 1, LEN([subcategory]) ) AS [subcategory], --[Sub-Category],
	SUBSTRING( [category], CHARINDEX(' ', [category]) + 1, LEN([category]) ) AS [category] --[Category]
FROM [LH_CSF_D365_Insights].[master].products
),


Mapping AS (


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

		-- Aug 18, 2026, when Banner = 'WALMART', 'SOJA' then dptbreakdown = 'NA - Others'
		--WHEN [Banner] = 'GOODFOOD' OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [Segment] <> 'LOBLAW') THEN 'NA - Others'		
		WHEN [Banner] IN ('GOODFOOD','WALMART','SOJA') OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [Segment] <> 'LOBLAW') THEN 'NA - Others'	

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

		-- Aug 18, 2026, when Banner = 'WALMART', 'SOJA' then dptbreakdown = 'NA - Others'
		--WHEN [Banner] = 'GOODFOOD' OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [Segment] <> 'LOBLAW') THEN 'NA - Others'		
		WHEN [Banner] IN ('GOODFOOD','WALMART','SOJA') OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [Segment] <> 'LOBLAW') THEN 'NA - Others'		----10.27 may need change?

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

---------------------2026.10.27 update-------------------
---------------------------------------------------------

	CASE
		WHEN [Type] = 'Food Service'
		 AND [segmentid] <> 'LOBLAW'
		THEN '1/FS'

		WHEN [Type] IN ('Grocery', 'Seafood')
		 AND [segmentid] <> 'LOBLAW'
		 THEN '3/Retail - Others'

		WHEN [segmentid] = 'LOBLAW'
		THEN '2/LCL'
	
	END AS [departmentv3],

--------------------------------------------------------------------------------------------------------------------------
	CASE
    -- 1. Food Service
    	WHEN [Type] = 'Food Service'
         AND [Banner] = 'TNT'
    	THEN '1/FS - TnT'

    	WHEN [Type] = 'Food Service'
         AND [Market] = 'Mainstream'
         AND [Banner] <> 'TNT'
         AND [segmentid] <> 'LOBLAW'
    	THEN '1/FS - Mainstream'

    	WHEN [Type] = 'Food Service'
         AND [Market] = 'Asian'
         AND [Banner] <> 'TNT'
         AND [segmentid] <> 'LOBLAW'
    	THEN '1/FS - Others'


    -- 2. LCL

    	WHEN [segmentid] = 'LOBLAW'
         AND [Banner] = 'SDM'
    	THEN '2/LCL - SDM'

    	WHEN [segmentid] = 'LOBLAW'
         AND [Banner] = 'TNT'
         AND [Type] <> 'Food Service'
    	THEN '2/LCL - TnT'

    	WHEN [segmentid] = 'LOBLAW'
         AND [Banner] NOT IN ('SDM','TNT')
    	THEN '2/LCL - LOBLAW'


    -- 3. Retail & Seafood   

    	WHEN [Type] IN ('Grocery','Seafood')   --need to use grocery rather than retail
         AND [Market] = 'Asian'
         AND [segmentid] <> 'LCL'
    	THEN '3/AM - Others'

    	WHEN [Type] IN ('Grocery','Seafood')     
         AND [Market] = 'Mainstream'
         AND [Banner] IN ('WALMART','COSTCO')
         AND [segmentid] <> 'LCL'
    	THEN '3/NA - Others'

    	WHEN [Type] IN ('Grocery','Seafood')
         AND [Market] = 'Mainstream'
         AND [segmentid] <> 'LCL'
         AND [Banner] NOT IN ('WALMART','COSTCO')
    	THEN '3/WM - Others'


    /* 4. Others */

    	WHEN [Type] = 'Other'        
		THEN '4/Others'

	END AS [dptbreakdownv3],
	------------------------------------------------
	------------------------------------------------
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
		COALESCE([Sales Manager], [Manager])AS [Sales Manager]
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
),
-------------------------------------------------------------------------------
Sage AS (


SELECT 
	[key] AS [Key], s.[site] AS [Division], [customeraccount] AS [Customer Account], 
	(CASE 
		WHEN [Banner] = 'NonProfit' THEN 'NonProfit'
		WHEN m.[Sales Manager] IS NULL AND m.[Customer Account] IS NULL THEN 'OTHERS'
		ELSE [Banner] 
	END) AS [Banner],
	(CASE 
		WHEN [Banner] = 'NonProfit' THEN 'NonProfit'
		WHEN m.[Sales Manager] IS NULL AND m.[Customer Account] IS NULL THEN t.[Sales Manager]
		ELSE m.[Sales Manager] 
	END) AS [Sales Manager],
	(CASE 
		WHEN [Banner] = 'NonProfit' THEN 'NonProfit' 
		ELSE [sagedepartment] 
	END) AS [Department],
	(CASE 
		WHEN [Banner] = 'NonProfit' THEN 'NonProfit'
		WHEN [sagedepartmentbreakdown] = 'SF' AND m.[Sales Manager] IN ('Eric Yuen', 'Lucy Hu') THEN 'AM - Others'
		WHEN [sagedepartmentbreakdown] = 'SF' AND m.[Sales Manager] IN ('Hanieh Haghi', 'Hanieh Haghi') THEN 'WM - Others'
		ELSE [sagedepartmentbreakdown] 
	END) AS [Department Breakdown], 
	(CASE 
		WHEN [Banner] = 'NonProfit' THEN 'NonProfit' 
		ELSE COALESCE([departmentv2], [sagedepartment])
	END) AS [Department v2],

	(CASE
    	WHEN [Banner] = 'NonProfit' THEN 'NonProfit'
    	ELSE COALESCE([departmentV3], [sagedepartment])
	END) AS [Department v3],	
	(CASE 
		WHEN [Banner] = 'NonProfit' THEN 'NonProfit'
		WHEN [sagedepartmentbreakdown] = 'SF' AND m.[Sales Manager] IN ('Eric Yuen', 'Lucy Hu') THEN 'AM - Others'
		WHEN [sagedepartmentbreakdown] = 'SF' AND m.[Sales Manager] IN ('Hanieh Haghi', 'Hanieh Haghi') THEN 'WM - Others'
		ELSE COALESCE([dptbreakdownv2], [sagedepartmentbreakdown])
	END) AS [Department Breakdown v2],
	(CASE
    WHEN [Banner] = 'NonProfit' THEN 'NonProfit'
    ELSE COALESCE([dptbreakdownv3], [sagedepartmentbreakdown])
END) AS [Department Breakdown v3],
	(CASE
		WHEN [Banner] = 'NonProfit' THEN 'NonProfit' 
		WHEN m.[Customer Account] IS NULL AND [sagedepartment] = 'FS' THEN 'Food Service'
		ELSE m.[CostVarGrp]
	END) AS [CostVarGrp], 
	[category] AS [Category],
	SUM([sales]) AS [Gross Sales],
	SUM([rebateamount]) AS [Rebates],
	SUM([qty]) AS [Qty Sold],
	SUM([cost]) AS [Cost]
FROM Reporting.snapshots.sagesalesinvoices s
LEFT JOIN Items
	ON [searchitem] = [searchname]
LEFT JOIN Reporting.snapshots.salespersonmapping pm
	ON pm.[site] = s.[site]
	AND pm.[salespersoncode] = s.[salespersoncode]
LEFT JOIN Mapping m
	ON m.[Customer Account] = [customeraccount]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = [salesperson]
WHERE LEFT([key], 4) IN (@lastyear, @year)
GROUP BY	
	[key], s.[site], [category], [Banner], [sagedepartment], [sagedepartmentbreakdown], [departmentv2], [departmentv3],
	[dptbreakdownv2], [dptbreakdownv3], m.[Customer Account], m.[Sales Manager], t.[Sales Manager], m.[CostVarGrp], [customeraccount]
),
---------------------10.27.2026 no need to use?------

Dataset AS (

SELECT 
	[Key], [Division], [Banner], 
	[Department], [Department Breakdown], 
	[Department v2], [Department Breakdown v2],
	[Department v3],
    [Department Breakdown v3],
	[Category], [Customer Account], 1 AS [rn],
	SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Qty Sold]) AS [Qty Sold],
	SUM([Cost]) AS [Cost],
	SUM( ([Gross Sales] - [Rebates]) * ISNULL([CostVarPct], 0) ) AS [Cost Var]
FROM Sage s
LEFT JOIN CostVarPct c
	ON c.[CostVarGrp] = s.[CostVarGrp]
GROUP BY	
	[Key], [Division], [Banner], [Department], [Department Breakdown], 
	[Department v2], [Department Breakdown v2], [Department v3],
    [Department Breakdown v3], [Category], [Customer Account]

UNION ALL

SELECT
	[Key], [Region] AS [Division], [Banner], 
	[department] AS [Department], 
	[dptbreakdown] AS [Department Breakdown],
	[departmentv2] AS [Department v2], 
	[dptbreakdownv2] AS [Department Breakdown v2],
	[departmentv3] AS [Department v3],
	[dptbreakdownv3] AS [Department Breakdown v3]
	[category] AS [Category], s.[Customer Account], [rn] AS [rn],
    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Qty Sold]) AS [Qty Sold],
	SUM([Cost]) AS [Cost],
	SUM( ([Gross Sales] - [Rebates]) * ISNULL([CostVarPct], 0) ) AS [Cost Var]
FROM [Reporting].[datamart].[SalesInvoices-StatCost] s
LEFT JOIN Items 
	ON [Item] = [itemnumber]
LEFT JOIN Mapping m
	ON s.[Customer Account] = m.[Customer Account]
LEFT JOIN CostVarPct c
	ON c.[CostVarGrp] = m.[CostVarGrp]
LEFT JOIN CustRanked r
	ON r.[Customer Account] = s.[Customer Account]
WHERE LEFT([Key], 4) IN (@lastyear, @year)
GROUP BY 
	[Key], [Region], [department], [rn], [dptbreakdown], [departmentv2],
	[dptbreakdownv2],[departmentv3],[dptbreakdownv3], [category], [Banner], s.[Customer Account]
)


INSERT INTO Reporting.datamart.SalesByDeptCat ([Key],	Division,	Banner,	Department,	[Department Breakdown],	[Department v2],	[Department Breakdown v2],	Category,	[Customer Account],	[Customer Name],	[Gross Sales],	[Rebates],	Cost,	[Qty Sold],	[Cost Var],	rn)
SELECT 
	[Key], [Division], d.[Banner], 
	d.[Department], [Department Breakdown], [Department v2], [Department Breakdown v2],[Department v3],[Department Breakdown v3],
	COALESCE([Category], 'Inactive') AS [Category], d.[Customer Account], [Customer Name], 
	[Gross Sales], [Rebates], [Cost], [Qty Sold], [Cost Var], [rn]	
--INTO Reporting.datamart.SalesByDeptCat
FROM Dataset d
LEFT JOIN [Reporting].datamart.Customers c
	ON d.[Customer Account] = c.[Customer Account]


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
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SELECT
    @year = [FYEAR],
	@period = RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2),
	@yearperiod = [FYEAR] + RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2)
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND]

DELETE FROM Reporting.datamart.SalesByDeptCat
WHERE [Key] LIKE @yearperiod + '%'

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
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
	@yearperiod = [FYEAR] * 100 + [FPERIOD]
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND];


WITH 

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

Exceptional AS (
SELECT 
    [Region], [Sage Customer],
    MAX(CASE WHEN rn = 1 THEN [Customer Account] END) AS Cust1,
    MAX(CASE WHEN rn = 2 THEN [Customer Account] END) AS Cust2
FROM (
    SELECT 
        c.[Region], c.[Sage Customer], [Customer Account], [Customer Since],
        ROW_NUMBER() OVER (PARTITION BY c.[Region], c.[Sage Customer] ORDER BY [Customer Since]) AS rn
    FROM [Reporting].[datamart].[Customers] c
    INNER JOIN (
            SELECT
	            [Region], [Sage Customer]
            FROM [Reporting].[datamart].[Customers]
            GROUP BY [Region], [Sage Customer]
            HAVING COUNT(DISTINCT [Banner]) > 1 AND [Sage Customer] IS NOT NULL
        ) o
        ON c.[Region] = o.[Region]
        AND c.[Sage Customer] = o.[Sage Customer]
    ) Sr
GROUP BY [Region], [Sage Customer]

),


SageCustBase AS (
SELECT 
	RTRIM([VALUE]) AS [Region], 
	RTRIM(a.IDCUST) AS [Sage Customer]
FROM [LH_CSF_D365_Insights].cannew.ARCUS a
LEFT JOIN [LH_CSF_D365_Insights].cannew.ARCUSO ao
	ON a.IDCUST = ao.IDCUST
	AND OPTFIELD = 'CLIENT'
WHERE SWACTV = 1

UNION ALL

SELECT 
	'ON' AS [Region], 
	RTRIM(a.IDCUST) AS [Sage Customer]
FROM [LH_CSF_D365_Insights].sixnew.ARCUS a
WHERE SWACTV = 1
        
 ),

CustBase AS (
SELECT
	c.[Region], [Site], c.[Sage Customer], 
	[Customer Account], [Industry],
	(CASE 
		WHEN [Customer Name] LIKE '%SEAFOOD DEPT%' OR [Customer Name] LIKE '%SEAFOOD DEPT' THEN REPLACE([Customer Name], '  ', ' ')
		ELSE [Customer Name]
	END) AS [Customer Name], [Customer Since], 
    (CASE
        WHEN s.[Sage Customer] IS NULL AND (RTRIM([Customer Name]) LIKE '% - [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '% - [A-Z]') THEN LEN('% - X')
		WHEN s.[Sage Customer] IS NULL AND (RTRIM([Customer Name]) LIKE '%.- [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%.- [A-Z]') THEN LEN('.- X')
        WHEN s.[Sage Customer] IS NULL AND (RTRIM([Customer Name]) LIKE '%- [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%- [A-Z]') THEN LEN('- X')
		WHEN s.[Sage Customer] IS NULL AND (RTRIM([Customer Name]) LIKE '%.-[A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%.-[A-Z]') THEN LEN('.-X')
        WHEN s.[Sage Customer] IS NULL AND (RTRIM([Customer Name]) LIKE '%-[A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%-[A-Z]') THEN LEN('%-X')  
		WHEN s.[Sage Customer] IS NULL AND RIGHT(RTRIM([Customer Name]), 2) IN ('AB','ON','BC') THEN 2
        WHEN s.[Sage Customer] IS NULL THEN 1
		WHEN s.[Sage Customer] IS NOT NULL THEN 0
    END) AS [flag]
FROM [Reporting].[datamart].[Customers] c
LEFT JOIN SageCustBase s
    ON c.[Region] = s.[Region]
    AND c.[Sage Customer] = s.[Sage Customer]
),

CustEnriched AS (


SELECT 
    [Region], [Site], [Sage Customer], [Customer Account], [Customer Since]
FROM (
    SELECT
        c.[Region], [Site], c.[Customer Account] AS [Sage Customer], 
		[Customer Account], [Customer Since]
    FROM CustBase c
    INNER JOIN Exceptional ex
	    ON c.[Region] = ex.[Region]
	    AND c.[Sage Customer] = ex.[Sage Customer]

    UNION ALL

    SELECT DISTINCT
        c.[Region], [Site],
        (CASE
            WHEN [flag] = 1 OR [Industry] = 'Staff' THEN c.[Customer Account]
			WHEN [flag] = 0 THEN c.[Sage Customer]
            ELSE LEFT(RTRIM([Customer Name]), LEN(RTRIM([Customer Name])) - [flag])
        END) AS [Sage Customer], [Customer Account], [Customer Since]
    FROM CustBase c
    LEFT JOIN Exceptional ex
	    ON c.[Region] = ex.[Region]
	    AND c.[Sage Customer] = ex.[Sage Customer]
    WHERE ex.[Sage Customer] IS NULL
	)sr
),

CustRanked AS (
SELECT 
    [Customer Account], 
    COUNT(*) OVER (PARTITION BY [Sage Customer], (CASE WHEN [Site] <> 'ON' THEN 1 ELSE 2 END)) AS [cnt],
    RANK() OVER (PARTITION BY [Sage Customer], (CASE WHEN [Site] <> 'ON' THEN 1 ELSE 2 END) 
                    ORDER BY [Customer Account], 
                             (CASE WHEN [Customer Since] IS NOT NULL THEN 1 ELSE 2 END), 
                             [Customer Since], (CASE WHEN [Site] <> 'ON' THEN 1 ELSE 2 END)
                ) AS [rn]
FROM CustEnriched
),


Items AS (

SELECT 
	[itemnumber], [searchname],
	SUBSTRING( [subcategory], CHARINDEX(' ', [subcategory]) + 1, LEN([subcategory]) ) AS [subcategory], --[Sub-Category],
	SUBSTRING( [category], CHARINDEX(' ', [category]) + 1, LEN([category]) ) AS [category] --[Category]
FROM [LH_CSF_D365_Insights].[master].products
),


Mapping AS (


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
	END) AS [Sales Manager],--------may need change 10.27.26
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
		
		-- Aug 18, 2026, when Banner = 'WALMART', 'SOJA' then dptbreakdown = 'NA - Others'
		--WHEN [Banner] = 'GOODFOOD' OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [Segment] <> 'LOBLAW') THEN 'NA - Others'
		WHEN [Banner] in ( 'GOODFOOD', 'WALMART', 'SOJA') OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [Segment] <> 'LOBLAW') THEN 'NA - Others'
		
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

		-- Aug 18, 2026, when Banner = 'WALMART', 'SOJA' then dptbreakdown = 'NA - Others'
		--WHEN [Banner] = 'GOODFOOD' OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [Segment] <> 'LOBLAW') THEN 'NA - Others'
		WHEN [Banner] in ( 'GOODFOOD', 'WALMART', 'SOJA') OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [Segment] <> 'LOBLAW') THEN 'NA - Others'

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

-----------------------2026.10.27 updates------------------------------------------------------------------------------------------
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

	END AS [dptbreakdownv3],
-----------------------------------------
---------------------------------------------------------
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
		COALESCE([Sales Manager], [Manager])AS [Sales Manager]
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
),


Dataset AS (


SELECT
	[Key], [Region] AS [Division], [Banner], 
	[department] AS [Department], 
	[dptbreakdown] AS [Department Breakdown],
	[departmentv2] AS [Department v2], 
	[dptbreakdownv2] AS [Department Breakdown v2],
	[category] AS [Category], s.[Customer Account], [rn] AS [rn], 

    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Qty Sold]) AS [Qty Sold],
	SUM([Cost]) AS [Cost],
	SUM( ([Gross Sales] - [Rebates]) * ISNULL([CostVarPct], 0) ) AS [Cost Var]
FROM [Reporting].[datamart].[SalesInvoices-StatCost] s
LEFT JOIN Items 
	ON [Item] = [itemnumber]
LEFT JOIN Mapping m
	ON s.[Customer Account] = m.[Customer Account]
LEFT JOIN CostVarPct c
	ON c.[CostVarGrp] = m.[CostVarGrp]
LEFT JOIN CustRanked r
	ON r.[Customer Account] = s.[Customer Account]
WHERE LEFT([Key], 6) = @yearperiod
GROUP BY 
	[Key], [Region], [department], [rn], [dptbreakdown], [departmentv2],
	[dptbreakdownv2], [category], [Banner], s.[Customer Account]
	
)

INSERT INTO Reporting.datamart.SalesByDeptCat ([Key],	Division,	Banner,	Department,	[Department Breakdown],	[Department v2],	[Department Breakdown v2],	Category,	[Customer Account],	[Customer Name],	[Gross Sales],	[Rebates],	Cost,	[Qty Sold],	[Cost Var],	rn)
SELECT 
	[Key], [Division], d.[Banner], 
	d.[Department], [Department Breakdown], [Department v2], [Department Breakdown v2],
	COALESCE([Category], 'Inactive') AS [Category], d.[Customer Account], [Customer Name], 
	[Gross Sales], [Rebates], [Cost], [Qty Sold], [Cost Var], [rn]
--INTO Reporting.datamart.SalesByDeptCat
FROM Dataset d
LEFT JOIN [Reporting].datamart.Customers c
	ON d.[Customer Account] = c.[Customer Account]




-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- CELL ********************

-- added on July 13, 2026 per Peter's request
update datamart.SalesByDeptCat 
set 

		[Director v3] = case when [Department Breakdown v2] in ('FS - Others', 'FS - TnT') then 'Kenneth Look'
					when [Department Breakdown v2] in ('LCL - LOBLAW', 'FS - Mainstream', 'NA - Others') then 'Anne Hui'
					when [Department Breakdown v2] in ('AM - Others','LCL - TnT','WM - Others','LCL - SDM') then 'Eric Yuen'
					when [Department Breakdown v2] is null then null
					else 'Others' end

	
	, [Department Breakdown v3] = 
				case when [Department Breakdown v2] in ('FS - Others', 'FS - TnT','LCL - LOBLAW', 'FS - Mainstream', 'NA - Others', 'AM - Others','LCL - TnT','WM - Others','LCL - SDM' )
						then [Department Breakdown v2]
					when [Department Breakdown v2] is null then null
					else 'Others' end




-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
