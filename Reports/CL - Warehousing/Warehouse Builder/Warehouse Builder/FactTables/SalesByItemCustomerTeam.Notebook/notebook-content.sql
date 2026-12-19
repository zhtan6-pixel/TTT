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

--DROP TABLE IF EXISTS Reporting.datamart.SalesByItemCustomerTeam;

TRUNCATE TABLE Reporting.datamart.SalesByItemCustomerTeam;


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
        WHEN s.[Sage Customer] IS NULL AND 
				((RTRIM([Customer Name]) LIKE '% - [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '% - [A-Z]') 
					OR (RTRIM([Customer Name]) LIKE '%.- [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%.- [A-Z]'))
						THEN 4
        WHEN s.[Sage Customer] IS NULL AND 
				((RTRIM([Customer Name]) LIKE '%- [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%- [A-Z]') 
					OR (RTRIM([Customer Name]) LIKE '%.-[A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%.-[A-Z]'))
						THEN 3
        WHEN s.[Sage Customer] IS NULL AND (RTRIM([Customer Name]) LIKE '%-[A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%-[A-Z]') THEN 2    
        WHEN s.[Sage Customer] IS NULL THEN 1
		WHEN s.[Sage Customer] IS NOT NULL THEN 0
    END) AS [flag],
	(CASE
		WHEN (RTRIM([Customer Name]) LIKE '%. - [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%. - [A-Z]') THEN 5
        WHEN ((RTRIM([Customer Name]) LIKE '% - [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '% - [A-Z]') 
				OR (RTRIM([Customer Name]) LIKE '%.- [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%.- [A-Z]'))
					THEN 4 
        WHEN ((RTRIM([Customer Name]) LIKE '%- [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%- [A-Z]') 
				OR (RTRIM([Customer Name]) LIKE '%.-[A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%.-[A-Z]'))
					THEN 3
        WHEN (RTRIM([Customer Name]) LIKE '%-[A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%-[A-Z]') THEN 2    
        ELSE 0
    END) AS [nameflag]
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
FROM [Reporting].datamart.Customers
),

Sage AS (

SELECT 
	[key] AS [Key], s.[site] AS [Division], 
	(CASE 
		WHEN [customeraccount] IS NULL OR m.[Customer Account] IS NULL THEN 'Inactive' ELSE [customeraccount] 
	END) AS [Customer Account], 
	(CASE 
		WHEN [salesperson] = 'Office' THEN 'Calvin Liu'
		WHEN t.[Sales Manager] IS NULL AND m.[Customer Account] IS NULL THEN t.[Sales Manager]
		ELSE t.[Sales Manager] 
	END) AS [Sales Manager], [salesperson] AS [Salesperson],
	(CASE
		WHEN m.[Customer Account] IS NULL AND [sagedepartment] = 'FS' THEN 'Food Service'
		ELSE m.[CostVarGrp]
	END) AS [CostVarGrp], [item] AS [Item],
	SUM([sales]) AS [Gross Sales],
	SUM([rebateamount]) AS [Rebates],
	SUM([qty]) AS [Qty Sold],
	SUM([cost]) AS [Cost]
FROM Reporting.snapshots.sagesalesinvoices s
LEFT JOIN Reporting.snapshots.salespersonmapping pm
	ON pm.[site] = s.[site]
	AND pm.[salespersoncode] = s.[salespersoncode]
LEFT JOIN Mapping m
	ON m.[Customer Account] = [customeraccount]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] != 'Eunice Tsang'
	AND t.[Salesperson] = [salesperson]
WHERE LEFT([key], 4) IN (@lastyear, @year)
GROUP BY	
	[key], s.[site], [item], [sagedepartment], [sagedepartmentbreakdown], 
	[salesperson], m.[Customer Account], t.[Sales Manager], m.[CostVarGrp], [customeraccount]

),


Dataset AS (
SELECT 
	[Key], [Division], [Customer Account], 
	[Salesperson], [Sales Manager], [Item], 1 AS [rn],
	SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Qty Sold]) AS [Qty Sold],
	SUM([Cost]) AS [Cost],
	SUM(([Gross Sales] - [Rebates]) * ISNULL([CostVarPct], 0)) AS [Cost Var]
FROM Sage s
LEFT JOIN CostVarPct c
	ON c.[CostVarGrp] = s.[CostVarGrp]
GROUP BY	
	[Key], [Division], [Customer Account], 
	[Salesperson], [Sales Manager], [Item]

UNION ALL

SELECT
	[Key], [Region] AS [Division], s.[Customer Account], 
	(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END) AS [Salesperson], 
	(CASE
		WHEN s.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager], 
	[Item], [rn] AS [rn],
    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Qty Sold]) AS [Qty Sold],
	SUM([Cost]) AS [Cost],
	SUM(([Gross Sales] - [Rebates]) * ISNULL([CostVarPct], 0)) AS [Cost Var]
FROM [Reporting].[datamart].[SalesInvoices-StatCost] s
LEFT JOIN Items 
	ON [Item] = [itemnumber]
LEFT JOIN [Reporting].[snapshots].customershist ch
	ON s.[Customer Account] = ch.accountnum
	AND s.[Key] LIKE [yearperiod] + '%'
LEFT JOIN Mapping m
	ON s.[Customer Account] = m.[Customer Account]
LEFT JOIN CostVarPct c
	ON c.[CostVarGrp] = m.[CostVarGrp]
LEFT JOIN CustRanked r
	ON r.[Customer Account] = s.[Customer Account]
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON s.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = (CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END)
WHERE LEFT([Key], 4) IN (@lastyear, @year)
GROUP BY 
	[Key], [Region], [rn], [Item], s.[Customer Account],
	(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END),
	(CASE
		WHEN s.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) 
)

INSERT INTO Reporting.datamart.SalesByItemCustomerTeam
SELECT 
	[Key], [Division], [Customer Account], 
	[Salesperson], [Sales Manager], [Item],
	[Gross Sales], [Rebates], 
	[Cost], [Qty Sold], [Cost Var], [rn]
--INTO Reporting.datamart.SalesByItemCustomerTeam
FROM Dataset d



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
	@period = RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2),
	@yearperiod = [FYEAR] + RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2)
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND];

DELETE FROM Reporting.datamart.SalesByItemCustomerTeam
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
        WHEN s.[Sage Customer] IS NULL AND 
				((RTRIM([Customer Name]) LIKE '% - [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '% - [A-Z]') 
					OR (RTRIM([Customer Name]) LIKE '%.- [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%.- [A-Z]'))
						THEN 4
        WHEN s.[Sage Customer] IS NULL AND 
				((RTRIM([Customer Name]) LIKE '%- [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%- [A-Z]') 
					OR (RTRIM([Customer Name]) LIKE '%.-[A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%.-[A-Z]'))
						THEN 3
        WHEN s.[Sage Customer] IS NULL AND (RTRIM([Customer Name]) LIKE '%-[A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%-[A-Z]') THEN 2    
        WHEN s.[Sage Customer] IS NULL THEN 1
		WHEN s.[Sage Customer] IS NOT NULL THEN 0
    END) AS [flag],
	(CASE
		WHEN (RTRIM([Customer Name]) LIKE '%. - [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%. - [A-Z]') THEN 5
        WHEN ((RTRIM([Customer Name]) LIKE '% - [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '% - [A-Z]') 
				OR (RTRIM([Customer Name]) LIKE '%.- [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%.- [A-Z]'))
					THEN 4 
        WHEN ((RTRIM([Customer Name]) LIKE '%- [A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%- [A-Z]') 
				OR (RTRIM([Customer Name]) LIKE '%.-[A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%.-[A-Z]'))
					THEN 3
        WHEN (RTRIM([Customer Name]) LIKE '%-[A-Z]' OR RTRIM(c.[Sage Customer]) LIKE '%-[A-Z]') THEN 2    
        ELSE 0
    END) AS [nameflag]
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
FROM [Reporting].datamart.Customers
),



Dataset AS (

SELECT
	[Key], [Region] AS [Division], s.[Customer Account], 
	(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END) AS [Salesperson], 
	(CASE
		WHEN s.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager], 
	[Item], [rn] AS [rn],
    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Qty Sold]) AS [Qty Sold],
	SUM([Cost]) AS [Cost],
	SUM(([Gross Sales] - [Rebates]) * ISNULL([CostVarPct], 0)) AS [Cost Var]
FROM [Reporting].[datamart].[SalesInvoices-StatCost] s
LEFT JOIN Items 
	ON [Item] = [itemnumber]
LEFT JOIN [Reporting].[snapshots].customershist ch
	ON s.[Customer Account] = ch.accountnum
	AND s.[Key] LIKE [yearperiod] + '%'
LEFT JOIN Mapping m
	ON s.[Customer Account] = m.[Customer Account]
LEFT JOIN CostVarPct c
	ON c.[CostVarGrp] = m.[CostVarGrp]
LEFT JOIN CustRanked r
	ON r.[Customer Account] = s.[Customer Account]
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON s.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = (CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END)
WHERE [Key] LIKE @yearperiod + '%'
GROUP BY 
	[Key], [Region], [rn], [Item], s.[Customer Account],
	(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END),
	(CASE
		WHEN s.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) 
)

INSERT INTO Reporting.datamart.SalesByItemCustomerTeam
SELECT 
	[Key], [Division], [Customer Account], 
	[Salesperson], [Sales Manager], [Item],
	[Gross Sales], [Rebates], 
	[Cost], [Qty Sold], [Cost Var], [rn]
--INTO Reporting.datamart.SalesByItemCustomerTeam
FROM Dataset d



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- CELL ********************

-- July 27, 2026 per Calvin, "Calvin Liu-Cco" will be assigned to 'Calvin Liu'
update Reporting.datamart.SalesByItemCustomerTeam
set [Sales Manager] = 'Calvin Liu'	
where Salesperson ='CalvinLiu - Cco'

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
