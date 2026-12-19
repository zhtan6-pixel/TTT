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

DROP TABLE IF EXISTS [Reporting].[datamart].[SageDprtMapping];


SELECT 
	[site] AS [Site],
    [searchcustomer] AS [Search Customer],
    [salespersoncode] AS [Salespersoncode],
	[salesperson] AS [Salesperson],
    [lcldepartment] AS [LCL Department],
    [lcldptbreakdown] AS [LCL Department Breakdown],
	[csfdptbreakdown] AS [CSF Department Breakdown]
INTO [Reporting].[datamart].[SageDprtMapping]
FROM [Reporting].[snapshots].[sagemapping]

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************

-- Finance Without New Accounts

--DROP TABLE IF EXISTS Reporting.datamart.BudgetF;

TRUNCATE TABLE Reporting.datamart.[BudgetF];

WITH
FISCALWEEK AS (
SELECT
    [FYEAR] AS [year],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
    [PERIODWEEK] AS [periodweek],
    [WEEKSTART] AS [weekstart],
    [WEEKEND] AS [weekend]
FROM Reporting.snapshots.fiscalweek
WHERE 
	[FYEAR] = '2025'
),

Cust AS (
SELECT
	[inventsiteid] AS [Site],
	[accountnum] AS [Customer Account],
	[searchname] AS [Search Customer]
FROM [LH_CSF_D365_Insights].[master].customers

),

Map AS (
SELECT
	[site] AS [Site], 
	[searchcustomer] AS [Search Customer], 
	[salespersoncode] AS [Salespersoncode],
	[lcldepartment] AS [LCL Department], 
	[lcldptbreakdown] AS [LCL Department Breakdown], 
	[csfdptbreakdown] AS [CSF Department Breakdown]
FROM [Reporting].snapshots.sagemapping
),

Bud AS (
SELECT 
    [Year], [Period], [Type],
    [Site], [Search Customer], 
    [Salesperson], [Salespersoncode],
    ISNULL([Net Sales], 0) AS [Budget Sales],
    ISNULL([Net Profit], 0) AS [Budget Profit]
FROM (
    SELECT
		[year] AS [Year], 
		RIGHT('0' + CAST([period] AS VARCHAR(2)), 2) AS [Period],
		[site] AS [Site],
		[searchname] AS [Search Customer],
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
		[type] = 'F' AND [code] = 'BUD'
) AS B4BUDGET 
PIVOT (
    SUM([Amount]) 
    FOR [Attribute] IN ([Net Sales], [Net Profit])
) AS PIVBUDGET
),

Dataset AS (
SELECT 
	Bud.[Year] + Bud.[Period] + '0' + CAST([periodweek] AS CHAR(2)) AS [Key],
	Bud.[Site], Bud.[Search Customer], 
	[Salesperson], [LCL Department], 
	[LCL Department Breakdown], 
	[CSF Department Breakdown], [Type],
	SUM([Budget Sales]/4) AS [Budget Sales],
	SUM([Budget Profit]/4) AS [Budget Profit]
FROM Bud
INNER JOIN Map
	ON Bud.[Search Customer] NOT LIKE 'NEW%' 
	AND Bud.[Site] = Map.[Site]
    AND Bud.[Search Customer] = Map.[Search Customer]
LEFT JOIN FISCALWEEK
	ON Bud.[Year] = FISCALWEEK.[year]
	AND Bud.[Period] = FISCALWEEK.[period]
GROUP BY 
	Bud.[Year], Bud.[Period], [periodweek],
	Bud.[Site], Bud.[Search Customer], 
	[Salesperson], [LCL Department], 
	[LCL Department Breakdown], 
	[CSF Department Breakdown], [Type]
)

INSERT INTO Reporting.datamart.[BudgetF]
SELECT
	[Key], d.[Site],
	[Customer Account], d.[Search Customer],
	[Salesperson], [LCL Department], 
	[LCL Department Breakdown], 
	[CSF Department Breakdown], [Type],
	[Budget Sales], [Budget Profit]
--INTO Reporting.datamart.BudgetF
FROM Dataset d
LEFT JOIN Cust c
	ON d.[Search Customer] = c.[Search Customer]
	AND d.[Site] = c.[Site]



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
