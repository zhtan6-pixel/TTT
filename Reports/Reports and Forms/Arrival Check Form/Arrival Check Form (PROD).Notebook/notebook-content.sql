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

--DROP TABLE IF EXISTS Reporting.master.ArrivalCheckHeader;
DELETE FROM Reporting.master.ArrivalCheckHeader;
With BOMOrigin AS (
    SELECT * FROM (
        SELECT h.journalid,l.finisheditemlot,l.itemid,l.lotid,l.inventbatchid,
        vl.voyageid,vl.vendname,vl.shipcontainerid,vl.shipcontainertypeid,vl.shiptheirsealnum,
        ROW_NUMBER()OVER(PARTITION BY h.journalid ORDER BY l.finisheditemlot) AS pick
        FROM master.inventory_journal_header h
        INNER JOIN master.inventory_journal_line l ON h.journalid=l.journalid
        LEFT JOIN master.products p ON p.itemnumber=l.itemid
        LEFT JOIN (
            SELECT t.itemid,t.batchid,t.lotid,t.referencelotid ,vn.vendname,
            vl.voyageid,vl.shipcontainerid,vl.shipcontainertypeid,vl.shiptheirsealnum,
            ROW_NUMBER()OVER(PARTITION BY t.itemid,t.batchid ORDER BY t.recid) AS pick
            FROM master.inventory_transactions t
            LEFT JOIN master.voyages_line vl ON vl.inventtransid=t.lotid
			LEFT JOIN master.voyages_header vh ON vh.voyageid=vl.voyageid
			LEFT JOIN master.vendors vn ON vn.vendnumber=vh.shipcompany
            WHERE t.type='Purchase order'
        ) vl ON vl.pick=1 AND l.itemid=vl.itemid AND l.inventbatchid=vl.batchid
        WHERE h.journaltype='BOM'
        AND l.bomline=1
        AND p.costgroupid='RM'
    ) AS temp
    WHERE pick=1
),
HeaderRaw AS (

    SELECT *,ROW_NUMBER()OVER(PARTITION BY PONumber,journalid ORDER BY VoyageNumber DESC) AS pick

    FROM (
        SELECT h.journalid,h.inventtransrefid AS PONumber,v.voyageid AS VoyageNumber,
        LEFT(p.requestedreceiptdate,10) AS ETADate,p.orderer AS InventoryPlanner,p.customerref AS Comments,
        vn.vendname AS Carrier,l.shipcontainerid AS ShippingContainer,l.shipcontainertypeid AS ContainerType,
        l.shiptheirsealnum AS SealNumber,
        v.shipnoofpallets AS NoOfPallet,
        p.inventsiteid AS Site
        FROM LH_CSF_D365_Insights.master.item_arrival_header h
        INNER JOIN LH_CSF_D365_Insights.master.purchase_orders_header p ON h.inventtransrefid=p.ordernumber
        LEFT JOIN LH_CSF_D365_Insights.master.voyages_header v ON v.bookingref=h.inventtransrefid
        LEFT JOIN LH_CSF_D365_Insights.master.voyages_line l ON v.voyageid=l.voyageid
        LEFT JOIN LH_CSF_D365_Insights.master.vendors vn ON vn.vendnumber=v.shipcompany
        WHERE h.reference IN ('Purchase order')
        AND p.requestedreceiptdate >= DATEADD(DAY, -300, GETDATE())

        UNION

        SELECT h.journalid,g.transrefid AS PONumber,v.voyageid AS VoyageNumber,
        LEFT(p.requestedreceiptdate,10) AS ETADate,p.orderer AS InventoryPlanner,p.customerref AS Comments,
        vn.vendname AS Carrier,l.shipcontainerid AS ShippingContainer,l.shipcontainertypeid AS ContainerType,
        l.shiptheirsealnum AS SealNumber,
        v.shipnoofpallets AS NoOfPallet,
        p.inventsiteid AS Site
        FROM LH_CSF_D365_Insights.master.item_arrival_line il
        INNER JOIN LH_CSF_D365_Insights.master.item_arrival_header h ON il.journalid=h.journalid
        INNER JOIN LH_CSF_D365_Insights.master.goods_in_transit_orders g ON il.inventtransrefid=g.gitid AND g.transtype='Purchase order'
        INNER JOIN LH_CSF_D365_Insights.master.purchase_orders_header p ON g.transrefid=p.ordernumber
        LEFT JOIN LH_CSF_D365_Insights.master.voyages_header v ON v.voyageid=g.voyageid
        LEFT JOIN LH_CSF_D365_Insights.master.voyages_line l ON v.voyageid=l.voyageid
        LEFT JOIN LH_CSF_D365_Insights.master.vendors vn ON vn.vendnumber=v.shipcompany
        WHERE h.reference IN ('Goods in transit')
        AND p.requestedreceiptdate >= DATEADD(DAY, -300, GETDATE())

        UNION

        SELECT h.journalid,h.inventtransrefid AS PONumber,'' AS VoyageNumber,
        LEFT(t.receivedate,10) AS ETADate,t.createdby AS InventoryPlanner,t.description_custom AS Comments,
        t.dlvmodeid AS Carrier,'' AS ShippingContainer,'' AS ContainerType,
        '' AS SealNumber,
        '' AS NoOfPallet,
        t.tosite AS Site
        FROM LH_CSF_D365_Insights.master.item_arrival_header h 
        INNER JOIN LH_CSF_D365_Insights.master.transfer_orders_header t ON h.inventtransrefid=t.transferid 
        WHERE h.reference IN ('Transfer order receive')
        AND t.receivedate >= DATEADD(DAY, -300, GETDATE())

        UNION

        SELECT h.journalid,h.inventtransrefid AS PONumber,'' AS VoyageNumber,
        LEFT(p.dlvdate,10) AS ETADate,p.createdby AS InventoryPlanner,'' AS Comments,
        '' AS Carrier,'' AS ShippingContainer,'' AS ContainerType,
        '' AS SealNumber,
        '' AS NoOfPallet,
        p.inventsiteid AS Site
        FROM LH_CSF_D365_Insights.master.item_arrival_header h 
        INNER JOIN LH_CSF_D365_Insights.master.production_orders p ON h.inventtransrefid=p.prodid
        WHERE h.reference IN ('Production')
        AND p.dlvdate >= DATEADD(DAY, -300, GETDATE())

        UNION

        SELECT h.journalid,h.inventtransrefid AS PONumber,'' AS VoyageNumber,
        LEFT(p.transdate,10) AS ETADate,p.posteduserid AS InventoryPlanner,p.description AS Comments,
        vl.vendname AS Carrier, vl.shipcontainerid AS ShippingContainer,vl.shipcontainertypeid AS ContainerType,
        vl.shiptheirsealnum AS SealNumber,
        '' AS NoOfPallet,
        p.inventsiteid AS Site
        FROM LH_CSF_D365_Insights.master.item_arrival_header h 
        INNER JOIN (
            SELECT h.journalid,h.journaltype,h.posteddatetime,h.posteduserid,h.inventsiteid,h.description,MIN(l.transdate) AS transdate
            FROM LH_CSF_D365_Insights.master.inventory_journal_header h
            INNER JOIN LH_CSF_D365_Insights.master.inventory_journal_line l ON h.journalid=l.journalid
            GROUP BY h.journalid,h.journaltype,h.posteddatetime,h.posteduserid,h.inventsiteid,h.description
        ) p ON h.inventtransrefid=p.journalid AND p.journaltype='BOM'
        LEFT JOIN BOMOrigin vl ON vl.journalid=h.inventtransrefid
        WHERE h.reference IN ('BOM')
        AND p.transdate >= DATEADD(DAY, -300, GETDATE())

    ) AS Temp
)


INSERT INTO Reporting.master.ArrivalCheckHeader (
    [Key],journalid,PONumber,POBarCode,VoyageNumber,ETADate,InventoryPlanner,Comments,Carrier,ShippingContainer,ContainerType,SealNumber,NoOfPallet,Site
)
SELECT CONCAT(PONumber,' / ',journalid) AS [Key],journalid,PONumber,PONumber AS POBarCode,VoyageNumber,ETADate,InventoryPlanner,Comments,Carrier,ShippingContainer,ContainerType,SealNumber,NoOfPallet,Site
--INTO Reporting.master.ArrivalCheckHeader
FROM HeaderRaw 
WHERE pick =1 


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.ArrivalCheckLine;
DELETE FROM Reporting.master.ArrivalCheckLine;

INSERT INTO Reporting.master.ArrivalCheckLine (
    [Key],journalid,PONumber,Item,Location,[Hold],Barcode,CaseBarcode,StorageCondition,Qty,Unit,CWQty,CWUnit,Lot,Pallet,ExpiryDate,ProductName,Ingredient,Weight,ProductOrigin,ProductDistributed
)
SELECT *,' ' AS ProductName,' ' AS Ingredient,' ' AS Weight,' ' AS ProductOrigin, ' ' AS ProductDistributed
--INTO Reporting.master.ArrivalCheckLine
FROM (
SELECT CONCAT(h.inventtransrefid,' / ',l.journalid) AS [Key],l.journalid,h.inventtransrefid AS PONumber,
CONCAT(l.itemid,'-',p.name) AS Item,l.inventlocationid AS Location,
CASE WHEN p.specialhandling='CFIA Inspection' THEN 'CFIA'
    WHEN p.specialhandling='Product Hold' THEN 'Hold'
    ELSE p.specialhandling END AS Hold,
u1.upc AS Barcode,u2.upc AS CaseBarcode,
p.storagecondcode AS StorageCondition,
CASE WHEN uom.factor is null THEN l.qty ELSE l.qty/uom.factor END AS Qty,
p.purchaseunit AS Unit, l.cwqty AS CWQty,p.cwunit AS CWUnit,
l.inventbatchid AS Lot,
CONCAT(p.palletti,' X ',p.pallethi) AS Pallet,
LEFT(b.expdate,10) AS ExpiryDate
FROM LH_CSF_D365_Insights.master.item_arrival_line l 
INNER JOIN LH_CSF_D365_Insights.master.item_arrival_header h ON l.journalid=h.journalid
INNER JOIN LH_CSF_D365_Insights.master.purchase_orders_header ph ON h.inventtransrefid=ph.ordernumber
LEFT JOIN LH_CSF_D365_Insights.master.products p ON p.itemnumber=l.itemid
LEFT JOIN LH_CSF_D365_Insights.master.inventory_batches b ON b.itemid=l.itemid AND l.inventbatchid=b.batchid
LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u1 ON u1.itemid=l.itemid AND u1.unit=p.inventoryunit
LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u2 ON u2.itemid=l.itemid AND u2.unit=p.purchaseunit
LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion uom ON uom.fromunit=p.purchaseunit AND uom.tounit=p.inventoryunit AND uom.itemid=l.itemid
WHERE h.reference IN ('Purchase order') AND ph.requestedreceiptdate >= DATEADD(DAY, -300, GETDATE())

UNION

SELECT CONCAT(g.transrefid,' / ',l.journalid) AS [Key],l.journalid,g.transrefid AS PONumber,
CONCAT(l.itemid,'-',p.name) AS Item,l.inventlocationid AS Location,
CASE WHEN p.specialhandling='CFIA Inspection' THEN 'CFIA'
    WHEN p.specialhandling='Product Hold' THEN 'Hold'
    ELSE p.specialhandling END AS Hold,
u1.upc AS Barcode,u2.upc AS CaseBarcode,
p.storagecondcode AS StorageCondition,
CASE WHEN uom.factor is null THEN l.qty ELSE l.qty/uom.factor END AS Qty,
p.purchaseunit AS Unit, l.cwqty AS CWQty,p.cwunit AS CWUnit,
l.inventbatchid AS Lot,
CONCAT(p.palletti,' X ',p.pallethi) AS Pallet,
LEFT(b.expdate,10) AS ExpiryDate
FROM LH_CSF_D365_Insights.master.item_arrival_line l 
INNER JOIN LH_CSF_D365_Insights.master.item_arrival_header h ON l.journalid=h.journalid
INNER JOIN LH_CSF_D365_Insights.master.goods_in_transit_orders g ON g.gitid=l.inventtransrefid AND g.transtype='Purchase order'
INNER JOIN LH_CSF_D365_Insights.master.purchase_orders_header ph ON g.transrefid=ph.ordernumber
LEFT JOIN LH_CSF_D365_Insights.master.products p ON p.itemnumber=l.itemid
LEFT JOIN LH_CSF_D365_Insights.master.inventory_batches b ON b.itemid=l.itemid AND l.inventbatchid=b.batchid
LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u1 ON u1.itemid=l.itemid AND u1.unit=p.inventoryunit
LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u2 ON u2.itemid=l.itemid AND u2.unit=p.purchaseunit
LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion uom ON uom.fromunit=p.purchaseunit AND uom.tounit=p.inventoryunit AND uom.itemid=l.itemid
WHERE h.reference IN ('Goods in transit') AND ph.requestedreceiptdate >= DATEADD(DAY, -300, GETDATE())

UNION

SELECT CONCAT(h.inventtransrefid,' / ',l.journalid) AS [Key],l.journalid,h.inventtransrefid AS PONumber,
CONCAT(l.itemid,'-',p.name) AS Item,l.inventlocationid AS Location,
CASE WHEN p.specialhandling='CFIA Inspection' THEN 'CFIA'
    WHEN p.specialhandling='Product Hold' THEN 'Hold'
    ELSE p.specialhandling END AS Hold,
u1.upc AS Barcode,u2.upc AS CaseBarcode,
p.storagecondcode AS StorageCondition,
CASE WHEN uom.factor is null THEN l.qty ELSE l.qty/uom.factor END AS Qty,
p.purchaseunit AS Unit, l.cwqty AS CWQty,p.cwunit AS CWUnit,
l.inventbatchid AS Lot,
CONCAT(p.palletti,' X ',p.pallethi) AS Pallet,
LEFT(b.expdate,10) AS ExpiryDate
FROM LH_CSF_D365_Insights.master.item_arrival_line l 
INNER JOIN LH_CSF_D365_Insights.master.item_arrival_header h ON l.journalid=h.journalid
INNER JOIN LH_CSF_D365_Insights.master.transfer_orders_header th ON h.inventtransrefid=th.transferid
LEFT JOIN LH_CSF_D365_Insights.master.products p ON p.itemnumber=l.itemid
LEFT JOIN LH_CSF_D365_Insights.master.inventory_batches b ON b.itemid=l.itemid AND l.inventbatchid=b.batchid
LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u1 ON u1.itemid=l.itemid AND u1.unit=p.inventoryunit
LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u2 ON u2.itemid=l.itemid AND u2.unit=p.purchaseunit
LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion uom ON uom.fromunit=p.purchaseunit AND uom.tounit=p.inventoryunit AND uom.itemid=l.itemid
WHERE h.reference IN ('Transfer order receive') AND th.receivedate >= DATEADD(DAY, -300, GETDATE())

UNION
-- Production (lb)
SELECT CONCAT(h.inventtransrefid,' / ',l.journalid) AS [Key],l.journalid,h.inventtransrefid AS PONumber,
CONCAT(l.itemid,'-',p.name) AS Item,
'' AS Location,
'' AS Hold,
u1.upc AS Barcode,u2.upc AS CaseBarcode,
'' AS StorageCondition,
CASE WHEN uom.factor is null THEN l.qty ELSE l.qty/uom.factor END AS Qty,
p.purchaseunit AS Unit, l.cwqty AS CWQty,p.cwunit AS CWUnit,
'' AS Lot,
'' AS Pallet,
'' AS ExpiryDate
FROM LH_CSF_D365_Insights.master.item_arrival_line l 
INNER JOIN LH_CSF_D365_Insights.master.item_arrival_header h ON l.journalid=h.journalid
INNER JOIN LH_CSF_D365_Insights.master.production_orders th ON h.inventtransrefid=th.prodid
LEFT JOIN LH_CSF_D365_Insights.master.products p ON p.itemnumber=l.itemid
LEFT JOIN LH_CSF_D365_Insights.master.inventory_batches b ON b.itemid=l.itemid AND l.inventbatchid=b.batchid
LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u1 ON u1.itemid=l.itemid AND u1.unit=p.inventoryunit
LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u2 ON u2.itemid=l.itemid AND u2.unit=p.purchaseunit
LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion uom ON uom.fromunit=p.purchaseunit AND uom.tounit=p.inventoryunit AND uom.itemid=l.itemid
WHERE h.reference IN ('Production') 
AND th.dlvdate >= DATEADD(DAY, -300, GETDATE()) 

UNION

-- Production (CW)
SELECT CONCAT(h.inventtransrefid,' / ',l.journalid) AS [Key],l.journalid,h.inventtransrefid AS PONumber,
CONCAT(l.itemid,'-',p.name) AS Item,l.inventlocationid AS Location,
CASE WHEN p.specialhandling='CFIA Inspection' THEN 'CFIA'
    WHEN p.specialhandling='Product Hold' THEN 'Hold'
    ELSE p.specialhandling END AS Hold,
u1.upc AS Barcode,u2.upc AS CaseBarcode,
p.storagecondcode AS StorageCondition,
l.cwqty AS Qty,
p.cwunit  AS Unit,
 l.cwqty AS CWQty,p.cwunit AS CWUnit,
l.inventbatchid AS Lot,
CONCAT(p.palletti,' X ',p.pallethi) AS Pallet,
LEFT(b.expdate,10) AS ExpiryDate
FROM LH_CSF_D365_Insights.master.item_arrival_line l 
INNER JOIN LH_CSF_D365_Insights.master.item_arrival_header h ON l.journalid=h.journalid
INNER JOIN LH_CSF_D365_Insights.master.production_orders th ON h.inventtransrefid=th.prodid
LEFT JOIN LH_CSF_D365_Insights.master.products p ON p.itemnumber=l.itemid
LEFT JOIN LH_CSF_D365_Insights.master.inventory_batches b ON b.itemid=l.itemid AND l.inventbatchid=b.batchid
LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u1 ON u1.itemid=l.itemid AND u1.unit=p.inventoryunit
LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u2 ON u2.itemid=l.itemid AND u2.unit=p.purchaseunit
LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion uom ON uom.fromunit=p.purchaseunit AND uom.tounit=p.inventoryunit AND uom.itemid=l.itemid
WHERE h.reference IN ('Production') 
AND th.dlvdate >= DATEADD(DAY, -300, GETDATE()) 

UNION


SELECT CONCAT(h.inventtransrefid,' / ',l.journalid) AS [Key],l.journalid,h.inventtransrefid AS PONumber,
CONCAT(l.itemid,'-',p.name) AS Item,l.inventlocationid AS Location,
CASE WHEN p.specialhandling='CFIA Inspection' THEN 'CFIA'
    WHEN p.specialhandling='Product Hold' THEN 'Hold'
    ELSE p.specialhandling END AS Hold,
u1.upc AS Barcode,u2.upc AS CaseBarcode,
p.storagecondcode AS StorageCondition,
CASE WHEN uom.factor is null THEN l.qty ELSE l.qty/uom.factor END AS Qty,
p.purchaseunit AS Unit, l.cwqty AS CWQty,p.cwunit AS CWUnit,
l.inventbatchid AS Lot,
CONCAT(p.palletti,' X ',p.pallethi) AS Pallet,
LEFT(b.expdate,10) AS ExpiryDate
FROM LH_CSF_D365_Insights.master.item_arrival_line l 
INNER JOIN LH_CSF_D365_Insights.master.item_arrival_header h ON l.journalid=h.journalid
INNER JOIN (
    SELECT h.journalid,h.journaltype,h.posteddatetime,h.posteduserid,h.inventsiteid,MIN(l.transdate) AS transdate
    FROM LH_CSF_D365_Insights.master.inventory_journal_header h
    INNER JOIN LH_CSF_D365_Insights.master.inventory_journal_line l ON h.journalid=l.journalid
    GROUP BY h.journalid,h.journaltype,h.posteddatetime,h.posteduserid,h.inventsiteid
) th ON h.inventtransrefid=th.journalid AND th.journaltype='BOM'
LEFT JOIN LH_CSF_D365_Insights.master.products p ON p.itemnumber=l.itemid
LEFT JOIN LH_CSF_D365_Insights.master.inventory_batches b ON b.itemid=l.itemid AND l.inventbatchid=b.batchid
LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u1 ON u1.itemid=l.itemid AND u1.unit=p.inventoryunit
LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u2 ON u2.itemid=l.itemid AND u2.unit=p.purchaseunit
LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion uom ON uom.fromunit=p.purchaseunit AND uom.tounit=p.inventoryunit AND uom.itemid=l.itemid
WHERE h.reference IN ('BOM') 
AND th.transdate >= DATEADD(DAY, -300, GETDATE())


) as temp


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.ArrivalCheckBarcode;

DELETE FROM Reporting.master.ArrivalCheckBarcode;

INSERT INTO Reporting.master.ArrivalCheckBarcode (
    ordertype,ordernumber,barcode,[order],[key]
)
SELECT b.ordertype,b.ordernumber,b.barcode,b.[order],h.[Key] AS [key]
FROM Reporting.master.ArrivalCheckHeader h
INNER JOIN LH_CSF_D365_Insights.master.order_barcode b ON h.PONumber=b.ordernumber


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
