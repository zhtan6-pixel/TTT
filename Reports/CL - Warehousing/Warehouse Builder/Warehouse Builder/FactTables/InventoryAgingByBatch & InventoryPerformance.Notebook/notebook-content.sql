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

--DROP TABLE IF EXISTS Reporting.datamart.[InventoryAgingByBatch]

TRUNCATE TABLE Reporting.datamart.[InventoryAgingByBatch];

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearperiod CHAR(6), 
    @year CHAR(4), @period SMALLINT, @week SMALLINT,
    @range SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)


SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
	@week = [PERIODWEEK],
	@yearperiod = [FYEAR] + RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2)
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND];


WITH 
FISCALWEEK AS (
SELECT 
	[WEEKSTART], [WEEKEND],
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [Key]
FROM (
		SELECT
			*, MAX(CASE WHEN [currprd] = 1 THEN [seq] END) OVER () AS [anchor]
		FROM (
				SELECT
					*,
					(CASE WHEN [FPERIOD] = @period AND [FYEAR] = @year THEN 1 ELSE 0 END) AS [currprd],
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FPERIOD]) AS [seq]
				FROM Reporting.snapshots.fiscalweek
		) sr1 
	)sr2
WHERE [seq] BETWEEN [anchor] - 1 AND [anchor]

),

InvAvgCost AS (
SELECT
    [Key], [Site], [Item],
    (CASE WHEN [Physical Inventory] = 0 THEN 0 ELSE [Stock Value]/[Physical Inventory] END) AS [Avg Unit Cost]
FROM (
    SELECT 
        [Key], RTRIM([Site]) AS [Site], RTRIM([Item]) AS [Item],  
        (CASE WHEN SUM([Physical Quantity]) = 0 THEN 0 ELSE SUM([Physical Quantity]/ISNULL([factor], 1)) END) AS [Physical Inventory],
        SUM([Physical Amount] + [Pending Financial Amount] + [Financial Amount] + [Adjustment Amount]) AS [Stock Value]
    FROM Reporting.snapshots.DailyInventorySnapshots
    INNER JOIN FISCALWEEK
        ON [UpdatedOn] = [WEEKEND]
    LEFT JOIN [LH_CSF_D365_Insights].[master].[products] Items
        ON [Item] = Items.[itemnumber]
    LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom
        ON [Item] = uom.[itemid]
	    AND Items.[inventoryunit] = uom.[tounit]
        AND uom.[fromunit] = RIGHT(Items.[uomseqgroupid],2)
    WHERE itemgroupname  <> 'Service Fee'
    GROUP BY [Key], [Site], [Item]
    )src
),

InvQty AS (
SELECT 
    [Key], RTRIM([Site]) AS [Site], RTRIM([Location]) AS [Location], 
    RTRIM([Batch]) AS [Batch], RTRIM([Item]) AS [Item],
    SUM( [Physical Quantity] / ISNULL([factor], 1) ) AS [Inventory Quantity] 
FROM Reporting.snapshots.DailyInventorySnapshots
INNER JOIN FISCALWEEK
    ON [UpdatedOn] = [WEEKEND]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] Items
    ON [Item] = Items.[itemnumber]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom
    ON [Item] = uom.[itemid]
	AND Items.[inventoryunit] = uom.[tounit]
    AND uom.[fromunit] = RIGHT(Items.[uomseqgroupid],2)
WHERE itemgroupname  <> 'Service Fee'
GROUP BY 
    [Key], [Site], [Location], [Batch], [Item]
),


ItemBatch AS (
SELECT
	[batchid], [itemid], 
	CAST([expdate] AS DATE) AS [expdate],
    DATEDIFF( DAY, CAST(GETDATE() AS DATE), [expdate]) AS [daystoexp]
FROM [LH_CSF_D365_Insights].[master].inventory_batches
WHERE dispositioncode = 'Available'
)

INSERT INTO Reporting.datamart.[InventoryAgingByBatch]
SELECT
    q.[Key], q.[Site], q.[Location], 
    q.[Item], q.[Batch], [Inventory Quantity],
    [Inventory Quantity]*ISNULL([Avg Unit Cost], 0) AS [Inventory Value],
    [expdate] AS [Expired Date], [daystoexp] AS [DaysToExpired], 
    (CASE
        WHEN [daystoexp] < -180 THEN '1/ Expired over 180'
        WHEN [daystoexp] BETWEEN -180 AND -91 THEN '2/ Expired 91-180'
        WHEN [daystoexp] BETWEEN -90  AND -31 THEN '3/ Expired 31-90 days'
        WHEN [daystoexp] BETWEEN -30  AND -1 THEN '4/ Expired in 30 days'
        WHEN [daystoexp] BETWEEN 0 AND 30 THEN '5/ Expires in 30 days'
        WHEN [daystoexp] BETWEEN 31 AND 90 THEN '7/ Expires 31-90 days'
        WHEN [daystoexp] BETWEEN 91 AND 180 THEN '8/ Expires 91-180 days'
        WHEN [daystoexp] > 180 THEN '9/ More than 180 days'
        ELSE 'Unknown'
    END) AS Bucket
--INTO Reporting.datamart.[InventoryAgingByBatch]
FROM InvQty q
LEFT JOIN InvAvgCost c
    ON q.[Key] = c.[Key]
    AND q.[Site] = c.[Site]
    AND q.[Item] = c.[Item]
LEFT JOIN ItemBatch b
    ON q.[Item] = b.[itemid]
    AND q.[Batch] = b.[batchid]

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.InventoryPerformance;


TRUNCATE TABLE Reporting.datamart.InventoryPerformance;

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearperiod CHAR(6), 
    @year CHAR(4), @period SMALLINT, @week SMALLINT,
    @range SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)


SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
	@week = [PERIODWEEK],
	@yearperiod = [FYEAR] + RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2)
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND];


WITH 
FISCALWEEK AS (
SELECT 
	[WEEKSTART], [WEEKEND],
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [Key]
FROM (
		SELECT
			*, MAX(CASE WHEN [currprd] = 1 THEN [seq] END) OVER () AS [anchor]
		FROM (
				SELECT
					*,
					(CASE WHEN [FPERIOD] = @period AND [FYEAR] = @year THEN 1 ELSE 0 END) AS [currprd],
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FPERIOD]) AS [seq]
				FROM Reporting.snapshots.fiscalweek
		) sr1 
	)sr2
WHERE [seq] BETWEEN [anchor] - 1 AND [anchor]
),

POReceived AS (
SELECT DISTINCT 
	purchnum, itemid
FROM (
	SELECT DISTINCT transrefid AS purchnum, itemid		
	FROM LH_CSF_D365_Insights.[master].goods_in_transit_orders g 			
	WHERE [status] = 'Received'			
			
	UNION ALL			
			
	SELECT DISTINCT h.ordernumber AS purchnum, l.itemid
	FROM [LH_CSF_D365_Insights].[master].purchase_orders_header h		
	INNER JOIN [LH_CSF_D365_Insights].[master].purchase_orders_line l 			
		ON h.ordernumber = l.ordernumber AND l.itemid IS NOT NULL		
		AND h.[approvalstatus] IN ('Confirmed', 'Approved')	
		AND h.[purchstatus] IN ('Received', 'Invoiced')
	LEFT JOIN [LH_CSF_D365_Insights].[master].goods_in_transit_orders g
		ON transrefid = l.ordernumber
		AND l.itemid = g.itemid
	WHERE transrefid IS NULL
	)sr
),

Inv AS (
SELECT DISTINCT
	[Key], [salesorder]
FROM [LH_CSF_D365_Insights].[master].customer_invoice_line Line
INNER JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header Header
    ON Header.[ordernumber] = Line.[salesorder]
	AND ([salestype] = 'Sales order' OR [salestype] = 'Returned order')
INNER JOIN FISCALWEEK
    ON Line.[invoicedate] BETWEEN [WEEKSTART] AND [WEEKEND]
),


QtyOrdered AS (

SELECT
	[Key], l.[itemid] AS [Item], 
    l.[inventsiteid] AS [Site], l.[inventlocationid] AS [Location],
	SUM(CASE 
			WHEN [iscwproduct] = 1 THEN [cwqty]
			ELSE [salesqty] / NULLIF(ISNULL([factor], 1), 0)
		END) AS [Qty Ordered]
FROM [LH_CSF_D365_Insights].[master].[sales_orders_line] l
INNER JOIN [LH_CSF_D365_Insights].[master].[sales_orders_header] h
    ON l.[ordernumber] = h.[ordernumber]
	AND (h.[salestype] = 'Sales order' OR h.[salestype] = 'Returned order')
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i
    ON l.[itemid] = i.[itemnumber]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom
    ON l.[itemid] = uom.[itemid]
	AND l.[salesunit] = uom.[tounit]
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)
INNER JOIN (
	SELECT DISTINCT
		[Key], [salesorder]
	FROM [LH_CSF_D365_Insights].[master].customer_invoice_line Line
	INNER JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header Header
		ON Header.[ordernumber] = Line.[salesorder]
		AND ([salestype] = 'Sales order' OR [salestype] = 'Returned order')
	INNER JOIN FISCALWEEK
		ON Line.[invoicedate] BETWEEN [WEEKSTART] AND [WEEKEND]
	) inv
	ON [salesorder] = l.[ordernumber]
GROUP BY [Key], l.[itemid], l.[inventsiteid], l.[inventlocationid]
),


Sales AS (
SELECT 
	s.[Key], [Item], [Site], [Location],
	SUM([Gross Sales]) AS [Gross Sales], 
	SUM([Gross Sales] - [Cost]) AS [Gross Profit],
	SUM([Qty Sold]) AS [Qty Sold],
	SUM([Cost]) AS [Cost],
	SUM([Rebates]) AS [Rebates]
FROM [Reporting].[datamart].[SalesInvoices-StatCost] s
INNER JOIN FISCALWEEK f
	ON s.[Key] = f.[Key]
GROUP BY s.[Key], [Item], [Site], [Location]
),

PurchOrder AS (
SELECT			
	[Key], l.[itemid] AS [Item], 
	l.[inventsiteid] AS [Site], l.[inventlocationid] AS [Location],		
	SUM( [purchqty]/ ISNULL([factor], 1) ) AS [Qty OnPO]		
FROM [LH_CSF_D365_Insights].[master].purchase_orders_header h 			
INNER JOIN [LH_CSF_D365_Insights].[master].purchase_orders_line l			
	ON h.ordernumber = l.ordernumber 
	AND l.itemid IS NOT NULL AND l.[purchstatus] <> 'Canceled'		
	AND h.[approvalstatus] IN ('Confirmed', 'Approved')
INNER JOIN FISCALWEEK f
	ON requestedreceiptdate BETWEEN [WEEKSTART] AND [WEEKEND]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i			
    ON l.[itemid] = i.[itemnumber]			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON l.[itemid] = uom.[itemid]			
	AND l.[purchunit] = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2) 			
LEFT JOIN POReceived r			
	ON r.purchnum = l.ordernumber		
	AND r.itemid = l.[itemid]		
WHERE r.purchnum IS NULL
GROUP BY [Key], l.[itemid], l.[inventsiteid], l.[inventlocationid]
),


Base AS (
SELECT
	 DISTINCT [Key], [Item], [Site], [Location]
FROM (
	SELECT DISTINCT [Key], [Item], [Site], [Location] FROM PurchOrder
	UNION ALL
	SELECT DISTINCT [Key], [Item], [Site], [Location] FROM QtyOrdered
	UNION ALL
	SELECT DISTINCT [Key], [Item], [Site], [Location] FROM Sales
	) sr
)

INSERT INTO Reporting.datamart.InventoryPerformance
SELECT
	b.[Key], b.[Item], b.[Site], b.[Location],
	ISNULL([Gross Sales], 0) AS [Gross Sales], 
	ISNULL([Gross Profit], 0) AS [Gross Profit],
	ISNULL([Cost], 0) AS [Cost],
	ISNULL([Rebates], 0) AS [Rebates],
	ISNULL([Qty Sold], 0) AS [Qty Sold],
	ISNULL([Qty Ordered], 0) AS [Qty Ordered],
	ISNULL([Qty OnPO], 0) AS [Qty OnPO]
--INTO Reporting.datamart.InventoryPerformance
FROM Base b
LEFT JOIN Sales s
	ON b.[Key] = s.[Key] AND b.[Item] = s.[Item]
	AND b.[Site] = s.[Site] AND b.[Location] = s.[Location]
LEFT JOIN QtyOrdered q
	ON b.[Key] = q.[Key] AND b.[Item] = q.[Item]
	AND b.[Site] = q.[Site] AND b.[Location] = q.[Location]
LEFT JOIN PurchOrder p
	ON b.[Key] = p.[Key] AND b.[Item] = p.[Item]
	AND b.[Site] = p.[Site] AND b.[Location] = p.[Location]

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
