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

--DROP TABLE IF EXISTS Reporting.datamart.[SalesByClearanceLocation];

TRUNCATE TABLE Reporting.datamart.[SalesByClearanceLocation];

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearperiod CHAR(6), 
    @year CHAR(4), @period SMALLINT, @week SMALLINT,
    @range SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SET @range = 7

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
    [FYEAR] AS [year], [FPERIOD] AS [fisperiod], 
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
    CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
    [WEEKSTART] AS [weekstart], [WEEKEND] AS [weekend], 
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [key]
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
WHERE ([anchor] - @range) <= [seq] AND [seq] <= [anchor]
),


Manager AS (
SELECT  
	[Customer Account], [Manager]
FROM Reporting.datamart.CustManagers
WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
),

InventStmGL AS (
    SELECT
        gl.fiscalyear AS [glyear],
        CAST(RIGHT(gl.fiscalperiod, 2) AS SMALLINT) AS [glperiod],
        s.inventtransid,
        s.itemid,
        SUM(s.[costamountadjustment]) AS [costamountadjustment]
    FROM [LH_CSF_D365_Insights].[master].[inventory_settlement] s
    INNER JOIN (
        SELECT DISTINCT fiscalyear, fiscalperiod, voucher 
        FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions]
        WHERE LEFT(ledgeraccount, 6) = '210000' 
            AND vouchertype = 'Adjustment vouchers'
    ) gl ON gl.voucher = s.voucher
    WHERE s.reference = 'Sales order'
    GROUP BY gl.fiscalyear, CAST(RIGHT(gl.fiscalperiod, 2) AS SMALLINT), s.inventtransid, s.itemid
),


    

Invoices AS (
    SELECT
        [year] + '-P' + [period] AS [yearperiod],
        [year] + '-P' + [period] + '-W' + [periodweek] AS [yearperiodweek],
        h.[custaccount], [salesorder], [salestype], it.[inventlocationid], 
        it.[inventsiteid], l.[itemid], [iscwproduct], it.[batchid],
        (CASE 
		    WHEN [salesresponsible] LIKE 'Natalie%' THEN 'Natalie Choi' 
            WHEN [salesresponsible] IN ('Calvin Liu', 'Cco') THEN 'CalvinLiu - Cco' 
		    ELSE [salesresponsible] 
	    END) AS [salesresponsible], [unitprice], [lineamount],
	    -1 * ( ISNULL(it.[qty], 0) / ISNULL(salesunit.[factor], 1) ) AS [salesqty], 
        -1 * ( ISNULL(it.[qty], 0) / ISNULL(uom.[factor], 1) ) AS [qty], 
	    (CASE
	    	WHEN [iscwproduct] = 1 THEN -1 * ISNULL(it.[cwqty], 1)
	        ELSE 0
	    END) AS [cwqty], 
	    (CASE
	    	WHEN c.[emprespnumber] = '000251' AND c.[type] =  'Organization' AND c.[lineofbusinessid] = 'LB035' THEN 0 
	    	ELSE -1 * ( ISNULL([costamountposted], 0) + ISNULL(ism.[costamountadjustment], 0) )
	    END) AS [cost]
    FROM [LH_CSF_D365_Insights].[master].customer_invoice_line l
    INNER JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header h
        ON h.[ordernumber] = l.[salesorder]
        AND [salestype] IN ('Sales order', 'Returned order')
    INNER JOIN FISCALWEEK
        ON CAST(l.[invoicedate] AS DATE) BETWEEN [weekstart] AND [weekend]
    LEFT JOIN [LH_CSF_D365_Insights].[master].[inventory_transactions] it
        ON it.[lotid] = l.[inventtransid]
        AND it.[itemid] = l.[itemid]
        AND it.[type] = 'Sales order'
        AND (it.[issue] = 'Sold' OR it.[receipt] = 'Purchased')
    LEFT JOIN InventStmGL ism
	    ON ism.[inventtransid] = l.[inventtransid]
	    AND ism.[itemid] = l.[itemid]
	    AND ism.[glyear] = [year]
	    AND ism.[glperiod] = [fisperiod]
    LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i
        ON l.[itemid] = i.[itemnumber]
    LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] salesunit
        ON l.[itemid] = salesunit.[itemid]
	    AND l.[salesunit] = salesunit.[fromunit]
        AND salesunit.[tounit] = it.unit
    LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom
        ON l.[itemid] = uom.[itemid]
        AND uom.[tounit] = it.[unit]
        AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)
    LEFT JOIN [LH_CSF_D365_Insights].[master].[customers] c
        ON h.[custaccount] = c.[accountnum]
    WHERE 
        it.[inventlocationid] IN ('B01C', 'T01C', 'C01C')
        AND CAST(l.[invoicedate] AS DATE) <= @end
),

Dataset AS (
SELECT 
    [yearperiod], [yearperiodweek], [custaccount], i.[salesorder], 
    i.[salestype], i.[inventlocationid], i.[inventsiteid], i.[itemid], 
    i.[iscwproduct], i.[batchid], [salesresponsible], [cost], 
    (CASE WHEN lineamount = 0 THEN 0 ELSE  [unitprice]*[qty] END) AS [amount],
    (CASE WHEN [cwqty] <> 0 THEN [cwqty] ELSE [qty] END) AS [qty]
FROM Invoices i

 
)


INSERT INTO Reporting.datamart.[SalesByClearanceLocation]
SELECT
	[yearperiod] AS [YearPeriod],
    [yearperiodweek] AS [YearPeriodWeek],
	[itemid] AS [Item], [inventsiteid] AS [Site],
	[inventlocationid] AS [Location], [batchid] AS [Batch],
    (CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END) AS Team,
    (CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND t.[Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager]
	END) AS [Sales Manager], 
    [salesresponsible] AS [Salesperson],
	SUM([amount]) AS [Gross Sales],
	SUM([qty]) AS [Qty Sold],
	SUM([cost]) AS [Cost]
--INTO Reporting.datamart.[SalesByClearanceLocation]
FROM Dataset
LEFT JOIN Manager m
	ON [custaccount] = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = [salesresponsible]
LEFT JOIN Reporting.datamart.SalesManagers sm
	ON sm.[Sales Manager] =
	(CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND t.[Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager]
	END)   
GROUP BY 
	[yearperiod], [yearperiodweek], [itemid], [batchid], [inventsiteid], [inventlocationid], [salesresponsible],
    (CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END),
    (CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND t.[Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager]
	END)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearperiod CHAR(6), 
    @year CHAR(4), @period SMALLINT, @week SMALLINT,
    @range SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SET @range = 7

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
	[FYEAR] + '-P' + RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [yearperiod],
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [key]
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
WHERE [seq] = [anchor]
)


DELETE s FROM Reporting.datamart.[SalesByClearanceLocation] s
INNER JOIN FISCALWEEK ON [yearperiod] = [YearPeriod]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************


DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearperiod CHAR(6), 
    @year CHAR(4), @period SMALLINT, @week SMALLINT,
    @range SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SET @range = 7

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
    [FYEAR] AS [year], [FPERIOD] AS [fisperiod], 
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
    CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
    [WEEKSTART] AS [weekstart], [WEEKEND] AS [weekend], 
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [key]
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
WHERE [seq] = [anchor]
),


Manager AS (
SELECT  
	[Customer Account], [Manager]
FROM Reporting.datamart.CustManagers
WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
),

InventStmGL AS (
    SELECT
        gl.fiscalyear AS [glyear],
        CAST(RIGHT(gl.fiscalperiod, 2) AS SMALLINT) AS [glperiod],
        s.inventtransid,
        s.itemid,
        SUM(s.[costamountadjustment]) AS [costamountadjustment]
    FROM [LH_CSF_D365_Insights].[master].[inventory_settlement] s
    INNER JOIN (
        SELECT DISTINCT fiscalyear, fiscalperiod, voucher 
        FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions]
        WHERE LEFT(ledgeraccount, 6) = '210000' 
            AND vouchertype = 'Adjustment vouchers'
    ) gl ON gl.voucher = s.voucher
    WHERE s.reference = 'Sales order'
    GROUP BY gl.fiscalyear, CAST(RIGHT(gl.fiscalperiod, 2) AS SMALLINT), s.inventtransid, s.itemid
),


    

Invoices AS (
    SELECT
        [year] + '-P' + [period] AS [yearperiod],
        [year] + '-P' + [period] + '-W' + [periodweek] AS [yearperiodweek],
        h.[custaccount], [salesorder], [salestype], it.[inventlocationid], 
        it.[inventsiteid], l.[itemid], [iscwproduct], it.[batchid],
        (CASE 
		    WHEN [salesresponsible] LIKE 'Natalie%' THEN 'Natalie Choi' 
            WHEN [salesresponsible] IN ('Calvin Liu', 'Cco') THEN 'CalvinLiu - Cco'
		    ELSE [salesresponsible] 
	    END) AS [salesresponsible], [unitprice], [lineamount],
	    -1 * ( ISNULL(it.[qty], 0) / ISNULL(salesunit.[factor], 1) ) AS [salesqty], 
        -1 * ( ISNULL(it.[qty], 0) / ISNULL(uom.[factor], 1) ) AS [qty], 
	    (CASE
	    	WHEN [iscwproduct] = 1 THEN -1 * ISNULL(it.[cwqty], 1)
	        ELSE 0
	    END) AS [cwqty], 
	    (CASE
	    	WHEN c.[emprespnumber] = '000251' AND c.[type] =  'Organization' AND c.[lineofbusinessid] = 'LB035' THEN 0 
	    	ELSE -1 * ( ISNULL([costamountposted], 0) + ISNULL(ism.[costamountadjustment], 0) )
	    END) AS [cost]
    FROM [LH_CSF_D365_Insights].[master].customer_invoice_line l
    INNER JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header h
        ON h.[ordernumber] = l.[salesorder]
        AND [salestype] IN ('Sales order', 'Returned order')
    INNER JOIN FISCALWEEK
        ON CAST(l.[invoicedate] AS DATE) BETWEEN [weekstart] AND [weekend]
    LEFT JOIN [LH_CSF_D365_Insights].[master].[inventory_transactions] it
        ON it.[lotid] = l.[inventtransid]
        AND it.[itemid] = l.[itemid]
        AND it.[type] = 'Sales order'
        AND (it.[issue] = 'Sold' OR it.[receipt] = 'Purchased')
    LEFT JOIN InventStmGL ism
	    ON ism.[inventtransid] = l.[inventtransid]
	    AND ism.[itemid] = l.[itemid]
	    AND ism.[glyear] = [year]
	    AND ism.[glperiod] = [fisperiod]
    LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i
        ON l.[itemid] = i.[itemnumber]
    LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] salesunit
        ON l.[itemid] = salesunit.[itemid]
	    AND l.[salesunit] = salesunit.[fromunit]
        AND salesunit.[tounit] = it.unit
    LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom
        ON l.[itemid] = uom.[itemid]
        AND uom.[tounit] = it.[unit]
        AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)
    LEFT JOIN [LH_CSF_D365_Insights].[master].[customers] c
        ON h.[custaccount] = c.[accountnum]
    WHERE 
        it.[inventlocationid] IN ('B01C', 'T01C', 'C01C')
        AND CAST(l.[invoicedate] AS DATE) <= @end
),

Dataset AS (
    SELECT 
        [yearperiod], [yearperiodweek], [custaccount], i.[salesorder], 
        i.[salestype], i.[inventlocationid], i.[inventsiteid], i.[itemid], 
        i.[iscwproduct], i.[batchid], [salesresponsible], [cost], 
        (CASE WHEN lineamount = 0 THEN 0 ELSE  [unitprice]*[qty] END) AS [amount],
        (CASE WHEN [cwqty] <> 0 THEN [cwqty] ELSE [qty] END) AS [qty]
    FROM Invoices i
 
)


INSERT INTO Reporting.datamart.[SalesByClearanceLocation]
SELECT
	[yearperiod] AS [YearPeriod],
    [yearperiodweek] AS [YearPeriodWeek],
	[itemid] AS [Item], [inventsiteid] AS [Site],
	[inventlocationid] AS [Location], [batchid] AS [Batch],
    (CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END) AS Team,
    (CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND t.[Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager]
	END) AS [Sales Manager], 
    [salesresponsible] AS [Salesperson],
	SUM([amount]) AS [Gross Sales],
	SUM([qty]) AS [Qty Sold],
	SUM([cost]) AS [Cost]
--INTO Reporting.datamart.[SalesByClearanceLocation]
FROM Dataset
LEFT JOIN Manager m
	ON [custaccount] = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = [salesresponsible]
LEFT JOIN Reporting.datamart.SalesManagers sm
	ON sm.[Sales Manager] =
	(CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND t.[Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager]
	END)   
GROUP BY 
	[yearperiod], [yearperiodweek], [itemid], [batchid], [inventsiteid], [inventlocationid], [salesresponsible],
    (CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END),
    (CASE
		WHEN [salesresponsible] = 'Admin Thl' OR ([Manager] IS NULL AND t.[Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager]
	END)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
