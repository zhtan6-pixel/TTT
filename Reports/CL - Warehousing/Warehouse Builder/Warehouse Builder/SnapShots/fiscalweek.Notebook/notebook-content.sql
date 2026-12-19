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
    @curryear CHAR(4);

SELECT 
    @curryear = fiscalyear
FROM [LH_CSF_D365_Insights].[master].fiscal_period
WHERE @asofdate BETWEEN startdate AND enddate;

WITH 

Base AS (
    SELECT
        fiscalyear, fiscalmonth, [quarter], startdate, enddate,
        (DATEDIFF(DAY, startdate, enddate) + 1) / 7 AS weekum
    FROM [LH_CSF_D365_Insights].[master].fiscal_period
    WHERE @curryear = fiscalyear
     
),

WeekOffsets AS (
    SELECT n
    FROM (VALUES (0),(1),(2),(3),(4)) v(n)
),

Weeks AS (
    SELECT
        b.fiscalyear AS FYEAR,
        b.fiscalmonth AS FPERIOD,
        b.[quarter] AS FQUARTER,
        DATEADD(DAY, wo.n * 7, b.startdate) AS WEEKSTART,
        DATEADD(DAY, wo.n * 7 + 6, b.startdate) AS WEEKEND
    FROM Base b
    CROSS APPLY WeekOffsets wo
    WHERE wo.n < b.weekum 
),

Final AS (
    SELECT
        FYEAR, FPERIOD, FQUARTER, CAST(WEEKSTART AS DATE) AS WEEKSTART, CAST(WEEKEND AS DATE) AS WEEKEND,
        ROW_NUMBER() OVER (PARTITION BY FYEAR, FPERIOD ORDER BY WEEKSTART) AS PERIODWEEK,
        DENSE_RANK() OVER (PARTITION BY FYEAR ORDER BY WEEKSTART) AS FWEEK
    FROM Weeks
)

INSERT INTO Reporting.snapshots.fiscalweek
SELECT
    FYEAR, FPERIOD, FWEEK, PERIODWEEK,
    FQUARTER, WEEKSTART, WEEKEND,
    (CASE
        WHEN PERIODWEEK = MAX(PERIODWEEK)
             OVER (PARTITION BY FYEAR, FPERIOD)
        THEN 1 ELSE 0
    END) AS PERIODEND
FROM Final f
WHERE NOT EXISTS (
    SELECT 1
    FROM Reporting.snapshots.fiscalweek t
    WHERE t.FYEAR = f.FYEAR
  )


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
