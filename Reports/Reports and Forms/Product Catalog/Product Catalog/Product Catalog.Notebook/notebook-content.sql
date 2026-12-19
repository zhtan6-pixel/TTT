-- Fabric notebook source

-- METADATA ********************

-- META {
-- META   "kernel_info": {
-- META     "name": "sqldatawarehouse"
-- META   },
-- META   "dependencies": {
-- META     "warehouse": {
-- META       "default_warehouse": "bab79c5a-9e28-4d56-9143-a3a8d74d6c49",
-- META       "known_warehouses": [
-- META         {
-- META           "id": "bab79c5a-9e28-4d56-9143-a3a8d74d6c49",
-- META           "type": "Lakewarehouse"
-- META         }
-- META       ]
-- META     }
-- META   }
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.ProductCatalogProducts;

DELETE FROM Reporting.master.ProductCatalogProducts;

INSERT INTO Reporting.master.ProductCatalogProducts(
    ItemNo,SearchName,ItemDesc,ItemChiDesc,MasterCaseUnit,SalesTax,Pallet,
    GrossWeight,CountryOfOrigin,ItemUPC,CaseUPC,
    Category,Subcategory,Brand,Channel,Cuisine,SalesSite
)
SELECT 
[itemnumber] AS ItemNo,
[searchname] AS SearchName,
CASE WHEN productdescription is null THEN LEFT([name],30)
    WHEN [productdescription] like '% X %' THEN
    LEFT(LEFT([productdescription],LEN(LEFT([productdescription], CHARINDEX(' X ', [productdescription])-1)) - CHARINDEX(' ',REVERSE(LEFT([productdescription], CHARINDEX(' X ', [productdescription])-1)))),30)
    ELSE [productdescription] END AS ItemDesc,
REPLACE(REPLACE([prodnamechi],char(10),''),char(13),'') AS ItemChiDesc,	
/*CASE WHEN [productdescription] like '% X %' THEN
    RIGHT([productdescription],LEN([productdescription]) - LEN(LEFT([productdescription], CHARINDEX(' X ', [productdescription])-1)) + CHARINDEX(' ',REVERSE(LEFT([productdescription], CHARINDEX(' X ', [productdescription])-1))))
    ELSE '' END AS MasterCaseUnit,*/
mastercaseunit AS MasterCaseUnit,
[salestaxgroup] AS SalesTax,
CONCAT([palletti],' X ',[pallethi]) AS Pallet,
FORMAT(ROUND([netweight]+[taraweight],4),'0.####') AS GrossWeight,
ISNULL([origcountryid],'No Country') AS CountryOfOrigin,
pu.ItemUPC,
cu.CaseUPC,
[category] AS Category,
[subcategory] AS Subcategory,
CASE WHEN brand is null THEN 'NB' ELSE brand END AS Brand,
ISNULL(pch.channel,'No Channel') AS Channel,
ISNULL(pcu.cuisine,'No Cuisine') AS Cuisine,
s.SalesSite
--INTO Reporting.master.ProductCatalogProducts
FROM [LH_CSF_D365_Insights].[master].[products]
INNER JOIN (
    
        SELECT itemnumber AS itemid,'AB' AS SalesSite
        FROM [LH_CSF_D365_Insights].[master].[products]
        WHERE populateincatalogab = 'yes'

        UNION ALL

        SELECT itemnumber AS itemid,'BC' AS SalesSite
        FROM [LH_CSF_D365_Insights].[master].[products]
        WHERE populateincatalogbc = 'yes'

        UNION ALL 

        SELECT itemnumber AS itemid,'ON' AS SalesSite
        FROM [LH_CSF_D365_Insights].[master].[products]
        WHERE populateincatalogon = 'yes'
   
) s ON s.itemid=itemnumber
LEFT JOIN (SELECT itemid,upc AS ItemUPC FROM [LH_CSF_D365_Insights].[master].[products_upc] WHERE type='Product UPC') pu ON itemnumber=pu.itemid
LEFT JOIN (SELECT itemid,upc AS CaseUPC FROM [LH_CSF_D365_Insights].[master].[products_upc] WHERE type='Case UPC') cu ON itemnumber=cu.itemid
LEFT JOIN (
    SELECT itemid, 
    CASE WHEN STRING_AGG(channel, ', ') WITHIN GROUP (ORDER BY channel) ='Food Service, Retail' THEN 'Both'
        ELSE STRING_AGG(channel, ', ') WITHIN GROUP (ORDER BY channel) END  AS channel
    FROM [LH_CSF_D365_Insights].[master].[products_channel]
    GROUP BY itemid
) pch ON pch.itemid=itemnumber
LEFT JOIN (
    SELECT itemid,STRING_AGG(cuisine, ', ') WITHIN GROUP (ORDER BY cuisine) AS cuisine
    FROM [LH_CSF_D365_Insights].[master].[products_cuisine]
    GROUP BY itemid
) pcu ON pcu.itemid=itemnumber
WHERE [category] not like '27%'
AND [category] not like '28%'
ORDER BY [itemnumber]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.ProductCatalogProductsPriceList;
DELETE FROM Reporting.master.ProductCatalogProductsPriceList;

INSERT INTO Reporting.master.ProductCatalogProductsPriceList(   
    PriceList,ItemNo,SearchName,ItemDesc,ItemChiDesc,MasterCaseUnit,SalesTax,Pallet,
    GrossWeight,CountryOfOrigin,ItemUPC,CaseUPC,
    Category,Subcategory,Brand,Channel,Cuisine
)
SELECT s.pricelist AS PriceList,
[itemnumber] AS ItemNo,
[searchname] AS SearchName,
CASE WHEN productdescription is null THEN [name]
    WHEN [productdescription] like '% X %' THEN
    LEFT([productdescription],LEN(LEFT([productdescription], CHARINDEX(' X ', [productdescription])-1)) - CHARINDEX(' ',REVERSE(LEFT([productdescription], CHARINDEX(' X ', [productdescription])-1))))
    ELSE [productdescription] END AS ItemDesc,
REPLACE(REPLACE([prodnamechi],char(10),''),char(13),'') AS ItemChiDesc,	
/*CASE WHEN [productdescription] like '% X %' THEN
    RIGHT([productdescription],LEN([productdescription]) - LEN(LEFT([productdescription], CHARINDEX(' X ', [productdescription])-1)) + CHARINDEX(' ',REVERSE(LEFT([productdescription], CHARINDEX(' X ', [productdescription])-1))))
    ELSE '' END AS MasterCaseUnit,*/
mastercaseunit AS MasterCaseUnit,
[salestaxgroup] AS SalesTax,
CONCAT([palletti],' X ',[pallethi]) AS Pallet,
FORMAT(ROUND([netweight]+[taraweight],4),'0.####') AS GrossWeight,
[origcountryid] AS CountryOfOrigin,
pu.ItemUPC,
cu.CaseUPC,
[category] AS Category,
[subcategory] AS Subcategory,
CASE WHEN brand is null THEN 'NB' ELSE brand END AS Brand,
pch.channel AS Channel,
pcu.cuisine AS Cuisine
--INTO Reporting.master.ProductCatalogProductsPriceList
FROM [LH_CSF_D365_Insights].[master].[products]
INNER JOIN (
    --SELECT itemid,STRING_AGG(site, ', ') WITHIN GROUP (ORDER BY site) AS SalesSite
    --FROM (
        SELECT itemnumber AS itemid,'AB' AS site
        FROM [LH_CSF_D365_Insights].[master].[products]
        WHERE populateincatalogab = 'yes'

        UNION ALL

        SELECT itemnumber AS itemid,'BC' AS site
        FROM [LH_CSF_D365_Insights].[master].[products]
        WHERE populateincatalogbc = 'yes'

        UNION ALL 

        SELECT itemnumber AS itemid,'ON' AS site
        FROM [LH_CSF_D365_Insights].[master].[products]
        WHERE populateincatalogon = 'yes'
    --) AS Temp
    --GROUP BY itemid
) st ON st.itemid=itemnumber
INNER JOIN (SELECT distinct accountrelation AS pricelist,itemrelation
        FROM [LH_CSF_D365_Insights].[master].[products_sales_price_list]) s ON s.itemrelation=itemnumber
LEFT JOIN (SELECT itemid,upc AS ItemUPC FROM [LH_CSF_D365_Insights].[master].[products_upc] WHERE type='Product UPC') pu ON itemnumber=pu.itemid
LEFT JOIN (SELECT itemid,upc AS CaseUPC FROM [LH_CSF_D365_Insights].[master].[products_upc] WHERE type='Case UPC') cu ON itemnumber=cu.itemid
LEFT JOIN (
    SELECT itemid, 
    CASE WHEN STRING_AGG(channel, ', ') WITHIN GROUP (ORDER BY channel) ='Food Service, Retail' THEN 'Both'
        ELSE STRING_AGG(channel, ', ') WITHIN GROUP (ORDER BY channel) END  AS channel
    FROM [LH_CSF_D365_Insights].[master].[products_channel]
    GROUP BY itemid
) pch ON pch.itemid=itemnumber
LEFT JOIN (
    SELECT itemid,STRING_AGG(cuisine, ', ') WITHIN GROUP (ORDER BY cuisine) AS cuisine
    FROM [LH_CSF_D365_Insights].[master].[products_cuisine]
    GROUP BY itemid
) pcu ON pcu.itemid=itemnumber
WHERE (LEFT(s.pricelist,2) not in ('BC','ON','AB') or st.site like '%' + LEFT(s.pricelist, 2) + '%')


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.ProductCatalogImages;
DELETE FROM Reporting.master.ProductCatalogImages;

INSERT INTO Reporting.master.ProductCatalogImages(
	ItemNo,ChopImage,[Order]
)
SELECT [itemcode] AS ItemNo,
CASE WHEN [order]=1 THEN RIGHT([image],LEN([image])-22) ELSE [image] END AS ChopImage,
[order] AS [Order]
--INTO Reporting.master.ProductCatalogImages
FROM [LH_CSF_D365_Insights].[master].[products_images_sharepoint]
WHERE [itemcode] IN (
	SELECT [itemnumber] FROM [LH_CSF_D365_Insights].[master].[products] 
	WHERE [populateincatalogbc] = 'yes' or [populateincatalogab] = 'yes' or [populateincatalogon] = 'yes'
)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

INSERT INTO Reporting.master.ProductCatalogImages(
	ItemNo,ChopImage,[Order]
)
SELECT distinct p.ItemNo,
CASE WHEN [order]=1 THEN RIGHT([image],LEN([image])-22) ELSE [image] END AS ChopImage,
i.[order] AS [Order]
FROM Reporting.master.ProductCatalogProducts p
CROSS JOIN (
	SELECT * FROM [LH_CSF_D365_Insights].[master].[products_images_sharepoint]
	WHERE itemcode='999999') i
WHERE p.ItemNo NOT IN (

	SELECT distinct ItemNo FROM Reporting.master.ProductCatalogImages
)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.ProductCatalogPriceList;
DELETE FROM Reporting.master.ProductCatalogPriceList;
INSERT INTO Reporting.master.ProductCatalogPriceList(
    PriceList
)
SELECT DISTINCT PriceList
--INTO Reporting.master.ProductCatalogPriceList
FROM Reporting.master.ProductCatalogProductsPriceList

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.ProductCatalogBrand;
DELETE FROM Reporting.master.ProductCatalogBrand;

INSERT INTO Reporting.master.ProductCatalogBrand(
    Brand
)
SELECT DISTINCT Brand
--INTO Reporting.master.ProductCatalogBrand
FROM Reporting.master.ProductCatalogProducts

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.ProductCatalogCountry;
DELETE FROM Reporting.master.ProductCatalogCountry;
INSERT INTO Reporting.master.ProductCatalogCountry(
    CountryOfOrigin,CountryName
)
SELECT DISTINCT CountryOfOrigin,c.shortname AS CountryName
--INTO Reporting.master.ProductCatalogCountry
FROM Reporting.master.ProductCatalogProducts
LEFT JOIN LH_CSF_D365_Insights.master.country c ON c.countryregionid=CountryOfOrigin 
WHERE CountryOfOrigin is not null

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.ProductCatalogCategory;
DELETE FROM Reporting.master.ProductCatalogCategory;
INSERT INTO Reporting.master.ProductCatalogCategory(
    Category
)
SELECT DISTINCT Category
--INTO Reporting.master.ProductCatalogCategory
FROM Reporting.master.ProductCatalogProducts

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.ProductCatalogChannel;
DELETE FROM Reporting.master.ProductCatalogChannel;
INSERT INTO Reporting.master.ProductCatalogChannel(
    Channel
)
SELECT DISTINCT Channel
--INTO Reporting.master.ProductCatalogChannel
FROM Reporting.master.ProductCatalogProducts
WHERE Channel is not null

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.ProductCatalogCuisine;
DELETE FROM Reporting.master.ProductCatalogCuisine;

INSERT INTO Reporting.master.ProductCatalogCuisine (
    Cuisine
)
SELECT DISTINCT cuisine AS Cuisine
--INTO Reporting.master.ProductCatalogCuisine
FROM [LH_CSF_D365_Insights].[master].[products_cuisine]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
