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

--DROP TABLE IF EXISTS Reporting.datamart.StockControl;

TRUNCATE TABLE Reporting.datamart.StockControl

DECLARE 			
    @asofdate DATE = DATEADD(DAY, -1, CAST(GETDATE() AS DATE)),			
	@lstupdate DATE = (SELECT MAX([updatedon]) FROM [LH_CSF_D365_Insights].[master].[inventory_balance]),		
			
    @start DATE, @end DATE, @yearperiod CHAR(8),			
    @year CHAR(4), @period SMALLINT, @week SMALLINT,			
			
	 @pivotCols NVARCHAR(MAX), @selectCols NVARCHAR(MAX), @sql NVARCHAR(MAX);		
			
SELECT			
    @year = [FYEAR],			
	@period = [FPERIOD],		
	@week = [PERIODWEEK],		
	@yearperiod = [FYEAR] + RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2)		
FROM Reporting.snapshots.fiscalweek			
WHERE @asofdate BETWEEN [WEEKSTART] AND [WEEKEND];			
			
			
SELECT 			
	@end = MAX([WEEKEND]) OVER (PARTITION BY [FYEAR], [FPERIOD])		
FROM Reporting.snapshots.fiscalweek			
WHERE @year = [FYEAR] AND @period = [FPERIOD];
			
			
WITH 			

FISCALWEEK AS (
SELECT 			
	[YearPeriod], [Key], DENSE_RANK() OVER (ORDER BY [YearPeriod] DESC) - 1 AS [Seq]		
		
FROM (
	SELECT 
		[FYEAR] + RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [YearPeriod],	
		CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [Key]
	FROM (
			SELECT
				*, 
				MAX(CASE WHEN (CASE WHEN [FYEAR] = @year AND [FPERIOD] = @period THEN 1 ELSE 0 END) = 1 THEN [periodseq] END) OVER () AS [periodanchor]
			FROM (
					SELECT
						*,
						DENSE_RANK() OVER (ORDER BY [FYEAR], [FPERIOD]) AS [periodseq]
					FROM Reporting.snapshots.fiscalweek
			) tbl1 
		) tbl2
	WHERE [periodseq] BETWEEN [periodanchor] - 13 AND [periodanchor]
	) tbl3
),

					
			
Received AS (	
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
			
Loc AS (			
SELECT			
	[site], [location], [loc],		
	(CASE		
        WHEN [loc] = 'GroupBuy' 			
			THEN (CASE RIGHT([location], 1) WHEN 'C' THEN 'AB' WHEN 'B' THEN 'BC' WHEN 'T' THEN 'ON' END)
	END) AS [tosite]		
FROM (			
	SELECT		
		[inventsiteid] AS [site], [inventlocationid] AS [location],	
		(CASE 	
			WHEN [inventlocationtype] = 'Transit' THEN 'Transit'
			WHEN [inventlocationtype] = 'GIT' THEN 'GIT'
			WHEN [inventlocationid] IN ('B05A', 'B07A', 'B10A', 'T04A', 'T06A', 'T07A', 'T08A', 'T09A') THEN '3rdLoc'
			WHEN [inventlocationid] IN ('B01GC','B01GT','C01GB','C01GT','T01GB','T01GC') THEN 'GroupBuy'
			WHEN [inventlocationid] IN ('B01D', 'T01D', 'C01D', 'B99A', 'T99A', 'C99A') THEN 'Excl'
			ELSE 'MainLoc'
		END) AS [loc],	
		(CASE RIGHT(inventlocationid, 1) WHEN 'C' THEN 'AB' WHEN 'B' THEN 'BC' WHEN 'T' THEN 'ON' END) AS [tosite]	
	FROM LH_CSF_D365_Insights.[master].warehouses		
	) a		
),			
			
			
			
Items AS (			
SELECT DISTINCT			
	[itemnumber], [site],
	(CASE 
		WHEN [searchname] LIKE '[0-9]%' 
			THEN [itemnumber] + ' / ' + [searchname] + ' - ' + [name]
		ELSE [itemnumber] + ' - ' + [name]
	END) AS [info],
	[iscwproduct], [channel], 		
	LEFT( [subcategory], 5) AS [subcategory]		
FROM [LH_CSF_D365_Insights].[master].products			
CROSS APPLY (VALUES ('AB'), ('BC'), ('ON')) AS v([site])			
LEFT JOIN (
		SELECT 			
			[itemid],			
			STRING_AGG([channel],' - ') AS [channel]			
		FROM [LH_CSF_D365_Insights].[master].[products_channel]			
		GROUP BY [itemid]			
	) Channel
	ON [itemnumber] = [itemid]		
WHERE 			
	itemgroupname <> 'Service Fee'		
	AND productlifecyclestateid = 'Active'		
),			
						
			
Sales AS (			
SELECT 			
	[Seq], [Site], [Item],		
	SUM([Qty Sold]) AS [Qty Sold]		
FROM (
	SELECT 			
		[key] AS [Key], 		
		[site] AS [Site],			
		[item] AS [Item], 		
		SUM([qty]) AS [Qty Sold]		
	FROM [Reporting].[snapshots].[sagesalesinvoices]			
	GROUP BY [key], [item], [site]		
			
	UNION 			
			
	SELECT 			
		[Key], [Site], [Item],		
		SUM([Qty Sold]) AS [Qty Sold]
	FROM [Reporting].[datamart].[SalesInvoices-StatCost]			
	GROUP BY [Key], [Site],[Item]
	) s
INNER JOIN FISCALWEEK f			
	ON s.[Key] = f.[Key]
GROUP BY [Seq],	[Site], [Item]		
),			
			
SalesPv AS (

SELECT 
    [Item], [Site], 
    ISNULL([0], 0) AS [Curr Period],
    ISNULL([1], 0) AS [Period - 1],
    ISNULL([2], 0) AS [Period - 2],
    ISNULL([3], 0) AS [Period - 3],
    ISNULL([4], 0) AS [Period - 4],
    ISNULL([5], 0) AS [Period - 5],
    ISNULL([6], 0) AS [Period - 6],
    ISNULL([7], 0) AS [Period - 7],
    ISNULL([8], 0) AS [Period - 8],
    ISNULL([9], 0) AS [Period - 9],
    ISNULL([10], 0) AS [Period - 10],
    ISNULL([11], 0) AS [Period - 11],
    ISNULL([12], 0) AS [Period - 12],
    ISNULL([13], 0) AS [Period - 13]
FROM Sales
PIVOT (SUM([Qty Sold]) FOR [Seq] IN ([0], [1], [2], [3], [4], [5], [6], [7], [8], [9], [10], [11], [12], [13])) AS Pv
),			
			
			
			
			
OnhandRaw AS (			
			
			
SELECT 			
	[itemcode], bal.[site], lm.[loc],		
	SUM([OnHandQuantity] / ISNULL([factor], 1) ) AS [onhandqty]		
FROM [LH_CSF_D365_Insights].[master].[inventory_balance] bal			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i			
    ON bal.[itemcode] = i.[itemnumber]			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON bal.[itemcode] = uom.[itemid]			
	AND 'EA' = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)			
INNER JOIN Loc lm			
	ON lm.[site] = bal.[site]		
	AND lm.[location] = [warehouse]		
	AND lm.[loc] NOT IN ('GIT', 'Excl', 'GroupBuy', 'Transit')		
WHERE 			
	CAST([updatedon] AS DATE) = (SELECT MAX([updatedon]) FROM [LH_CSF_D365_Insights].[master].[inventory_balance])		
GROUP BY 			
	[itemcode], bal.[site], lm.[loc]		
			
			
UNION ALL			
			
SELECT 			
	[itemcode], bal.[site], 'GbFrom', 		
	-1 * SUM( [OnHandQuantity] / ISNULL([factor], 1) ) AS [onhandqty]		
FROM [LH_CSF_D365_Insights].[master].[inventory_balance] bal			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i			
    ON bal.[itemcode] = i.[itemnumber]			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON bal.[itemcode] = uom.[itemid]			
	AND 'EA' = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)			
INNER JOIN Loc lgb			
	ON lgb.[site] = bal.[site]		
	AND lgb.[location] = [warehouse]		
	AND lgb.[loc] IN ('GroupBuy')		
			
WHERE 			
	CAST([updatedon] AS DATE) = (SELECT MAX([updatedon]) FROM [LH_CSF_D365_Insights].[master].[inventory_balance])		
GROUP BY 			
	[itemcode], bal.[site]		
			
UNION ALL			
			
SELECT 			
	[itemcode], lgb.[tosite] AS [site], 'GbTo', 		
	SUM( [OnHandQuantity] / ISNULL([factor], 1) ) AS [onhandqty]		
FROM [LH_CSF_D365_Insights].[master].[inventory_balance] bal			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i			
    ON bal.[itemcode] = i.[itemnumber]			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON bal.[itemcode] = uom.[itemid]			
	AND 'EA' = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)			
INNER JOIN Loc lgb			
	ON lgb.[site] = bal.[site]		
	AND lgb.[location] = [warehouse]		
	AND lgb.[loc] IN ('GroupBuy')		
WHERE 			
	CAST([updatedon] AS DATE) = (SELECT MAX([updatedon]) FROM [LH_CSF_D365_Insights].[master].[inventory_balance])		
GROUP BY 			
	[itemcode], lgb.[tosite]
),			
			
			
Onhand AS (			
SELECT			
	[itemcode], [site],		
	ISNULL([MainLoc], 0) AS [OnHand/MainLoc],		
	ISNULL([3rdLoc], 0) AS [OnHand/3rdLoc],		
	ISNULL([GbFrom], 0) AS [OnHand/GbFrom],		
	ISNULL([GbTo], 0) AS [OnHand/GbTo]		
FROM OnhandRaw			
PIVOT (SUM([onhandqty]) FOR [loc] IN ([MainLoc], [3rdLoc] , [GbTo], [GbFrom])) AS Pv			
),			
			
PurchRaw AS (			
SELECT			
	l.[itemid], l.[inventsiteid], lm.[loc],		
	SUM( [purchqty]/ ISNULL([factor], 1) ) AS [purchqty]		
FROM [LH_CSF_D365_Insights].[master].purchase_orders_header h 			
INNER JOIN [LH_CSF_D365_Insights].[master].purchase_orders_line l			
	ON h.ordernumber = l.ordernumber 
	AND l.itemid IS NOT NULL AND l.[purchstatus] <> 'Canceled'		
	AND h.[approvalstatus] IN ('Confirmed', 'Approved')	
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i			
    ON l.[itemid] = i.[itemnumber]			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON l.[itemid] = uom.[itemid]			
	AND l.[purchunit] = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2) 			
LEFT JOIN Received r			
	ON r.purchnum = l.ordernumber		
	AND r.itemid = l.[itemid]		
INNER JOIN Loc lm			
	ON lm.[site] = l.[inventsiteid]		
	AND lm.[location] = l.[inventlocationid]		
	AND lm.[loc] NOT IN ('GroupBuy', 'GIT', 'Excl')		
WHERE r.purchnum IS NULL		
GROUP BY 			
	l.[itemid], l.[inventsiteid], lm.[loc]		
			
UNION ALL			
			
SELECT			
	l.[itemid], l.[inventsiteid], 'GbFrom',		
	-1 * SUM( [purchqty]/ ISNULL([factor], 1) ) AS [purchqty]		
FROM [LH_CSF_D365_Insights].[master].purchase_orders_header h 			
INNER JOIN [LH_CSF_D365_Insights].[master].purchase_orders_line l			
	ON h.ordernumber = l.ordernumber 
	AND l.itemid IS NOT NULL AND l.[purchstatus] <> 'Canceled'		
	AND h.[approvalstatus] IN ('Confirmed', 'Approved')	
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i			
    ON l.[itemid] = i.[itemnumber]			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON l.[itemid] = uom.[itemid]			
	AND l.[purchunit] = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2) 			
LEFT JOIN Received r			
	ON r.purchnum = l.ordernumber		
	AND r.itemid = l.[itemid]		
INNER JOIN Loc lgb			
	ON lgb.[site] = l.[inventsiteid]		
	AND lgb.[location] = l.[inventlocationid]		
	AND lgb.[loc] IN ('GroupBuy')		
WHERE r.purchnum IS NULL
GROUP BY 			
	l.[itemid], l.[inventsiteid], lgb.[loc]		
			
UNION ALL			
			
SELECT			
	l.[itemid], lgb.[tosite] AS [inventsiteid], 'GbTo',		
	SUM( [purchqty]/ ISNULL([factor], 1) ) AS [purchqty]		
FROM [LH_CSF_D365_Insights].[master].purchase_orders_header h 			
INNER JOIN [LH_CSF_D365_Insights].[master].purchase_orders_line l			
	ON h.ordernumber = l.ordernumber 
	AND l.itemid IS NOT NULL AND l.[purchstatus] <> 'Canceled'		
	AND h.[approvalstatus] IN ('Confirmed', 'Approved')	
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i			
    ON l.[itemid] = i.[itemnumber]			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON l.[itemid] = uom.[itemid]			
	AND l.[purchunit] = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2) 			
LEFT JOIN Received r			
	ON r.purchnum = l.ordernumber		
	AND r.itemid = l.[itemid]		
INNER JOIN Loc lgb			
	ON lgb.[site] = l.[inventsiteid]		
	AND lgb.[location] = l.[inventlocationid]		
	AND lgb.[loc] IN ('GroupBuy')		
WHERE r.purchnum IS NULL
GROUP BY 			
	l.[itemid], lgb.[tosite], lgb.[loc]		
),			
			
Purch AS (			
SELECT			
	[itemid], [inventsiteid],		
	ISNULL([MainLoc], 0) AS [OnPO/MainLoc],		
	ISNULL([3rdLoc], 0) AS [OnPO/3rdLoc],		
	ISNULL([GbFrom], 0) AS [OnPO/GbFrom],		
	ISNULL([GbTo], 0) AS [OnPO/GbTo]		
FROM PurchRaw			
PIVOT (SUM([purchqty]) FOR [loc] IN ([MainLoc], [3rdLoc] , [GbTo], [GbFrom])) AS Pv			
			
),

TransRaw AS (
SELECT 			
	l.itemid, [fromsite] AS [site],	
	'GbFrom' AS [loc], 'TransferGroupBuy' AS [transfertype],
	-1 * SUM( ([qtytransfer]-[qtyreceived]) / ISNULL([factor], 1))  AS [qtytransferremain]		
FROM [LH_CSF_D365_Insights].[master].transfer_orders_header h			
INNER JOIN [LH_CSF_D365_Insights].[master].transfer_orders_line l			
	ON h.transferid = l.transferid		
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i			
    ON l.itemid = i.[itemnumber]			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON l.itemid = uom.[itemid]			
	AND 'EA' = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)			
INNER JOIN (SELECT DISTINCT [loc], [location] FROM Loc WHERE [loc] = 'GroupBuy') l1			
	ON l1.[location] = [fromwarehouse]		
WHERE 
	[qtyremainreceive] <> 0	AND transferstatus = 'Shipped'
GROUP BY 			
	l.itemid, [fromsite], l1.[loc]		
					
UNION ALL			
			
SELECT 			
	l.itemid, h.[tosite] AS [site], 
	'GbTo' + l2.[loc] AS [loc], 'TransferGroupBuy' AS [transfertype],
	SUM( ([qtytransfer]-[qtyreceived]) / ISNULL([factor], 1))  AS [qtytransferremain]		
FROM [LH_CSF_D365_Insights].[master].transfer_orders_header h			
INNER JOIN [LH_CSF_D365_Insights].[master].transfer_orders_line l			
	ON h.transferid = l.transferid		
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i			
    ON l.itemid = i.[itemnumber]			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON l.itemid = uom.[itemid]			
	AND 'EA' = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)			
INNER JOIN (SELECT DISTINCT [loc], [location] FROM Loc WHERE [loc] = 'GroupBuy') l1			
	ON l1.[location] = [fromwarehouse]		
LEFT JOIN (SELECT DISTINCT [loc], [location] FROM Loc) l2			
	ON l2.[location] = [towarehouse]		
WHERE 			
	[qtyremainreceive] <> 0	AND transferstatus = 'Shipped'
GROUP BY 			
	l.itemid, h.[tosite], l2.[loc]		

UNION ALL

SELECT 			
	l.itemid, [fromsite] AS [site],	'From' + l1.[loc] AS [loc], 'Transfer' AS [transfertype],		
	-1 * SUM( ([qtytransfer]-[qtyreceived]) / ISNULL([factor], 1))  AS [qtytransferremain]		
FROM [LH_CSF_D365_Insights].[master].transfer_orders_header h			
INNER JOIN [LH_CSF_D365_Insights].[master].transfer_orders_line l			
	ON h.transferid = l.transferid		
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i			
    ON l.itemid = i.[itemnumber]			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON l.itemid = uom.[itemid]			
	AND 'EA' = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)			
INNER JOIN (SELECT DISTINCT [loc], [location] FROM Loc WHERE [loc] <> 'GroupBuy') l1			
	ON l1.[location] = [fromwarehouse]		
WHERE 			
	[qtyremainreceive] <> 0	AND transferstatus = 'Shipped'
GROUP BY 			
	l.itemid, [fromsite], l1.[loc]		
					
UNION ALL			
			
SELECT 			
	l.itemid, h.[tosite] AS [site], 'To' + l2.[loc] AS [loc], 'Transfer' AS [transfertype],
	SUM( ([qtytransfer]-[qtyreceived]) / ISNULL([factor], 1))  AS [qtytransferremain]		
FROM [LH_CSF_D365_Insights].[master].transfer_orders_header h			
INNER JOIN [LH_CSF_D365_Insights].[master].transfer_orders_line l			
	ON h.transferid = l.transferid		
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i			
    ON l.itemid = i.[itemnumber]			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON l.itemid = uom.[itemid]			
	AND 'EA' = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)			
INNER JOIN (SELECT DISTINCT [loc], [location] FROM Loc WHERE [loc] <> 'GroupBuy') l1			
	ON l1.[location] = [fromwarehouse]		
LEFT JOIN (SELECT DISTINCT [loc], [location] FROM Loc) l2			
	ON l2.[location] = [towarehouse]		
WHERE 			
	[qtyremainreceive] <> 0	AND transferstatus = 'Shipped'
GROUP BY 			
	l.itemid, h.[tosite], l2.[loc]			
),

TransOthers AS (
SELECT			
	[itemid], [site],		
	ISNULL([FromMainLoc], 0) AS [OnTO/FromMainLoc],		
	ISNULL([From3rdLoc], 0) AS [OnTO/From3rdLoc],		
	ISNULL([ToMainLoc], 0) AS [OnTO/ToMainLoc],
	ISNULL([To3rdLoc], 0) AS [OnTO/To3rdLoc]		
FROM (SELECT * FROM TransRaw WHERE [transfertype] <> 'TransferGroupBuy') SrcE
PIVOT (SUM([qtytransferremain]) FOR [loc] IN ([FromMainLoc], [From3rdLoc], [ToMainLoc], [To3rdLoc])) AS Pv
),

TransGb AS (
SELECT			
	[itemid], [site],		
	ISNULL([GbFrom], 0) AS [OnTO/GbFrom],		
	ISNULL([GbToMainLoc], 0) AS [OnTO/GbToMainLoc],
	ISNULL([GbTo3rdLoc], 0) AS [OnTO/GbTo3rdLoc]
FROM (SELECT * FROM TransRaw WHERE [transfertype] = 'TransferGroupBuy') SrcE
PIVOT (SUM([qtytransferremain]) FOR [loc] IN ([GbToMainLoc], [GbTo3rdLoc], [GbFrom])) AS Pv		

),
			

Dataset AS (
SELECT 			
	i.[itemnumber] AS [Item], i.[site] AS [Site], i.[info] AS [Item Info],
	[iscwproduct] AS [CW Item], [subcategory] AS [Sub-Cat Code], [channel] AS [Channel], 		

	SUM( ISNULL([OnTO/ToMainLoc], 0) + ISNULL([OnTO/To3rdLoc], 0) + ISNULL([OnTO/GbToMainLoc], 0) + ISNULL([OnTO/GbTo3rdLoc], 0) ) AS [OnTO/Incoming],

	SUM( ISNULL([OnHand/MainLoc], 0) ) AS [OnHand/MainLoc],		
	SUM( ISNULL([OnHand/3rdLoc], 0) )  AS [OnHand/3rdLoc],	
	SUM( ISNULL([OnHand/GbTo], 0) ) AS [OnHand/GbTo],
	
	SUM( ISNULL([OnPO/MainLoc], 0) + ISNULL([OnPO/GbTo], 0)) AS [OnPO/MainLoc],		
	SUM( ISNULL([OnPO/3rdLoc], 0) )  AS [OnPO/3rdLoc],		
	
	SUM( ISNULL([Curr Period], 0) ) AS [Curr Period],
	SUM( ISNULL([Period - 1], 0) ) AS [Period - 1],
	SUM( ISNULL([Period - 2], 0) ) AS [Period - 2],
	SUM( ISNULL([Period - 3], 0) ) AS [Period - 3],
	SUM( ISNULL([Period - 4], 0) ) AS [Period - 4],
	SUM( ISNULL([Period - 5], 0) ) AS [Period - 5],
	SUM( ISNULL([Period - 6], 0) ) AS [Period - 6],
	SUM( ISNULL([Period - 7], 0) ) AS [Period - 7],
	SUM( ISNULL([Period - 8], 0) ) AS [Period - 8],
	SUM( ISNULL([Period - 9], 0) ) AS [Period - 9],
	SUM( ISNULL([Period - 10], 0) ) AS [Period - 10],
	SUM( ISNULL([Period - 11], 0) ) AS [Period - 11],
	SUM( ISNULL([Period - 12], 0) ) AS [Period - 12],
	SUM( ISNULL([Period - 13], 0) ) AS [Period - 13]
		
FROM Items i			
LEFT JOIN SalesPv s			
	ON i.[itemnumber] = [Item]		
	AND i.[site] = [Site]		
LEFT JOIN Onhand oh			
	ON i.[itemnumber] = oh.[itemcode]		
	AND i.[site] = oh.[site]		
LEFT JOIN Purch p			
	ON i.[itemnumber] = [itemid]		
	AND i.[site] = [inventsiteid]
LEFT JOIN TransOthers t1			
	ON i.[itemnumber] = t1.[itemid]		
	AND i.[site] = t1.[site]
LEFT JOIN TransGb t2		
	ON i.[itemnumber] = t2.[itemid]		
	AND i.[site] = t2.[site]
GROUP BY i.[itemnumber], i.[site], i.info, [iscwproduct], [channel], [subcategory]		
),

NextPO AS (
SELECT 
    [itemid] AS [Item], [inventsiteid] AS [Site],
	[requestedreceiptdate] AS [Est Arrival Date],
    STRING_AGG([ordernumber], ', ') [Next POs]
FROM (
	SELECT			
		l.[itemid], l.[inventsiteid], h.[ordernumber],l.[inventlocationid],
		CAST([requestedreceiptdate] AS DATE) AS [requestedreceiptdate],
		RANK() OVER (PARTITION BY l.[itemid], l.[inventsiteid] ORDER BY [requestedreceiptdate]) AS rn
	FROM [LH_CSF_D365_Insights].[master].purchase_orders_header h 			
	INNER JOIN [LH_CSF_D365_Insights].[master].purchase_orders_line l			
		ON h.ordernumber = l.ordernumber 
		AND l.itemid IS NOT NULL AND l.[purchstatus] <> 'Canceled'		
		AND h.[approvalstatus] IN ('Confirmed', 'Approved')	
	LEFT JOIN Received r			
		ON r.purchnum = l.ordernumber		
		AND r.itemid = l.[itemid]
	INNER JOIN Loc lm			
		ON lm.[site] = l.[inventsiteid]		
		AND lm.[location] = l.[inventlocationid]		
		AND lm.[loc] NOT IN ('Excl')			
	WHERE r.purchnum IS NULL
	)src
WHERE rn = 1
GROUP BY [itemid], [inventsiteid], [requestedreceiptdate]
),

NextExp AS (
SELECT 
    [itemid] AS [Item], 
    [expdate] AS [Next Expired Dates],
    STRING_AGG([batchid], ' - ') AS [Batch Lists]
FROM (
    SELECT 
        [batchid], [itemid],
        CAST([expdate] AS DATE) AS [expdate],
        RANK() OVER (PARTITION BY [itemid] ORDER BY [expdate] ASC) AS rn
    FROM [LH_CSF_D365_Insights].[master].[inventory_batches]
    WHERE [dispositioncode] = 'Available' AND [batchid] <> 'B9999999'
    ) src
WHERE rn = 1
GROUP BY [itemid], [expdate]
)

INSERT INTO Reporting.datamart.StockControl
SELECT 
	d.[Item], d.[Site], d.[Item Info],
	[CW Item], [Sub-Cat Code], [Channel], [OnTO/Incoming], 
	[OnHand/MainLoc], [OnHand/3rdLoc], [OnHand/GbTo],
	[OnHand/MainLoc] +  [OnHand/3rdLoc] AS [OnHand/Total],
	[OnPO/MainLoc], [OnPO/3rdLoc],	
	[OnPO/MainLoc] + [OnPO/3rdLoc] AS [OnPO/Total],
	[Next POs], [Est Arrival Date], [Next Expired Dates], [Batch Lists],
	[Curr Period], [Period - 1], [Period - 2], [Period - 3], [Period - 4], 
	[Period - 5], [Period - 6], [Period - 7], [Period - 8], [Period - 9],
	[Period - 10], [Period - 11], [Period - 12], [Period - 13]
--INTO Reporting.datamart.StockControl
FROM Dataset d
LEFT JOIN NextExp ne
	ON d.[Item] = ne.[Item]
LEFT JOIN NextPO np
	ON d.[Site] = np.[Site]
	AND d.[Item] = np.[Item]

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
