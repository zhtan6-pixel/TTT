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

--DROP TABLE IF EXISTS Reporting.datamart.Items;

TRUNCATE TABLE Reporting.datamart.[Items];

; WITH 

Items AS (
SELECT 
	[itemnumber], [searchname], [name],
	[productlifecyclestateid], [iscwproduct], 
	[subcategory], [category], [itemgroupname], 
	[brand], [storagecondcode], [storagecondition], 
	[origcountryid], [ior], [buyer],
	CAST([palletti] AS SMALLINT) AS [palletti],
	CAST([pallethi] AS SMALLINT) AS [pallethi]
FROM [LH_CSF_D365_Insights].[master].products Info
)
, new_item as (		-- added on July 6, 2026
	select h.journalid , l.itemid, h.posteddatetime
	, ROW_NUMBER() OVER(partition by l.itemid order by h.posteddatetime) rn
	FROM [LH_CSF_D365_Insights].[master].[item_arrival_line] l
	join [LH_CSF_D365_Insights].[master].[item_arrival_header] h
		on h.journalid = l.journalid
	where h.posted = 1	-- first arrival in wms
)
, Dataset AS (

SELECT 
	[itemnumber] AS [Item], 
	[searchname] AS [Sage Item],
	[name] AS [Item Name],
	[productlifecyclestateid] AS [Status],
	[iscwproduct] AS [CW Item],
	LEFT( [subcategory], CHARINDEX(' ', [subcategory]) - 1) AS [Sub-Category Code],
	SUBSTRING( [subcategory], CHARINDEX(' ', [subcategory]) + 1, LEN([subcategory]) ) AS [Sub-Category],
	LEFT( [category], CHARINDEX(' ', [category]) - 1) AS [Category Code],
	SUBSTRING( [category], CHARINDEX(' ', [category]) + 1, LEN([category]) ) AS [Category],
	[itemgroupname] AS [Item Group], 
	[brand] AS [Brand], 
	[storagecondition] AS [Storage Cond], 
	[origcountryid] AS [Orig Country], 
	[ior] AS [IOR],
	[palletti] AS [Ti],
	[pallethi] AS [Hi],
	[buyer] AS [Inventory Planner], 
	is_new = iif(new_item.itemid is not null, 1, 0) -- new listed product <= 180 days; added on July 6, 2026
FROM Items
left join (select itemid from new_item where rn = 1 and datediff(dd, posteddatetime , getdate()) <= 180) new_item -- added on July 6, 2026
	on Items.[itemnumber] = new_item.itemid
)


INSERT INTO Reporting.datamart.Items
SELECT 
	[Item],	[Sage Item], [Item Name],
	[Status], [CW Item], [Sub-Category Code],
	[Sub-Category], [Category Code], 
	(CASE
		WHEN [Category] = 'Cindiments' THEN 'Condiments'
		ELSE [Category]
	END) AS [Category],
	[Item Group], [Brand], [Storage Cond], [Ti], [Hi],
	[Orig Country], [IOR], [Inventory Planner],
	(CASE 
		WHEN [Sage Item] LIKE '[0-9]%' 
			THEN [Item] + ' / ' + [Sage Item] + ' - ' + [Item Name]
		ELSE [Item] + ' - ' + [Item Name]
	END) AS [ItemInfo],
	is_new				-- added on July 6, 2026
--INTO Reporting.datamart.Items
FROM Dataset

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.ItemsChannel;

TRUNCATE TABLE Reporting.datamart.[ItemsChannel];


WITH 
ItemsChannel AS (
SELECT 
    [itemid],
    STRING_AGG([channel],' - ') AS [channel]
FROM [LH_CSF_D365_Insights].[master].[products_channel]
GROUP BY [itemid]
)

INSERT INTO Reporting.datamart.[ItemsChannel]
SELECT 
	[itemid] AS [Item], 
	[channel] AS [Channel]
--INTO Reporting.datamart.ItemsChannel
FROM ItemsChannel


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.ItemsCuisine;

TRUNCATE TABLE Reporting.datamart.[ItemsCuisine];

WITH 
ItemsCuisine AS (
SELECT 
	[itemid], [cuisine]
FROM [LH_CSF_D365_Insights].[master].[products_cuisine]
)

INSERT INTO Reporting.datamart.[ItemsCuisine]
SELECT 
	[itemid] AS [Item], 
	[cuisine] AS [Cuisine]
--INTO Reporting.datamart.ItemsCuisine
FROM ItemsCuisine


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.ItemsBottomPrice;

TRUNCATE TABLE Reporting.datamart.[ItemsBottomPrice];

WITH 
ItemsBottomPrice AS (
SELECT 
	[itemnumber], 
	[site], 
	(CASE 
		WHEN purchasestopped = 1 AND salesstopped = 1 THEN 'Inactive'
		WHEN purchasestopped = 1 AND salesstopped = 0  THEN 'DNO'
    ELSE 'Active' END) AS [status], [bottomprice]
FROM [LH_CSF_D365_Insights].[master].[products_order_setting]
WHERE bottomprice <> 0
)

INSERT INTO Reporting.datamart.[ItemsBottomPrice]
SELECT	
	[itemnumber] AS [Item], 
	[site] AS [Site],
	[status] AS [Status],
	[bottomprice] AS [Bottom Price]
--INTO Reporting.datamart.ItemsBottomPrice
FROM ItemsBottomPrice


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.ItemsPriceList;

TRUNCATE TABLE Reporting.datamart.[ItemsPriceList];

WITH 

ItemsPriceList AS (

SELECT 
	[accountcode], [accountrelation],
	[itemrelation], [amount], [currency], [unitid], 
	CAST([fromdate] AS DATE) AS [fromdate],
	CAST([todate] AS DATE) AS [todate]
FROM [LH_CSF_D365_Insights].[master].[products_sales_price_list]
)

INSERT INTO Reporting.datamart.[ItemsPriceList]
SELECT 
	[itemrelation] AS [Item],
	[accountrelation] AS [Price List],
	[amount] AS [Amount],
	[unitid] AS [Unit],
	[fromdate] AS [Valid From],
	[fromdate] AS [Valid To]
--INTO Reporting.datamart.ItemsPriceList
FROM ItemsPriceList

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.Vendors;

TRUNCATE TABLE Reporting.datamart.[Vendors];

WITH Vendors AS (
SELECT 
	[vendnumber], [vendname], [inventsiteid],
	[inventlocation], [paymmode], [taxgroup],
	[itmcosttypegroupid], [currency], [searchname],
	[vendgroupid], [vendgroup], [plannerid], [planner],
	[dlvtermid], [dlvterm], [paymtermid], [paymterm], [defaultdimension]
FROM [LH_CSF_D365_Insights].[master].[vendors]
) 


INSERT INTO Reporting.datamart.Vendors
SELECT
	[vendnumber] AS [Vendor],
	[vendname] AS [Vendor Name],
	[inventsiteid] AS [Inventory Site],
	[inventlocation] AS [Inventory Location],
	[paymmode] AS [Paymode], 
	[taxgroup] AS [Tax Group],
	[currency] AS [Currency],
	[vendgroup] AS [Vendor Group],
	[planner] AS [Demand Planner],
	[paymterm] AS [Payment Term],
	[vendnumber] + ' - ' + UPPER([vendname]) AS [VendorInfo]
--INTO Reporting.datamart.Vendors
FROM Vendors

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.ItemVendor;

TRUNCATE TABLE Reporting.datamart.[ItemVendor];

WITH 
ItemVendor AS (
SELECT 
	[itemid], 
	(CASE
        WHEN [vendorid] = 'V0228' THEN 'V1290'
        WHEN [vendorid] = 'V0139' THEN 'V0959'
		WHEN [vendorid] = 'V0081' THEN 'V1084'
        ELSE [vendorid]
    END) AS [vendorid],
	CAST([validfrom] AS DATE) AS [validfrom], 
	CAST([validto] AS DATE) AS [validto], [valid],
	RANK() OVER (PARTITION BY [itemid] ORDER BY [vendorid] ASC) AS [rankbyvendor]  
FROM [LH_CSF_D365_Insights].[master].[products_approved_vendor]
)

INSERT INTO Reporting.datamart.[ItemVendor]
SELECT
	[itemid] AS [Item], 
	[vendorid] AS [Vendor],
	[rankbyvendor] AS [Rank By Vend]
--INTO Reporting.datamart.ItemVendor
FROM ItemVendor
WHERE [valid] = 1 AND [validto] >= CAST(GETDATE() AS DATE)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.ItemsUPC;

TRUNCATE TABLE Reporting.datamart.[ItemsUPC];

WITH 
ItemsUPC AS (
SELECT 
	[itemid],
	MAX(CASE WHEN unit = inventoryunit THEN upc ELSE '' END) AS itemupc,
	MAX(CASE WHEN unit = purchaseunit THEN upc ELSE '' END) AS caseupc
FROM [LH_CSF_D365_Insights].[master].[products_upc] UPC
INNER JOIN [LH_CSF_D365_Insights].[master].[products] Items
	ON Items.itemnumber = UPC.itemid
GROUP BY itemid
)

INSERT INTO Reporting.datamart.[ItemsUPC]
SELECT
    [itemid] AS [Item],
    [itemupc] AS [Item UPC],
    [caseupc] AS [Case UPC]
--INTO Reporting.datamart.ItemsUPC
FROM ItemsUPC

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************


DROP TABLE IF EXISTS Reporting.datamart.ItemLocation;


WITH
ItemsLocations AS (
SELECT DISTINCT
    [itemid], [location]
FROM 
    [LH_CSF_D365_Insights].[master].[inventory_onhand]
WHERE 
	[site] IS NOT NULL 
	AND [location] IS NOT NULL 
	AND [inventbatchid] IS NOT NULL 
)

SELECT
	[itemid] AS [Item],
	[location] AS [Location]
INTO Reporting.datamart.ItemLocation
FROM ItemsLocations
ORDER BY 
	[Item], [Location]

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************


-- DROP TABLE IF EXISTS Reporting.datamart.LocationSite;

TRUNCATE TABLE Reporting.datamart.[LocationSite];

WITH
LocationSite AS (
SELECT 
	[inventsiteid], [inventlocationid], 
	[name], [inventlocationtype]
FROM LH_CSF_D365_Insights.[master].warehouses
)

INSERT INTO Reporting.datamart.[LocationSite]
SELECT 
	[inventsiteid] AS [Site],
	[inventlocationid] AS [Location]
-- INTO Reporting.datamart.LocationSite
FROM LocationSite

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.[Locations]; 

TRUNCATE TABLE Reporting.datamart.[Locations];

WITH
Locations AS (
SELECT DISTINCT
	[inventlocationid], [name], [inventlocationtype]
FROM LH_CSF_D365_Insights.[master].warehouses
)

INSERT INTO Reporting.datamart.[Locations]
SELECT DISTINCT
	[inventlocationid] AS [Location],
	[name] AS [Location Name], 
	[inventlocationtype] AS [Location Type]
-- INTO Reporting.datamart.Locations
FROM Locations


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.[Sites];

TRUNCATE TABLE Reporting.datamart.[Sites];

WITH
[Sites] AS (
SELECT 
	inventlocationid,
	inventsiteid, [name]
FROM LH_CSF_D365_Insights.[master].warehouses
WHERE 
	inventsiteid IS NOT NULL 
	AND inventlocationid IS NOT NULL
)

INSERT INTO Reporting.datamart.[Sites]
SELECT DISTINCT
	inventsiteid AS [Site]
--INTO Reporting.datamart.[Sites]
FROM [Sites]

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.[Batches];

TRUNCATE TABLE Reporting.datamart.[Batches];

WITH
ItemsBatch AS (
SELECT DISTINCT
	[batchid]
FROM [LH_CSF_D365_Insights].[master].[inventory_transactions]
WHERE [batchid] IS NOT NULL AND [datephysical] <> '1900-01-01'
)

INSERT INTO Reporting.datamart.[Batches]
SELECT 
	[batchid] AS [Batch]
--INTO Reporting.datamart.[Batches]
FROM ItemsBatch

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.StorageCond;

TRUNCATE TABLE Reporting.datamart.StorageCond;

WITH

Base AS (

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

INSERT INTO Reporting.datamart.StorageCond
SELECT DISTINCT 
	[storagecondcode] AS [StorageCondCode],
	[storagecondition] AS [Storage Cond]
--INTO Reporting.datamart.StorageCond
FROM Base


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
