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

-- GenerateReportWMSBinLocation

--DROP TABLE IF EXISTS Reporting.master.WMSBinLocation;
DELETE FROM Reporting.master.WMSBinLocation;
WITH D365_BatchOrigin AS(

	SELECT itemid,batchid,type,referenceid,p.Vendor
	FROM (
		SELECT itemid,batchid,type,
		CASE WHEN type='Inventory adjustment' THEN batchid ELSE referenceid END AS referenceid,
		ROW_NUMBER()OVER(PARTITION BY itemid,batchid ORDER BY CASE WHEN type='Purchase order' THEN CONCAT(1,'-',recid) ELSE CONCAT(2,'-',recid) END) AS Pick
		FROM LH_CSF_D365_Insights.master.inventory_transactions
		WHERE receipt IN ('Purchased','Received') AND batchid!='B9999999'
		AND type not in ('Weighted average inventory closing','Sales order')
	) AS temp
	LEFT JOIN (SELECT ordernumber,CONCAT(orderaccount,' - ',purchname) AS Vendor FROM LH_CSF_D365_Insights.master.purchase_orders_header) p ON temp.type='Purchase order' AND referenceid=p.ordernumber
	WHERE  Pick=1 AND type in ('Purchase order','Inventory adjustment')
)

INSERT INTO Reporting.master.WMSBinLocation (
PRODUCT
,WAREHOUSE
,BINLABEL
,QUANTITY
,PACKSIZE
,EXTENDED_SITE
,EXTENDED_PONUMBER
,PO_NUM
,EXTENDED
,EXPIRYDATE
,CLIENTNAME
,COMMENT_IN
,RESERVED
,PLANNER
,VENDOR
)


SELECT
BINLOCAT.PRODUCT
,BINLOCAT.WAREHOUSE
,BINLOCAT.BINLABEL
,BINLOCAT.QUANTITY
,BINLOCAT.PACKSIZE
,CASE WHEN CHARINDEX('/',BINLOCAT.EXTENDED) > 0 
THEN
SUBSTRING(BINLOCAT.EXTENDED,CHARINDEX('/',BINLOCAT.EXTENDED) + 1,2)
ELSE
''
END AS EXTENDED_SITE
,CASE WHEN CHARINDEX('/',BINLOCAT.EXTENDED) > 0 
THEN
REVERSE(SUBSTRING(REVERSE(BINLOCAT.EXTENDED),1,CHARINDEX('/',REVERSE(BINLOCAT.EXTENDED)) - 1))
ELSE
''
END AS EXTENDED_PONUMBER
,BINLOCAT.PO_NUM
,BINLOCAT.EXTENDED
,CONVERT(VARCHAR,BINLOCAT.DATECREATE,23) AS EXPIRYDATE
,BINLOCAT.CLIENTNAME
,BINLOCAT.COMMENT_IN
,BINLOCAT.RESERVED
,ISNULL(v.planner,'VACANT') AS PLANNER
,b.Vendor AS VENDOR
--INTO Reporting.master.WMSBinLocation
FROM LH_CSF_D365_Insights.wms.BINLOCAT 
LEFT JOIN LH_CSF_D365_Insights.master.products p
	ON p.itemnumber=BINLOCAT.PRODUCT
LEFT JOIN LH_CSF_D365_Insights.master.vendors v
	ON v.vendnumber=p.primaryvendorid
LEFT JOIN D365_BatchOrigin b ON b.itemid= BINLOCAT.PRODUCT
	AND b.batchid=CASE WHEN CHARINDEX('/',BINLOCAT.EXTENDED) > 0 THEN REVERSE(SUBSTRING(REVERSE(BINLOCAT.EXTENDED),1,CHARINDEX('/',REVERSE(BINLOCAT.EXTENDED)) - 1)) ELSE '' END
WHERE BINLOCAT.PRODUCT NOT IN ('A1','A2','B1','B2')

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
