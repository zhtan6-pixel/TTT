-- Fabric notebook source

-- METADATA ********************

-- META {
-- META   "kernel_info": {
-- META     "name": "sqldatawarehouse"
-- META   },
-- META   "dependencies": {
-- META     "warehouse": {
-- META       "default_warehouse": "bab79c5a-9e28-4d56-9143-a3a8d74d6c49",
-- META       "known_warehouses": [
-- META         {
-- META           "id": "bab79c5a-9e28-4d56-9143-a3a8d74d6c49",
-- META           "type": "Lakewarehouse"
-- META         }
-- META       ]
-- META     }
-- META   }
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.SalesOrdersCreationReport;

DELETE FROM Reporting.master.SalesOrdersCreationReport;

INSERT INTO Reporting.master.SalesOrdersCreationReport(
    OrderNum,Site,OrderOrigin,CreatedDate,CreatedHour,[DayOfWeek],DayOfWeekOrder,[Week],
    SalesResponsible,SalesTaker,NumOfOrders,NumOfLines,Amount
)

SELECT h.ordernumber AS OrderNum,
h.inventsiteid AS Site,
ISNULL(salesoriginid,'D365') AS OrderOrigin,

CASE WHEN h.inventsiteid='BC' THEN CAST(createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Pacific Standard Time' AS Date)
    WHEN h.inventsiteid='AB' THEN CAST(createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Mountain Standard Time' AS Date)
    WHEN h.inventsiteid='ON' THEN CAST(createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Eastern Standard Time' AS Date) END AS CreatedDate,


CASE WHEN h.inventsiteid='BC' THEN CAST(FORMAT(createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Pacific Standard Time','HH:00') AS VARCHAR(5))
    WHEN h.inventsiteid='AB' THEN CAST(FORMAT(createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Mountain Standard Time','HH:00') AS VARCHAR(5))
    WHEN h.inventsiteid='ON' THEN CAST(FORMAT(createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Eastern Standard Time','HH:00') AS VARCHAR(5)) END AS CreatedHour,



CASE WHEN h.inventsiteid='BC' THEN CAST(FORMAT(createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Pacific Standard Time','ddd') AS VARCHAR(3))
    WHEN h.inventsiteid='AB' THEN CAST(FORMAT(createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Mountain Standard Time','ddd') AS VARCHAR(3))
    WHEN h.inventsiteid='ON' THEN CAST(FORMAT(createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Eastern Standard Time','ddd') AS VARCHAR(3)) END AS DayOfWeek,



CASE WHEN h.inventsiteid='BC' THEN DATEPART(WEEKDAY,createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Pacific Standard Time')
    WHEN h.inventsiteid='AB' THEN DATEPART(WEEKDAY,createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Mountain Standard Time')
    WHEN h.inventsiteid='ON' THEN DATEPART(WEEKDAY,createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Eastern Standard Time') END AS DayOfWeekOrder,



CASE WHEN h.inventsiteid='BC' THEN    
    CONCAT(DATEPART(WEEK,createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Pacific Standard Time'),' (',
    CAST(FORMAT(DATEADD(day,(DATEPART(WEEKDAY,createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Pacific Standard Time')-1)*-1,createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Pacific Standard Time'),'yyyy MMM d') AS VARCHAR(12)),
    ' to ',CAST(FORMAT(DATEADD(day,7-DATEPART(WEEKDAY,createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Pacific Standard Time'),createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Pacific Standard Time'),'MMM d') AS VARCHAR(6)),')') 
    WHEN h.inventsiteid='AB' THEN    
    CONCAT(DATEPART(WEEK,createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Mountain Standard Time'),' (',
    CAST(FORMAT(DATEADD(day,(DATEPART(WEEKDAY,createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Mountain Standard Time')-1)*-1,createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Mountain Standard Time'),'yyyy MMM d') AS VARCHAR(12)),
    ' to ',CAST(FORMAT(DATEADD(day,7-DATEPART(WEEKDAY,createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Mountain Standard Time'),createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Mountain Standard Time'),'MMM d') AS VARCHAR(6)),')') 
    WHEN h.inventsiteid='ON' THEN    
    CONCAT(DATEPART(WEEK,createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Eastern Standard Time'),' (',
    CAST(FORMAT(DATEADD(day,(DATEPART(WEEKDAY,createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Eastern Standard Time')-1)*-1,createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Eastern Standard Time'),'yyyy MMM d') AS VARCHAR(12)),
    ' to ',CAST(FORMAT(DATEADD(day,7-DATEPART(WEEKDAY,createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Eastern Standard Time'),createddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Eastern Standard Time'),'MMM d') AS VARCHAR(6)),')') 
    END AS Week,
    
h.salesresponsible AS SalesResponsible,
h.salestaker AS SalesTaker,
1 AS NumOfOrders,
COUNT(l.linenum) AS NumOfLines,
SUM(l.netamount) AS Amount
--INTO Reporting.master.SalesOrdersCreationReport
FROM LH_CSF_D365_Insights.master.sales_orders_header h
INNER JOIN LH_CSF_D365_Insights.master.sales_orders_line l ON h.ordernumber=l.ordernumber
WHERE h.salestype='Sales order'
GROUP BY h.ordernumber,h.inventsiteid,salesoriginid,createddatetime,salesresponsible,salestaker

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************


INSERT INTO Reporting.master.SalesOrdersCreationReport(
    OrderNum,Site,OrderOrigin,CreatedDate,CreatedHour,[DayOfWeek],DayOfWeekOrder,[Week],
    SalesResponsible,SalesTaker,NumOfOrders,NumOfLines,Amount
)

SELECT DISTINCT '' AS OrderNum,s.Site,OrderOrigin, 
NULL AS CreatedDate,
h.CreatedHour,d.[DayOfWeek],d.DayOfWeekOrder,Week,
SalesResponsible,SalesTaker,
0 AS NumOfOrders,0 AS NumOfLines,0 AS Amount
FROM (SELECT DISTINCT Site,OrderOrigin,SalesResponsible,SalesTaker,Week
FROM Reporting.master.SalesOrdersCreationReport) s
CROSS JOIN (SELECT DISTINCT [DayOfWeek],DayOfWeekOrder
FROM Reporting.master.SalesOrdersCreationReport) d 
CROSS JOIN (SELECT DISTINCT CreatedHour
FROM Reporting.master.SalesOrdersCreationReport) h 
ORDER BY Site,Week,OrderOrigin,DayOfWeekOrder,CreatedHour



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
