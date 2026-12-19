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

--DROP TABLE IF EXISTS Reporting.datamart.[LclDirectShipment];

TRUNCATE TABLE Reporting.datamart.[LclDirectShipment];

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
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND];


WITH
GIT AS (
SELECT 
	CAST([expecteddate] AS DATE) AS [expecteddate], [status],
	[transrefid] AS [purchnum], [gitid], [voyageid], 
	[voystatus], [shipcontainerid], g.[itemid], 
	[qty] / NULLIF(ISNULL([factor], 1), 0) AS [qty]
FROM LH_CSF_D365_Insights.[master].goods_in_transit_orders g 
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i
    ON g.[itemid] = i.[itemnumber]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom
    ON g.[itemid] = uom.[itemid]
	AND i.[inventoryunit] = uom.[tounit]
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2) 
WHERE inventlocationid IN ('B99A', 'T99A') AND [status] = 'In transit'

),

PriceList AS (
SELECT 
	[accountrelation], [itemrelation], 
	[amount] AS [unitpricelist]
FROM [LH_CSF_D365_Insights].[master].[products_sales_price_list]
WHERE 
	[accountrelation]  = 'LCL'
	AND [fromdate] = '1900-01-01' 
	AND [todate] = '1900-01-01'

),

SO AS (
SELECT
    h.[ordernumber], h.salesstatus, [inventtransid],
	[custaccount], l.[customerref], [custname],
	l.[itemid], [salesqty], l.[salesunit], [netamount],
	CAST([createddatetime] AS DATE) AS [createddatetime]
FROM [LH_CSF_D365_Insights].[master].[sales_orders_line] l
INNER JOIN [LH_CSF_D365_Insights].[master].[sales_orders_header] h
    ON l.[ordernumber] = h.[ordernumber]
LEFT JOIN [LH_CSF_D365_Insights].[master].customers c
	ON c.[accountnum] = h.[custaccount]
WHERE 
	h.salesstatus = 'Open order'
	AND l.inventlocationid IN ('B99A', 'T99A')
	AND subsegment = 'LOBLAW WH'
),


Dataset AS (

SELECT
	l.[inventsiteid], l.[ordernumber] AS [purhnum], h.[purchstatus], 
	l.[customerref], l.[itemid], [externalitemid], l.[name], [lineamount], 
	( [purchqty]/ NULLIF(ISNULL([factor], 1), 0) ) AS [purchqty], 
	l.[currencycode], s.[ordernumber], s.[salesstatus], s.[salesqty], 
	s.[salesunit], [unitpricelist], s.[netamount], s.[createddatetime],
	g.[status], g.[gitid], g.[voyageid], g.[voystatus], g.[shipcontainerid], g.[qty],
	CAST(h.[createddatetime] AS DATE) AS [purchcreateddate],
	CAST(h.[onboarddate] AS DATE) AS [onboarddate],
	CAST([requestedreceiptdate] AS DATE) AS [requestedreceiptdate], g.[expecteddate]
FROM [LH_CSF_D365_Insights].[master].purchase_orders_header h 
INNER JOIN [LH_CSF_D365_Insights].[master].purchase_orders_line l
	ON h.ordernumber = l.ordernumber
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i
    ON l.[itemid] = i.[itemnumber]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom
    ON l.[itemid] = uom.[itemid]
	AND l.[purchunit] = uom.[tounit]
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2) 
INNER JOIN SO s
	ON l.customerref LIKE '%' + s.customerref + '%'
	AND l.itemid = s.itemid
LEFT JOIN [LH_CSF_D365_Insights].[master].products_customer_external_description e
	ON i.[itemnumber] = e.itemid
	AND s.custaccount = e.custrelation
LEFT JOIN PriceList p
	ON s.itemid = p.itemrelation
LEFT JOIN GIT g
	ON l.ordernumber = g.[purchnum]
	AND l.itemid = g.[itemid]
WHERE 
	l.inventlocationid IN ('B99A', 'T99A')
)

INSERT INTO Reporting.datamart.[LclDirectShipment] 
SELECT 
	[inventsiteid] AS [Site], [purhnum] AS [PO Num], [purchstatus] AS [PO Status],
	[ordernumber] AS [SO Num], [salesstatus] AS [SO Status], [customerref] AS [Customer Reference],
	[itemid] AS [Item], [externalitemid] AS [Article], [name] AS [Item Name], [purchqty] AS [PO Quantity],
	[lineamount]  AS [PO Amount], [currencycode] AS [Currency], [unitpricelist] AS [Unit Price List], 
	[salesqty] AS [SO Quantity], [netamount] AS [SO Amount], [status] AS [GIT Satus], [gitid] AS [GIT], 
	[voyageid] AS [Voyage], [voystatus] AS [Voyage satus], [shipcontainerid] AS [Ship Container], 
	[qty] AS [GIT Quantity], [purchcreateddate] AS [PO Created  Date], [onboarddate] AS [On Board Date],
	[requestedreceiptdate] AS [ETA Date], [expecteddate] AS [GIT - ETA Date]
--INTO Reporting.datamart.[LclDirectShipment]
FROM Dataset


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
