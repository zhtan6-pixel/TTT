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

DROP TABLE IF EXISTS Reporting.master.SalesInventoryBalance3rdParty;
SELECT CASE WHEN i.site IN ('BC','AB') THEN 'West' ELSE 'East' END AS Region,
i.itemid As ItemNo,
i.location AS [Location],
i.inventbatchid AS BatchId,
i.expdate AS Expiry,
i.physicalinvent AS Onhand_inv,i.physicalinvent/ISNULL(u.factor,1) AS Onhand_pur,
CONCAT(CASE WHEN i.site IN ('BC','AB') THEN 'West' ELSE 'East' END,'/',i.itemid) AS [Key]
INTO Reporting.master.SalesInventoryBalance3rdParty
FROM master.inventory_onhand i
LEFT JOIN master.products p ON p.itemnumber=i.itemid
LEFT JOIN master.products_unit_conversion u ON u.itemid=i.itemid AND u.fromunit=p.purchaseunit ANd u.tounit=p.inventoryunit
WHERE [location] IN ('B05A','B07A','HCOLD','B10A','B15A','T06A','T08A','T15A', 'T14A') -- T14A is added on Dec 7, 2026
ANd i.physicalinvent!=0

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DROP TABLE IF EXISTS Reporting.master.SalesInventoryBalanceMain;
SELECT CASE WHEN i.site IN ('BC','AB') THEN 'West' ELSE 'East' END AS Region,
i.itemid As ItemNo,
i.location AS [Location],
i.inventbatchid AS BatchId,
i.expdate AS Expiry,
i.physicalinvent AS Onhand_inv,i.physicalinvent/ISNULL(u.factor,1) AS Onhand_pur,
CONCAT(CASE WHEN i.site IN ('BC','AB') THEN 'West' ELSE 'East' END,'/',i.itemid) AS [Key]
INTO Reporting.master.SalesInventoryBalanceMain
FROM master.inventory_onhand i
LEFT JOIN master.products p ON p.itemnumber=i.itemid
LEFT JOIN master.products_unit_conversion u ON u.itemid=i.itemid AND u.fromunit=p.purchaseunit ANd u.tounit=p.inventoryunit
WHERE [location] IN ('B01A','T01A')
ANd i.physicalinvent!=0

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.SalesInventoryBalanceReport;
DELETE FROM  Reporting.master.SalesInventoryBalanceReport;

DECLARE @FromWeek INT =
    (
        SELECT fiscalyear*10000+fiscalmonth*100+fiscalweek
        FROM Reporting.master.FiscalWeek
        WHERE startdate<= DATEADD(week,1,GETDATE()) AND enddate>= DATEADD(week,1,GETDATE())
    );

DECLARE @ToWeek INT =
    (
        SELECT fiscalyear*10000+fiscalmonth*100+fiscalweek
        FROM Reporting.master.FiscalWeek
        WHERE startdate<= DATEADD(week,4,GETDATE()) AND enddate>= DATEADD(week,4,GETDATE())
    );

With ABAvgSales AS(

    SELECT ItemId,'West' AS Region,
    CASE WHEN SUM(Qty_inv)/1.5<0 THEN 0 ELSE SUM(Qty_inv)/1.5 END AS AvgSales_inv,
    CASE WHEN SUM(CASE WHEN TransType='LCL' THEN Qty_inv ELSE 0.0 END)/1.5<0 THEN 0 
      ELSE SUM(CASE WHEN TransType='LCL' THEN Qty_inv ELSE 0.0 END)/1.5 END AS AvgSalesLCL_inv,
    InvUnit,
    CASE WHEN SUM(Qty_pur)/1.5<0 THEN 0 ELSE SUM(Qty_pur)/1.5 END AS AvgSales_pur,
    CASE WHEN SUM(CASE WHEN TransType='LCL' THEN Qty_pur ELSE 0.0 END)/1.5<0 THEN 0 
        ELSE SUM(CASE WHEN TransType='LCL' THEN Qty_pur ELSE 0.0 END)/1.5 END AS AvgSalesLCL_pur,
    PurUnit
    FROM (
        SELECT h.printmgmtsiteid AS [Site],l.itemid AS ItemId,--l.qty,l.salesunit,
        CASE WHEN l.salesunit=p.inventoryunit THEN l.qty ELSE l.qty*ui.factor END AS Qty_inv,
        p.inventoryunit AS InvUnit,
        CASE WHEN l.salesunit=p.purchaseunit or p.inventoryunit=l.salesunit THEN l.qty
            WHEN p.purchaseunit=p.inventoryunit THEN l.qty*ui.factor
            ELSE l.qty*ui.factor/up.factor END AS Qty_pur,
        p.purchaseunit AS PurUnit,
        CASE WHEN h.salesresponsible='Anne Hui' THEN 'LCL' ELSE 'Others' END AS TransType
        FROM master.customer_invoice_header h
        INNER JOIN master.customer_invoice_line l ON h.invoicenumber=l.invoicenumber
        LEFT JOIN master.products p ON p.itemnumber=l.itemid
        LEFT JOIN master.products_unit_conversion ui ON ui.itemid=l.itemid AND ui.fromunit=l.salesunit AND ui.tounit=p.inventoryunit
        LEFT JOIN master.products_unit_conversion up ON up.itemid=l.itemid AND up.fromunit=p.purchaseunit AND up.tounit=p.inventoryunit
        WHERE h.invoicedate >= CAST(DATEADD(day,-90,GETDATE()) AS DATE)
        AND h.salestype IN ('Sales order','Returned order')
        AND h.printmgmtsiteid IN ('AB')
    ) AS temp
    GROUP BY Site,ItemId,InvUnit,PurUnit

),
RegionAvgSales AS(

    SELECT ItemId, 
    'West' AS Region,
    CASE WHEN SUM(Qty_inv)/4<0 THEN 0 ELSE SUM(Qty_inv)/4 END AS AvgSales_inv,
    CASE WHEN SUM(CASE WHEN TransType='LCL' THEN Qty_inv ELSE 0.0 END)/4<0 THEN 0 
        ELSE SUM(CASE WHEN TransType='LCL' THEN Qty_inv ELSE 0.0 END)/4 END AS AvgSalesLCL_inv,
    InvUnit,
    CASE WHEN SUM(Qty_pur)/4<0 THEN 0 ELSE SUM(Qty_pur)/4 END AS AvgSales_pur,
    CASE WHEN SUM(CASE WHEN TransType='LCL' THEN Qty_pur ELSE 0.0 END)/4<0 THEN 0 
        ELSE SUM(CASE WHEN TransType='LCL' THEN Qty_pur ELSE 0.0 END)/4 END AS AvgSalesLCL_pur,
    PurUnit
    FROM (
        SELECT h.printmgmtsiteid AS [Site],l.itemid AS ItemId,
        CASE WHEN l.salesunit=p.inventoryunit THEN l.qty ELSE l.qty*ui.factor END AS Qty_inv,
        p.inventoryunit AS InvUnit,
        CASE WHEN l.salesunit=p.purchaseunit or p.inventoryunit=l.salesunit THEN l.qty
            WHEN p.purchaseunit=p.inventoryunit THEN l.qty*ui.factor
            ELSE l.qty*ui.factor/up.factor END AS Qty_pur,
        p.purchaseunit AS PurUnit,
        CASE WHEN h.salesresponsible='Anne Hui' THEN 'LCL' ELSE 'Others' END AS TransType
        FROM master.customer_invoice_header h
        INNER JOIN master.customer_invoice_line l ON h.invoicenumber=l.invoicenumber
        LEFT JOIN master.products p ON p.itemnumber=l.itemid
        LEFT JOIN master.products_unit_conversion ui ON ui.itemid=l.itemid AND ui.fromunit=l.salesunit AND ui.tounit=p.inventoryunit
        LEFT JOIN master.products_unit_conversion up ON up.itemid=l.itemid AND up.fromunit=p.purchaseunit AND up.tounit=p.inventoryunit
        WHERE h.invoicedate >= CAST(DATEADD(day,-84,GETDATE()) AS DATE)
        AND h.salestype IN ('Sales order','Returned order')
    ) AS temp
    WHERE Site NOT IN ('ON')
    GROUP BY CASE WHEN Site IN ('ON') THEN 'East' ELSE 'West' END,ItemId,InvUnit,PurUnit

    UNION ALL

    
    SELECT ItemId, 
    'East' AS Region,
    CASE WHEN SUM(Qty_inv)/3<0 THEN 0 ELSE SUM(Qty_inv)/3 END AS AvgSales_inv,
    CASE WHEN SUM(CASE WHEN TransType='LCL' THEN Qty_inv ELSE 0.0 END)/3<0 THEN 0 
        ELSE SUM(CASE WHEN TransType='LCL' THEN Qty_inv ELSE 0.0 END)/3 END AS AvgSalesLCL_inv,
    InvUnit,
    CASE WHEN SUM(Qty_pur)/3<0 THEN 0 ELSE SUM(Qty_pur)/3 END AS AvgSales_pur,
    CASE WHEN SUM(CASE WHEN TransType='LCL' THEN Qty_pur ELSE 0.0 END)/3<0 THEN 0 
        ELSE SUM(CASE WHEN TransType='LCL' THEN Qty_pur ELSE 0.0 END)/3 END AS AvgSalesLCL_pur,
    PurUnit
    FROM (
        SELECT h.printmgmtsiteid AS [Site],l.itemid AS ItemId,
        CASE WHEN l.salesunit=p.inventoryunit THEN l.qty ELSE l.qty*ui.factor END AS Qty_inv,
        p.inventoryunit AS InvUnit,
        CASE WHEN l.salesunit=p.purchaseunit or p.inventoryunit=l.salesunit THEN l.qty
            WHEN p.purchaseunit=p.inventoryunit THEN l.qty*ui.factor
            ELSE l.qty*ui.factor/up.factor END AS Qty_pur,
        p.purchaseunit AS PurUnit,
        CASE WHEN h.salesresponsible='Anne Hui' THEN 'LCL' ELSE 'Others' END AS TransType
        FROM master.customer_invoice_header h
        INNER JOIN master.customer_invoice_line l ON h.invoicenumber=l.invoicenumber
        LEFT JOIN master.products p ON p.itemnumber=l.itemid
        LEFT JOIN master.products_unit_conversion ui ON ui.itemid=l.itemid AND ui.fromunit=l.salesunit AND ui.tounit=p.inventoryunit
        LEFT JOIN master.products_unit_conversion up ON up.itemid=l.itemid AND up.fromunit=p.purchaseunit AND up.tounit=p.inventoryunit
        WHERE h.invoicedate >= CAST(DATEADD(day,-93,GETDATE()) AS DATE)
        AND h.salestype IN ('Sales order','Returned order')
    ) AS temp
    WHERE Site IN ('ON')
    GROUP BY CASE WHEN Site IN ('ON') THEN 'East' ELSE 'West' END,ItemId,InvUnit,PurUnit

),
Inventory AS(

    SELECT i.itemid AS ItemId,
	CASE WHEN site IN ('BC','AB') THEN 'West' ELSE 'East' END AS Region,
    SUM(CASE WHEN location IN ('B01A','B01C') THEN physicalinvent ELSE 0 END) AS InternalInventBC_inv,
	SUM(CASE WHEN location IN ('C01A') THEN physicalinvent ELSE 0 END) AS InternalInventAB_inv,
	SUM(CASE WHEN location IN ('T01A') THEN physicalinvent ELSE 0 END) AS InternalInventON_inv,
    SUM(CASE WHEN location IN ('B14A') THEN physicalinvent ELSE 0 END) AS LCLInventBC_inv,
    SUM(CASE WHEN location IN ('B05A','B07A','HCOLD','B10A','B15A') THEN physicalinvent ELSE 0 END) AS ExternalInventBC_inv,
    SUM(CASE WHEN location IN ('T17A') THEN physicalinvent ELSE 0 END) AS LCLInventON_inv,
    SUM(CASE WHEN location IN ('T06A','T08A','T15A') THEN physicalinvent ELSE 0 END) AS ExternalInventON_inv,
	SUM(onorder) AS OnOrder_inv,
    SUM(received+registered+ordered) AS Incoming_inv,
    p.inventoryunit AS InvUnit,
    SUM(CASE WHEN location IN ('B01A','B01C') THEN physicalinvent ELSE 0 END)/ISNULL(u.factor,1) AS InternalInventBC_pur,
	SUM(CASE WHEN location IN ('C01A') THEN physicalinvent ELSE 0 END)/ISNULL(u.factor,1) AS InternalInventAB_pur,
	SUM(CASE WHEN location IN ('T01A') THEN physicalinvent ELSE 0 END)/ISNULL(u.factor,1) AS InternalInventON_pur,
    SUM(CASE WHEN location IN ('B14A') THEN physicalinvent ELSE 0 END)/ISNULL(u.factor,1) AS LCLInventBC_pur,
    SUM(CASE WHEN location IN ('B05A','B07A','HCOLD','B10A','B15A') THEN physicalinvent ELSE 0 END)/ISNULL(u.factor,1) AS ExternalInventBC_pur,
    SUM(CASE WHEN location IN ('T17A') THEN physicalinvent ELSE 0 END)/ISNULL(u.factor,1) AS LCLInventON_pur,
	SUM(CASE WHEN location IN ('T06A','T08A','T15A', 'T14A') THEN physicalinvent ELSE 0 END)/ISNULL(u.factor,1) AS ExternalInventON_pur, -- Add 'T14A'
    SUM(onorder)/ISNULL(u.factor,1) AS OnOrder_pur,
    SUM(received+registered+ordered)/ISNULL(u.factor,1) AS Incoming_pur,
    p.purchaseunit AS PurUnit
    FROM master.inventory_onhand i
    LEFT JOIN master.products p ON p.itemnumber=i.itemid
    LEFT JOIN master.products_unit_conversion u ON u.itemid=i.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
    WHERE location is not null 
    GROUP BY i.itemid,p.inventoryunit,p.purchaseunit,u.factor,CASE WHEN site IN ('BC','AB') THEN 'West' ELSE 'East' END

),
IncomingTrans AS (
    
    SELECT itemid AS ItemId,
	CASE WHEN inventsiteid IN ('BC','AB') THEN 'West' ELSE 'East' END AS Region,
	STRING_AGG(CONCAT(referenceid,' [',dateexpected,']'),' ,') WITHIN GROUP (ORDER BY dateexpected) AS IncomingTrans
    FROM(
    SELECT DISTINCT itemid,inventsiteid,referenceid,dateexpected
    FROM master.inventory_transactions
    WHERE receipt IN ('Ordered')
    ) AS Temp
    GROUP BY itemid,CASE WHEN inventsiteid IN ('BC','AB') THEN 'West' ELSE 'East' END

),
NextArrival AS (
    
    SELECT t.itemid AS ItemId,t.Region,
	CONCAT(referenceid,' [',dateexpected,']') AS NextArrival,
    t.qty AS NextArrival_inv,
    CASE WHEN p.purchaseunit=t.unit THEN t.qty ELSE t.qty/u.factor END AS NextArrival_pur
    FROM(
        SELECT itemid,CASE WHEN inventsiteid IN ('BC','AB') THEN 'West' ELSE 'East' END AS Region,
		referenceid,dateexpected,qty,unit,
        ROW_NUMBER()OVER(PARTITION BY itemid,CASE WHEN inventsiteid IN ('BC','AB') THEN 'West' ELSE 'East' END
		ORDER BY CASE WHEN type='Sales order' THEN DATEADD(year,1,dateexpected) ELSE dateexpected END) AS pick
        FROM master.inventory_transactions
        WHERE receipt IN ('Ordered')
    ) AS t
    LEFT JOIN master.products p ON p.itemnumber=t.itemid
    LEFT JOIN master.products_unit_conversion u ON u.itemid=t.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
    WHERE pick=1


),
Forecast AS (



    SELECT itemno,case when site='ON' then 'East' ELSE 'West' END AS Region,
    SUM(qty_pur) AS Forecast_pur,
    SUM(qty_inv) AS Forecast_inv
    FROM Reporting.master.SalesDemandForecast
    WHERE salesmanager='Anne Hui'
    AND fiscalyear*10000+fiscalmonth*100+fiscalweek BETWEEN @FromWeek AND @ToWeek
    group by itemno,case when site='ON' then 'East' ELSE 'West' END


)

INSERT INTO Reporting.master.SalesInventoryBalanceReport(
    ItemSearchName,Item,ItemId,Region,
    InternalInventBC_inv,InternalInventAB_inv,InternalInventON_inv,
    LCLInventBC_inv,ExternalInventBC_inv,
    LCLInventON_inv,ExternalInventON_inv,
    OnOrder_inv,Incoming_inv,InvUnit,
    InternalInventBC_pur,InternalInventAB_pur,InternalInventON_pur,
    LCLInventBC_pur,ExternalInventBC_pur,
    LCLInventON_pur,ExternalInventON_pur,
    OnOrder_pur,Incoming_pur,PurUnit,
    AvgSalesAB_inv,AvgSalesAB_pur,
    AvgSalesLCLAB_inv,AvgSalesLCLAB_pur,
    AvgSales_inv,AvgSales_pur,
    AvgSalesLCL_inv,AvgSalesLCL_pur,
    ForecastLCL_inv,ForecastLCL_pur,
    IncomingTrans,NextArrival,
    NextArrival_inv,NextArrival_pur,
    InventoryPlanner,PalletTi,PalletHi,
    Location_3rd,BatchId_3rd,Expiry_3rd,Onhand3rd_inv,Onhand3rd_pur,
    Location_main,BatchId_main,Expiry_main,Onhandmain_inv,Onhandmain_pur,
    Status_bc,Status_on,Status_ab,
    [Key]
)
SELECT CONCAT(i.ItemId,' - ',p.name,' (',p.searchname,')') AS ItemSearchName,
p.name AS Item,
i.* ,
ISNULL(sa.AvgSales_inv,0) AS AvgSalesAB_inv,
ISNULL(sa.AvgSales_pur,0) AS AvgSalesAB_pur,
ISNULL(sa.AvgSalesLCL_inv,0) AS AvgSalesLCLAB_inv,
ISNULL(sa.AvgSalesLCL_pur,0) AS AvgSalesLCLAB_pur,
ISNULL(ra.AvgSales_inv,0) AS AvgSales_inv,
ISNULL(ra.AvgSales_pur,0) AS AvgSales_pur,
ISNULL(ra.AvgSalesLCL_inv,0) AS AvgSalesLCL_inv,
ISNULL(ra.AvgSalesLCL_pur,0) AS AvgSalesLCL_pur,
ISNULL(f.Forecast_inv,0) AS ForecastLCL_inv,
ISNULL(f.Forecast_pur,0) AS ForecastLCL_pur,
CASE WHEN i.Incoming_inv=0 THEN NULL ELSE t.IncomingTrans END AS IncomingTrans,
CASE WHEN i.Incoming_inv=0 THEN NULL ELSE n.NextArrival END AS NextArrival,
CASE WHEN i.Incoming_inv=0 THEN NULL ELSE n.NextArrival_inv END AS NextArrival_inv,
CASE WHEN i.Incoming_inv=0 THEN NULL ELSE n.NextArrival_pur END AS NextArrival_pur,
ISNULL(v.planner,'VACANT') AS InventoryPlanner,
p.palletti AS PalletTi,
p.pallethi AS PalletHi,
th.Location AS Location_3rd,
th.BatchId AS BatchId_3rd,
th.Expiry AS Expiry_3rd,
th.Onhand_inv AS Onhand3rd_inv,
th.Onhand_pur AS Onhand3rd_pur,
m.Location AS Location_main,
m.BatchId AS BatchId_main,
m.Expiry AS Expiry_main,
m.Onhand_inv AS Onhandmain_inv,
m.Onhand_pur AS Onhandmain_pur,
CASE WHEN o1.salesstopped=0 AND o1.purchasestopped=0 THEN 'Active' ELSE 'DNO' END AS Status_bc,
CASE WHEN o2.salesstopped=0 AND o2.purchasestopped=0 THEN 'Active' ELSE 'DNO' END AS Status_on,
CASE WHEN o3.salesstopped=0 AND o3.purchasestopped=0 THEN 'Active' ELSE 'DNO' END AS Status_ab,
CONCAT(i.Region,'/',i.ItemId) AS [Key]
--INTO Reporting.master.SalesInventoryBalanceReport
FROM Inventory i 
LEFT JOIN master.products p ON i.ItemId=p.itemnumber
LEFT JOIN master.products_order_setting o1 ON o1.site='BC' AND o1.itemnumber=p.itemnumber 
LEFT JOIN master.products_order_setting o2 ON o2.site='ON' AND o2.itemnumber=p.itemnumber 
LEFT JOIN master.products_order_setting o3 ON o3.site='AB' AND o3.itemnumber=p.itemnumber 
LEFT JOIN ABAvgSales sa ON sa.ItemId=i.ItemId AND sa.Region=i.Region
LEFT JOIN RegionAvgSales ra ON ra.ItemId=i.ItemId AND ra.Region=i.Region
LEFT JOIN IncomingTrans t ON t.ItemId=i.ItemId AND t.Region=i.Region
LEFT JOIN NextArrival n ON n.ItemId=i.ItemId AND t.Region=n.Region
LEFT JOIN master.vendors v ON p.primaryvendorid=v.vendnumber
LEFT JOIN Forecast f ON f.itemno=i.ItemId AND f.Region=i.Region
LEFT JOIN (
    SELECT * , ROW_NUMBER()OVER(PARTITION BY [Key] ORDER BY Expiry,Onhand_inv DESC) AS Pick
    FROM Reporting.master.SalesInventoryBalance3rdParty
) th ON th.[Key]=CONCAT(i.Region,'/',i.ItemId) AND th.Pick=1
LEFT JOIN (
    SELECT * , ROW_NUMBER()OVER(PARTITION BY [Key] ORDER BY Expiry,Onhand_inv DESC) AS Pick
    FROM Reporting.master.SalesInventoryBalanceMain
) m ON m.[Key]=CONCAT(i.Region,'/',i.ItemId) AND m.Pick=1


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
