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

--DROP TABLE Reporting.master.ItemDuplicatedArtNumbers;
DELETE FROM Reporting.master.ItemDuplicatedArtNumbers;

With ExternalDesc AS (
	SELECT fd.banner,e.externalitemid,e.itemid,p.name,p.searchname,CONCAT(e.custrelation,' - ',c.custname) AS customer
	FROM master.products_customer_external_description e
	LEFT JOIN master.customers c ON c.accountnum=e.custrelation
	LEFT JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
	LEFT JOIN master.products p ON p.itemnumber=e.itemid
	WHERE e.externalitemid is not null
	--ORDER BY e.itemid,fd.banner,e.externalitemid
)

INSERT INTO Reporting.master.ItemDuplicatedArtNumbers(
	Banner,ArtNumber,ItemNo,Searchname,ItemName,Item,Customer
)
SELECT banner AS Banner,
externalitemid AS ArtNumber,
itemid AS ItemNo,
searchname AS Searchname,
name AS ItemName,
CONCAT(itemid,' - ',name,' (',searchname,')') AS Item,
customer AS Customer 
--INTO Reporting.master.ItemDuplicatedArtNumbers
FROM ExternalDesc 
WHERE CONCAT(externalitemid,banner) IN (
	SELECT CONCAT(externalitemid,banner)
	FROM ExternalDesc
	GROUP BY externalitemid,banner
	HAVING count(distinct itemid)>1
)
ORDER BY externalitemid,banner





-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
