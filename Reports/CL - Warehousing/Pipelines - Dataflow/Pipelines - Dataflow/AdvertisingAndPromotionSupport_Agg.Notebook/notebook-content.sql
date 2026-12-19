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
-- META         }
-- META       ]
-- META     }
-- META   }
-- META }

-- CELL ********************

DROP TABLE IF EXISTS datamart.AdvertisingAndPromotionSupport_Agg;

CREATE TABLE datamart.AdvertisingAndPromotionSupport_Agg AS
SELECT
    Salesperson,
    Period,
    CONCAT(Salesperson, '|', CAST(Period AS VARCHAR(2))) AS SalespersonPeriodKey,
    SUM(Amount) AS AP_Support
FROM Reporting.datamart.AdvertisingAndPromotionSupportBySalespersons
GROUP BY
    Salesperson,
    Period;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
