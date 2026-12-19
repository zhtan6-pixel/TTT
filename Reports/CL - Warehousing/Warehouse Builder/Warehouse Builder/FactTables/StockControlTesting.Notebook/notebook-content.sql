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

--DROP TABLE IF EXISTS Reporting.datamart.InventoryOnHandAndIncoming;

TRUNCATE TABLE Reporting.datamart.InventoryOnHandAndIncoming


DECLARE 			
    @asofdate DATE = DATEADD(DAY, -1, CAST(GETDATE() AS DATE)),			
	@lastupdatedon DATE = (SELECT MAX(updatedon) FROM [LH_CSF_D365_Insights].[master].inventory_balance),	
	@yearperiod INT, @yearquarterperiod INT, @key INT,
    @year CHAR(4), @period SMALLINT, @week SMALLINT		
			
SELECT			
    @year = [FYEAR],			
	@period = [FPERIOD],		
	@key = [FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK],		
	@yearperiod = [FYEAR] *100 + [FPERIOD],
	@yearquarterperiod = [FYEAR] * 10000 + FQUARTER * 100 + [FPERIOD]
FROM Reporting.snapshots.fiscalweek			
WHERE @asofdate BETWEEN [WEEKSTART] AND [WEEKEND];			
		
						
WITH 
 

FiscBase AS (
SELECT 
	*, [FYEAR]*10000 + [FPERIOD]*100 + [PERIODWEEK] AS [key], [FYEAR]*10000 + [FPERIOD]*100 + FWEEK AS [key_v2],
	MAX(CASE WHEN (CASE WHEN [FYEAR] *100 + [FPERIOD] = @yearperiod THEN 1 ELSE 0 END) = 1 THEN [periodseq] END) OVER () AS [periodanchor]
FROM (
	SELECT
		fw.*,
		DENSE_RANK() OVER (ORDER BY FYEAR, FPERIOD) AS periodseq
	FROM Reporting.snapshots.fiscalweek fw
	) sr
),


FISCALWEEK AS (
SELECT 
	CAST(cy.[key] AS CHAR(8)) AS [Key], ly.[key_v2], cy.[WEEKSTART], cy.[WEEKEND],
	COALESCE(ly.[WEEKSTART], cy.[WEEKSTART]) AS [WEEKSTART_v2],
	COALESCE(ly.[WEEKEND], (CASE WHEN cy.[key] = @key AND @asofdate < cy.[WEEKEND] THEN @lastupdatedon ELSE cy.[WEEKEND] END)) AS [WEEKEND_v2], 
	(CASE WHEN cy.[key] <= @key THEN 1 ELSE 0 END) AS [Flag]
FROM FiscBase cy
LEFT JOIN FiscBase ly
	ON cy.[key] > @key
	AND ly.[FYEAR] = cy.[FYEAR] - 1 AND cy.FWEEK = ly.FWEEK
WHERE cy.[periodseq] BETWEEN cy.[periodanchor] - 6 AND cy.[periodanchor] + 6

),

					
			
Received AS (	
SELECT DISTINCT 
	purchnum, itemid
FROM (
	SELECT DISTINCT transrefid AS purchnum, itemid		
	FROM  LH_CSF_D365_Insights.[master].goods_in_transit_orders g 			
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
	[Key], [Flag], [itemnumber], [site]
FROM [LH_CSF_D365_Insights].[master].products
CROSS APPLY (SELECT [Key], [Flag] FROM FISCALWEEK) fw
CROSS APPLY (VALUES ('AB'), ('BC'), ('ON')) AS v([site])			
WHERE itemgroupname <> 'Service Fee' AND productlifecyclestateid = 'Active'		
),

OnHandBase AS (
SELECT
	fw.[Key], [itemcode], [site], [warehouse],
	[OnHandQuantity]/ISNULL([factor], 1) AS [onhandqty]
FROM [LH_CSF_D365_Insights].[master].[inventory_balance] bal
INNER JOIN FISCALWEEK fw
	ON updatedon = fw.[WEEKEND_v2]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] p			
    ON bal.[itemcode] = p.[itemnumber]			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON bal.[itemcode] = uom.[itemid]			
	AND 'EA' = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(p.[uomseqgroupid],2)					

UNION ALL

SELECT
	[Key], RTRIM(op.[VALUE]) AS [itemcode], 
	(CASE WHEN LEFT(ic.[LOCATION], 1) = 'C' THEN 'AB' ELSE 'BC' END) AS [site],
	(CASE
		WHEN RTRIM(ic.[LOCATION]) IN ('4', '04') THEN 'B01D'
		WHEN RTRIM(ic.[LOCATION]) LIKE '[0-9]%' OR RTRIM(ic.[LOCATION]) LIKE '[0-9][0-9]%' 
			THEN CONCAT('B', RIGHT('0' + RTRIM(ic.[LOCATION]), 2),'A')
		ELSE RTRIM(ic.[LOCATION])
	END) AS [warehouse],
	(ic.QTYONHAND + ic.QTYADNOCST + ic.QTYSHNOCST + ic.QTYRENOCST)/ISNULL([factor], 1) AS [onhandqty]
FROM [LH_CSF_D365_Insights].candasnapshots.ICILOC_HIST ic
INNER JOIN FISCALWEEK f
	ON FISCYR != '2022S'
	AND CAST(FISCYR AS SMALLINT)*10000 + FISCPER*100 + FISCWK = [key_v2]
LEFT JOIN [LH_CSF_D365_Insights].cannew.ICITEM i 
	ON i.ITEMNO = ic.ITEMNO
LEFT JOIN [LH_CSF_D365_Insights].cannew.ICITEMO op 
	ON op.ITEMNO = ic.ITEMNO AND op.OPTFIELD = 'UNIQUECODE'
INNER JOIN [LH_CSF_D365_Insights].[master].products p
	ON p.itemnumber = RTRIM(op.[VALUE])
	AND productlifecyclestateid = 'Active'
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON p.itemnumber = uom.[itemid]			
	AND 'EA' = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(p.[uomseqgroupid],2)			
WHERE ic.QTYONHAND + ic.QTYADNOCST + ic.QTYSHNOCST + ic.QTYRENOCST != 0

UNION ALL

SELECT
	[Key], RTRIM(op.[VALUE]) AS [itemcode], 'ON' AS [site],
	(CASE
		WHEN RTRIM(ic.[LOCATION]) IN ('4', '04') THEN 'T01D'
		WHEN RTRIM(ic.[LOCATION]) LIKE '[0-9]%' OR RTRIM(ic.[LOCATION]) LIKE '[0-9][0-9]%' 
			THEN CONCAT('T', RIGHT('0' + RTRIM(ic.[LOCATION]), 2),'A')
		ELSE RTRIM(ic.[LOCATION])
	END) AS [warehouse],
	(ic.QTYONHAND + ic.QTYADNOCST + ic.QTYSHNOCST + ic.QTYRENOCST)/ISNULL([factor], 1) AS [onhandqty]
FROM [LH_CSF_D365_Insights].sixsnapshots.ICILOC_HIST ic
INNER JOIN FISCALWEEK f
	ON FISCYR != '2022S'
	AND CAST(FISCYR AS SMALLINT)*10000 + FISCPER*100 + FISCWK = [key_v2]
LEFT JOIN [LH_CSF_D365_Insights].sixnew.ICITEM i 
	ON i.ITEMNO = ic.ITEMNO
LEFT JOIN [LH_CSF_D365_Insights].sixnew.ICITEMO op 
	ON op.ITEMNO = ic.ITEMNO AND op.OPTFIELD = 'UNIQUECODE'
INNER JOIN [LH_CSF_D365_Insights].[master].products p
	ON p.itemnumber = RTRIM(op.[VALUE])
	AND productlifecyclestateid = 'Active' 
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON p.itemnumber = uom.[itemid]			
	AND 'EA' = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(p.[uomseqgroupid],2)			
WHERE ic.QTYONHAND + ic.QTYADNOCST + ic.QTYSHNOCST + ic.QTYRENOCST != 0

),

OnhandRaw AS (			
					
SELECT 
	[Key], [itemcode], b.[site], lm.[loc],		
	SUM([onhandqty]) AS [onhandqty]		
FROM OnHandBase b
INNER JOIN Loc lm			
	ON lm.[site] = b.[site]		
	AND lm.[location] = [warehouse]		
	AND lm.[loc] NOT IN ('GIT', 'Excl', 'GroupBuy', 'Transit')		
GROUP BY [Key], [itemcode], b.[site], lm.[loc]	
			
			
UNION ALL			
			
SELECT 			
	[Key], [itemcode], b.[site], 'GbFrom', 		
	-1 * SUM([onhandqty]) AS [onhandqty]		
FROM OnHandBase b
INNER JOIN Loc lgb			
	ON lgb.[site] = b.[site]		
	AND lgb.[location] = [warehouse]		
	AND lgb.[loc] IN ('GroupBuy')		
GROUP BY [Key], [itemcode], b.[site]			

			
UNION ALL			
			
SELECT 			
	[Key], [itemcode], lgb.[tosite] AS [site], 'GbTo', 		
	SUM([onhandqty]) AS [onhandqty]		
FROM OnHandBase	b
INNER JOIN Loc lgb			
	ON lgb.[site] = b.[site]		
	AND lgb.[location] = [warehouse]		
	AND lgb.[loc] IN ('GroupBuy')		
GROUP BY [Key], [itemcode], lgb.[tosite]
),			
			
			
Onhand AS (			
SELECT			
	[Key], [itemcode], [site],		
	ISNULL([MainLoc], 0) AS [OnHand/MainLoc],		
	ISNULL([3rdLoc], 0) AS [OnHand/3rdLoc],		
	ISNULL([GbFrom], 0) AS [OnHand/GbFrom],		
	ISNULL([GbTo], 0) AS [OnHand/GbTo]		
FROM OnhandRaw			
PIVOT (SUM([onhandqty]) FOR [loc] IN ([MainLoc], [3rdLoc] , [GbTo], [GbFrom])) AS Pv			
),			
			
PurchRaw AS (			
SELECT
	[Key], l.[itemid], l.[inventsiteid], lm.[loc],		
	SUM( [purchqty]/ ISNULL([factor], 1) ) AS [purchqty]		
FROM [LH_CSF_D365_Insights].[master].purchase_orders_header h
INNER JOIN [LH_CSF_D365_Insights].[master].purchase_orders_line l			
	ON h.ordernumber = l.ordernumber 
	AND l.itemid IS NOT NULL AND l.[purchstatus] <> 'Canceled'		
	AND h.[approvalstatus] IN ('Confirmed', 'Approved')
INNER JOIN FISCALWEEK
	ON (CASE WHEN h.confirmeddlvdate = '1900-01-01' THEN h.requestedreceiptdate 
		ELSE h.confirmeddlvdate END) BETWEEN [WEEKSTART] AND [WEEKEND]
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
GROUP BY [Key], l.[itemid], l.[inventsiteid], lm.[loc]
			
UNION ALL			
			
SELECT			
	[Key], l.[itemid], l.[inventsiteid], 'GbFrom',		
	-1 * SUM( [purchqty]/ ISNULL([factor], 1) ) AS [purchqty]		
FROM [LH_CSF_D365_Insights].[master].purchase_orders_header h
INNER JOIN [LH_CSF_D365_Insights].[master].purchase_orders_line l			
	ON h.ordernumber = l.ordernumber 
	AND l.itemid IS NOT NULL AND l.[purchstatus] <> 'Canceled'		
	AND h.[approvalstatus] IN ('Confirmed', 'Approved')
INNER JOIN FISCALWEEK
	ON (CASE WHEN h.confirmeddlvdate = '1900-01-01' THEN h.requestedreceiptdate 
		ELSE h.confirmeddlvdate END) BETWEEN [WEEKSTART] AND [WEEKEND]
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
GROUP BY [Key], l.[itemid], l.[inventsiteid], lgb.[loc]		
			
UNION ALL			
			
SELECT			
	[Key], l.[itemid], lgb.[tosite] AS [inventsiteid], 'GbTo',		
	SUM( [purchqty]/ ISNULL([factor], 1) ) AS [purchqty]		
FROM [LH_CSF_D365_Insights].[master].purchase_orders_header h
INNER JOIN [LH_CSF_D365_Insights].[master].purchase_orders_line l			
	ON h.ordernumber = l.ordernumber 
	AND l.itemid IS NOT NULL AND l.[purchstatus] <> 'Canceled'		
	AND h.[approvalstatus] IN ('Confirmed', 'Approved')
INNER JOIN FISCALWEEK
	ON (CASE WHEN h.confirmeddlvdate = '1900-01-01' THEN h.requestedreceiptdate 
		ELSE h.confirmeddlvdate END) BETWEEN [WEEKSTART] AND [WEEKEND]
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
GROUP BY [Key], l.[itemid], lgb.[tosite], lgb.[loc]		
),			
			
Purch AS (			
SELECT			
	[Key], [itemid], [inventsiteid],		
	ISNULL([MainLoc], 0) AS [OnPO/MainLoc],		
	ISNULL([3rdLoc], 0) AS [OnPO/3rdLoc],		
	ISNULL([GbFrom], 0) AS [OnPO/GbFrom],		
	ISNULL([GbTo], 0) AS [OnPO/GbTo]		
FROM PurchRaw			
PIVOT (SUM([purchqty]) FOR [loc] IN ([MainLoc], [3rdLoc] , [GbTo], [GbFrom])) AS Pv			
			
),

TransRaw AS (
SELECT 			
	[Key], l.itemid, [fromsite] AS [site],	
	'GbFrom' AS [loc], 'TransferGroupBuy' AS [transfertype],
	-1 * SUM( ([qtytransfer]-[qtyreceived]) / ISNULL([factor], 1))  AS [qtytransferremain]		
FROM [LH_CSF_D365_Insights].[master].transfer_orders_header h			
INNER JOIN [LH_CSF_D365_Insights].[master].transfer_orders_line l			
	ON h.transferid = l.transferid
INNER JOIN FISCALWEEK
	ON h.receivedate BETWEEN [WEEKSTART] AND [WEEKEND]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i			
    ON l.itemid = i.[itemnumber]			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON l.itemid = uom.[itemid]			
	AND 'EA' = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)			
INNER JOIN (SELECT DISTINCT [loc], [location] FROM Loc WHERE [loc] = 'GroupBuy') l1			
	ON l1.[location] = [fromwarehouse]		
WHERE [qtyremainreceive] != 0 AND transferstatus = 'Shipped'
GROUP BY [Key], l.itemid, [fromsite], l1.[loc]		
					
UNION ALL			
			
SELECT 			
	[Key], l.itemid, h.[tosite] AS [site], 
	'GbTo' + l2.[loc] AS [loc], 'TransferGroupBuy' AS [transfertype],
	SUM( ([qtytransfer]-[qtyreceived]) / ISNULL([factor], 1))  AS [qtytransferremain]		
FROM [LH_CSF_D365_Insights].[master].transfer_orders_header h			
INNER JOIN [LH_CSF_D365_Insights].[master].transfer_orders_line l			
	ON h.transferid = l.transferid
INNER JOIN FISCALWEEK
	ON h.receivedate BETWEEN [WEEKSTART] AND [WEEKEND]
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
WHERE [qtyremainreceive] <> 0	AND transferstatus = 'Shipped'
GROUP BY [Key], l.itemid, h.[tosite], l2.[loc]		

UNION ALL

SELECT 			
	[Key], l.itemid, [fromsite] AS [site], 'From' + l1.[loc] AS [loc], 'Transfer' AS [transfertype],		
	-1 * SUM( ([qtytransfer]-[qtyreceived]) / ISNULL([factor], 1))  AS [qtytransferremain]		
FROM [LH_CSF_D365_Insights].[master].transfer_orders_header h			
INNER JOIN [LH_CSF_D365_Insights].[master].transfer_orders_line l			
	ON h.transferid = l.transferid
INNER JOIN FISCALWEEK
	ON h.receivedate BETWEEN [WEEKSTART] AND [WEEKEND]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i			
    ON l.itemid = i.[itemnumber]			
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
    ON l.itemid = uom.[itemid]			
	AND 'EA' = uom.[tounit]		
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)			
INNER JOIN (SELECT DISTINCT [loc], [location] FROM Loc WHERE [loc] <> 'GroupBuy') l1			
	ON l1.[location] = [fromwarehouse]		
WHERE [qtyremainreceive] <> 0	AND transferstatus = 'Shipped'
GROUP BY [Key], l.itemid, [fromsite], l1.[loc]		
					
UNION ALL			
			
SELECT 			
	[Key], l.itemid, h.[tosite] AS [site], 'To' + l2.[loc] AS [loc], 'Transfer' AS [transfertype],
	SUM( ([qtytransfer]-[qtyreceived]) / ISNULL([factor], 1))  AS [qtytransferremain]		
FROM [LH_CSF_D365_Insights].[master].transfer_orders_header h			
INNER JOIN [LH_CSF_D365_Insights].[master].transfer_orders_line l			
	ON h.transferid = l.transferid
INNER JOIN FISCALWEEK
	ON h.receivedate BETWEEN [WEEKSTART] AND [WEEKEND]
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
WHERE [qtyremainreceive] <> 0	AND transferstatus = 'Shipped'
GROUP BY 			
	[Key], l.itemid, h.[tosite], l2.[loc]			
),

TransOthers AS (
SELECT			
	[Key], [itemid], [site],		
	ISNULL([FromMainLoc], 0) AS [OnTO/FromMainLoc],		
	ISNULL([From3rdLoc], 0) AS [OnTO/From3rdLoc],		
	ISNULL([ToMainLoc], 0) AS [OnTO/ToMainLoc],
	ISNULL([To3rdLoc], 0) AS [OnTO/To3rdLoc]		
FROM (SELECT * FROM TransRaw WHERE [transfertype] <> 'TransferGroupBuy') SrcE
PIVOT (SUM([qtytransferremain]) FOR [loc] IN ([FromMainLoc], [From3rdLoc], [ToMainLoc], [To3rdLoc])) AS Pv
),

TransGb AS (
SELECT			
	[Key], [itemid], [site],		
	ISNULL([GbFrom], 0) AS [OnTO/GbFrom],		
	ISNULL([GbToMainLoc], 0) AS [OnTO/GbToMainLoc],
	ISNULL([GbTo3rdLoc], 0) AS [OnTO/GbTo3rdLoc]
FROM (SELECT * FROM TransRaw WHERE [transfertype] = 'TransferGroupBuy') SrcE
PIVOT (SUM([qtytransferremain]) FOR [loc] IN ([GbToMainLoc], [GbTo3rdLoc], [GbFrom])) AS Pv		

),
			

Dataset AS (
SELECT 			
	i.[Key], i.[Flag], i.[itemnumber] AS [Item], i.[site] AS [Site], 

	SUM( ISNULL([OnTO/ToMainLoc], 0) + ISNULL([OnTO/To3rdLoc], 0) + ISNULL([OnTO/GbToMainLoc], 0) + ISNULL([OnTO/GbTo3rdLoc], 0) ) AS [OnTO/Incoming],

	SUM( ISNULL([OnHand/MainLoc], 0) ) AS [OnHand/MainLoc],		
	SUM( ISNULL([OnHand/3rdLoc], 0) )  AS [OnHand/3rdLoc],	
	SUM( ISNULL([OnHand/GbTo], 0) ) AS [OnHand/GbTo],
	
	SUM( ISNULL([OnPO/MainLoc], 0) + ISNULL([OnPO/GbTo], 0)) AS [OnPO/MainLoc],		
	SUM( ISNULL([OnPO/3rdLoc], 0) )  AS [OnPO/3rdLoc]
	
FROM Items i
LEFT JOIN Onhand h			
	ON i.[Key] = h.[Key]
	AND i.[itemnumber] = h.[itemcode]		
	AND i.[site] = h.[site]		
LEFT JOIN Purch p			
	ON i.[Key] = p.[Key]
	AND i.[itemnumber] = [itemid]		
	AND i.[site] = [inventsiteid]
LEFT JOIN TransOthers t1			
	ON i.[Key] = t1.[Key]
	AND i.[itemnumber] = t1.[itemid]		
	AND i.[site] = t1.[site]
LEFT JOIN TransGb t2		
	ON i.[Key] = t2.[Key]
	AND i.[itemnumber] = t2.[itemid]		
	AND i.[site] = t2.[site]
GROUP BY i.[Key], i.[Flag], i.[itemnumber], i.[site]	
)

INSERT INTO Reporting.datamart.InventoryOnHandAndIncoming
SELECT 
	[Key], [Flag], [Item], [Site],
	[OnHand/MainLoc] +  [OnHand/3rdLoc] AS [OnHand],
	[OnPO/MainLoc] + [OnPO/3rdLoc] + [OnTO/Incoming] + [OnHand/GbTo] AS [Incoming]
--INTO Reporting.datamart.InventoryOnHandAndIncoming
FROM Dataset d


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.InventorySalesMovement;


TRUNCATE TABLE Reporting.datamart.InventorySalesMovement


DECLARE 			
    @asofdate DATE = DATEADD(DAY, -1, CAST(GETDATE() AS DATE)),			
			
	@yearperiod INT, @yearquarterperiod INT, @key INT,
    @year CHAR(4), @period SMALLINT, @week SMALLINT		
			
SELECT			
    @year = [FYEAR],			
	@period = [FPERIOD],		
	@key = [FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK],		
	@yearperiod = [FYEAR] *100 + [FPERIOD],
	@yearquarterperiod = [FYEAR] * 10000 + FQUARTER * 100 + [FPERIOD]
FROM Reporting.snapshots.fiscalweek			
WHERE @asofdate BETWEEN [WEEKSTART] AND [WEEKEND];			
		
			
			
WITH 			

FISCALWEEK AS (
SELECT 
	[Key], [Rec], [Flag]
FROM (
		SELECT
			*, 
			CASE WHEN [FYEAR]*10000 + [FPERIOD]*100 + [PERIODWEEK] <= @key THEN 1 ELSE 0 END AS [Flag], [FYEAR]*10000 + [FPERIOD]*100 + [PERIODWEEK] AS [Key],
			CASE WHEN [FYEAR]*10000 + [FPERIOD]*100 + [PERIODWEEK] <= @key THEN ([FYEAR]*10000 + [FPERIOD]*100 + [PERIODWEEK]) ELSE ([FYEAR]-1)*10000 + [FPERIOD]*100 + [PERIODWEEK] END AS [Rec], 
			MAX(CASE WHEN (CASE WHEN [FYEAR] *100 + [FPERIOD] = @yearperiod THEN 1 ELSE 0 END) = 1 THEN [periodseq] END) OVER () AS [periodanchor]
		FROM (
				SELECT
					*,  
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FPERIOD]) AS [periodseq]
				FROM Reporting.snapshots.fiscalweek
		) tbl1 
	) tbl2
WHERE [periodseq] BETWEEN [periodanchor] - 6 AND [periodanchor] + 6
),

Mapping AS (
SELECT 
	[Customer Account], [Region],
	(CASE
		WHEN [Line Of Business ID] = 'LB035' OR [Industry] IN ('Staff', 'Nonprofit') OR [Salesperson] IN ('Calvin Lau', 'Derek Chan', 'Admin Thl', 'Admin THL') THEN 'NonProfit'
		WHEN [Banner] IN ('LOBLAW', 'SOJA', 'WALMART', 'GFS', 'SYSCO', 'FANTUAN', 'SDM', 'PARKLAND', 'GOODFOOD') THEN [Banner]
		WHEN [Banner] IN ('TNT') AND [Sub-Segment] = 'T&T-SUSHI' THEN 'T&T-SUSHI'
		WHEN [Banner] IN ('TNT') AND [Sub-Segment] <> 'T&T-SUSHI' THEN 'T&T'
		WHEN [Banner] IN ('TNT') AND [Sub-Segment] <> 'T&T-SUSHI' THEN 'T&T'
		ELSE 'OTHERS'
	END) AS [Banner],
	(CASE
		WHEN [Line Of Business ID] = 'LB035' OR [Industry] IN ('Staff', 'Nonprofit') OR [Salesperson] IN ('Calvin Lau', 'Derek Chan', 'Admin Thl', 'Admin THL') THEN 'NonProfit'
		WHEN [Salesperson] IN ('Anne Hui', 'Calvin Liu',  'Kishore Kutty', 'Justin Hui') THEN [Salesperson]
		WHEN [Region] = 'BC' AND [Banner] = 'TNT' THEN 'Eric Yuen'
		WHEN [Region] = 'ON' AND [Banner] = 'TNT' AND [Sub-Segment] <> 'T&T-SUSHI' THEN 'Lucy Hu'
		WHEN [Region] = 'ON' AND [Banner] = 'TNT' AND [Sub-Segment] = 'T&T-SUSHI' THEN 'Kenneth Look'
		WHEN [Sales Manager] IN ('Hanieh Haghi', 'Edmond Peng', 'Eunhee Jung', 'Yan Liu', 'Kenneth Look', 'Eric Yuen') THEN [Sales Manager]
		ELSE [Sales Manager]
	END) AS [Sales Manager],
	(CASE
		WHEN [Line Of Business ID] = 'LB035' OR [Industry] IN ('Staff', 'Nonprofit') OR [Salesperson] IN ('Calvin Lau', 'Derek Chan', 'Admin Thl', 'Admin THL') THEN 'NonProfit'
		WHEN [Segment] = 'LOBLAW' AND [Banner] = 'TNT' AND [Sub-Segment] LIKE '%SUSHI' THEN 'FS' 
		WHEN [Segment] = 'LOBLAW' THEN 'LCL'
		WHEN [Banner] = 'GOODFOOD' OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [Segment] <> 'LOBLAW') THEN 'Retail Others'
		WHEN [Type] = 'Food Service' THEN 'FS'
		ELSE 'Retail Others' 
	END) AS [department],
	(CASE
		WHEN [Line Of Business ID] = 'LB035' OR [Industry] IN ('Staff', 'Nonprofit') OR [Salesperson] IN ('Calvin Lau', 'Derek Chan', 'Admin Thl', 'Admin THL') THEN 'NonProfit'
		WHEN [Banner] = 'GOODFOOD' OR ([Business Unit] = 'National' AND [Banner] <> 'FANTUAN' AND [Segment] <> 'LOBLAW') THEN 'NA - Others'
		WHEN [Segment] = 'LOBLAW' AND [Banner] = 'TNT' AND [Sub-Segment] LIKE '%SUSHI' THEN 'FS - TnT' 
		WHEN [Segment] = 'LOBLAW' AND [Banner] = 'TNT' AND [Sub-Segment] NOT LIKE '%SUSHI' THEN 'LCL - TnT'
		WHEN [Segment] = 'LOBLAW' AND [Banner] = 'SDM' THEN 'LCL - SDM'
		WHEN [Segment] = 'LOBLAW' THEN 'LCL - LOBLAW'
		WHEN [Banner] = 'FANTUAN' THEN 'AM - Others'
		WHEN [Type] = 'Food Service' THEN 'FS - Others'
		WHEN [Type] = 'Grocery' AND [Market] = 'Mainstream' AND [Segment] <> 'LOBLAW' THEN 'WM - Others'
		WHEN [Type] = 'Grocery' AND [Market] = 'Asian' AND [Segment] <> 'LOBLAW' THEN 'AM - Others'	
		WHEN [Type] = 'Seafood' AND [Market] = 'Asian' THEN 'AM - Others'
		WHEN [Type] = 'Seafood' AND [Market] = 'Mainstream' THEN 'WM - Others'
	END) AS [dptbreakdown]
FROM (
	SELECT 
		[Region], [Business Unit], [Industry], [Market], [Type], [Banner], 
		[Segment], [Sub-Segment], c.[Customer Account], c.[Salesperson], [Line Of Business ID],
		(CASE
			WHEN [Sales Manager] = 'Anne Hui' THEN c.[Salesperson]
			WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
		END) AS [Sales Manager]
	FROM [Reporting].datamart.Customers c
	LEFT JOIN (
			SELECT  
				[Customer Account], [Manager]
			FROM Reporting.datamart.CustManagers
			WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
			) m
		ON c.[Customer Account] = m.[Customer Account]
	LEFT JOIN Reporting.datamart.SalesTeams t
		ON t.[Salesperson] <> 'Eunice Tsang'
		AND c.[Salesperson] = t.[Salesperson]
	) Sr
),


SalesHist AS (				
SELECT 
	fw.[Key], [Flag], s.[site] AS [Site],
	(CASE 
		WHEN m.[Sales Manager] IS NULL AND m.[Customer Account] IS NULL THEN 'OTHERS'
		ELSE [Banner] 
	END) AS [Banner],
	(CASE 
		WHEN m.[Sales Manager] IS NULL AND m.[Customer Account] IS NULL THEN t.[Sales Manager]
		ELSE m.[Sales Manager] 
	END) AS [Sales Manager], 
	[item] AS [Item], 
	SUM([qty]) AS [Qty Sold]
FROM Reporting.snapshots.sagesalesinvoices s
INNER JOIN FISCALWEEK fw
	ON fw.[Rec] = s.[key]
LEFT JOIN Reporting.snapshots.salespersonmapping pm
	ON pm.[site] = s.[site]
	AND pm.[salespersoncode] = s.[salespersoncode]
LEFT JOIN Mapping m
	ON m.[Customer Account] = [customeraccount]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = [salesperson]
WHERE [Banner] != 'NonProfit'
GROUP BY 
	[Banner], m.[Sales Manager], t.[Sales Manager],
	[Flag], fw.[Key], s.[site], [item], m.[Customer Account]


UNION ALL

SELECT
	fw.[Key], [Flag], [Site], [Banner],
	[Sales Manager], [Item], SUM([Qty Sold]) AS [Qty Sold]
FROM [Reporting].[datamart].[SalesInvoices-StatCost] s
INNER JOIN FISCALWEEK fw
	ON fw.[Rec] = s.[Key]
LEFT JOIN Mapping m
	ON s.[Customer Account] = m.[Customer Account]
GROUP BY fw.[Key], [Flag], [Site], [Banner], [Sales Manager], [Item]
)


INSERT INTO Reporting.datamart.InventorySalesMovement
SELECT
	[Key], [Flag], [Site], [Item], [Banner], 
	COALESCE([Team], 'NA') AS [Team],
	s.[Sales Manager], [Qty Sold]
--INTO Reporting.datamart.InventorySalesMovement
FROM SalesHist s
LEFT JOIN Reporting.datamart.SalesManagers m
	ON s.[Sales Manager] = m.[Sales Manager]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

TRUNCATE TABLE Reporting.datamart.InventorySalesDemand

INSERT INTO Reporting.datamart.InventorySalesDemand
SELECT
	CAST(FiscalYear * 10000 + FiscalPeriod * 100 + [Week] AS CHAR(8)) AS [Key],
	[Site], [Banner], [Item], [Team], [SalesManager], Qty AS Qty
--INTO Reporting.datamart.InventorySalesDemand
FROM [LH_CSF_D365_Insights].[upload].sales_demand

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
