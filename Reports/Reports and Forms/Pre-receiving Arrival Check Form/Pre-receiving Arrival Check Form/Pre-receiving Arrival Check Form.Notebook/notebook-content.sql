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

--DROP TABLE IF EXISTS Reporting.master.PreReceivingArrivalHeader;
DELETE FROM Reporting.master.PreReceivingArrivalHeader;

INSERT INTO Reporting.master.PreReceivingArrivalHeader (
    PONumber,VoyageNumber,ETADate,InventoryPlanner,Comments,Carrier,ShippingContainer,ContainerType,SealNumber,NoOfPallet,Site
)

SELECT PONumber,VoyageNumber,ETADate,InventoryPlanner,Comments,Carrier,ShippingContainer,ContainerType,SealNumber,NoOfPallet,Site
--INTO Reporting.master.PreReceivingArrivalHeader
FROM (
    SELECT p.ordernumber AS PONumber,v.voyageid AS VoyageNumber,
    LEFT(p.requestedreceiptdate,10) AS ETADate,p.orderer AS InventoryPlanner,p.customerref AS Comments,
    vn.vendname AS Carrier,l.shipcontainerid AS ShippingContainer,l.shipcontainertypeid AS ContainerType,
    l.shiptheirsealnum AS SealNumber,
    '' AS NoOfPallet,
    p.inventsiteid AS Site,
    ROW_NUMBER()OVER(PARTITION BY p.ordernumber ORDER BY l.shipcontainerid) AS Pick
    FROM LH_CSF_D365_Insights.master.purchase_orders_header p 
    LEFT JOIN LH_CSF_D365_Insights.master.voyages_header v ON v.bookingref=p.ordernumber
    LEFT JOIN LH_CSF_D365_Insights.master.voyages_line l ON v.voyageid=l.voyageid
    LEFT JOIN LH_CSF_D365_Insights.master.vendors vn ON vn.vendnumber=v.shipcompany
    WHERE (p.requestedreceiptdate >= DATEADD(DAY, -400, GETDATE()) OR p.requestedreceiptdate='1900-01-01')
    AND p.approvalstatus IN ('Confirmed','Approved') AND p.purchtype='Purchase order' 

    UNION ALL

    SELECT t.transferid AS PONumber,'' AS VoyageNumber,
    LEFT(t.receivedate,10) AS ETADate,t.createdby AS InventoryPlanner,t.description_custom AS Comments,
    t.dlvmodeid AS Carrier,'' AS ShippingContainer,'' AS ContainerType,
    '' AS SealNumber,
    '' AS NoOfPallet,
    t.tosite AS Site,
    1 AS Pick
    FROM LH_CSF_D365_Insights.master.transfer_orders_header t 
    WHERE t.receivedate >= DATEADD(DAY, -400, GETDATE())
    AND transferstatus IN ('Shipped','Received')

    UNION ALL

    SELECT p.prodid AS PONumber,'' AS VoyageNumber,
    LEFT(p.dlvdate,10) AS ETADate,p.createdby AS InventoryPlanner,'' AS Comments,
    '' AS Carrier,'' AS ShippingContainer,'' AS ContainerType,
    '' AS SealNumber,
    '' AS NoOfPallet,
    p.inventsiteid AS Site,
    1 AS Pick
    FROM LH_CSF_D365_Insights.master.production_orders p 
    WHERE p.dlvdate >= DATEADD(DAY, -400, GETDATE())

    UNION ALL

    SELECT b.journalid AS PONumber,'' AS VoyageNumber,
    LEFT(b.posteddatetime,10) AS ETADate,b.posteduserid AS InventoryPlanner,b.description AS Comments,
    '' AS Carrier,'' AS ShippingContainer,'' AS ContainerType,
    '' AS SealNumber,
    '' AS NoOfPallet,
    b.inventsiteid AS Site,
    1 AS Pick
    FROM LH_CSF_D365_Insights.master.inventory_journal_header b
    WHERE b.journaltype='BOM'
    AND b.posteddatetime >= DATEADD(DAY, -400, GETDATE())

) AS temp
WHERE Pick=1

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.PreReceivingArrivalLine;
DELETE FROM Reporting.master.PreReceivingArrivalLine;

INSERT INTO Reporting.master.PreReceivingArrivalLine (

    PONumber,Item,Location,[Hold],Barcode,CaseBarcode,StorageCondition,Qty,Unit,CWQty,CWUnit,Lot,Pallet,ExpiryDate,ProductName,Ingredient,Weight,ProductOrigin,ProductDistributed

)
SELECT PONumber,Item,Location,[Hold],Barcode,CaseBarcode,StorageCondition,Qty,Unit,CWQty,CWUnit,Lot,Pallet,ExpiryDate,ProductName,Ingredient,Weight,ProductOrigin,ProductDistributed
--INTO Reporting.master.PreReceivingArrivalLine
FROM (
    SELECT ph.ordernumber AS PONumber,
    CONCAT(l.itemid,'-',p.name) AS Item,
    l.inventlocationid AS Location,
    p.specialhandling AS Hold,
    u1.upc AS Barcode,
    u2.upc AS CaseBarcode,
    p.storagecondcode AS StorageCondition,
    l.purchqty AS Qty,
    l.purchunit AS Unit, 
    l.cwqty AS CWQty,
    p.cwunit AS CWUnit,
    l.inventbatchid AS Lot,
    CONCAT(p.palletti,' X ',p.pallethi) AS Pallet,
    LEFT(b.expdate,10) AS ExpiryDate,
    ' ' AS ProductName,' ' AS Ingredient,' ' AS Weight,' ' AS ProductOrigin, ' ' AS ProductDistributed
    FROM LH_CSF_D365_Insights.master.purchase_orders_line l 
    INNER JOIN LH_CSF_D365_Insights.master.purchase_orders_header ph ON l.ordernumber=ph.ordernumber
    LEFT JOIN LH_CSF_D365_Insights.master.products p ON p.itemnumber=l.itemid
    LEFT JOIN LH_CSF_D365_Insights.master.inventory_batches b ON b.itemid=l.itemid AND l.inventbatchid=b.batchid
    LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u1 ON u1.itemid=l.itemid AND u1.unit=p.inventoryunit
    LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u2 ON u2.itemid=l.itemid AND u2.unit=p.purchaseunit
    LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion uom ON uom.fromunit=p.purchaseunit AND uom.tounit=p.inventoryunit AND uom.itemid=l.itemid
    WHERE (ph.requestedreceiptdate >= DATEADD(DAY, -400, GETDATE()) OR ph.requestedreceiptdate='1900-01-01')
    AND ph.approvalstatus IN ('Confirmed','Approved') AND ph.purchtype='Purchase order'

    UNION 

    SELECT l.transferid AS PONumber,
    CONCAT(l.itemid,'-',p.name) AS Item,ba.inventlocationid AS Location,
    CASE WHEN p.specialhandling='CFIA Inspection' THEN 'CFIA'
        WHEN p.specialhandling='Product Hold' THEN 'Hold'
        ELSE p.specialhandling END AS Hold,
    u1.upc AS Barcode,u2.upc AS CaseBarcode,
    p.storagecondcode AS StorageCondition,
    CASE WHEN uom.factor is null THEN l.qtytransfer ELSE l.qtytransfer/uom.factor END AS Qty,
    p.purchaseunit AS Unit,
    l.pdscwqtytransfer AS CWQty,
    p.cwunit AS CWUnit,
    ba.batchid AS Lot,
    CONCAT(p.palletti,' X ',p.pallethi) AS Pallet,
    ba.expdate AS ExpiryDate,
    ' ' AS ProductName,' ' AS Ingredient,' ' AS Weight,' ' AS ProductOrigin, ' ' AS ProductDistributed
    FROM LH_CSF_D365_Insights.master.transfer_orders_line l 
    INNER JOIN LH_CSF_D365_Insights.master.transfer_orders_header th ON l.transferid=th.transferid
    LEFT JOIN LH_CSF_D365_Insights.master.products p ON p.itemnumber=l.itemid
    LEFT JOIN (SELECT itemid,lotid,STRING_AGG(batchid,', ')AS batchid,inventlocationid,CAST(STRING_AGG(FORMAT(expdate,'yyyy-MM-dd'),', ') AS VARCHAR(255)) AS expdate
                FROM LH_CSF_D365_Insights.master.inventory_transactions 
                WHERE type = 'Transfer order receive' 
                group by itemid,lotid,inventlocationid) ba ON ba.itemid=l.itemid AND l.inventtransidreceive=ba.lotid
    LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u1 ON u1.itemid=l.itemid AND u1.unit=p.inventoryunit
    LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u2 ON u2.itemid=l.itemid AND u2.unit=p.purchaseunit
    LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion uom ON uom.fromunit=p.purchaseunit AND uom.tounit=p.inventoryunit AND uom.itemid=l.itemid
    WHERE  th.receivedate >= DATEADD(DAY, -400, GETDATE()) AND th.transferstatus IN ('Shipped','Received') 

    UNION

    SELECT l.prodid AS PONumber,
    CONCAT(l.itemid,'-',p.name) AS Item,
    l.inventlocationid AS Location,
    CASE WHEN p.specialhandling='CFIA Inspection' THEN 'CFIA'
        WHEN p.specialhandling='Product Hold' THEN 'Hold'
        ELSE p.specialhandling END AS Hold,
    u1.upc AS Barcode,
    u2.upc AS CaseBarcode,
    p.storagecondcode AS StorageCondition,
    l.cwqty AS Qty,
    l.cwunit AS Unit,
    l.cwqty AS CWQty,
    l.cwunit AS CWUnit,
    l.inventbatchid AS Lot,
    CONCAT(p.palletti,' X ',p.pallethi) AS Pallet,
    LEFT(b.expdate,10) AS ExpiryDate,
    ' ' AS ProductName,' ' AS Ingredient,' ' AS Weight,' ' AS ProductOrigin, ' ' AS ProductDistributed
    FROM LH_CSF_D365_Insights.master.production_orders l 
    LEFT JOIN LH_CSF_D365_Insights.master.products p ON p.itemnumber=l.itemid
    LEFT JOIN LH_CSF_D365_Insights.master.inventory_batches b ON b.itemid=l.itemid AND l.inventbatchid=b.batchid
    LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u1 ON u1.itemid=l.itemid AND u1.unit=p.inventoryunit
    LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u2 ON u2.itemid=l.itemid AND u2.unit=p.purchaseunit
    WHERE l.dlvdate >= DATEADD(DAY, -400, GETDATE())

    UNION 

    SELECT ph.journalid AS PONumber,
    CONCAT(l.itemid,'-',p.name) AS Item,
    l.inventlocationid AS Location,
    p.specialhandling AS Hold,
    u1.upc AS Barcode,u2.upc AS CaseBarcode,
    p.storagecondcode AS StorageCondition,
    l.qty AS Qty,
    l.unit AS Unit, 
    l.cwqty AS CWQty,
    l.cwunit AS CWUnit,
    l.inventbatchid AS Lot,
    CONCAT(p.palletti,' X ',p.pallethi) AS Pallet,
    LEFT(b.expdate,10) AS ExpiryDate,
    ' ' AS ProductName,' ' AS Ingredient,' ' AS Weight,' ' AS ProductOrigin, ' ' AS ProductDistributed
    FROM LH_CSF_D365_Insights.master.inventory_journal_line l 
    INNER JOIN LH_CSF_D365_Insights.master.inventory_journal_header ph ON l.journalid=ph.journalid
    LEFT JOIN LH_CSF_D365_Insights.master.products p ON p.itemnumber=l.itemid
    LEFT JOIN LH_CSF_D365_Insights.master.inventory_batches b ON b.itemid=l.itemid AND l.inventbatchid=b.batchid
    LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u1 ON u1.itemid=l.itemid AND u1.unit=p.inventoryunit
    LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.products_upc) u2 ON u2.itemid=l.itemid AND u2.unit=p.purchaseunit
    LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion uom ON uom.fromunit=p.purchaseunit AND uom.tounit=p.inventoryunit AND uom.itemid=l.itemid
    WHERE l.bomline=0 AND ph.journaltype='BOM'
    AND ph.posteddatetime >= DATEADD(DAY, -400, GETDATE())

) AS Temp




-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
