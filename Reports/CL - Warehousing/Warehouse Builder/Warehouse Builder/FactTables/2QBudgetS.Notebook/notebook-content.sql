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

--TRUNCATE TABLE Reporting.datamart.[2QBudgetS];

DECLARE 
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @start DATE, @end DATE, @lastyear CHAR(4), @lastquater SMALLINT, @lastweek SMALLINT,
    @laststartprd SMALLINT, @lastendprd SMALLINT, @currstartprd SMALLINT, @currendprd SMALLINT,
    @curryear CHAR(4), @currquater SMALLINT, @currperiod SMALLINT, @currweek SMALLINT;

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
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND];

IF @currquater = 1 AND @currperiod = 1 AND @currweek = 1
BEGIN
    SELECT
        @lastyear = [FYEAR],
        @lastquater = [FQUARTER]
    FROM Reporting.snapshots.fiscalweek
    WHERE [FYEAR] = @curryear - 1 AND [FPERIOD] = 13 AND [FQUARTER] = 4
END
ELSE
BEGIN
    SELECT
		@lastyear = @curryear,
        @lastquater = @currquater - 1
END;

SELECT TOP 1 
    @laststartprd = MIN([FPERIOD]), @lastendprd = MAX([FPERIOD])
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @lastyear AND [FQUARTER] = @lastquater;

SELECT TOP 1 
    @currstartprd = MIN([FPERIOD]), @currendprd = MAX([FPERIOD])
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @curryear AND [FQUARTER] = @currquater;



WITH

FISCALWEEK AS (
SELECT
    [FYEAR] AS [year],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
    CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
	COUNT([PERIODWEEK]) OVER (PARTITION BY [FYEAR], [FPERIOD]) AS [weeknum]
FROM Reporting.snapshots.fiscalweek
WHERE 
	[FYEAR] = '2025' AND 11 <= [FPERIOD] AND [FPERIOD] <= 13
), 

Cust AS (
SELECT DISTINCT
	[Region], [Sage Customer],
	[Type], [Market], [Segment], 
	[Sub-Segment], [Banner]
FROM [Reporting].[datamart].[Customers]
),

NewCustMap AS (
SELECT DISTINCT
	[CustomerId],
	[Department]
FROM [Reporting].[snapshots].[acctvsbudcust]
WHERE 
	[Period] = 6
	AND [CustomerId] LIKE 'NEW%'
	AND [Department] IS NOT NULL

),

Map AS (
SELECT 
	[site], [searchcustomer], 
	[salespersoncode], [lcldepartment],
	[lcldptbreakdown], [csfdptbreakdown]
FROM [Reporting].[snapshots].[sagemapping]
),

Bud AS (
SELECT 
    [Year], [Period], 
    [Site], [Sage Customer], 
    [Salesperson], [Salespersoncode],
    ISNULL([Net Sales], 0) AS [Budget Sales],
    ISNULL([Net Profit], 0) AS [Budget Profit]
FROM (
    SELECT
		[year] AS [Year], 
		RIGHT('0' + CAST([period] AS VARCHAR(2)), 2) AS [Period],
		[site] AS [Site],
		[searchname] AS [Sage Customer],
		[salesperson] AS [Salesperson], 
		[salespersoncode] AS [Salespersoncode],
		[type] AS [Type],
		[attribute] AS [Attribute],
		[amount] AS [Amount]
    FROM [Reporting].snapshots.[budgetori]
    CROSS APPLY (
        VALUES
			('01', owner01, owner01name, netperd01),
			('02', owner02, owner02name, netperd02),
			('03', owner03, owner03name, netperd03),
			('04', owner04, owner04name, netperd04),
			('05', owner05, owner05name, netperd05),
			('06', owner06, owner06name, netperd06),
			('07', owner07, owner07name, netperd07),
			('08', owner08, owner08name, netperd08),
			('09', owner09, owner09name, netperd09),
			('10', owner10, owner10name, netperd10),
			('11', owner11, owner11name, netperd11),
			('12', owner12, owner12name, netperd12),
			('13', owner13, owner13name, netperd13)
    ) AS T0 ([period], [salespersoncode], [salesperson], [amount])
    WHERE 
		[type] = 'S' AND [code] = 'BUD'
		AND ([year] = '2025' AND 11 <= [period] AND [period] <= 13) 
) AS B4BUDGET 
PIVOT (
    SUM([Amount]) 
    FOR [Attribute] IN ([Net Sales], [Net Profit])
) AS PIVBUDGET
),



Joined AS (      
  
SELECT  
	b.[Year] AS [Year],
    b.[Period] AS [Period],
	[Site], b.[Sage Customer],
	(CASE
		WHEN [Salesperson] = 'Cco' THEN 'CalvinLiu - Cco'
		ELSE [Salesperson]
	END) AS [Salesperson], 
	[Department], [lcldepartment], [lcldptbreakdown], [csfdptbreakdown],
	(CASE
		WHEN b.[Sage Customer] IN ('G811') THEN 'Food Service'
		WHEN [Type] IS NULL AND [Salesperson] IN ('Kishore Kutty', 'Anne Hui', 'CalvinLiu - Cco') THEN 'Grocery'
		WHEN [Type] IS NULL AND [Salesperson] IN ('Justin Hui') AND b.[Sage Customer] IN ('NEW.NAOGFS') THEN 'Food Service'
		WHEN [Type] IS NULL AND [Salesperson] IN ('Justin Hui') AND b.[Sage Customer] IN ('NEW.WMOJH', 'NEW.NAOSY') THEN 'Grocery'
		WHEN [Type] IS NULL AND ([csfdptbreakdown] LIKE 'FS%' OR b.[Sage Customer] LIKE '%FS%' OR ([Department] = 'FS' AND b.[Sage Customer] LIKE 'NEW.%')) THEN 'Food Service'
		WHEN [Type] IS NULL AND ([csfdptbreakdown] LIKE 'OM%' OR [csfdptbreakdown] LIKE 'AM%' OR b.[Sage Customer] LIKE '%OM%' OR ([Department] = 'OM' AND b.[Sage Customer] LIKE 'NEW.%')) THEN 'Grocery'
		WHEN [Type] IS NULL AND ([csfdptbreakdown] LIKE 'SF%' OR b.[Sage Customer] LIKE '%SF%' OR ([Department] = 'SF' AND b.[Sage Customer] LIKE 'NEW.%')) THEN 'Seafood'
		WHEN [Type] IS NULL AND ([csfdptbreakdown] LIKE 'WM%' OR b.[Sage Customer] LIKE '%WM%') THEN 'Grocery'

		ELSE [Type]
	END) AS [Type], 

	(CASE
		WHEN [Market] IS NULL AND [Salesperson] IN ('Kishore Kutty', 'Anne Hui', 'CalvinLiu - Cco') THEN 'Mainstream'
		WHEN [Market] IS NULL AND ([csfdptbreakdown] LIKE 'FS%' OR b.[Sage Customer] LIKE '%FS%' OR ([Department] = 'FS' AND b.[Sage Customer] LIKE 'NEW.%')) THEN 'Asian'
		WHEN [Market] IS NULL AND ([csfdptbreakdown] LIKE 'OM%' OR [csfdptbreakdown] LIKE 'AM%' OR b.[Sage Customer] LIKE '%OM%' OR ([Department] = 'FS' AND b.[Sage Customer] LIKE 'NEW.%')) THEN 'Asian'
		WHEN [Market] IS NULL AND ([csfdptbreakdown] LIKE 'SF%' OR b.[Sage Customer] LIKE '%SF%' OR ([Department] = 'FS' AND b.[Sage Customer] LIKE 'NEW.%')) THEN 'Asian'
		WHEN [Market] IS NULL AND ([csfdptbreakdown] LIKE 'WM%' OR b.[Sage Customer] LIKE '%WM%')THEN 'Asian'
		WHEN [Market] IS NULL THEN 'Asian'
		ELSE [Market]
	END) AS [Market],

	(CASE
		WHEN [Segment] IS NULL AND [Salesperson] = 'Anne Hui' THEN 'LOBLAW'
		WHEN [Segment] IS NULL AND [Salesperson] = 'Kishore Kutty' THEN 'WALMART'
		WHEN [Segment] IS NULL AND b.[Sage Customer] = 'NEW.OMTTSBEY' THEN 'LOBLAW'
		WHEN [Segment] IS NULL AND b.[Sage Customer] = 'NEW.NAOGFS' THEN 'GFS'
		WHEN [Segment] IS NULL AND b.[Sage Customer] = 'NEW.NAOSY' THEN 'SYSCO'
		WHEN [Segment] IS NULL AND b.[Sage Customer] IN ('NEW.NAOSOJ', 'J370') THEN 'OTHER'
		ELSE [Segment]
	END) AS [Segment],

	(CASE
		WHEN [Sub-Segment] IS NULL AND [Salesperson] = 'Anne Hui' THEN 'LOBLAW WH'
		WHEN [Sub-Segment] IS NULL AND [Salesperson] = 'Kishore Kutty' THEN 'WALMART-WH'
		WHEN [Sub-Segment] IS NULL AND b.[Sage Customer] = 'NEW.OMTTSBEY' THEN 'T&T-SUSHI'
		WHEN [Sub-Segment] IS NULL AND b.[Sage Customer] = 'NEW.NAOGFS' THEN 'GFSDSD'
		WHEN [Sub-Segment] IS NULL AND b.[Sage Customer] = 'NEW.NAOSY' THEN 'SYSCO'
		WHEN [Sub-Segment] IS NULL AND b.[Sage Customer] IN ('NEW.NAOSOJ', 'J370') THEN 'SOJA INTERNATIONAL'
		ELSE [Sub-Segment]
	END) AS [Sub-Segment],

	(CASE
		WHEN [Banner] IS NULL AND [Salesperson] = 'Anne Hui' THEN 'LOBLAW'
		WHEN [Banner] IS NULL AND [Salesperson] = 'Kishore Kutty' THEN 'WALMART'
		WHEN [Banner] IS NULL AND b.[Sage Customer] = 'NEW.OMTTSBEY' THEN 'LOBLAW'
		WHEN [Banner] IS NULL AND b.[Sage Customer] = 'NEW.NAOGFS' THEN 'GFS'
		WHEN [Banner] IS NULL AND b.[Sage Customer] = 'NEW.NAOSY' THEN 'SYSCO'
		WHEN [Banner] IS NULL AND b.[Sage Customer] IN ('NEW.NAOSOJ', 'J370') THEN 'OTHER'
		ELSE [Segment]
	END) AS [Banner],
	SUM([Budget Sales]) AS [Budget Sales],
    SUM([Budget Profit]) AS [Budget Profit]
--INTO Reporting.datamart.[2P_PTDBudgetS]
FROM Bud b
LEFT JOIN Cust c
	ON b.[Sage Customer] = c.[Sage Customer]
	AND b.[Site] = c.[Region]
LEFT JOIN Map m2
	ON b.[Sage Customer] = m2.[searchcustomer]
	AND b.[Site] = m2.[site]
LEFT JOIN NewCustMap
	ON b.[Sage Customer] = [CustomerId]
GROUP BY 
	b.[Year], b.[Period], [Site], 
	b.[Sage Customer], [Salesperson],
	[Type], [Market], [Segment], [Sub-Segment], [Banner],
	[Department], [lcldepartment], [lcldptbreakdown], [csfdptbreakdown]
),

Dataset AS (
SELECT 
	[Year], [Period],
	[Site], [Salesperson], 
	[Type], [Market], 
	SUM([Budget Sales]) AS [Budget Sales],
    SUM([Budget Profit]) AS [Budget Profit]
FROM Joined
GROUP BY 
	[Year], [Period], 
	[Site], [Salesperson], 
	[Type], [Market], [Segment], 
	[Sub-Segment], [Banner]
HAVING 
	SUM([Budget Sales]) <> 0 
	AND SUM([Budget Profit]) <> 0
)

--INSERT INTO Reporting.datamart.[2QBudgetS] 
SELECT 
	[Year] + [Period] + '0' + [periodweek] AS [Key],
	[Site] AS [Division], 
	(CASE 
		WHEN d.[Salesperson] = 'Eunice Tsang' THEN 'Eric Yuen' 
		ELSE [Sales Manager]
	END) AS [Sales Manager], 
	d.[Salesperson], [Type], [Market], [Period],
    SUM([Budget Sales]/[weeknum]) AS [Budget Sales],
    SUM([Budget Profit]/[weeknum]) AS [Budget Profit]
--INTO Reporting.datamart.[2QBudgetS]
FROM Dataset d
INNER JOIN FISCALWEEK
	ON [Year] = [year]
	AND [Period] = [period]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND d.[Salesperson] = t.[Salesperson]
--WHERE d.Salesperson LIKE 'Calvin%'
GROUP BY 
	[Site], [Year], [Period], [periodweek], 
	d.[Salesperson], [Type], [Market],
	(CASE WHEN d.[Salesperson] = 'Eunice Tsang' THEN 'Eric Yuen' ELSE [Sales Manager] END)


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
    @start DATE, @end DATE, @lastyear CHAR(4), @lastquater SMALLINT, @lastweek SMALLINT,
    @laststartprd SMALLINT, @lastendprd SMALLINT, @currstartprd SMALLINT, @currendprd SMALLINT,
    @currkey CHAR(8), @curryear CHAR(4), @currquater SMALLINT, @currperiod SMALLINT, @currweek SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)


SELECT
    @curryear = [FYEAR],
	@currperiod = [FPERIOD],
	@currweek = [PERIODWEEK],
    @currquater = [FQUARTER],
    @currkey = [FYEAR] + RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) + '0' + CAST([PERIODWEEK] AS CHAR(1))
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND];

IF @currquater = 1
BEGIN
    SELECT
        @lastyear = [FYEAR],
        @lastquater = [FQUARTER]
    FROM Reporting.snapshots.fiscalweek
    WHERE [FYEAR] = @curryear - 1 AND [FPERIOD] = 13 AND [FQUARTER] = 4
END
ELSE
BEGIN
    SELECT
		@lastyear = @curryear,
        @lastquater = @currquater - 1
END;

SELECT TOP 1 
    @laststartprd = MIN([FPERIOD]), @lastendprd = MAX([FPERIOD])
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @lastyear AND [FQUARTER] = @lastquater;

SELECT TOP 1 
    @currstartprd = MIN([FPERIOD]), @currendprd = MAX([FPERIOD])
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @curryear AND [FQUARTER] = @currquater;




WITH

FISCALWEEK AS (
SELECT
    [FYEAR] AS [year],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
    CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
    [WEEKSTART] AS [weekstart],
    [WEEKEND] AS [weekend]
FROM Reporting.snapshots.fiscalweek
WHERE 
	[PERIODWEEK] <> 5 
	AND(
		(FYEAR = @lastyear AND @laststartprd <= FPERIOD AND FPERIOD <= @lastendprd) 
		OR (FYEAR = @curryear AND @currstartprd <= FPERIOD AND FPERIOD <= @currperiod) 
		)
), 

Cust AS (
SELECT DISTINCT
	[Region], [Customer Account], [Type], 
	[Market], [Segment], [Sub-Segment], [Banner]
FROM [Reporting].[datamart].[Customers]
),

NewCustMap AS (
SELECT 
	[Division], [Banner], 
	[Sales Manager], [Salesperson], [Period],
	[Net Sales], [Net Profit]
FROM [Reporting].[snapshots].[budgetsummary]
WHERE 
	[Type] = 'S' AND [Year] = @curryear
),

Manager AS (
SELECT  
	[Customer Account], [Manager]
FROM Reporting.datamart.CustManagers
WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
),



Bud AS (
	SELECT 
		[Year], [Period], [Site], 
		[Customer Account], [Salesperson],
		ISNULL([Net Sales], 0) AS [Budget Sales],
		ISNULL([Net Profit], 0) AS [Budget Profit]
	FROM (
		SELECT
			[year] AS [Year], 
			RIGHT('0' + CAST([period] AS VARCHAR(2)), 2) AS [Period],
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
			[type] = 'S' AND [code] = 'BUD'
			AND [year] = @curryear AND @currstartprd <= [period] AND [period] <= @currperiod
	) AS B4BUDGET 
	PIVOT ( SUM([Amount]) FOR [Attribute] IN ([Net Sales], [Net Profit]) ) AS PIVBUDGET
),



Joined AS (      
SELECT  
	b.[Year] AS [Year],
    b.[Period] AS [Period],
	[Site], b.[Customer Account], 


	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' AND b.[Salesperson] = 'Kai Chen' THEN 'Kenneth Look'
		WHEN b.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager], 

	(CASE
		WHEN b.[Salesperson] = 'Cco' THEN 'CalvinLiu - Cco'
		ELSE b.[Salesperson]
	END) AS [Salesperson], 
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'Food Service'
		ELSE [Type]		
	END) AS [Type],
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'Asian'
		ELSE [Market]
	END) AS [Market],
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'New Account'
		ELSE [Segment]
	END) AS [Segment],
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'New Account'
		ELSE [Sub-Segment]
	END) AS [Sub-Segment],
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'New Account'
		ELSE [Banner]
	END) AS [Banner],
	SUM([Budget Sales]) AS [Budget Sales],
    SUM([Budget Profit]) AS [Budget Profit]
--INTO Reporting.datamart.[2P_PTDBudgetS]
FROM Bud b
LEFT JOIN Cust c
	ON b.[Customer Account] = c.[Customer Account]
	AND b.[Site] = c.[Region]
LEFT JOIN Manager m
	ON b.[Customer Account] = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = (CASE WHEN b.[Salesperson] = 'Cco' THEN 'Calvin Liu' ELSE b.[Salesperson] END)
GROUP BY 
	b.[Year], b.[Period], [Site], [Manager],
	b.[Customer Account], [Sales Manager], b.[Salesperson], 
	[Type], [Market], [Segment], [Sub-Segment], [Banner]
),

Dataset AS (
SELECT 
	[Year], [Period], [Site], [Sales Manager], 
	[Salesperson], [Type], [Market], 
	SUM([Budget Sales]) AS [Budget Sales],
    SUM([Budget Profit]) AS [Budget Profit]
FROM Joined
GROUP BY 
	[Year], [Period], [Site], [Sales Manager], 
	[Salesperson], [Type], [Market]
HAVING 
	SUM([Budget Sales]) <> 0 
	AND SUM([Budget Profit]) <> 0
),

FinalData AS (
SELECT 
	[Year] + [Period] + '0' + [periodweek] AS [Key], [Site] AS [Division], 
	(CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END) AS Team,
	CASE WHEN [Salesperson]='CalvinLiu - Cco' THEN 'Calvin Liu' ELSE d.[Sales Manager] END AS [Sales Manager], 
	CASE WHEN [Salesperson]='Calvin Liu' THEN 'CalvinLiu - Cco' ELSE [Salesperson] END AS [Salesperson],
	[Type], [Market], [Period],
    SUM([Budget Sales]/4) AS [Budget Sales],
    SUM([Budget Profit]/4) AS [Budget Profit]
FROM Dataset d
INNER JOIN FISCALWEEK
	ON [Year] = [year]
	AND [Period] = [period]
LEFT JOIN Reporting.datamart.SalesManagers sm
	ON sm.[Sales Manager] = d.[Sales Manager]
GROUP BY 
	[Site], [Year], [Period], [periodweek], 
	d.[Sales Manager], [Salesperson], [Type], [Market],
	(CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END)
)

INSERT INTO Reporting.datamart.[2QBudgetS]
SELECT 
    f.[Key], f.[Division], f.[Team],
	f.[Sales Manager], f.[Salesperson], 
	f.[Type], f.[Market], f.[Period], 
	f.[Budget Sales], f.[Budget Profit]
FROM FinalData f
WHERE NOT EXISTS (
    SELECT 1 
    FROM Reporting.datamart.[2QBudgetS] existing
    WHERE 
		existing.[Key] = f.[Key]
		AND coalesce(existing.[Team], '') = coalesce(f.[Team], '')
		AND coalesce(existing.[Period], '') = coalesce(f.[Period], '')
		AND coalesce(existing.[Type], '') = coalesce(f.[Type], '')
		AND coalesce(existing.[Market], '') = coalesce(f.[Market], '')
		AND coalesce(existing.[Division], '') = coalesce(f.[Division], '')
		AND coalesce(existing.[Salesperson], '') = coalesce(f.[Salesperson], '')
		AND coalesce(existing.[Sales Manager], '') = coalesce(f.[Sales Manager], '')
)


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- CELL ********************


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
