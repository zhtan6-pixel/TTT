-- Fabric notebook source

-- METADATA ********************

-- META {
-- META   "kernel_info": {
-- META     "name": "sqldatawarehouse"
-- META   },
-- META   "dependencies": {
-- META     "lakehouse": {
-- META       "default_lakehouse_name": "",
-- META       "default_lakehouse_workspace_id": ""
-- META     },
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

--DROP TABLE IF EXISTS Reporting.master.ItemSalesTradeAgreement;
DELETE FROM Reporting.master.ItemSalesTradeAgreement;
INSERT INTO Reporting.master.ItemSalesTradeAgreement(
	[Site]
      ,[PriceList]
      ,[Category]
      ,[Brand]
      ,[ItemNo]
      ,[ItemName]
      ,[Item]
      ,[Unit]
      ,[Amount]
      ,[ButtomPrice]
      ,[SalesStopped]
      ,[SalesUnit]
      ,[InvUnit]
      ,[Conversion]
      ,[Factor]
      ,[FromDate]
      ,[ToDate]
      ,[FindNext]
      ,[Status]
      ,[Error]
      ,[Duplicated]
      ,[ModifiedOn]
      ,recid
)

SELECT
--st.site AS [Site],
coalesce(s.site, '') AS [Site], 
s.accountrelation AS PriceList,
p.category AS Category,
p.brand AS Brand,
p.itemnumber AS ItemNo,
p.name AS ItemName,
CASE WHEN p.searchname is not null THEN CONCAT(p.itemnumber,' - ',p.name,' (',p.searchname,')') 
 ELSE CONCAT(p.itemnumber,' - ',p.name) END AS Item,
s.unitid AS Unit,
CAST(s.amount AS DECIMAL(8,2))  AS Amount,
o.bottomprice AS ButtomPrice,
CASE WHEN o.salesstopped=0 THEN 'No' ELSE 'Yes' END SalesStopped,
p.salesunit AS SalesUnit,
p.inventoryunit AS InvUnit,
CASE WHEN p.itemnumber='101797' THEN 'EA PK' ELSE ISNULL(u.conversion,p.inventoryunit) END AS Conversion,
CASE WHEN p.itemnumber='101797' THEN '1-1' ELSE ISNULL(u.factor,'1') END AS Factor,
s.fromdate AS FromDate,
s.todate AS ToDate,
CASE WHEN s.findnext=1 THEN 'Yes' ELSE 'No' END AS FindNext,
CASE WHEN fromdate='1900-01-01' AND CAST(GETDATE() AS DATE)<= todate THEN 'Active'
	WHEN todate='1900-01-01' AND CAST(GETDATE() AS DATE)>=fromdate THEN 'Active'
	WHEN CAST(GETDATE() AS DATE) BETWEEN fromdate AND todate THEN 'Active' ELSE 'Inactive' END AS Status,
CASE WHEN p.itemnumber='101797' AND CHARINDEX(s.unitid,'EA PK')=0 THEN 'Yes'
      WHEN p.itemnumber='101797' AND CHARINDEX(s.unitid,'EA PK')!=0 THEN 'No'
      WHEN CHARINDEX(s.unitid,ISNULL(u.conversion,p.inventoryunit))=0 THEN 'Yes' ELSE 'No' END AS Error,
CAST('No' AS VARCHAR(3)) AS Duplicated,
s.modifiedon AS ModifiedOn,
s.recid
--INTO Reporting.master.ItemSalesTradeAgreement
FROM master.products_sales_price_list s
LEFT JOIN master.products p ON s.itemrelation=p.itemnumber
CROSS JOIN (SELECT distinct site FROM master.products_order_setting) st 
LEFT JOIN master.products_order_setting o ON o.site=st.site AND  o.itemnumber=s.itemrelation
LEFT JOIN (
	SELECT u.itemid,
	CONCAT(p.inventoryunit,' ',STRING_AGG(u.fromunit,' ') WITHIN GROUP(ORDER BY u.factor)) AS conversion,
	CAST(CONCAT('1-',STRING_AGG(CAST(u.factor AS INT),'-') WITHIN GROUP(ORDER BY u.factor)) AS VARCHAR(50)) AS factor
	FROm master.products_unit_conversion u
	LEFT JOIN master.products p ON u.itemid=p.itemnumber
	WHERE p.inventoryunit=u.tounit
	GROUP BY u.itemid,p.inventoryunit
) u ON u.itemid=s.itemrelation
WHERE LEFT(s.accountrelation,2)=st.site OR LEFT(s.accountrelation,2) not in ('BC','ON','AB')

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- CELL ********************

-- July 17, 2026 DO NOT USE. Mandy ask to modify the logic and she want to put on hold. 
DELETE FROM Reporting.master.ItemSalesTradeAgreement;

INSERT INTO Reporting.master.ItemSalesTradeAgreement(
	[Site]
      ,[PriceList]
      ,[Category]
      ,[Brand]
      ,[ItemNo]
      ,[ItemName]
      ,[Item]
      ,[Unit]
      ,[Amount]
      ,[ButtomPrice]
      ,[SalesStopped]
      ,[SalesUnit]
      ,[InvUnit]
      ,[Conversion]
      ,[Factor]
      ,[FromDate]
      ,[ToDate]
      ,[FindNext]
      ,[Status]
      ,[Error]
      ,[Duplicated]
      ,[ModifiedOn]
      ,recid
)

SELECT
--st.site AS [Site],
coalesce(s.site, '') AS [Site], 
s.accountrelation AS PriceList,
p.category AS Category,
p.brand AS Brand,
p.itemnumber AS ItemNo,
p.name AS ItemName,
CASE WHEN p.searchname is not null THEN CONCAT(p.itemnumber,' - ',p.name,' (',p.searchname,')') 
ELSE CONCAT(p.itemnumber,' - ',p.name) END AS Item,
s.unitid AS Unit,
CAST(s.amount AS DECIMAL(8,2))  AS Amount,
o.bottomprice AS ButtomPrice,
CASE WHEN o.salesstopped=0 THEN 'No' ELSE 'Yes' END SalesStopped,
p.salesunit AS SalesUnit,
p.inventoryunit AS InvUnit,
CASE WHEN p.itemnumber='101797' THEN 'EA PK' ELSE ISNULL(u.conversion,p.inventoryunit) END AS Conversion,
CASE WHEN p.itemnumber='101797' THEN '1-1' ELSE ISNULL(u.factor,'1') END AS Factor,
s.fromdate AS FromDate,
s.todate AS ToDate,
CASE WHEN s.findnext=1 THEN 'Yes' ELSE 'No' END AS FindNext,
CASE WHEN fromdate='1900-01-01' AND CAST(GETDATE() AS DATE)<= todate THEN 'Active'
    WHEN todate='1900-01-01' AND CAST(GETDATE() AS DATE)>=fromdate THEN 'Active'
    WHEN CAST(GETDATE() AS DATE) BETWEEN fromdate AND todate THEN 'Active' ELSE 'Inactive' END AS Status,
CASE WHEN p.itemnumber='101797' AND CHARINDEX(s.unitid,'EA PK')=0 THEN 'Yes'
    WHEN p.itemnumber='101797' AND CHARINDEX(s.unitid,'EA PK')!=0 THEN 'No'
    WHEN CHARINDEX(s.unitid,ISNULL(u.conversion,p.inventoryunit))=0 THEN 'Yes' ELSE 'No' END AS Error,
CAST('No' AS VARCHAR(3)) AS Duplicated,
s.modifiedon AS ModifiedOn,
s.recid
FROM master.products_sales_price_list s
LEFT JOIN master.products p ON s.itemrelation=p.itemnumber
    --CROSS JOIN (SELECT distinct site FROM master.products_order_setting) st 
LEFT JOIN master.products_order_setting o ON s.site=o.site AND  o.itemnumber=s.itemrelation
LEFT JOIN (
    SELECT u.itemid,
    CONCAT(p.inventoryunit,' ',STRING_AGG(u.fromunit,' ') WITHIN GROUP(ORDER BY u.factor)) AS conversion,
    CAST(CONCAT('1-',STRING_AGG(CAST(u.factor AS INT),'-') WITHIN GROUP(ORDER BY u.factor)) AS VARCHAR(50)) AS factor
    FROm master.products_unit_conversion u
    LEFT JOIN master.products p ON u.itemid=p.itemnumber
    WHERE p.inventoryunit=u.tounit
    GROUP BY u.itemid,p.inventoryunit
) u ON u.itemid=s.itemrelation
WHERE LEFT(s.accountrelation,2) in ('BC','ON','AB')   -- NON-LCL, NON-WMT products

UNION 

SELECT
--st.site AS [Site],
coalesce(s.site, o.site) AS [Site], 
s.accountrelation AS PriceList,
p.category AS Category,
p.brand AS Brand,
p.itemnumber AS ItemNo,
p.name AS ItemName,
CASE WHEN p.searchname is not null THEN CONCAT(p.itemnumber,' - ',p.name,' (',p.searchname,')') 
ELSE CONCAT(p.itemnumber,' - ',p.name) END AS Item,
s.unitid AS Unit,
CAST(s.amount AS DECIMAL(8,2))  AS Amount,
o.bottomprice AS ButtomPrice,
CASE WHEN o.salesstopped=0 THEN 'No' ELSE 'Yes' END SalesStopped,
p.salesunit AS SalesUnit,
p.inventoryunit AS InvUnit,
CASE WHEN p.itemnumber='101797' THEN 'EA PK' ELSE ISNULL(u.conversion,p.inventoryunit) END AS Conversion,
CASE WHEN p.itemnumber='101797' THEN '1-1' ELSE ISNULL(u.factor,'1') END AS Factor,
s.fromdate AS FromDate,
s.todate AS ToDate,
CASE WHEN s.findnext=1 THEN 'Yes' ELSE 'No' END AS FindNext,
CASE WHEN fromdate='1900-01-01' AND CAST(GETDATE() AS DATE)<= todate THEN 'Active'
    WHEN todate='1900-01-01' AND CAST(GETDATE() AS DATE)>=fromdate THEN 'Active'
    WHEN CAST(GETDATE() AS DATE) BETWEEN fromdate AND todate THEN 'Active' ELSE 'Inactive' END AS Status,
CASE WHEN p.itemnumber='101797' AND CHARINDEX(s.unitid,'EA PK')=0 THEN 'Yes'
    WHEN p.itemnumber='101797' AND CHARINDEX(s.unitid,'EA PK')!=0 THEN 'No'
    WHEN CHARINDEX(s.unitid,ISNULL(u.conversion,p.inventoryunit))=0 THEN 'Yes' ELSE 'No' END AS Error,
CAST('No' AS VARCHAR(3)) AS Duplicated,
s.modifiedon AS ModifiedOn,
s.recid
FROM master.products_sales_price_list s
LEFT JOIN master.products p ON s.itemrelation=p.itemnumber
    --CROSS JOIN (SELECT distinct site FROM master.products_order_setting) st -- removed on July 17, 2026
RIGHT JOIN master.products_order_setting o ON o.itemnumber=s.itemrelation
LEFT JOIN (
    SELECT u.itemid,
    CONCAT(p.inventoryunit,' ',STRING_AGG(u.fromunit,' ') WITHIN GROUP(ORDER BY u.factor)) AS conversion,
    CAST(CONCAT('1-',STRING_AGG(CAST(u.factor AS INT),'-') WITHIN GROUP(ORDER BY u.factor)) AS VARCHAR(50)) AS factor
    FROm master.products_unit_conversion u
    LEFT JOIN master.products p ON u.itemid=p.itemnumber
    WHERE p.inventoryunit=u.tounit
    GROUP BY u.itemid,p.inventoryunit
) u ON u.itemid=s.itemrelation
WHERE s.accountrelation in ('LCL', 'WMT')   -- LCL, WMT products

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************

UPDATE Reporting.master.ItemSalesTradeAgreement
SET Duplicated = 'Yes'
WHERE Status='Active'
AND CONCAT(ItemNo,PriceList,Unit,Site) IN (

	SELECT CONCAT(ItemNo,PriceList,Unit,Site) FROM
	Reporting.master.ItemSalesTradeAgreement
	WHERE Status='Active'
	GROUP BY CONCAT(ItemNo,PriceList,Unit,Site)
	HAVING count(*)>1
);

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
