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

--DROP TABLE IF EXISTS Reporting.master.InventoryMovementJournal;
DELETE FROM Reporting.master.InventoryMovementJournal;
INSERT INTO Reporting.master.InventoryMovementJournal(
    JournalNum,JournalName,JournalDesc,PostedDate,PostedBy,ItemNo,ItemName,FiscalPeriod,FiscalPeriodOrder,
    TransDate,Qty,Unit,CostPrice,CostAmount,OffsetAccount,Site,Warehouse,BatchNum,LotId,Voucher,PickSeq,ItemGroup
)
SELECT h.journalid AS JournalNum,
h.journalnameid AS JournalName,
h.description AS JournalDesc,
h.posteddatetime AT TIME ZONE 'UTC' AT TIME ZONE 'Eastern Standard Time' AS PostedDate,
h.posteduserid AS PostedBy,
l.itemid AS ItemNo,
p.name AS ItemName,
CONCAT(f.fiscalyear,'-',f.fiscalmonth) AS FiscalPeriod,
f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
l.transdate AS TransDate,
l.unitqty AS Qty,
p.inventoryunit AS Unit,
l.costprice AS CostPrice,
l.costamount AS CostAmount,
CONCAT(ld.mainaccountcode,' : ',ld.mainaccount) AS OffsetAccount,
l.inventsiteid AS [Site],
l.inventlocationid AS Warehouse,
l.inventbatchid AS BatchNum,
l.lotid AS LotId,
l.voucher AS Voucher,
p.pickingseq AS PickSeq,
p.itemgroupid AS ItemGroup
--INTO Reporting.master.InventoryMovementJournal
FROM master.inventory_journal_header h
INNER JOIN master.inventory_journal_line l ON h.journalid=l.journalid
LEFT JOIN master.products p ON p.itemnumber=l.itemid
LEFT JOIN master.fiscal_period f ON f.startdate<=CAST(l.transdate AS DATE) AND f.enddate>=CAST(l.transdate AS DATE)
LEFT JOIN master.ledger_dimension ld ON ld.ledgerdimensionid=l.ledgerdimension
WHERE h.journaltype='Movement' AND h.posted=1 

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.InventoryCoutingJournal;
DELETE FROM Reporting.master.InventoryCoutingJournal;

WITH D365OnHand AS (
    SELECT itemid AS ItemNo,site AS Site,location AS Warehouse,
    inventbatchid AS BatchNum,SUM(availphysical) AS D365OnHand,SUM(fincostamount) AS Cost
    FROM master.inventory_onhand
    GROUP BY itemid,site,location,inventbatchid
)

INSERT INTO Reporting.master.InventoryCoutingJournal(
    MessageKey,ProcessingStatus,JournalId,ClientName,Warehouse,ProductCode,ProductName,Attribute2,
    BinOnHand_inv,BinOnHand_pur,QtyDiff_inv,QtyDiff_pur,D365OnHand_inv,D365OnHand_pur,
    InvUnit,PurUnit,Cost,RowId,PickSeq,ItemGroup
)
SELECT h.messagekey AS MessageKey,h.processingstatus AS ProcessingStatus,h.journalid AS JournalId,
l.clientname AS ClientName,l.warehouse AS Warehouse,
l.productcode AS ProductCode,
p.name AS ProductName,
l.attribute2 AS Attribute2,
l.binonhand AS BinOnHand_inv,
l.binonhand/ISNULL(u.factor,1) AS BinOnHand_pur,
ABS(l.binonhand -d.D365OnHand) AS QtyDiff_inv,
ABS(l.binonhand -d.D365OnHand)/ISNULL(u.factor,1) AS QtyDiff_pur,
d.D365OnHand AS D365OnHand_inv,
d.D365OnHand/ISNULL(u.factor,1) AS D365OnHand_pur,
p.inventoryunit AS InvUnit,
p.purchaseunit AS PurUnit,
d.Cost,
l.rowid AS RowId,
p.pickingseq AS PickSeq,
p.itemgroupid AS ItemGroup
--INTO Reporting.master.InventoryCoutingJournal
FROM master.aif_counting_journal_header h
INNER JOIN master.aif_counting_journal_line l ON h.messagekey=l.messagekey
LEFT JOIN master.products p ON p.itemnumber=l.productcode
LEFT JOIN master.products_unit_conversion u ON u.itemid=l.productcode AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
LEFT JOIN D365OnHand d ON d.ItemNo=l.productcode AND d.Site=l.clientname AND d.Warehouse=l.warehouse AND d.BatchNum=l.attribute2


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
