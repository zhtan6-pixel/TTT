-- Fabric notebook source

-- METADATA ********************

-- META {
-- META   "kernel_info": {
-- META     "name": "sqldatawarehouse"
-- META   },
-- META   "dependencies": {
-- META     "lakehouse": {
-- META       "default_lakehouse": "cd318b2f-d877-4348-b0de-f3cda309d077",
-- META       "default_lakehouse_name": "LH_CSF_D365_Insights",
-- META       "default_lakehouse_workspace_id": "d73eb3f3-afa9-4ba8-82ff-a5e57c213928",
-- META       "known_lakehouses": [
-- META         {
-- META           "id": "cd318b2f-d877-4348-b0de-f3cda309d077"
-- META         }
-- META       ]
-- META     },
-- META     "warehouse": {
-- META       "default_warehouse": "ebce9a5a-4772-88cf-4219-d1795d4bcc61",
-- META       "known_warehouses": [
-- META         {
-- META           "id": "ebce9a5a-4772-88cf-4219-d1795d4bcc61",
-- META           "type": "Datawarehouse"
-- META         }
-- META       ]
-- META     }
-- META   }
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.WarehouseBluePallet;

TRUNCATE TABLE Reporting.datamart.WarehouseBluePallet;

WITH

Packslip AS (
SELECT
	PACKSLIP AS packslip, SUM(QTY) AS [qty]
FROM LH_CSF_D365_Insights.wms.SHIPDETL_ALL WHERE [PRODUCT] IN ('A1','A2')
GROUP BY PACKSLIP

),

Dataset AS (

SELECT
	CAST(sh.shippingdaterequested AS DATE) AS shippingdaterequested, CAST(sh.deliverydate AS DATE) AS deliverydate,
	ISNULL((
			SELECT (CASE WHEN MAX(registrationnumber) <> '' THEN MAX(registrationnumber) ELSE 'UNKNOWN' END) AS registrationnumber 
			FROM LH_CSF_D365_Insights.[master].customers_address_registration 
			WHERE customers_address_registration.accountnum = ih.custaccount AND customers_address_registration.[type] = 'CHEP CLASSIFICATION'
			),'') AS chep,
	ISNULL((
			SELECT MAX(registrationnumber) 
			FROM LH_CSF_D365_Insights.[master].customers_address_registration 
			WHERE customers_address_registration.accountnum =ih.custaccount AND customers_address_registration.[type] = 'CHEP ACCOUNT'
			),'') AS chepacc,
	ih.custaccount, c.searchname, c.custname, ISNULL(p.qty,0) AS qty ,ih.ordernumber, 
	ISNULL(sh.customerref,'') AS custponumber, 1 AS ordercount, ih.printmgmtsiteid,
	(CASE WHEN ih.printmgmtsiteid = 'ON' THEN '4000580780-Canda Six Fortune Enterprise Co Ltd' ELSE '4000565554-Canda Six Fortune Enterprise Co Ltd' END) AS [location],
	'OUT' AS direction, '4001-48x 40 CHEP Pallets' AS equipment
FROM LH_CSF_D365_Insights.[master].customer_invoice_header ih
LEFT JOIN LH_CSF_D365_Insights.[master].sales_orders_header sh
	ON sh.ordernumber = ih.ordernumber
LEFT JOIN LH_CSF_D365_Insights.[master].customers c 
	ON c.accountnum = ih.custaccount
LEFT JOIN Packslip p
	ON p.packslip = ih.ordernumber
WHERE sh.shippingdaterequested IS NOT NULL AND sh.deliverydate IS NOT NULL AND p.qty > 0
)

INSERT INTO Reporting.datamart.WarehouseBluePallet
SELECT
	shippingdaterequested AS [Requested Ship Date], deliverydate AS [Delivery Date],
	chep AS [Class], chepacc AS [CHEP Account], custaccount AS [Customer], 
	searchname AS [Customer Search Name], custname AS [Customer Name], qty AS [Quantity], 
	ordernumber AS [Order Num], custponumber AS [Purch Num], ordercount AS [Num Of Orders], 
	printmgmtsiteid AS [Site], [location] AS [Location], direction AS [Direction], equipment AS [Equipment]
--INTO Reporting.datamart.WarehouseBluePallet
FROM Dataset

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
