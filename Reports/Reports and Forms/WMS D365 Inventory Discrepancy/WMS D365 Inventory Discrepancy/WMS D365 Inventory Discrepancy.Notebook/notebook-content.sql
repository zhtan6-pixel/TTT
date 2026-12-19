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

--DROP TABLE IF EXISTS Reporting.master.WMSD365InventoryDiscrepancy;
DELETE FROM Reporting.master.WMSD365InventoryDiscrepancy;

WITH D365_Inventory AS (
	SELECT site AS [Site],
	ISNULL([location],'') AS [Warehouse],
	i.itemid AS [ItemNo],
	p.name AS [ItemName],
	p.costgroupid AS CostGroup,
	ISNULL(inventbatchid,'') AS BatchNumber,
	CAST(b.expdate AS Date) AS D365ExpiryDate,
	SUM(fincostamount) AS FinCostAmt,
	SUM(physicalinvent) AS D365QtyInvUnit,
	CASE WHEN p.inventoryunit=p.purchaseunit THEN SUM(physicalinvent) ELSE SUM(physicalinvent)/u.factor END AS D365QtyPurUnit,
	p.inventoryunit AS InvUnit,
	p.purchaseunit AS PurUnit,
	MAX(i.modifiedon) AS D365ModifiedOn
	FROM master.inventory_onhand i 
	LEFT JOIN master.products p ON i.itemid=p.itemnumber
	LEFT JOIN master.products_unit_conversion u ON i.itemid=u.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
	LEFT JOIN master.inventory_batches b ON b.itemid=i.itemid AND b.batchid=i.inventbatchid
	GROUP BY i.itemid,site,location,inventbatchid,p.name,p.inventoryunit,b.expdate,p.costgroupid,p.purchaseunit,u.factor
),
D365_BatchOrigin AS(

	SELECT itemid,batchid,type,referenceid
	FROM (
		SELECT itemid,batchid,type,
		CASE WHEN type='Inventory adjustment' THEN batchid ELSE referenceid END AS referenceid,
		ROW_NUMBER()OVER(PARTITION BY itemid,batchid ORDER BY CASE WHEN type='Purchase order' THEN CONCAT(1,'-',recid) ELSE CONCAT(2,'-',recid) END) AS Pick
		FROM master.inventory_transactions
		WHERE receipt is not null AND batchid!='B9999999'
		AND type not in ('Weighted average inventory closing','Sales order')
	) AS temp
	WHERE  Pick=1 AND type in ('Purchase order','Inventory adjustment','Transfer order receive')
),
WMS_Inventory AS (

SELECT RIGHT(LEFT(w.EXTENDED,CHARINDEX('/',w.EXTENDED)+2),2) AS [Site],
	w.WAREHOUSE AS Warehouse,
	w.[PRODUCT] AS ItemNo,
	p.[name] AS ItemName,
	p.costgroupid AS CostGroup,
	CASE WHEN LEN(w.EXTENDED)-LEN(REPLACE(w.EXTENDED, '/', ''))=2 THEN RIGHT(w.[EXTENDED],CHARINDEX('/',REVERSE(EXTENDED))-1) ELSE '' END AS BatchNumber,
	MIN(CAST(w.[DATECREATE] AS DATE)) AS WMSExpiryDate,
	SUM(QUANTITY*PACKSIZE) AS WMSQtyInvUnit,
	CASE WHEN p.inventoryunit=p.purchaseunit THEN SUM(QUANTITY*PACKSIZE) ELSE SUM(QUANTITY*PACKSIZE)/u.factor END AS WMSQtyPurUnit,
	p.inventoryunit AS InvUnit,
	p.purchaseunit AS PurUnit,
	MIN(w.PO_NUM) AS PONumber
FROM [LH_CSF_D365_Insights].[wms].[BINLOCAT] w
INNER JOIN [LH_CSF_D365_Insights].[master].[products] p ON w.PRODUCT=p.itemnumber
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] u ON w.PRODUCT=u.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
GROUP BY CASE WHEN LEN(w.EXTENDED)-LEN(REPLACE(w.EXTENDED, '/', ''))=2 THEN RIGHT(w.[EXTENDED],CHARINDEX('/',REVERSE(EXTENDED))-1) ELSE '' END,
	RIGHT(LEFT(w.EXTENDED,CHARINDEX('/',w.EXTENDED)+2),2),
	w.WAREHOUSE,w.[PRODUCT],p.inventoryunit,p.[name],p.costgroupid,p.purchaseunit,u.factor

)

INSERT INTO Reporting.master.WMSD365InventoryDiscrepancy(
    DataSource,Site,Warehouse,Item,CostGroup,PONumber,BatchNumber,
	WMSExpiryDate,WMSQtyInvUnit,InvUnit,WMSQtyPurUnit,PurUnit,
	D365ExpiryDate,FinCostAmt,D365QtyInvUnit,D365QtyPurUnit,
	DiffQtyInvUnit,DiffQtyPurUnit,
	D365ModifiedOn,SameExpiry,SameQty,InvPlanner
)
SELECT * 
--INTO Reporting.master.WMSD365InventoryDiscrepancy
FROM (
SELECT CASE WHEN d.ItemNo IS NULL THEN 'WMS' ELSE 'WMS & D365' END AS DataSource,
w.Site,w.Warehouse,CONCAT(w.ItemNo,' - ',w.ItemName) AS Item,w.CostGroup,w.PONumber,w.BatchNumber,
w.WMSExpiryDate,w.WMSQtyInvUnit,w.InvUnit,w.WMSQtyPurUnit,w.PurUnit,
d.D365ExpiryDate,d.FinCostAmt,d.D365QtyInvUnit,d.D365QtyPurUnit,
CASE WHEN d.ItemNo IS NOT NULL THEN ABS(w.WMSQtyInvUnit-d.D365QtyInvUnit) ELSE NULL END AS DiffQtyInvUnit,
CASE WHEN d.ItemNo IS NOT NULL THEN ABS(w.WMSQtyPurUnit-d.D365QtyPurUnit) ELSE NULL END AS DiffQtyPurUnit,
d.D365ModifiedOn,
CASE WHEN d.ItemNo IS NULL THEN NULL
	WHEN w.WMSExpiryDate!=d.D365ExpiryDate THEN 0 
	ELSE 1 END AS SameExpiry,
CASE WHEN d.ItemNo IS NULL THEN NULL
	WHEN w.WMSQtyInvUnit!=d.D365QtyInvUnit THEN 0 
	ELSE 1 END AS SameQty,
ISNULL(v.planner,'VACANT') AS InvPlanner
FROM WMS_Inventory w
LEFT JOIN D365_Inventory d ON w.ItemNo=d.ItemNo AND w.BatchNumber=d.BatchNumber AND w.Warehouse=d.Warehouse AND w.Site=d.Site
LEFT JOIN master.products p ON p.itemnumber=w.ItemNo
LEFt JOIN master.vendors v ON p.primaryvendorid=v.vendnumber
/*LEFT JOIN (
	SELECT itemnumber,site,invplanner 
	FROM master.products_order_setting
	WHERE site in ('BC','ON')
) ip ON w.ItemNo=ip.itemnumber AND ((ip.site='BC' AND w.Site IN ('AB','BC')) OR (ip.site='ON'AND ip.site=w.Site))*/

UNION ALL 

SELECT CASE WHEN w.ItemNo IS NULL THEN 'D365' ELSE 'WMS & D365' END AS DataSource,
d.Site,d.Warehouse,CONCAT(d.ItemNo,' - ',d.ItemName) AS Item,d.CostGroup,do.referenceid AS PONumber,d.BatchNumber,
w.WMSExpiryDate,w.WMSQtyInvUnit,d.InvUnit,w.WMSQtyPurUnit,d.PurUnit,
d.D365ExpiryDate,d.FinCostAmt,d.D365QtyInvUnit,d.D365QtyPurUnit,
NULL AS DiffQtyInvUnit,
NULL AS DiffQtyPurUnit,
d.D365ModifiedOn,
NULL AS SameExpiry,
NULL AS SameQty,
ISNULL(v.planner,'VACANT') AS InvPlanner
FROM D365_Inventory d
LEFT JOIN master.products p ON p.itemnumber=d.ItemNo
LEFt JOIN master.vendors v ON p.primaryvendorid=v.vendnumber
/*LEFT JOIN (
	SELECT itemnumber,site,invplanner 
	FROM master.products_order_setting
	WHERE site in ('BC','ON')
) ip ON d.ItemNo=ip.itemnumber AND ((ip.site='BC' AND d.Site IN ('AB','BC')) OR (ip.site='ON'AND ip.site=d.Site))*/
LEFT JOIN D365_BatchOrigin do ON do.itemid=d.ItemNo AND do.batchid=d.BatchNumber
LEFT JOIN WMS_Inventory w ON w.ItemNo=d.ItemNo AND w.BatchNumber=d.BatchNumber AND w.Warehouse=d.Warehouse AND w.Site=d.Site
WHERE w.ItemNo is null AND d.D365QtyInvUnit !=0 AND d.Warehouse not like '%GIT'
) AS Temp



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.WMSExpiryDiscrepancy;
DELETE FROM Reporting.master.WMSExpiryDiscrepancy;

With WMSFull AS (
SELECT RIGHT(LEFT(w.EXTENDED,CHARINDEX('/',w.EXTENDED)+2),2) AS [Site],
	w.WAREHOUSE AS Warehouse,
	w.[PRODUCT] AS ItemNo,
	p.[name] AS ItemName,
	p.costgroupid AS CostGroup,
	CASE WHEN LEN(w.EXTENDED)-LEN(REPLACE(w.EXTENDED, '/', ''))=2 THEN RIGHT(w.[EXTENDED],CHARINDEX('/',REVERSE(EXTENDED))-1) ELSE '' END AS BatchNumber,
	CAST(w.[DATECREATE] AS DATE) AS WMSExpiryDate,
	QUANTITY*PACKSIZE AS WMSQtyInvUnit,
	CASE WHEN p.inventoryunit=p.purchaseunit THEN QUANTITY*PACKSIZE ELSE QUANTITY*PACKSIZE/u.factor END AS WMSQtyPurUnit,
	p.inventoryunit AS InvUnit,
	p.purchaseunit AS PurUnit,
	w.PO_NUM AS PONumber
FROM [LH_CSF_D365_Insights].[wms].[BINLOCAT] w
INNER JOIN [LH_CSF_D365_Insights].[master].[products] p ON w.PRODUCT=p.itemnumber
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] u ON w.PRODUCT=u.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
)
INSERT INTO Reporting.master.WMSExpiryDiscrepancy(
    Site,Warehouse,ItemNo,Item,CostGroup,BatchNumber,WMSExpiryDate,WMSQtyInvUnit,WMSQtyPurUnit,InvUnit,PurUnit,PONumber,InvPlanner
)
SELECT w.[Site],w.Warehouse,w.ItemNo,CONCAT(w.ItemNo,' - ',w.ItemName) AS Item,
w.CostGroup,w.BatchNumber,w.WMSExpiryDate,w.WMSQtyInvUnit,w.WMSQtyPurUnit,w.InvUnit,w.PurUnit,w.PONumber,
ISNULL(v.planner,'VACANT') AS InvPlanner
--INTO Reporting.master.WMSExpiryDiscrepancy
FROM WMSFull w
LEFT JOIN master.products p ON p.itemnumber=w.ItemNo
LEFt JOIN master.vendors v ON p.primaryvendorid=v.vendnumber
/*LEFT JOIN (
	SELECT itemnumber,site,invplanner 
	FROM master.products_order_setting
	WHERE site in ('BC','ON')
) ip ON w.ItemNo=ip.itemnumber AND ((ip.site='BC' AND w.Site IN ('AB','BC')) OR (ip.site='ON'AND ip.site=w.Site)) */
WHERE CONCAT(ItemNo,BatchNumber) IN ( 
    SELECT CONCAT(ItemNo,BatchNumber)
    FROM WMSFull
    GROUP BY CONCAT(ItemNo,BatchNumber)
    HAVING count(DISTINCT WMSExpiryDate)>1
)
ORDER BY ItemNo,BatchNumber

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
