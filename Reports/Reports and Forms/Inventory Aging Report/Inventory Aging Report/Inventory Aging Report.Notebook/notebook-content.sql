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

DROP TABLE IF EXISTS Reporting.master.InventoryAgingReportItemBatches;

DECLARE @CurrentFiscalSeq INT;

SET @CurrentFiscalSeq = (
    SELECT Seq
    FROM Reporting.master.FiscalPeriodSeq
    WHERE startdate<=CAST(GETDATE() AS DATE)
    AND enddate>=CAST(GETDATE() AS DATE)
);

With StartInventory AS(
    SELECT itemid,batchid,datephysical as receivedate,qty AS startqty,cost
    FROM (
        SELECT itemid,
        batchid,
        datephysical,
        qty,
        costamountposted+costamountadjustment AS cost,
        ROW_NUMBER()OVER(PARTITION BY itemid,batchid ORDER BY CASE WHEN qty>0 THEN 1 ELSE 0 END DESC,datephysical) AS Pick
        FROm Reporting.master.DailyInventoryBalanceByItemBatch
        WHERE qty+costamountposted+costamountadjustment!=0 
    ) AS Temp
    WHERE Pick=1
),
POReceiptHistory AS (

    SELECT  'BC' AS Site,h.PONUMBER,
    MIN(CONVERT(DATE, CONVERT(CHAR(8), CAST(h.DATE AS INT)), 112)) AS RCPDATE
    FROM cannew.PORCPH1 h
    INNER JOIN cannew.PORCPL l ON h.RCPHSEQ=l.RCPHSEQ
    INNER JOIN cannew.ICITEMO i ON i.ITEMNO=l.ITEMNO AND i.OPTFIELD='UNIQUECODE'
    GROUP BY h.PONUMBER

    UNION ALL

    SELECT  'ON' AS Site,h.PONUMBER,
    MIN(CONVERT(DATE, CONVERT(CHAR(8), CAST(h.DATE AS INT)), 112)) AS RCPDATE
    FROM sixnew.PORCPH1 h
    INNER JOIN sixnew.PORCPL l ON h.RCPHSEQ=l.RCPHSEQ
    INNER JOIN sixnew.ICITEMO i ON i.ITEMNO=l.ITEMNO AND i.OPTFIELD='UNIQUECODE'
    GROUP BY h.PONUMBER
),
ItemBatch AS (


    SELECT  i.site AS Site,
    i.itemid AS ItemNo,
    p.name AS ItemName,
    p.searchname AS Searchname,
    i.location AS Location,
    w.name AS LocationName,
    CASE WHEN w.name like '%DAMAGE%' THEN 'Damage'
        WHEN w.name like '%ON HOLD%'  THEN 'On Hold'
        WHEN UPPER(w.name) like '%GROUP BUY%' OR UPPER(w.name) like '%GROUP BY%' THEN 'Group Buy'
        WHEN w.name like '%SHORT DATED%' THEN 'Short Dated'
        WHEN w.name like '%MAIN%' AND p.pickingseq='Frozen' THEN 'Main - Frozen'
        WHEN w.name like '%MAIN%' AND (p.pickingseq!='Frozen' or p.pickingseq is null) THEN 'Main - Dry'
        WHEN i.location IN ('B14A','T17A') THEN 'LCL'
        WHEN i.location IN ('B05A', 'B07A', 'HCOLD', 'B10A','T06A','T08A','T15A','B15A') AND p.pickingseq='Frozen' THEN '3rd Party - Frozen'
        WHEN i.location IN ('B05A', 'B07A', 'HCOLD', 'B10A','T06A','T08A','T15A','B15A') AND (p.pickingseq!='Frozen' or p.pickingseq is null) THEN '3rd Party - Dry'
        WHEN w.inventlocationtype IN ('Transit','GIT') THEN 'GIT and Transit'
        ELSE 'Others' END  AS LocationType,
    i.inventbatchid AS BatchNum,
    CAST(b.expdate AS DATE) AS ExpiryDate,
    CASE WHEN s.receivedate IN ('2025-06-13','2025-06-14') 
        THEN ISNULL(ISNULL(h.RCPDATE,h2.RCPDATE),s.receivedate)
        ELSE s.receivedate END AS ReceiveDate,
    v.OrderType,
    v.SourceOrder,
    v.OrderAccount,
    s.startqty AS StartQty_inv,
    s.startqty/ISNULL(u.factor,1) AS StartQty_pur,
    ISNULL(s.cost,0) AS StartCost,
    i.physicalinvent AS OnHandQty_inv,
    i.physicalinvent/ISNULL(u.factor,1) AS OnHandQty_pur,
    i.fincostamount AS OnHandCost,
    i.recid
    FROM master.inventory_onhand i
    LEFT JOIN master.warehouses w ON w.inventlocationid=i.location
    LEFT JOIN master.products p On i.itemid=p.itemnumber
    LEFT JOIN master.products_unit_conversion u On u.itemid=i.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
    LEFT JOIN  StartInventory s 
        ON  s.itemid=i.itemid AND i.inventbatchid=s.batchid
    LEFT JOIN master.inventory_batches b ON b.batchid=i.inventbatchid AND b.itemid=i.itemid
    LEFT JOIN POReceiptHistory h ON  h.PONUMBER=i.inventbatchid AND ((i.site IN ('BC','AB') AND h.Site='BC') OR (i.site IN ('ON') AND h.Site='ON'))
    LEFT JOIN POReceiptHistory h2 ON  h.PONUMBER=LEFT(i.inventbatchid,LEN(i.inventbatchid)-1) AND ((i.site IN ('BC','AB') AND h2.Site='BC') OR (i.site IN ('ON') AND h2.Site='ON'))
    LEFT JOIN Reporting.master.InventoryBatchVendor v ON v.ItemNo=i.itemid AND v.BatchId=i.inventbatchid 
    WHERE i.physicalinvent>0  

)


SELECT * 
INTO Reporting.master.InventoryAgingReportItemBatches
FROM (
SELECT DISTINCT b.ItemNo,CONCAT(b.ItemNo,' - ',b.ItemName,' (',b.Searchname,')') AS Item,BatchNum,
ExpiryDate,
CASE WHEN b.ExpiryDate='1900-01-01' THEN 'No Expiry Date'
    WHEN DATEDIFF(day,GETDATE(),b.ExpiryDate)<=0 THEN 'Expired'
    WHEN DATEDIFF(day,GETDATE(),b.ExpiryDate)<=30 THEN '0-30 Days'
    WHEN DATEDIFF(day,GETDATE(),b.ExpiryDate)<=60  THEN '31-60 Days'
    WHEN DATEDIFF(day,GETDATE(),b.ExpiryDate)<=90 THEN '61-90 Days'
    WHEN DATEDIFF(day,GETDATE(),b.ExpiryDate)<=180 THEN '91-180 Days'
    WHEN DATEDIFF(day,GETDATE(),b.ExpiryDate)<=360 THEN '181-360 Days'
    WHEN DATEDIFF(day,GETDATE(),b.ExpiryDate)>360 THEN '361+ Days'
    ELSE NULL END 
   AS DaysTillExpired,
CASE WHEN b.ExpiryDate='1900-01-01' THEN 6
    WHEN DATEDIFF(day,GETDATE(),b.ExpiryDate)<=0 THEN 0
    WHEN DATEDIFF(day,GETDATE(),b.ExpiryDate)<=30 THEN 1
    WHEN DATEDIFF(day,GETDATE(),b.ExpiryDate)<=60  THEN 2
    WHEN DATEDIFF(day,GETDATE(),b.ExpiryDate)<=90 THEN 3
    WHEN DATEDIFF(day,GETDATE(),b.ExpiryDate)<=180 THEN 4
    WHEN DATEDIFF(day,GETDATE(),b.ExpiryDate)<=360 THEN 5
    WHEN DATEDIFF(day,GETDATE(),b.ExpiryDate)>360 THEN 6
    ELSE NULL END 
   AS DaysTillExpiredOrder,
ReceiveDate,
f1.fiscalperiod AS ReceivePeriod,
CASE WHEN DATEDIFF(day,b.ReceiveDate,GETDATE())<=30 THEN '0-30 Days'
    WHEN DATEDIFF(day,b.ReceiveDate,GETDATE())<=60  THEN '31-60 Days'
    WHEN DATEDIFF(day,b.ReceiveDate,GETDATE())<=90 THEN '61-90 Days'
    WHEN DATEDIFF(day,b.ReceiveDate,GETDATE())<=120 THEN '91-120 Days'
    WHEN DATEDIFF(day,b.ReceiveDate,GETDATE())<=150 THEN '121-150 Days'
    WHEN DATEDIFF(day,b.ReceiveDate,GETDATE())<=180 THEN '151-180 Days'
    WHEN DATEDIFF(day,b.ReceiveDate,GETDATE())>180 THEN '181+ Days' ELSE NULL END 
   AS DaysSinceReceived,
CASE WHEN DATEDIFF(day,b.ReceiveDate,GETDATE())<=30 THEN 1
    WHEN DATEDIFF(day,b.ReceiveDate,GETDATE())<=60  THEN 2
    WHEN DATEDIFF(day,b.ReceiveDate,GETDATE())<=90 THEN 3
    WHEN DATEDIFF(day,b.ReceiveDate,GETDATE())<=120 THEN 4
     WHEN DATEDIFF(day,b.ReceiveDate,GETDATE())<=150 THEN 5
    WHEN DATEDIFF(day,b.ReceiveDate,GETDATE())<=180 THEN 6
    WHEN DATEDIFF(day,b.ReceiveDate,GETDATE())>180 THEN 7 ELSE NULL END 
   AS DaysSinceReceivedOrder,
OrderType,
SourceOrder,
RTRIM(OrderAccount) AS Vendor,
StartQty_inv,StartQty_pur,StartCost,
CONCAT(b.ItemNo,'/',BatchNum) AS ItemBatch,
ROW_NUMBER()OVER(PARTITION BY b.ItemNo,BatchNum ORDER BY ReceiveDate) AS Pick


FROM ItemBatch b
LEFT JOIN Reporting.master.FiscalPeriodSeq f1 ON f1.startdate<=b.ReceiveDate AND f1.enddate>=b.ReceiveDate
LEFT JOIN Reporting.master.FiscalPeriodSeq f2 ON f2.startdate<=b.ExpiryDate AND f2.enddate>=b.ExpiryDate
LEFT JOIN master.vendors vn on vn.vendnumber=b.OrderAccount
) AS Temp
WHERE Pick=1



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.InventoryAgingReportSales;
DELETE FROM Reporting.master.InventoryAgingReportSales;

With SalesByPeriod AS (
         
    SELECT itemid,batchid,inventlocationid,fiscalperiod,fiscalperiodorder,Seq,Type,
        SUM(Qty_inv) AS SoldQty_inv,SUM(Qty_pur) AS SoldQty_pur
    FROM (
            SELECT t.itemid,batchid,inventlocationid,f.fiscalperiod,f.fiscalperiodorder,f.Seq,
            CASE WHEN fd.banner='LOBLAW' THEN 'LCL' ELSE 'Others' ENd AS Type,
            SUM(qty*-1) AS Qty_inv,
            SUM(qty*-1)/ISNULL(u.factor,1) AS Qty_pur

            FROM master.inventory_transactions t
            LEFT JOIN master.customers c ON t.accountnum=c.accountnum
            LEFT JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
            LEFT JOIN master.products p ON p.itemnumber=t.itemid
            LEFT JOIN master.products_unit_conversion u ON u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit AND u.itemid=t.itemid
            LEFT JOIN Reporting.master.FiscalPeriodSeq f On f.startdate<=datephysical AND f.enddate>=datephysical
            WHERE (t.issue='Sold' OR t.receipt='Purchased') AND t.type='Sales order'
            GROUP BY t.itemid,t.batchid,t.accountnum,fd.banner,c.custname, fd.bannercode,u.factor,inventlocationid,f.fiscalperiod,f.fiscalperiodorder,f.Seq
    )AS temp
    GROUP BY itemid,batchid,inventlocationid,fiscalperiod,fiscalperiodorder,Seq,Type
)

INSERT INTO Reporting.master.InventoryAgingReportSales(
    ItemNo,BatchNum,Location,ReceivePeriod,ReceiveDate,
    Sales_1P_inv,Sales_3P_inv,Sales_6P_inv,Sales_Total_inv,
    Sales_1P_pur,Sales_3P_pur,Sales_6P_pur,Sales_Total_pur,[Key]
)

SELECT s.itemid AS ItemNo,
s.batchid AS BatchNum,
s.inventlocationid AS Location,
b.ReceivePeriod,
b.ReceiveDate,
SUM(CASE WHEN s.Seq-f.Seq<=1 THEN s.SoldQty_inv ELSE 0 END) AS [Sales_1P_inv],
SUM(CASE WHEN s.Seq-f.Seq>=2 AND s.Seq-f.Seq<=3 THEN s.SoldQty_inv ELSE 0 END) AS [Sales_3P_inv] ,
SUM(CASE WHEN s.Seq-f.Seq>=4 AND s.Seq-f.Seq<=6 THEN s.SoldQty_inv ELSE 0 END) AS [Sales_6P_inv] ,
SUM(s.SoldQty_inv) AS [Sales_Total_inv] ,
SUM(CASE WHEN s.Seq-f.Seq<=1 THEN s.SoldQty_pur ELSE 0 END) AS [Sales_1P_pur],
SUM(CASE WHEN s.Seq-f.Seq>=2 AND s.Seq-f.Seq<=3 THEN s.SoldQty_pur ELSE 0 END) AS [Sales_3P_pur] ,
SUM(CASE WHEN s.Seq-f.Seq>=4 AND s.Seq-f.Seq<=6 THEN s.SoldQty_pur ELSE 0 END) AS [Sales_6P_pur] ,
SUM(s.SoldQty_pur) AS [Sales_Total_pur] ,
CONCAT(s.itemid,'/',s.batchid,'/',s.inventlocationid) AS [Key]
--INTO Reporting.master.InventoryAgingReportSales
FROM SalesByPeriod s
INNER JOIN Reporting.master.InventoryAgingReportItemBatches b ON b.ItemNo=s.itemid AND b.BatchNum=s.batchid 
LEFT JOIN Reporting.master.FiscalPeriodSeq f ON f.fiscalperiod=b.ReceivePeriod
GROUP BY s.itemid,s.batchid,s.inventlocationid,b.ReceivePeriod,b.ReceiveDate



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.InventoryAgingReportInventoryOnHand;
DELETE FROM Reporting.master.InventoryAgingReportInventoryOnHand; 

INSERT INTO Reporting.master.InventoryAgingReportInventoryOnHand(
    Site,ItemNo,Item,ItemSearchName,Category,BatchNum,Planner,LocationType,Location,LocationName,
    ExpiryDate,DaysTillExpired,DaysTillExpiredOrder,ExpiryStatus,ReceiveDate,ReceivePeriod,DaysSinceReceived,DaysSinceReceivedOrder,
    OrderType,SourceOrder,Vendor,OnHandQty_inv,OnHandQty_pur,OnHandCost,ItemBatch,[Key],recid,
    Sales_1P_inv,Sales_3P_inv,Sales_6P_inv,Sales_Total_inv,
    Sales_1P_pur,Sales_3P_pur,Sales_6P_pur,Sales_Total_pur,
    AvgQtySold_inv,AvgQtySold_pur
)

SELECT  i.site AS Site,
i.itemid AS ItemNo,
CONCAT(i.itemid,' - ',p.name) AS Item,
CONCAT(i.itemid,' - ',p.name,' (',p.searchname,')') AS ItemSearchName,
p.subcategory AS Category,
i.inventbatchid AS BatchNum,
ISNULL(v.planner,'VACANT') AS Planner,
CASE WHEN w.name like '%DAMAGE%' THEN 'Damage'
    WHEN w.name like '%ON HOLD%'  THEN 'On Hold'
    WHEN UPPER(w.name) like '%GROUP BUY%' OR UPPER(w.name) like '%GROUP BY%' THEN 'Group Buy'
    WHEN w.name like '%SHORT DATED%' THEN 'Short Dated'
    WHEN w.name like '%MAIN%' AND p.pickingseq='Frozen' THEN 'Main - Frozen'
    WHEN w.name like '%MAIN%' AND (p.pickingseq!='Frozen' or p.pickingseq is null) THEN 'Main - Dry'
    WHEN i.location IN ('B14A','T17A') THEN 'LCL'
    WHEN i.location IN ('B05A', 'B07A', 'HCOLD', 'B10A','T06A','T08A','T15A','B15A') AND p.pickingseq='Frozen' THEN '3rd Party - Frozen'
    WHEN i.location IN ('B05A', 'B07A', 'HCOLD', 'B10A','T06A','T08A','T15A','B15A') AND (p.pickingseq!='Frozen' or p.pickingseq is null) THEN '3rd Party - Dry'
    WHEN w.inventlocationtype IN ('Transit','GIT') THEN 'GIT and Transit'
    ELSE 'Others' END  AS LocationType,
i.location AS Location,
w.name AS LocationName, 
b.ExpiryDate,
b.DaysTillExpired,
b.DaysTillExpiredOrder,
CASE WHEN b.DaysTillExpired='Expired' THEN 'Expired' ELSE 'Not expired' END AS ExpiryStatus,
b.ReceiveDate,
b.ReceivePeriod,
b.DaysSinceReceived,
b.DaysSinceReceivedOrder,
b.OrderType,
b.SourceOrder,
b.Vendor,
i.physicalinvent AS OnHandQty_inv,
i.physicalinvent/ISNULL(u.factor,1) AS OnHandQty_pur,
i.fincostamount AS OnHandCost,
CoNCAT(i.itemid,'/',i.inventbatchid) AS ItemBatch,
CONCAT(i.itemid,'/',i.inventbatchid,'/',i.location) AS [Key],
i.recid,
s.Sales_1P_inv,
s.Sales_3P_inv,
s.Sales_6P_inv,
s.Sales_Total_inv,
s.Sales_1P_pur,
s.Sales_3P_pur,
s.Sales_6P_pur,
s.Sales_Total_pur,
s1.AvgQtySold_inv,
s1.AvgQtySold_pur
--INTO Reporting.master.InventoryAgingReportInventoryOnHand
FROM master.inventory_onhand i
LEFT JOIN master.warehouses w ON w.inventlocationid=i.location
LEFT JOIN master.products p On i.itemid=p.itemnumber
LEFT JOIN master.vendors v ON p.primaryvendorid=v.vendnumber
LEFT JOIN master.products_unit_conversion u On u.itemid=i.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
LEFT JOIN Reporting.master.InventoryAgingReportItemBatches b ON b.ItemNo=i.itemid AND b.BatchNum=i.inventbatchid
LEFT JOIN Reporting.master.InventoryAgingReportSales s ON s.[Key]=CONCAT(i.itemid,'/',i.inventbatchid,'/',i.location)
LEFt JOIN (
	SELECT * FROM Reporting.master.InventoryTurnoverReport
	WHERE Pick=1
  ) s1 On s1.Site=i.site AND s1.ItemNo=i.itemid
WHERE i.physicalinvent>0  

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.InventoryAgingReportInventoryOnHandbyItem;
DELETE FROM Reporting.master.InventoryAgingReportInventoryOnHandbyItem; 

INSERT INTO Reporting.master.InventoryAgingReportInventoryOnHandbyItem(
    Site,ItemNo,Item,ItemSearchName,Category,Planner,LocationType,Location,LocationName,
    ExpiryDate,DaysTillExpired,DaysTillExpiredOrder,ExpiryStatus,
    ReceiveDate,ReceivePeriod,DaysSinceReceived,DaysSinceReceivedOrder,
    OnHandQty_inv,OnHandQty_pur,OnHandCost,s.AvgQtySold_inv,s.AvgQtySold_pur
)
SELECT h.Site,h.ItemNo,h.Item,h.ItemSearchName,
h.Category,h.Planner,h.LocationType,h.Location,h.LocationName,
h.ExpiryDate,h.DaysTillExpired,h.DaysTillExpiredOrder,h.ExpiryStatus,
h.ReceiveDate,h.ReceivePeriod,h.DaysSinceReceived,h.DaysSinceReceivedOrder,
SUM(h.OnHandQty_inv) AS OnHandQty_inv,
SUM(h.OnHandQty_pur) AS OnHandQty_pur,
SUM(h.OnHandCost) AS OnHandCost,
s.AvgQtySold_inv,
s.AvgQtySold_pur
--INTO Reporting.master.InventoryAgingReportInventoryOnHandbyItem
FROM Reporting.master.InventoryAgingReportInventoryOnHand h
LEFt JOIN (
	SELECT * FROM Reporting.master.InventoryTurnoverReport
	WHERE Pick=1
  ) s On s.Site=h.Site AND s.ItemNo=h.ItemNo
GROUP BY h.Site,h.ItemNo,h.Item,ItemSearchName,
h.Category,h.Planner,LocationType,Location,LocationName,
ExpiryDate,DaysTillExpired,DaysTillExpiredOrder,ExpiryStatus,
ReceiveDate,ReceivePeriod,DaysSinceReceived,DaysSinceReceivedOrder,
s.AvgQtySold_inv,s.AvgQtySold_pur


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
