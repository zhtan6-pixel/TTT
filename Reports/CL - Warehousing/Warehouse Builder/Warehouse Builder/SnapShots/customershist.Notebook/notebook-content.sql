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

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
	@year CHAR(4), @period CHAR(2), @week CHAR(2)

SELECT
	@year = [FYEAR],
	@period = RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2)
FROM Reporting.snapshots.fiscalweek
WHERE @asofdate BETWEEN [WEEKSTART] AND [WEEKEND];


WITH 

Manager AS (
SELECT		
	[Customer Account], [Manager]
FROM Reporting.datamart.CustManagers
WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
),

CustBase AS (
SELECT 
	[inventsiteid], [accountnum], [searchname], 
	[custname], [invoiceaccount], [businessunit], 
	[department], [industry], [types], [market], 
	[banner], [segmentid], [subsegment], [lineofbusiness], 
	[itemgroup], [salesdistrictid], [salesdistrict],
	(CASE 
		WHEN CHARINDEX(' ', [employeeresponsible]) <> 0 
			THEN LEFT([employeeresponsible], 1) + 
				 LOWER(SUBSTRING([employeeresponsible], 2, CHARINDEX(' ', [employeeresponsible]) - 1)) + 
				 SUBSTRING([employeeresponsible], CHARINDEX(' ', [employeeresponsible]) + 1, 1) + 
				 LOWER(SUBSTRING([employeeresponsible], CHARINDEX(' ', [employeeresponsible]) + 2, LEN([employeeresponsible])))
		ELSE LEFT([employeeresponsible], 1) + LOWER(SUBSTRING([employeeresponsible], 2, LEN([employeeresponsible])))
	END) AS [employeeresponsible],
	CAST([customersince] AS DATE) AS [customersince]
FROM [LH_CSF_D365_Insights].[master].customers
LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension 
	ON [defaultdimension] = [dimensionid]
WHERE 
	[employeeresponsible] IS NOT NULL
),



Dataset AS (
SELECT
	@year + @period AS [yearperiod],	
	[inventsiteid] AS [inventsiteid],
	[accountnum] AS [accountnum],
	[searchname] AS [searchname],
	[custname] AS [custname],
	[invoiceaccount] AS [Invoice Account],
	(CASE	
		WHEN [employeeresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco'
		WHEN [employeeresponsible] LIKE 'Natalie%' THEN 'Natalie Choi'
		ELSE [employeeresponsible]
	END) AS [employeeresponsible]
FROM CustBase 
)


INSERT INTO Reporting.snapshots.customershist
SELECT 
	t.[yearperiod],	t.[accountnum], t.[searchname], 
	t.[custname], t.[employeeresponsible]
FROM Dataset t
WHERE NOT EXISTS (
	SELECT 1
	FROM Reporting.snapshots.customershist s
	WHERE 
		t.[yearperiod] = s.[yearperiod]
		AND t.[accountnum] = s.[accountnum]
)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }
