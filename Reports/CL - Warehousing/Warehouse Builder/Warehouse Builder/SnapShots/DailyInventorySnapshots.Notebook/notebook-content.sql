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

DROP TABLE IF EXISTS Reporting.snapshots.[DailyInventorySnapshots];

CREATE TABLE Reporting.snapshots.[DailyInventorySnapshots] (
    [UpdatedOn] DATE NOT NULL,
    [Item] CHAR(6) NOT NULL,
    [Site] CHAR(2) NOT NULL,
    [Location] CHAR(6) NOT NULL,
    [Batch] CHAR(12) NOT NULL,
    [Physical Quantity] DECIMAL(18,3) NOT NULL,
    [Physical Amount] DECIMAL(18,3) NOT NULL,
    [Pending Financial Amount] DECIMAL(18,3) NOT NULL,
    [Financial Amount] DECIMAL(18,3) NOT NULL,
    [Adjustment Amount] DECIMAL(18,3) NOT NULL
);

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************

TRUNCATE TABLE Reporting.snapshots.[DailyInventorySnapshots];

DECLARE
    @asofdate DATE = DATEADD(DAY, -1, CAST(GETDATE() AS DATE)),
    @mindatephysical DATE, @rundate DATE, @prevdate DATE;

SELECT 
    @mindatephysical = MIN([datephysical])
FROM LH_CSF_D365_Insights.[master].inventory_transactions
WHERE datephysical <> '1900-01-01';

IF OBJECT_ID('tempdb..#datesToRun') IS NOT NULL DROP TABLE #datesToRun;

SELECT 
    DISTINCT CAST([date] AS DATE) AS [rundate]
INTO #datesToRun
FROM LH_CSF_D365_Insights.[master].calendars
WHERE @mindatephysical <= [date] AND [date] <= @asofdate
ORDER BY [rundate];

SELECT 
    TOP 1 @prevdate = DATEADD(DAY, -1, [rundate])
FROM #datesToRun 
ORDER BY [rundate];

IF @prevdate IS NULL RETURN;

WHILE EXISTS (SELECT 1 FROM #datesToRun)
BEGIN
    SELECT TOP 1 @rundate = [rundate]
    FROM #datesToRun 
    ORDER BY [rundate];

WITH 
PhyTrans AS (
    SELECT
        itemid, inventsiteid, inventlocationid, batchid,
        SUM(CASE
                WHEN [type] = 'Production line' AND @rundate < datefinancial THEN 0
                ELSE [qty]
            END) AS physical_quantity,
        SUM(CASE
                WHEN [type] = 'Production line' AND @rundate < datefinancial THEN 0
                WHEN @rundate < datefinancial THEN costamountphysical
                ELSE 0
            END) AS physical_amount,
        SUM(CASE 
                WHEN [type] = 'Production line' THEN 0
                WHEN datefinancial = '1900-01-01' THEN costamountphysical
                ELSE 0 
            END) AS pending_financial_amount
    FROM LH_CSF_D365_Insights.[master].inventory_transactions
    WHERE 
        datephysical <> '1900-01-01'
        AND datephysical = @rundate
    GROUP BY itemid, inventsiteid, inventlocationid, batchid
),

MovingPhyTrans AS (
    SELECT
        itemid, inventsiteid, inventlocationid, batchid,
        SUM(CASE
                WHEN [type] = 'Production line' AND @rundate < datefinancial THEN 0
                ELSE costamountphysical
            END) AS moving_physical_amount
    FROM LH_CSF_D365_Insights.[master].inventory_transactions
    WHERE 
        datephysical <= @prevdate
        AND datefinancial > @rundate
        AND datephysical <> '1900-01-01'
    GROUP BY itemid, inventsiteid, inventlocationid, batchid
),


FinTrans AS (
    SELECT
        itemid, inventsiteid, inventlocationid, batchid,
        SUM(CASE
                WHEN [type] = 'Production line' AND @rundate < datefinancial THEN costamountposted
                ELSE costamountposted
            END) AS financial_amount
    FROM LH_CSF_D365_Insights.[master].inventory_transactions
    WHERE 
        datefinancial = @rundate
        AND (datephysical <> '1900-01-01' OR datefinancial <> '1900-01-01')
    GROUP BY itemid, inventsiteid, inventlocationid, batchid
),

CostAdj AS (
    SELECT
        t.itemid, t.inventsiteid, t.inventlocationid, t.batchid,
        SUM(CASE
                WHEN [type] = 'Production line' AND @rundate < datefinancial THEN s.costamountadjustment
                ELSE s.costamountadjustment
            END) AS adjustment_amount
    FROM LH_CSF_D365_Insights.[master].inventory_settlement s
    INNER JOIN LH_CSF_D365_Insights.[master].inventory_transactions t 
        ON t.recid = s.inventtransrecid
    WHERE 
        s.principle <> 'Physical value'
        AND s.[posted] = 1 AND s.[cancelled] = 0
        AND s.transdate = @rundate
    GROUP BY t.itemid, t.inventsiteid, t.inventlocationid, t.batchid
    HAVING SUM(s.costamountadjustment) <> 0
),

CombinedCurrent AS (
    SELECT
        COALESCE(p.itemid, m.itemid, f.itemid, a.itemid) AS itemid,
        COALESCE(p.inventsiteid, m.inventsiteid, f.inventsiteid, a.inventsiteid) AS inventsiteid,
        COALESCE(p.inventlocationid, m.inventlocationid, f.inventlocationid, a.inventlocationid) AS inventlocationid,
        COALESCE(p.batchid, m.batchid, f.batchid, a.batchid) AS batchid,
        ISNULL(p.physical_quantity, 0) AS physical_quantity,
        ISNULL(p.physical_amount, 0) + ISNULL(m.moving_physical_amount, 0) AS physical_amount,
        ISNULL(p.pending_financial_amount, 0) AS pending_financial_amount,
        ISNULL(f.financial_amount, 0) AS financial_amount,
        ISNULL(a.adjustment_amount, 0) AS adjustment_amount
    FROM PhyTrans p
    FULL OUTER JOIN MovingPhyTrans m 
        ON p.itemid = m.itemid 
        AND p.inventsiteid = m.inventsiteid 
        AND p.inventlocationid = m.inventlocationid
        AND p.batchid = m.batchid
    FULL OUTER JOIN FinTrans f 
        ON COALESCE(p.itemid, m.itemid) = f.itemid 
        AND COALESCE(p.inventsiteid, m.inventsiteid) = f.inventsiteid 
        AND COALESCE(p.inventlocationid, m.inventlocationid) = f.inventlocationid
        AND COALESCE(p.batchid, m.batchid) = f.batchid
    FULL OUTER JOIN CostAdj a 
        ON COALESCE(p.itemid, m.itemid, f.itemid) = a.itemid 
        AND COALESCE(p.inventsiteid, m.inventsiteid, f.inventsiteid) = a.inventsiteid 
        AND COALESCE(p.inventlocationid, m.inventlocationid, f.inventlocationid) = a.inventlocationid
        AND COALESCE(p.batchid, m.batchid, f.batchid) = a.batchid
),

PrevSnapshot AS (
    SELECT
        [Item], [Site], [Location], [Batch],
        [Physical Quantity], [Physical Amount],
        [Pending Financial Amount],
        [Financial Amount], [Adjustment Amount]
    FROM Reporting.snapshots.[DailyInventorySnapshots]
    WHERE [UpdatedOn] = @prevdate
),

FinalCalc AS (
    SELECT
        COALESCE(c.itemid, p.[Item]) AS [Item],
        COALESCE(c.inventsiteid, p.[Site]) AS [Site],
        COALESCE(c.inventlocationid, p.[Location]) AS [Location],
        COALESCE(c.batchid, p.[Batch]) AS [Batch],
        ISNULL(p.[Physical Quantity], 0) + ISNULL(c.physical_quantity, 0) AS [Physical Quantity],
        ISNULL(c.physical_amount, 0) AS [Physical Amount],
        ISNULL(p.[Pending Financial Amount], 0) + ISNULL(c.pending_financial_amount, 0) AS [Pending Financial Amount],
        ISNULL(p.[Financial Amount], 0) + ISNULL(c.financial_amount, 0) AS [Financial Amount],
        ISNULL(p.[Adjustment Amount], 0) + ISNULL(c.adjustment_amount, 0) AS [Adjustment Amount]
    FROM CombinedCurrent c
    FULL OUTER JOIN PrevSnapshot p
        ON c.itemid = p.[Item]
        AND c.inventsiteid = p.[Site]
        AND c.inventlocationid = p.[Location]
        AND c.batchid = p.[Batch]
    WHERE COALESCE(c.itemid, p.[Item]) IS NOT NULL
),

InvBalance AS (
    SELECT
        @rundate AS [UpdatedOn],
        [Item], [Site], [Location], [Batch],
        [Physical Quantity], [Physical Amount],
        [Pending Financial Amount],
        [Financial Amount], [Adjustment Amount]
    FROM FinalCalc f
    WHERE EXISTS (
            SELECT 1
            FROM [LH_CSF_D365_Insights].[master].products pr
            WHERE f.[Item] = pr.itemnumber
            AND pr.itemgroupname <> 'Service Fee'
        ) 
    AND [Site] IS NOT NULL
    AND (
            ([Location] IS NOT NULL AND [Batch] IS NOT NULL)  
            OR (
            [Physical Quantity] <> 0
            OR [Physical Amount] <> 0
            OR [Pending Financial Amount] <> 0
            OR [Financial Amount] <> 0
            OR [Adjustment Amount] <> 0
            )
        )
)

INSERT INTO Reporting.snapshots.[DailyInventorySnapshots]
SELECT
    [UpdatedOn], [Item], [Site], 
    (CASE
        WHEN [Location] IS NULL THEN 'WAIC'
        ELSE [Location]
    END) AS [Location], 
    (CASE
        WHEN [Location] IS NULL THEN 'WAIC'
        ELSE [Batch]
    END) AS [Batch],
    [Physical Quantity], [Physical Amount], 
    [Pending Financial Amount], 
    [Financial Amount], [Adjustment Amount]
FROM InvBalance;

SET @prevdate = @rundate;

DELETE FROM #datesToRun WHERE [rundate] = @rundate;
END;


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************

DECLARE
    @asofdate DATE = DATEADD(DAY, -1, CAST(GETDATE() AS DATE)),
    @rundate DATE, @prevdate DATE,
    @curr_periodstart DATE, @curr_periodend DATE,
    @prev_periodstart DATE, @prev_periodend DATE,
    @anchor DATE, @rebuildFrom DATE;

SELECT
    @curr_periodstart = startdate,
    @curr_periodend = enddate,
    @prev_periodstart = DATEADD(DAY, -28, startdate),
    @prev_periodend = DATEADD(DAY, -28, enddate)
FROM LH_CSF_D365_Insights.[master].fiscal_period
WHERE @asofdate BETWEEN startdate AND enddate;

SET @anchor = DATEADD(DAY, 3, @prev_periodend);


SET @rebuildFrom = CASE
    WHEN @asofdate <= @anchor THEN @prev_periodstart
    ELSE @curr_periodstart
END;


DELETE FROM Reporting.snapshots.[DailyInventorySnapshots]
WHERE [UpdatedOn] BETWEEN @rebuildFrom AND @asofdate;

IF OBJECT_ID('tempdb..#RebuildDaily') IS NOT NULL DROP TABLE #RebuildDaily;

SELECT DISTINCT CAST([date] AS DATE) AS rundate
INTO #RebuildDaily
FROM LH_CSF_D365_Insights.[master].calendars
WHERE @rebuildFrom <= [date]
  AND [date] <= @asofdate;

SELECT TOP 1 @prevdate = DATEADD(DAY, -1, rundate)
FROM #RebuildDaily 
ORDER BY rundate;

IF @prevdate IS NULL RETURN;

WHILE EXISTS (SELECT 1 FROM #RebuildDaily)
BEGIN
    SELECT TOP 1 @rundate = rundate
    FROM #RebuildDaily
    ORDER BY rundate;

WITH
PhyTrans AS (
    SELECT
        itemid, inventsiteid, inventlocationid, batchid,
        SUM(CASE
                WHEN [type] = 'Production line' AND @rundate < datefinancial THEN 0
                ELSE [qty]
            END) AS physical_quantity,
        SUM(CASE
                WHEN [type] = 'Production line' AND @rundate < datefinancial THEN 0
                WHEN @rundate < datefinancial THEN costamountphysical
                ELSE 0
            END) AS physical_amount,
        SUM(CASE 
                WHEN [type] = 'Production line' THEN 0
                WHEN datefinancial = '1900-01-01' THEN costamountphysical
                ELSE 0 
            END) AS pending_financial_amount
    FROM LH_CSF_D365_Insights.[master].inventory_transactions
    WHERE 
        datephysical <> '1900-01-01'
        AND datephysical = @rundate
    GROUP BY itemid, inventsiteid, inventlocationid, batchid
),

MovingPhyTrans AS (
    SELECT
        itemid, inventsiteid, inventlocationid, batchid,
        SUM(CASE
                WHEN [type] = 'Production line' AND @rundate < datefinancial THEN 0
                ELSE costamountphysical
            END) AS moving_physical_amount
    FROM LH_CSF_D365_Insights.[master].inventory_transactions
    WHERE 
        datephysical <= @prevdate
        AND datefinancial > @rundate
        AND datephysical <> '1900-01-01'
    GROUP BY itemid, inventsiteid, inventlocationid, batchid
),


FinTrans AS (
    SELECT
        itemid, inventsiteid, inventlocationid, batchid,
        SUM(CASE
                WHEN [type] = 'Production line' AND @rundate < datefinancial THEN costamountposted
                ELSE costamountposted
            END) AS financial_amount
    FROM LH_CSF_D365_Insights.[master].inventory_transactions
    WHERE 
        datefinancial = @rundate
        AND (datephysical <> '1900-01-01' OR datefinancial <> '1900-01-01')
    GROUP BY itemid, inventsiteid, inventlocationid, batchid
),

CostAdj AS (
    SELECT
        t.itemid, t.inventsiteid, t.inventlocationid, t.batchid,
        SUM(CASE
                WHEN [type] = 'Production line' AND @rundate < datefinancial THEN s.costamountadjustment
                ELSE s.costamountadjustment
            END) AS adjustment_amount
    FROM LH_CSF_D365_Insights.[master].inventory_settlement s
    INNER JOIN LH_CSF_D365_Insights.[master].inventory_transactions t 
        ON t.recid = s.inventtransrecid
    WHERE 
        s.principle <> 'Physical value'
        AND s.[posted] = 1 AND s.[cancelled] = 0
        AND s.transdate = @rundate
    GROUP BY t.itemid, t.inventsiteid, t.inventlocationid, t.batchid
    HAVING SUM(s.costamountadjustment) <> 0
),

CombinedCurrent AS (
    SELECT
        COALESCE(p.itemid, m.itemid, f.itemid, a.itemid) AS itemid,
        COALESCE(p.inventsiteid, m.inventsiteid, f.inventsiteid, a.inventsiteid) AS inventsiteid,
        COALESCE(p.inventlocationid, m.inventlocationid, f.inventlocationid, a.inventlocationid) AS inventlocationid,
        COALESCE(p.batchid, m.batchid, f.batchid, a.batchid) AS batchid,
        ISNULL(p.physical_quantity, 0) AS physical_quantity,
        ISNULL(p.physical_amount, 0) + ISNULL(m.moving_physical_amount, 0) AS physical_amount,
        ISNULL(p.pending_financial_amount, 0) AS pending_financial_amount,
        ISNULL(f.financial_amount, 0) AS financial_amount,
        ISNULL(a.adjustment_amount, 0) AS adjustment_amount
    FROM PhyTrans p
    FULL OUTER JOIN MovingPhyTrans m 
        ON p.itemid = m.itemid 
        AND p.inventsiteid = m.inventsiteid 
        AND p.inventlocationid = m.inventlocationid
        AND p.batchid = m.batchid
    FULL OUTER JOIN FinTrans f 
        ON COALESCE(p.itemid, m.itemid) = f.itemid 
        AND COALESCE(p.inventsiteid, m.inventsiteid) = f.inventsiteid 
        AND COALESCE(p.inventlocationid, m.inventlocationid) = f.inventlocationid
        AND COALESCE(p.batchid, m.batchid) = f.batchid
    FULL OUTER JOIN CostAdj a 
        ON COALESCE(p.itemid, m.itemid, f.itemid) = a.itemid 
        AND COALESCE(p.inventsiteid, m.inventsiteid, f.inventsiteid) = a.inventsiteid 
        AND COALESCE(p.inventlocationid, m.inventlocationid, f.inventlocationid) = a.inventlocationid
        AND COALESCE(p.batchid, m.batchid, f.batchid) = a.batchid
),

PrevSnapshot AS (
    SELECT
        [Item], [Site], [Location], [Batch],
        [Physical Quantity], [Physical Amount],
        [Pending Financial Amount],
        [Financial Amount], [Adjustment Amount]
    FROM Reporting.snapshots.[DailyInventorySnapshots]
    WHERE [UpdatedOn] = @prevdate
),

FinalCalc AS (
    SELECT
        COALESCE(c.itemid, p.[Item]) AS [Item],
        COALESCE(c.inventsiteid, p.[Site]) AS [Site],
        COALESCE(c.inventlocationid, p.[Location]) AS [Location],
        COALESCE(c.batchid, p.[Batch]) AS [Batch],
        ISNULL(p.[Physical Quantity], 0) + ISNULL(c.physical_quantity, 0) AS [Physical Quantity],
        ISNULL(c.physical_amount, 0) AS [Physical Amount],
        ISNULL(p.[Pending Financial Amount], 0) + ISNULL(c.pending_financial_amount, 0) AS [Pending Financial Amount],
        ISNULL(p.[Financial Amount], 0) + ISNULL(c.financial_amount, 0) AS [Financial Amount],
        ISNULL(p.[Adjustment Amount], 0) + ISNULL(c.adjustment_amount, 0) AS [Adjustment Amount]
    FROM CombinedCurrent c
    FULL OUTER JOIN PrevSnapshot p
        ON c.itemid = p.[Item]
        AND c.inventsiteid = p.[Site]
        AND c.inventlocationid = p.[Location]
        AND c.batchid = p.[Batch]
    WHERE COALESCE(c.itemid, p.[Item]) IS NOT NULL
),

InvBalance AS (
    SELECT
        @rundate AS [UpdatedOn],
        [Item], [Site], [Location], [Batch],
        [Physical Quantity], [Physical Amount],
        [Pending Financial Amount],
        [Financial Amount], [Adjustment Amount]
    FROM FinalCalc f
    WHERE EXISTS (
            SELECT 1
            FROM [LH_CSF_D365_Insights].[master].products pr
            WHERE f.[Item] = pr.itemnumber
            AND pr.itemgroupname <> 'Service Fee'
        ) 
    AND [Site] IS NOT NULL
    AND (
            ([Location] IS NOT NULL AND [Batch] IS NOT NULL)  
            OR (
            [Physical Quantity] <> 0
            OR [Physical Amount] <> 0
            OR [Pending Financial Amount] <> 0
            OR [Financial Amount] <> 0
            OR [Adjustment Amount] <> 0
            )
        )
)

INSERT INTO Reporting.snapshots.[DailyInventorySnapshots]
SELECT
    [UpdatedOn], [Item], [Site], 
    (CASE
        WHEN [Location] IS NULL THEN 'WAIC'
        ELSE [Location]
    END) AS [Location], 
    (CASE
        WHEN [Location] IS NULL THEN 'WAIC'
        ELSE [Batch]
    END) AS [Batch],
    [Physical Quantity], [Physical Amount], 
    [Pending Financial Amount], 
    [Financial Amount], [Adjustment Amount]
FROM InvBalance;
SET @prevdate = @rundate;

DELETE FROM #RebuildDaily WHERE rundate = @rundate;
END;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }
