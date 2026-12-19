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

DROP TABLE IF EXISTS Reporting.datamart.NextPurchPerItem;

WITH PurchaseOrder AS (
SELECT
	Line.[ordernumber], Header.[purchtype], 
	Header.[purchstatus], Header.[documentstatus], [orderaccount],
	Line.[itemid], ( [purchqty]/ISNULL([factor], 1) ) AS [purchqty], 
	[lineamount], [origcountryregionid],
	CAST([requestedreceiptdate] AS DATE) AS [requestedreceiptdate],
	Line.[currencycode], [inventtransid], 
	Line.[inventsiteid], Line.[inventlocationid], 
	[inventbatchid], [inventstatusid], Line.defaultdimension	
FROM [LH_CSF_D365_Insights].[master].purchase_orders_header Header 
INNER JOIN [LH_CSF_D365_Insights].[master].purchase_orders_line Line
	ON Header.ordernumber = Line.ordernumber
	AND Header.purchtype = Line.purchtype
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] Items
    ON Line.[itemid] = Items.[itemnumber]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] ItemsUOM
    ON Line.[itemid] = ItemsUOM.[itemid]
	AND Line.[purchunit] = ItemsUOM.[tounit]
    AND ItemsUOM.[fromunit] = RIGHT(Items.[uomseqgroupid],2) 
),

Dataset AS (
SELECT
	[ordernumber] AS [PO Number], 
	[orderaccount] AS [Vendor],
	[itemid] AS [Item],
	MAX([requestedreceiptdate]) AS [Est Arrival Date],
	SUM([purchqty]) AS [Qty OnPO], 
	SUM([lineamount]) AS [PO Amount], 
	[currencycode] AS [Currency],  
	[inventtransid] AS [Lot], 
	[inventsiteid] AS [Site],
	[inventlocationid] AS [Location], 
	[inventbatchid] AS [Batch], 
	[inventstatusid] AS [Invent Status]
FROM PurchaseOrder
GROUP BY 
	[ordernumber], [inventsiteid], [itemid],
	[currencycode], [inventtransid], [orderaccount], 
	[inventlocationid], [inventbatchid], 
	[inventstatusid]
),

RankedPO AS (
 SELECT
    [PO Number], [Item], 
    [Est Arrival Date], [Qty OnPO],
	[Lot], [Site],	[Location],
    RANK() OVER (PARTITION BY [Item], [Site] ORDER BY [Est Arrival Date]) AS [Rank]
FROM Dataset
WHERE [Site] IS NOT NULL
)

SELECT 
	[PO Number] AS [Next PO], 
	[Item], [Est Arrival Date], 
	[Qty OnPO], [Lot], [Site], [Location]
INTO Reporting.datamart.NextPurchPerItem
FROM RankedPO 
WHERE [Rank] = 1



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.PurchaseOrderDetails;

TRUNCATE TABLE Reporting.datamart.PurchaseOrderDetails;

DECLARE @asofdate DATE = CAST(GETDATE() AS DATE);


WITH 
FISCALWEEK AS (
SELECT
   [FYEAR] AS [year],
   (CASE 
        WHEN [FPERIOD] > 9 THEN CAST([FPERIOD] AS CHAR(2))
        ELSE CONCAT('0', CAST([FPERIOD] AS CHAR(1)))
    END) AS [period],
    [PERIODWEEK] AS [periodweek],
    [WEEKSTART] AS [weekstart],
    [WEEKEND] AS [weekend]
FROM [Reporting].snapshots.fiscalweek
),

UOM AS (
SELECT 
	[itemid] AS [item], 
	[fromunit] AS [unit], 
	[factor] AS [factor]
FROM [LH_CSF_D365_Insights].[master].products_unit_conversion Con
LEFT JOIN [LH_CSF_D365_Insights].[master].products Items
	ON Items.itemnumber = Con.itemid
WHERE [tounit] = [inventoryunit] 

UNION

SELECT 
	[itemnumber] AS [item], 
	[inventoryunit] AS [unit], 
	1 AS [factor]
FROM [LH_CSF_D365_Insights].[master].products 
),

LargestUom AS (

SELECT
	[item], [unit], [factor]
FROM UOM
INNER JOIN [LH_CSF_D365_Insights].[master].[products] p
    ON [item] = [itemnumber]
    AND [unit] = RIGHT(p.[uomseqgroupid],2) 
),

ItemsBase AS (
SELECT 
	[itemnumber], [searchname],
	[productlifecyclestateid], [origcountryid],
	[shelflife], [bestbefore], [altitemnumber],
	[palletti], [pallethi],[grossdepth], [grossheight], 
	[grosswidth], [depth], [height], [width], [netweight], 
	[unitvolume], [iscwproduct], [producttype], 
	[cwunit], [name], [prodnamefre], [subcategory], [category], 
	[itemgroupname], [brand], [pickingseq], [storagecondcode], 
	[storagecondition], [uomseqgroupid], [buyerid], [buyer], 
	[inventoryunit], [purchasetaxgroup], [purchaseunit], [salestaxgroup],
	[salesunit], [chargesgroup], [chargevolume], [innermultiple],
	[cbsahealthcertificate], [cbsaingredientlist], [cbsaproductlabel],
	[duty], [fishcsnetweight], [fishcommodity], [fishinspectionrate],
	[hscode], [ior], [importpermit], [productdescription], 
	[sfcrcategory], [sfcrlicense], [specialhandling], 
	RIGHT([uomseqgroupid],2) AS [largestuom],
	(CASE WHEN [palletti] < 10 THEN 1 WHEN [palletti] >= 10 THEN 2 END) AS [pallettilen],
	(CASE
		WHEN [pallethi] < 10 THEN 1
		WHEN [pallethi] >= 10 THEN 2 
	END) AS [pallethilen]
FROM [LH_CSF_D365_Insights].[master].products Info
),

Items AS (

SELECT 
	[itemnumber], [searchname], [name], [productlifecyclestateid],
	[subcategory], [category], [itemgroupname], [brand], [storagecondition], 
    [origcountryid], [ior], [largestuom], ISNULL([factor], 1) AS [factor],
	CAST([netweight] AS DECIMAL(19,3)) AS [netweight],
	CAST([unitvolume] AS DECIMAL(19,3)) AS [unitvolume],
	(CASE
		WHEN [pallettilen] = 1 AND [pallethilen] = 1 
			THEN CAST([palletti] AS CHAR(1)) + 'x' + CAST([pallethi] AS CHAR(1))

		WHEN [pallettilen] = 1 AND [pallethilen] = 2 
			THEN CAST([palletti] AS CHAR(1)) + 'x' + CAST([pallethi] AS CHAR(2))

		WHEN [pallettilen] = 2 AND [pallethilen] = 1 
			THEN CAST([palletti] AS CHAR(2)) + 'x' + CAST([pallethi] AS CHAR(1))

		WHEN [pallettilen] = 2 AND [pallethilen] = 2 
			THEN CAST([palletti] AS CHAR(2)) + 'x' + CAST([pallethi] AS CHAR(2))
	END) AS [tixhi],
	[hscode], [cbsahealthcertificate], 
	[cbsaingredientlist], [cbsaproductlabel], [fishcommodity],
	CAST([fishcsnetweight] AS DECIMAL(19,3)) AS [fishcsnetweight], 
	CAST([fishinspectionrate] AS DECIMAL(19,3)) AS [fishinspectionrate],
	CAST([duty] AS DECIMAL(19,3))/100 AS [duty],
	[sfcrcategory], [sfcrlicense], [specialhandling]
FROM ItemsBase i
LEFT JOIN LargestUom u
	ON [item] = itemnumber
WHERE itemgroupname <> 'Service Fee'
),


PurchaseOrder AS (
SELECT
	h.[ordernumber], h.[purchtype], h.[purchstatus], 
	h.[documentstatus], [orderaccount], [purchname], l.[itemid], 
	[origcountryregionid], l.[currencycode], l.[inventsiteid], [purchunit],
	SUM([lineamount]) AS [lineamount],
	SUM([purchqty]/ISNULL([factor], 1)) AS [purchqty],
	CAST([requestedreceiptdate] AS DATE) AS [requestedreceiptdate]
FROM [LH_CSF_D365_Insights].[master].purchase_orders_header h 
INNER JOIN [LH_CSF_D365_Insights].[master].purchase_orders_line l
	ON h.ordernumber = l.ordernumber
	AND h.purchtype = l.purchtype
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i
    ON l.[itemid] = i.[itemnumber]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom
    ON l.[itemid] = uom.[itemid]
	AND l.[purchunit] = uom.[tounit]
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2) 
GROUP BY 
	h.[ordernumber], h.[purchtype], h.[purchstatus], h.[documentstatus], 
	[orderaccount], [purchname], l.[itemid], [requestedreceiptdate],
	[origcountryregionid], l.[currencycode], l.[inventsiteid], [purchunit]
),

ExchangeRate AS (
SELECT 
	[fromcurrencycode], [tocurrencycode], 
	CAST([exchangerate]/100 AS DECIMAL(19,3)) AS [exchangerate],
	CAST([validfrom] AS DATE) AS [validfrom],
	CAST([validto] AS DATE) AS [validto]
FROM [LH_CSF_D365_Insights].[master].[exchange_rate]
WHERE
	[exchangeratetype] = 'Default'
	AND @asOfDate BETWEEN [validfrom] AND [validto]

) 

INSERT INTO Reporting.datamart.PurchaseOrderDetails
SELECT
	[year] + [period] + '0' + CAST([periodweek] AS CHAR(2)) AS [Key], 
	[requestedreceiptdate] AS [Est Arrival Date], [ordernumber] AS [PO Number], 
	[purchtype] AS [Purch Type], [purchstatus] AS [Purch Status], [documentstatus] AS [Doc Status],
	[orderaccount] AS [Vendor], [purchname] AS [Vendor Name], [inventsiteid] AS [Site], [purchqty] AS [Qty OnPO], 
	[lineamount] AS [PO Amount], [currencycode] AS [Currency], ISNULL([exchangerate], 1) AS [Exchange Rate], 
	[lineamount] * ISNULL([exchangerate], 1) AS [PO Amount (CAD)], 
	(CASE
		WHEN [purchqty] = 0 OR [lineamount] * ISNULL([exchangerate], 1) = 0 THEN 0
		ELSE ( [lineamount] * ISNULL([exchangerate], 1) * ISNULL([duty], 0) ) / [purchqty]
	END) AS [Duty$ Per Case],
	(CASE
		WHEN [purchqty] = 0 OR [lineamount] * ISNULL([exchangerate], 1) = 0 THEN 0
		ELSE ( [lineamount] * ISNULL([exchangerate], 1) * ISNULL([duty], 0) )
	END) AS [Duty$ By Item (CAD)],
	[purchunit] AS [UOM], [itemid] AS [Item], [searchname] AS [Sage Item], [name] AS [Item Name], 
	[productlifecyclestateid] AS [Status], [subcategory] AS [Sub-Category], [category] AS [Category], 
	[itemgroupname] AS [Item Group], [brand] AS [Brand], [storagecondition] AS [Storage Cond], 
	[origcountryid] AS [Orig Country], [ior] AS [IOR], [largestuom] AS [Largest UOM], 
	[factor] AS [Factor], [netweight] AS [Net Weight],
	[unitvolume] AS [Unit Volume], [tixhi] AS [TixHi], [hscode] AS [HS Code], 
	[cbsahealthcertificate] AS [CBSA Certificate], [cbsaingredientlist] AS [CBSA Ingredient List], 
	[cbsaproductlabel] AS [CBSA Product Label], [fishcommodity] AS [Fish Commodity], 
	[fishcsnetweight] AS [Fish CS Net Weight], [fishinspectionrate] AS [Fish Inspection Rate],
	[fishcsnetweight] * [fishinspectionrate] AS [Converted Insp Rate per CS],
	[fishcsnetweight] * [fishinspectionrate] * [purchqty] AS [Subtotal Insp Fee $ By Item (CAD)],
	ISNULL([duty], 0) AS [Duty], [sfcrcategory] AS [SFCR Category], 
	[sfcrlicense] AS [SFCR License], [specialhandling] AS [Special Handling]
--INTO Reporting.datamart.PurchaseOrderDetails
FROM PurchaseOrder
LEFT JOIN FISCALWEEK
	ON [requestedreceiptdate] BETWEEN [weekstart] AND [weekend]
LEFT JOIN Items
	ON [itemid] = [itemnumber]
LEFT JOIN ExchangeRate	
	ON [fromcurrencycode] = [currencycode]
WHERE itemid IS NOT NULL


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
