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

CREATE TABLE Reporting.snapshots.products_order_setting_hist
(
    yearperiod      CHAR(6)         NOT NULL,
    itemnumber      VARCHAR(8000)   NULL,
    site            VARCHAR(8000)   NULL,
    [rank]          BIGINT          NULL,
    purchasestopped BIGINT          NULL,
    bottomprice     DECIMAL(18,4)   NULL,
    replenisher     VARCHAR(8000)   NULL,
    recid           BIGINT          NULL,
    modifiedon      DATETIME2(6)       NULL,
    snapshotdate    DATETIME2(6)       NOT NULL
);
GO

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year CHAR(4),
    @period CHAR(2);

SELECT
    @year = fiscalyear,
    @period = RIGHT('0' + CAST(fiscalmonth AS VARCHAR(2)), 2)
FROM Reporting.master.FiscalWeek
WHERE @asofdate BETWEEN startdate AND enddate;

INSERT INTO Reporting.snapshots.products_order_setting_hist
(
    yearperiod,
    itemnumber,
    site,
    [rank],
    purchasestopped,
    bottomprice,
    replenisher,
    recid,
    modifiedon,
    snapshotdate
)
SELECT
    @year + @period,
    p.itemnumber,
    p.site,
    p.[rank],
    p.purchasestopped,
    p.bottomprice,
    p.replenisher,
    p.recid,
    p.modifiedon,
    GETDATE()
FROM LH_CSF_D365_Insights.master.products_order_setting p
WHERE NOT EXISTS
(
    SELECT 1
    FROM Reporting.snapshots.products_order_setting_hist h
    WHERE h.yearperiod = @year + @period
      AND h.recid = p.recid
);



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
