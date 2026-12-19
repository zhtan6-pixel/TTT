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

--DROP TABLE IF EXISTS Reporting.datamart.PalletOnHand;

TRUNCATE TABLE Reporting.datamart.PalletOnHand;

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearperiod CHAR(6), 
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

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
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND]


SELECT TOP 1
    @start = [WEEKSTART]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FPERIOD] = @period
ORDER BY [FYEAR], [FPERIOD];

WITH

FISCALWEEK AS (
SELECT 
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [fiskey],
	[PERIODEND] AS [prdend], [WEEKSTART] AS [weekstart], [WEEKEND] AS [weekend]
FROM (
		SELECT
			*, MAX(CASE WHEN (CASE WHEN [FPERIOD] = @period AND [FYEAR] = @year THEN 1 ELSE 0 END) = 1 THEN [periodseq] END) OVER () AS [periodanchor]
		FROM (
				SELECT
					*,
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FPERIOD]) AS [periodseq]
				FROM Reporting.snapshots.fiscalweek
		) sr1 
	)sr2
WHERE ([periodanchor] - 3) <= [periodseq] AND [periodseq] <= ([periodanchor] + 3)
),
	

ItemPall AS (
SELECT 
	[itemnumber], [searchname], [name], 
	[storagecondcode], [storagecondition],
	CAST([palletti] AS SMALLINT) AS [palletti],
	CAST([pallethi] AS SMALLINT) AS [pallethi],
	(CASE
		WHEN CAST([palletti] AS SMALLINT) = 0 AND CAST([pallethi] AS SMALLINT) <> 0 THEN CAST([pallethi] AS SMALLINT)
		WHEN CAST([palletti] AS SMALLINT) <> 0 AND CAST([pallethi] AS SMALLINT) = 0 THEN CAST([palletti] AS SMALLINT)
		ELSE CAST([palletti] AS SMALLINT) * CAST([pallethi] AS SMALLINT)
	END) AS [csperpal]
FROM [LH_CSF_D365_Insights].[master].products
WHERE productlifecyclestateid = 'Active' AND itemgroupid NOT IN ('028', '300')
)


INSERT INTO Reporting.datamart.PalletOnHand
SELECT 
	[fiskey] AS [Key], [site] AS [Site],
	[warehouse] AS [Location], [storagecondcode] AS [StorageCondCode], 
	SUM(CASE WHEN [csperpal] <> 0 AND [csperpal] <> 1 THEN [onhandqty] / [csperpal] END) AS [Pallet OnHand]
--INTO Reporting.datamart.PalletOnHand
FROM (
	SELECT 			
		[fiskey], [itemcode], [site], [warehouse],
		SUM([OnHandQuantity] / ISNULL([factor], 1) ) AS [onhandqty]
	FROM [LH_CSF_D365_Insights].[master].[inventory_balance] b
	INNER JOIN FISCALWEEK f		 	
		ON [updatedon] = [weekend]
	LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i			
		ON b.[itemcode] = i.[itemnumber]			
	LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
		ON b.[itemcode] = uom.[itemid]			
		AND 'EA' = uom.[tounit]		
		AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)
	WHERE [warehouse] NOT LIKE '%GIT'
	GROUP BY 			
		[fiskey], [itemcode], [site], [warehouse]
	) OnHandRaw
LEFT JOIN ItemPall
	ON [itemcode] = [itemnumber]
WHERE [csperpal] <> 0 AND [csperpal] <> 1
GROUP BY [fiskey], [site], [warehouse], [storagecondcode]	
	

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

-- DROP TABLE IF EXISTS Reporting.datamart.PalletSold;

TRUNCATE TABLE Reporting.datamart.PalletSold;

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearperiod CHAR(6), 
    @year CHAR(4), @period SMALLINT, @maxkey CHAR(8),
	@week SMALLINT, @fisweek SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SET @maxkey = (SELECT MAX([Key]) AS [Key] FROM [Reporting].[datamart].[SalesInvoices-StatCost])

SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
	@fisweek = [FWEEK],
	@week = [PERIODWEEK],
	@yearperiod = [FYEAR] + RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2)
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND]


SELECT TOP 1
    @start = [WEEKSTART]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FPERIOD] = @period
ORDER BY [FYEAR], [FPERIOD];


WITH

FISCALWEEK AS (
SELECT 
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [fiskey]
FROM (
		SELECT
			*, 
			MAX(CASE WHEN (CASE WHEN [FPERIOD] = @period AND [FYEAR] = @year THEN 1 ELSE 0 END) = 1 THEN [periodseq] END) OVER () AS [periodanchor],
			MAX(CASE WHEN (CASE WHEN [FPERIOD] = @period AND [FYEAR] = @year AND [FWEEK] = @fisweek THEN 1 ELSE 0 END) = 1 THEN [weekseq] END) OVER () AS [weekanchor]
		FROM (
				SELECT
					*,
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FPERIOD]) AS [periodseq],
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FPERIOD], [FWEEK]) AS [weekseq]
				FROM Reporting.snapshots.fiscalweek
		) sr1 
	)sr2
WHERE ([periodanchor] - 3) <= [periodseq] AND [periodseq] <= ([periodanchor] + 3)
),
	

ItemPall AS (
SELECT 
	[itemnumber], [searchname], [name], 
	[storagecondcode], [storagecondition],
	CAST([palletti] AS SMALLINT) AS [palletti],
	CAST([pallethi] AS SMALLINT) AS [pallethi],
	(CASE
		WHEN CAST([palletti] AS SMALLINT) = 0 AND CAST([pallethi] AS SMALLINT) <> 0 THEN CAST([pallethi] AS SMALLINT)
		WHEN CAST([palletti] AS SMALLINT) <> 0 AND CAST([pallethi] AS SMALLINT) = 0 THEN CAST([palletti] AS SMALLINT)
		ELSE CAST([palletti] AS SMALLINT) * CAST([pallethi] AS SMALLINT)
	END) AS [csperpal]
FROM [LH_CSF_D365_Insights].[master].products
WHERE productlifecyclestateid = 'Active' AND itemgroupid NOT IN ('028', '300')
)

INSERT INTO Reporting.datamart.PalletSold
SELECT 			
	[Key], [Site], [Location], [storagecondcode] AS [StorageCondCode],
	SUM(CASE WHEN [csperpal] <> 0 AND [csperpal] <> 1 THEN [Qty Sold] / [csperpal] END) AS [Pallet Sold]
-- INTO Reporting.datamart.PalletSold
FROM [Reporting].[datamart].[SalesInvoices-StatCost]
INNER JOIN FISCALWEEK
	ON [Key] = [fiskey]
LEFT JOIN ItemPall
	ON [Item] = [itemnumber]
WHERE [csperpal] <> 0 AND [csperpal] <> 1
GROUP BY [Key], [Site], [Location], [storagecondcode]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

-- DROP TABLE IF EXISTS Reporting.datamart.PalletOnPO;

TRUNCATE TABLE Reporting.datamart.PalletOnPO;

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearperiod CHAR(6), 
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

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
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND]


SELECT TOP 1
    @start = [WEEKSTART]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FPERIOD] = @period
ORDER BY [FYEAR], [FPERIOD];

WITH

FISCALWEEK AS (
SELECT 
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [fiskey],
	[WEEKSTART] AS [weekstart], [WEEKEND] AS [weekend]
FROM (
		SELECT
			*, MAX(CASE WHEN (CASE WHEN [FPERIOD] = @period AND [FYEAR] = @year THEN 1 ELSE 0 END) = 1 THEN [periodseq] END) OVER () AS [periodanchor]
		FROM (
				SELECT
					*,
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FPERIOD]) AS [periodseq]
				FROM Reporting.snapshots.fiscalweek
		) sr1 
	)sr2
WHERE ([periodanchor] - 3) <= [periodseq] AND [periodseq] <= ([periodanchor] + 3)
),


PurchReceived AS (	
SELECT DISTINCT 
	purchnum, itemid
FROM (
	SELECT DISTINCT 
		transrefid AS purchnum, itemid		
	FROM LH_CSF_D365_Insights.[master].goods_in_transit_orders g 			
	WHERE [status] = 'Received'			
			
	UNION ALL			
			
	SELECT DISTINCT 
		h.ordernumber AS purchnum, l.itemid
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

ItemPall AS (
SELECT 
	[itemnumber], [searchname], [name], 
	[storagecondcode], [storagecondition],
	CAST([palletti] AS SMALLINT) AS [palletti],
	CAST([pallethi] AS SMALLINT) AS [pallethi],
	(CASE
		WHEN CAST([palletti] AS SMALLINT) = 0 AND CAST([pallethi] AS SMALLINT) <> 0 THEN CAST([pallethi] AS SMALLINT)
		WHEN CAST([palletti] AS SMALLINT) <> 0 AND CAST([pallethi] AS SMALLINT) = 0 THEN CAST([palletti] AS SMALLINT)
		ELSE CAST([palletti] AS SMALLINT) * CAST([pallethi] AS SMALLINT)
	END) AS [csperpal]
FROM [LH_CSF_D365_Insights].[master].products
WHERE productlifecyclestateid = 'Active' AND itemgroupid NOT IN ('028', '300')
)

INSERT INTO Reporting.datamart.PalletOnPO
SELECT
	[fiskey] AS [Key], [inventsiteid] AS [Site],
	[inventlocationid] AS [Location], [storagecondcode] AS [StorageCondCode], 
	SUM(CASE WHEN [csperpal] <> 0 AND [csperpal] <> 1 THEN [purchqty] / [csperpal] END) AS [Pallet OnPO]
-- INTO Reporting.datamart.PalletOnPO
FROM (
	SELECT			
		[fiskey], l.[itemid], l.[inventsiteid], l.[inventlocationid],
		SUM( [purchqty]/ ISNULL([factor], 1) ) AS [purchqty]		
	FROM [LH_CSF_D365_Insights].[master].purchase_orders_header h 			
	INNER JOIN [LH_CSF_D365_Insights].[master].purchase_orders_line l			
		ON h.ordernumber = l.ordernumber 
		AND l.itemid IS NOT NULL AND l.[purchstatus] <> 'Canceled'		
		AND h.[approvalstatus] IN ('Confirmed', 'Approved')
	INNER JOIN FISCALWEEK f		 	
		ON [weekstart] <= [requestedreceiptdate] AND [requestedreceiptdate] <= [weekend]	
	LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i			
		ON l.[itemid] = i.[itemnumber]			
	LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom			
		ON l.[itemid] = uom.[itemid]			
		AND l.[purchunit] = uom.[tounit]		
		AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)
	LEFT JOIN PurchReceived r			
		ON r.purchnum = l.ordernumber		
		AND r.itemid = l.[itemid]	
	WHERE r.purchnum IS NULL
	GROUP BY [fiskey], l.[itemid], l.[inventsiteid], l.[inventlocationid]
	) PurchRaw
LEFT JOIN ItemPall
	ON [itemid] = [itemnumber]
WHERE [csperpal] <> 0 AND [csperpal] <> 1
GROUP BY [fiskey], [inventsiteid], [inventlocationid], [storagecondcode]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
