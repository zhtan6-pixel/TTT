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

--DROP TABLE IF EXISTS Reporting.datamart.AvgUnitCostAudit;

TRUNCATE TABLE Reporting.datamart.AvgUnitCostAudit;

DECLARE 
    @asofdate DATE, 
    @curr_periodstart DATE, @curr_periodend DATE,
    @prev_periodstart DATE, @prev_periodend DATE

SET @asofdate = (SELECT MAX([UpdatedOn]) FROM Reporting.snapshots.[DailyInventorySnapshots])

SELECT
    @curr_periodstart = fp.startdate,
    @curr_periodend = fp.enddate,
    @prev_periodstart = DATEADD(DAY, -28, fp.startdate),
    @prev_periodend = DATEADD(DAY, -28, fp.enddate)
FROM LH_CSF_D365_Insights.[master].fiscal_period fp
WHERE @asofdate BETWEEN fp.startdate AND fp.enddate;

 
 
WITH
 
Base AS (
SELECT 
    (CASE WHEN  @prev_periodend = [UpdatedOn] THEN 1 ELSE 0 END) AS [Flag],
    [UpdatedOn], 
    RTRIM([Site]) AS [Site], RTRIM([Item]) AS [Item],  
    SUM(CASE 
        WHEN [Physical Quantity] = 0 THEN 0 
        WHEN iscwproduct = 1 THEN [Physical Quantity]
        ELSE ([Physical Quantity]/ISNULL([factor], 1)) 
    END) AS [Physical Inventory],
    SUM([Physical Amount] + [Pending Financial Amount] + [Financial Amount] + [Adjustment Amount]) AS [Stock Value]
FROM Reporting.snapshots.[DailyInventorySnapshots]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] Items
    ON [Item] = Items.[itemnumber]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom
    ON [Item] = uom.[itemid]
	AND Items.[inventoryunit] = uom.[tounit]
    AND uom.[fromunit] = RIGHT(Items.[uomseqgroupid],2)
WHERE 
    @prev_periodend = [UpdatedOn] OR [UpdatedOn] = @asofdate 
    AND itemgroupname  <> 'Service Fee'
GROUP BY [UpdatedOn], [Site], [Item]
),

SalesInvoice AS (
SELECT 
    [Site], [Item], [Reference], [Unit Cost] AS [LastestInvoice Record]
FROM (
    SELECT
        [Site], [Item], [Order Num], [Invoice Num], [Unit Cost], [Invoice Date],
        CONCAT( CONVERT(VARCHAR(10), [Invoice Date], 23), ' - ', [Order Num], ' - ', [Invoice Num]) AS [Reference],
        ROW_NUMBER() OVER (PARTITION BY [Site], [Item] ORDER BY [Invoice Date] DESC, [Invoice Num] DESC) AS rn
    FROM Reporting.snapshots.SalesInvoiceCostDetails
    WHERE [Sales Type] = 'Sales order'
    ) src
WHERE rn = 1
),
 
AvgUnitCost AS (
SELECT
    [Flag], [UpdatedOn], [Site], [Item],
    (CASE 
        WHEN [Stock Value] = 0 OR [Physical Inventory] = 0 THEN 0 ELSE
        CAST([Stock Value]/[Physical Inventory] AS DECIMAL(19,3)) 
    END) AS [Avg UnitCost]
FROM Base
WHERE [Physical Inventory] <> 0
),

Dataset AS (
SELECT
    [Flag], [UpdatedOn], [Site], 
    [Item], [Avg UnitCost] AS [AsOfDate Record],
    LAG([Avg UnitCost]) OVER (PARTITION BY [Site], [Item] ORDER BY [UpdatedOn]) AS [PrevMonthEnd Record]
FROM AvgUnitCost

)

INSERT INTO Reporting.datamart.AvgUnitCostAudit
SELECT
    [UpdatedOn], d.[Site], d.[Item],
    (CASE 
		WHEN [searchname] IS NOT NULL 
			THEN d.[Item] + ' / ' + [searchname] + ' - ' + [name]
		ELSE d.[Item] + ' - ' + [name]
	END) AS [ItemInfo],
    COALESCE([PrevMonthEnd Record], 0) AS [PrevMonthEnd Record],
    COALESCE([AsOfDate Record], 0) AS [AsOfDate Record],
    COALESCE([LastestInvoice Record], 0) AS [LastestInvoice Record], [Reference]
--INTO Reporting.datamart.AvgUnitCostAudit
FROM Dataset d
LEFT JOIN SalesInvoice s
    ON d.[Site] = s.[Site]
    AND d.[Item] = s.[Item]
LEFT JOIN [LH_CSF_D365_Insights].[master].products 
    ON d.Item = itemnumber
WHERE Flag = 0

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }
