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

INSERT INTO Reporting.datamart.Salespersons
SELECT
    w.personnelnumber AS ID,
    w.[name] AS Salesperson,
    w.[status] AS [Status],
    LOWER(
        LEFT(w.[name], CHARINDEX(' ', w.[name]) - 1)
        + '.' +
        SUBSTRING(w.[name], CHARINDEX(' ', w.[name]) + 1, LEN(w.[name]))
        + '@thlfoods.com'
    ) AS Email
FROM [LH_CSF_D365_Insights].[master].workers w
WHERE w.title = 'Sales Representative'
  AND CHARINDEX(' ', w.[name]) > 0
  AND w.personnelnumber!='000234' 
  AND CAST(GETDATE() AS DATE) <= w.validfrom
  AND NOT EXISTS (
        SELECT 1
        FROM Reporting.datamart.Salespersons t
        WHERE t.ID = w.personnelnumber
  )


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- CELL ********************

INSERT INTO Reporting.datamart.SalesManagers
SELECT
    w.[name] AS [Sales Manager],
    NULL AS Team, NULL AS [Division]
FROM [LH_CSF_D365_Insights].[master].workers w
WHERE w.title = 'Sales Manager'
  AND CAST(GETDATE() AS DATE) <= w.validfrom
  AND NOT EXISTS (
        SELECT 1
        FROM Reporting.datamart.SalesManagers t
        WHERE t.[Sales Manager] = w.[name]
  )


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

INSERT INTO Reporting.datamart.SalesTeams
SELECT
    CONCAT(w.personnelnumber, '-', Team) AS DepartmentKey, 
    w.[salesmanager] AS [Sales Manager],
    w.[name] AS Salesperson
FROM [LH_CSF_D365_Insights].[master].workers w
LEFT JOIN [Reporting].datamart.SalesManagers m
    ON [salesmanager] = [Sales Manager]
WHERE w.title = 'Sales Representative'
  AND CHARINDEX(' ', w.[name]) > 0
  AND CAST(GETDATE() AS DATE) <= w.validfrom
  AND NOT EXISTS (
        SELECT 1
        FROM Reporting.datamart.SalesTeams t
        WHERE t.DepartmentKey = CONCAT(w.personnelnumber, '-', Team)
  )


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
