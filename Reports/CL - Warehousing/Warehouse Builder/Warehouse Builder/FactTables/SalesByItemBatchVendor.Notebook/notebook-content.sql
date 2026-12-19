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

--DROP TABLE IF EXISTS Reporting.datamart.[SalesByItemBatchVendor];

TRUNCATE TABLE Reporting.datamart.[SalesByItemBatchVendor];

DECLARE 
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE,
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
    SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
    SET @end = DATEADD(DAY, -1, @asofdate)

SELECT TOP 1
    @year = [FYEAR],
    @period = [FPERIOD],
    @week = [PERIODWEEK],
    @start = [WEEKSTART]
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND];

WITH 

FISCALWEEK AS (
    SELECT
        [FYEAR] AS [year],
        [FPERIOD] AS [fisperiod],
        RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
        CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
        [WEEKSTART] AS [weekstart],
        [WEEKEND] AS [weekend]
    FROM Reporting.snapshots.fiscalweek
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

D365VendBase AS (
    SELECT * FROM (
        SELECT
	        [vendnumber],
	        SUBSTRING(searchname, 2, CHARINDEX(' ', [searchname]) - 2) AS [id],
	        RANK() OVER (PARTITION BY SUBSTRING(searchname, 2, CHARINDEX(' ', [searchname]) - 2) ORDER BY vendnumber) AS [rn]
        FROM [LH_CSF_D365_Insights].[master].vendors
        WHERE 
	        LEFT(searchname, 1) IN ('B', '2')
        ) b WHERE [rn] = 1
),

D365PO AS (
    SELECT DISTINCT
        l.[itemid],
        [inventbatchid] AS [batchid],
        (CASE
            WHEN [orderaccount] = 'V0228' THEN 'V1290'
            WHEN [orderaccount] = 'V0139' THEN 'V0959'
            WHEN [orderaccount] = 'V0081' THEN 'V1084'
            ELSE [orderaccount]
        END) AS [vendnum]
    FROM [LH_CSF_D365_Insights].[master].[purchase_orders_line] l
    INNER JOIN [LH_CSF_D365_Insights].[master].[purchase_orders_header] h
        ON l.[ordernumber] = h.[ordernumber]
    WHERE l.[itemid] IS NOT NULL 
),

SingledItemVend AS (
SELECT
    [itemid], 
    STRING_AGG([vendorid], ', ') AS [vendnum]
FROM (
SELECT 
    [itemid], 
    (CASE
        WHEN [vendorid] = 'V0228' THEN 'V1290'
        WHEN [vendorid] = 'V0139' THEN 'V0959'
        WHEN [vendorid] = 'V0081' THEN 'V1084'
        ELSE [vendorid]
    END) AS [vendorid]
FROM [LH_CSF_D365_Insights].[master].[products_approved_vendor]
WHERE [valid] = 1 
    AND [validto] >= CAST(GETDATE() AS DATE)
GROUP BY 
    [itemid], 
    (CASE
        WHEN [vendorid] = 'V0228' THEN 'V1290'
        WHEN [vendorid] = 'V0139' THEN 'V0959'
        WHEN [vendorid] = 'V0081' THEN 'V1084'
        ELSE [vendorid]
    END)
) b GROUP BY [itemid] HAVING COUNT([vendorid]) = 1
),

SagePO AS (
    SELECT DISTINCT
        RTRIM(p.[itemnumber]) AS [itemid],
        RTRIM(h.PONUMBER) AS [batchid], 
        RTRIM(h.VDCODE) AS VDCODE,
        (CASE 
            WHEN [vendnumber] IS NOT NULL THEN [vendnumber]
            WHEN RTRIM(h.VDCODE) = 'THE001U' THEN 'V0249'
            WHEN RTRIM(h.VDCODE) = 'AMY001U' THEN 'V1059'
            WHEN RTRIM(h.VDCODE) = 'MET001U' THEN 'V0212'
            WHEN RTRIM(h.VDCODE) = 'TID001U' THEN 'V0251'
            WHEN RTRIM(h.VDCODE) = 'KAD001U' THEN 'V0056'
            WHEN RTRIM(h.VDCODE) = 'CLE003U' THEN 'V0027'
            WHEN RTRIM(h.VDCODE) = 'HAN003U' THEN 'V0048'
            WHEN RTRIM(h.VDCODE) = 'GLO003' THEN 'V1332'
            WHEN RTRIM(h.VDCODE) = 'SEA008U' THEN 'V0087'
            WHEN RTRIM(h.VDCODE) = 'ALA002U' THEN 'V0004'
            WHEN RTRIM(h.VDCODE) = 'CAL002U' THEN 'V0018'
            WHEN RTRIM(h.VDCODE) = 'KEW001U' THEN 'V1290'
            ELSE RTRIM(h.VDCODE)  
        END) AS [vendnum]
    FROM (
        SELECT 
            SUBSTRING(VDCODE, 2, LEN(VDCODE)) AS VDCODE,
            PORHSEQ, PONUMBER, 'CAN' AS SOURCECODE
        FROM [LH_CSF_D365_Insights].[cannew].POPORH1
        UNION ALL
        SELECT 
            SUBSTRING(VDCODE, 2, LEN(VDCODE)) AS VDCODE,
            PORHSEQ, PONUMBER, 'SIX' AS SOURCECODE
        FROM [LH_CSF_D365_Insights].[sixnew].POPORH1
    ) h
    INNER JOIN (
        SELECT PORHSEQ, ITEMNO, 'CAN' AS SOURCECODE
        FROM [LH_CSF_D365_Insights].[cannew].POPORL
        UNION ALL
        SELECT PORHSEQ, ITEMNO, 'SIX' AS SOURCECODE
        FROM [LH_CSF_D365_Insights].[sixnew].POPORL
    ) l ON h.PORHSEQ = l.PORHSEQ AND h.SOURCECODE = l.SOURCECODE
    LEFT JOIN [LH_CSF_D365_Insights].[master].products p
        ON RTRIM(l.ITEMNO) = p.searchname
    LEFT JOIN D365VendBase v
        ON RTRIM(h.VDCODE) = id
    WHERE p.[itemnumber] IS NOT NULL
),

BomBase AS (
    SELECT 
        h.[journalid], l.[itemid], 
         (CASE
            WHEN h.[journalid] = 'INJ000001734' AND l.[itemid] = '103037' THEN 'B0002529'
            ELSE l.[inventbatchid]   
        END) AS [batchid], l.[bomline]
    FROM [LH_CSF_D365_Insights].[master].inventory_journal_header h 
    INNER JOIN [LH_CSF_D365_Insights].[master].inventory_journal_line l
        ON h.[journalid] = l.[journalid]
    WHERE h.[journalnameid] = 'BOM'

),

ProdBase AS (
    SELECT 
        h.[prodid], l.[itemid],
         (CASE
            WHEN h.[journalid] = 'PRJ-200076' AND h.[prodid] = 'PROD-200055' THEN 'B0004778'
            ELSE l.[inventbatchid]   
        END) AS [batchid], h.[journalname]
    FROM [LH_CSF_D365_Insights].[master].production_journal_header h 
    INNER JOIN [LH_CSF_D365_Insights].[master].production_journal_line l
        ON h.[journalid] = l.[journalid]
    WHERE l.inventbatchid IS NOT NULL
),

ProdBomVend AS (
    SELECT DISTINCT
        prod.[itemid], prod.[batchid],
        COALESCE(po.accountnum, sv.[vendnum]) AS [vendnum]
    FROM ProdBase prod
    INNER JOIN ProdBase prodline
        ON prod.[prodid] = prodline.[prodid]
        AND prod.[journalname] = 'RAF'
        AND prodline.[journalname] = 'Picking'
    LEFT JOIN [LH_CSF_D365_Insights].[master].inventory_transactions po 
        ON po.[type] = 'Purchase order'
        AND prodline.[itemid] = po.[itemid]
        AND prodline.[batchid] = po.[batchid]
    LEFT JOIN SagePO sv
        ON prodline.[itemid] = sv.[itemid]
        AND prodline.[batchid] = sv.[batchid]
    INNER JOIN [LH_CSF_D365_Insights].[master].products p
        ON prodline.[itemid] = p.[itemnumber]
        AND itemgroupid NOT IN ('028', '300')

    UNION ALL

    SELECT DISTINCT
        bom.[itemid], bom.[batchid],
        COALESCE(po.accountnum, sv.[vendnum]) AS [vendnum]
    FROM BomBase bom
    INNER JOIN BomBase bomline
        ON bom.[journalid] = bomline.[journalid]
        AND bom.[bomline] = 0
        AND bomline.[bomline] = 1
    LEFT JOIN [LH_CSF_D365_Insights].[master].inventory_transactions po 
        ON po.[type] = 'Purchase order'
        AND bomline.[itemid] = po.[itemid]
        AND bomline.[batchid] = po.[batchid]
    LEFT JOIN SagePO sv
        ON bomline.[itemid] = sv.[itemid]
        AND bomline.[batchid] = sv.[batchid]
    INNER JOIN [LH_CSF_D365_Insights].[master].products p
        ON bomline.[itemid] = p.[itemnumber]
        AND itemgroupid NOT IN ('028', '300')

      
),

Invoices AS (
    SELECT
        [year] + [period] + '0' + [periodweek] AS [key], [salesorder], [salestype], 
	    it.[inventlocationid], it.[inventsiteid], l.[itemid], [iscwproduct], it.[batchid],
        (CASE 
		    WHEN [salesresponsible] LIKE 'Natalie%' THEN 'Natalie Choi' 
		    WHEN [salesresponsible] = 'Cco' THEN 'Calvin Liu' 
		    ELSE [salesresponsible] 
	    END) AS [salesresponsible], lineamount, [unitprice],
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
        ON h.[invoicenumber] = l.[invoicenumber]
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
    WHERE l.[invoicedate] <= @end 
       
),

Dataset AS (
    SELECT 
        [key], i.[salesorder], i.[salestype], i.[inventlocationid], i.[inventsiteid], 
        i.[itemid], i.[iscwproduct], i.[batchid], [salesresponsible], [cost], 
        (CASE WHEN lineamount = 0 THEN 0 ELSE  [unitprice]*[salesqty] END) AS [amount],
        (CASE WHEN [cwqty] <> 0 THEN [cwqty] ELSE [qty] END) AS [qty],
        COALESCE(s.vendnum, pmv.vendnum, dv.vendnum, sv.vendnum) AS [vendnum]
    FROM Invoices i
    LEFT JOIN SagePO s
        ON i.[batchid] = s.[batchid]
        AND i.[itemid] = s.[itemid]
    LEFT JOIN D365PO dv
        ON i.[batchid] = dv.[batchid]
        AND i.[itemid] = dv.[itemid]
    LEFT JOIN ProdBomVend pmv
        ON i.[batchid] = pmv.[batchid]
        AND i.[itemid] = pmv.[itemid]
    LEFT JOIN SingledItemVend sv
        ON i.[itemid] = sv.[itemid]
 
)

INSERT INTO Reporting.datamart.[SalesByItemBatchVendor]
SELECT
	[key] AS [Key],
	[itemid] AS [Item],
	[inventsiteid] AS [Site],
	[inventlocationid] AS [Location],
	[batchid] AS [Batch],
    COALESCE([vendnum], 'NA') AS [Vendor],
    [salesresponsible] AS [Salesperson],
	SUM([amount]) AS [Gross Sales],
	SUM([qty]) AS [Qty Sold],
	SUM([cost]) AS [Cost]
--INTO Reporting.datamart.[SalesByItemBatchVendor]
FROM Dataset
GROUP BY 
	[key], [itemid], [batchid], [vendnum],
	[inventsiteid], [inventlocationid], [salesresponsible]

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
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SELECT
    @year = [FYEAR],
	@period = RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2),
	@yearperiod = [FYEAR] + RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2)
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND]

DELETE FROM [Reporting].[datamart].[SalesByItemBatchVendor]
WHERE [Key] LIKE @yearperiod + '%'


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************



DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE,
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
	@week = [PERIODWEEK]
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
        [FYEAR] AS [year],
        [FPERIOD] AS [fisperiod],
        RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
        CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
        [WEEKSTART] AS [weekstart],
        [WEEKEND] AS [weekend]
    FROM Reporting.snapshots.fiscalweek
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

D365VendBase AS (
    SELECT * FROM (
        SELECT
	        [vendnumber],
	        SUBSTRING(searchname, 2, CHARINDEX(' ', [searchname]) - 2) AS [id],
	        RANK() OVER (PARTITION BY SUBSTRING(searchname, 2, CHARINDEX(' ', [searchname]) - 2) ORDER BY vendnumber) AS [rn]
        FROM [LH_CSF_D365_Insights].[master].vendors
        WHERE 
	        LEFT(searchname, 1) IN ('B', '2')
        ) b WHERE [rn] = 1
),

D365PO AS (
    SELECT DISTINCT
        l.[itemid],
        [inventbatchid] AS [batchid],
        (CASE
            WHEN [orderaccount] = 'V0228' THEN 'V1290'
            WHEN [orderaccount] = 'V0139' THEN 'V0959'
            WHEN [orderaccount] = 'V0081' THEN 'V1084'
            ELSE [orderaccount]
        END) AS [vendnum]
    FROM [LH_CSF_D365_Insights].[master].[purchase_orders_line] l
    INNER JOIN [LH_CSF_D365_Insights].[master].[purchase_orders_header] h
        ON l.[ordernumber] = h.[ordernumber]
    WHERE l.[itemid] IS NOT NULL 
),

SingledItemVend AS (
SELECT
    [itemid], 
    STRING_AGG([vendorid], ', ') AS [vendnum]
FROM (
SELECT 
    [itemid], 
    (CASE
        WHEN [vendorid] = 'V0228' THEN 'V1290'
        WHEN [vendorid] = 'V0139' THEN 'V0959'
        WHEN [vendorid] = 'V0081' THEN 'V1084'
        ELSE [vendorid]
    END) AS [vendorid]
FROM [LH_CSF_D365_Insights].[master].[products_approved_vendor]
WHERE [valid] = 1 
    AND [validto] >= CAST(GETDATE() AS DATE)
GROUP BY 
    [itemid], 
    (CASE
        WHEN [vendorid] = 'V0228' THEN 'V1290'
        WHEN [vendorid] = 'V0139' THEN 'V0959'
        WHEN [vendorid] = 'V0081' THEN 'V1084'
        ELSE [vendorid]
    END)
) b GROUP BY [itemid] HAVING COUNT([vendorid]) = 1
),

SagePO AS (
    SELECT DISTINCT
        RTRIM(p.[itemnumber]) AS [itemid],
        RTRIM(h.PONUMBER) AS [batchid], 
        RTRIM(h.VDCODE)  as VDCODE,
        (CASE 
            WHEN [vendnumber] IS NOT NULL THEN [vendnumber]
            WHEN RTRIM(h.VDCODE) = 'THE001U' THEN 'V0249'
            WHEN RTRIM(h.VDCODE) = 'AMY001U' THEN 'V1059'
            WHEN RTRIM(h.VDCODE) = 'MET001U' THEN 'V0212'
            WHEN RTRIM(h.VDCODE) = 'TID001U' THEN 'V0251'
            WHEN RTRIM(h.VDCODE) = 'KAD001U' THEN 'V0056'
            WHEN RTRIM(h.VDCODE) = 'CLE003U' THEN 'V0027'
            WHEN RTRIM(h.VDCODE) = 'HAN003U' THEN 'V0048'
            WHEN RTRIM(h.VDCODE) = 'GLO003' THEN 'V1332'
            WHEN RTRIM(h.VDCODE) = 'SEA008U' THEN 'V0087'
            WHEN RTRIM(h.VDCODE) = 'ALA002U' THEN 'V0004'
            WHEN RTRIM(h.VDCODE) = 'CAL002U' THEN 'V0018'
            WHEN RTRIM(h.VDCODE) = 'KEW001U' THEN 'V1290'
            ELSE RTRIM(h.VDCODE) 
        END) AS [vendnum]
    FROM (
        SELECT 
            SUBSTRING(VDCODE, 2, LEN(VDCODE)) AS VDCODE,
            PORHSEQ, PONUMBER, 'CAN' AS SOURCECODE
        FROM [LH_CSF_D365_Insights].[cannew].POPORH1
        UNION ALL
        SELECT 
            SUBSTRING(VDCODE, 2, LEN(VDCODE)) AS VDCODE,
            PORHSEQ, PONUMBER, 'SIX' AS SOURCECODE
        FROM [LH_CSF_D365_Insights].[sixnew].POPORH1
    ) h
    INNER JOIN (
        SELECT PORHSEQ, ITEMNO, 'CAN' AS SOURCECODE
        FROM [LH_CSF_D365_Insights].[cannew].POPORL
        UNION ALL
        SELECT PORHSEQ, ITEMNO, 'SIX' AS SOURCECODE
        FROM [LH_CSF_D365_Insights].[sixnew].POPORL
    ) l ON h.PORHSEQ = l.PORHSEQ AND h.SOURCECODE = l.SOURCECODE
    LEFT JOIN [LH_CSF_D365_Insights].[master].products p
        ON RTRIM(l.ITEMNO) = p.searchname
    LEFT JOIN D365VendBase v
        ON RTRIM(h.VDCODE) = id
    WHERE p.[itemnumber] IS NOT NULL
),

BomBase AS (
    SELECT 
        h.[journalid], l.[itemid], 
         (CASE
            WHEN h.[journalid] = 'INJ000001734' AND l.[itemid] = '103037' THEN 'B0002529'
            ELSE l.[inventbatchid]   
        END) AS [batchid], l.[bomline]
    FROM [LH_CSF_D365_Insights].[master].inventory_journal_header h 
    INNER JOIN [LH_CSF_D365_Insights].[master].inventory_journal_line l
        ON h.[journalid] = l.[journalid]
    WHERE h.[journalnameid] = 'BOM'

),

ProdBase AS (
    SELECT 
        h.[prodid], l.[itemid],
         (CASE
            WHEN h.[journalid] = 'PRJ-200076' AND h.[prodid] = 'PROD-200055' THEN 'B0004778'
            ELSE l.[inventbatchid]   
        END) AS [batchid], h.[journalname]
    FROM [LH_CSF_D365_Insights].[master].production_journal_header h 
    INNER JOIN [LH_CSF_D365_Insights].[master].production_journal_line l
        ON h.[journalid] = l.[journalid]
    WHERE l.inventbatchid IS NOT NULL
),

ProdBomVend AS (
    SELECT DISTINCT
        prod.[itemid], prod.[batchid],
        COALESCE(po.accountnum, sv.[vendnum]) AS [vendnum]
    FROM ProdBase prod
    INNER JOIN ProdBase prodline
        ON prod.[prodid] = prodline.[prodid]
        AND prod.[journalname] = 'RAF'
        AND prodline.[journalname] = 'Picking'
    LEFT JOIN [LH_CSF_D365_Insights].[master].inventory_transactions po 
        ON po.[type] = 'Purchase order'
        AND prodline.[itemid] = po.[itemid]
        AND prodline.[batchid] = po.[batchid]
    LEFT JOIN SagePO sv
        ON prodline.[itemid] = sv.[itemid]
        AND prodline.[batchid] = sv.[batchid]
    INNER JOIN [LH_CSF_D365_Insights].[master].products p
        ON prodline.[itemid] = p.[itemnumber]
        AND itemgroupid NOT IN ('028', '300')

    UNION ALL

    SELECT DISTINCT
        bom.[itemid], bom.[batchid],
        COALESCE(po.accountnum, sv.[vendnum]) AS [vendnum]
    FROM BomBase bom
    INNER JOIN BomBase bomline
        ON bom.[journalid] = bomline.[journalid]
        AND bom.[bomline] = 0
        AND bomline.[bomline] = 1
    LEFT JOIN [LH_CSF_D365_Insights].[master].inventory_transactions po 
        ON po.[type] = 'Purchase order'
        AND bomline.[itemid] = po.[itemid]
        AND bomline.[batchid] = po.[batchid]
    LEFT JOIN SagePO sv
        ON bomline.[itemid] = sv.[itemid]
        AND bomline.[batchid] = sv.[batchid]
    INNER JOIN [LH_CSF_D365_Insights].[master].products p
        ON bomline.[itemid] = p.[itemnumber]
        AND itemgroupid NOT IN ('028', '300')

      
),

Invoices AS (
    SELECT
        [year] + [period] + '0' + [periodweek] AS [key], [salesorder], [salestype], 
	    it.[inventlocationid], it.[inventsiteid], l.[itemid], [iscwproduct], it.[batchid],
        (CASE 
		    WHEN [salesresponsible] LIKE 'Natalie%' THEN 'Natalie Choi' 
		    WHEN [salesresponsible] = 'Cco' THEN 'Calvin Liu' 
		    ELSE [salesresponsible] 
	    END) AS [salesresponsible], lineamount, [unitprice],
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
        ON h.[invoicenumber] = l.[invoicenumber]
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
    WHERE @start <= l.[invoicedate] AND l.[invoicedate] <= @end 
),

Dataset AS (
    SELECT 
        [key], i.[salesorder], i.[salestype], i.[inventlocationid], i.[inventsiteid], 
        i.[itemid], i.[iscwproduct], i.[batchid], [salesresponsible], [cost], 
        (CASE WHEN lineamount = 0 THEN 0 ELSE  [unitprice]*[salesqty] END) AS [amount],
        (CASE WHEN [cwqty] <> 0 THEN [cwqty] ELSE [qty] END) AS [qty],
        COALESCE(s.vendnum, pmv.vendnum, dv.vendnum, sv.vendnum) AS [vendnum]
    FROM Invoices i
    LEFT JOIN SagePO s
        ON i.[batchid] = s.[batchid]
        AND i.[itemid] = s.[itemid]
    LEFT JOIN D365PO dv
        ON i.[batchid] = dv.[batchid]
        AND i.[itemid] = dv.[itemid]
    LEFT JOIN ProdBomVend pmv
        ON i.[batchid] = pmv.[batchid]
        AND i.[itemid] = pmv.[itemid]
    LEFT JOIN SingledItemVend sv
        ON i.[itemid] = sv.[itemid]
 
)

INSERT INTO Reporting.[datamart].[SalesByItemBatchVendor]
SELECT
	[key] AS [Key],
	[itemid] AS [Item],
	[inventsiteid] AS [Site],
	[inventlocationid] AS [Location],
	[batchid] AS [Batch],
    COALESCE([vendnum], 'NA') AS [Vendor],
    [salesresponsible] AS [Salesperson],
	SUM([amount]) AS [Gross Sales],
	SUM([qty]) AS [Qty Sold],
	SUM([cost]) AS [Cost]
--INTO Reporting.[datamart].[SalesByItemBatchVendor]
FROM Dataset
GROUP BY 
	[key], [itemid], [batchid], [vendnum],
	[inventsiteid], [inventlocationid], [salesresponsible]

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }
