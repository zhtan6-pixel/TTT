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

-- MARKDOWN ********************

-- ###### Sales History

-- CELL ********************

-- Sales History
--DROP TABLE IF EXISTS Reporting.master.InventoryTurnoverReportSales;
DELETE FROM Reporting.master.InventoryTurnoverReportSales;

INSERT INTO Reporting.master.InventoryTurnoverReportSales (
    [Site],SalesType,InvoiceNum,FiscalYear,FiscalPeriod,FiscalPeriodOrder,InvoiceDate,SalesManager,Customer,
    SalesOrder,Salesperson,ItemNo,Item,BatchNum,SalesUnit,Qty_sales,QtyBO_sales,InvUnit,Qty_inv,QtyBO_inv,PurUnit,Qty_pur,QtyBO_pur,
    Sales,Cost,Margin,UnitPrice,UnitPrice_inv,UnitPrice_pur,UnitCost_inv,UnitCost_pur,
    ReturnDisposition,[Group],Market,Types,Banner,Pick
)
SELECT * , DENSE_RANK()OVER(PARTITION BY ItemNo,[Site] ORDER BY FiscalPeriodOrder DESC) AS Pick          --Sales invoice history
--INTO Reporting.master.InventoryTurnoverReportSales
FROM (
    SELECT h.printmgmtsiteid AS [Site],
    --CASE WHEN c.custname like '%- A' OR c.custname like '%- B' OR h.custaccount='C003798' THEN 'AB' ELSE h.printmgmtsiteid END AS [Site],
    h.salestype AS SalesType,
    h.invoicenumber AS InvoiceNum,
    f.fiscalyear AS FiscalYear,
    CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
    f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
    CAST(h.invoicedate AS DATE) AS InvoiceDate,
    CASE WHEN w.title='Sales Manager' THEN c.employeeresponsible ELSE w.salesmanager END AS SalesManager,
    CONCAT(h.custaccount,' - ',c.custname) AS Customer,
    h.ordernumber AS SalesOrder,
    h.salesresponsible AS Salesperson,
    l.itemid AS ItemNo,
    CONCAT(l.itemid,' - ',p.[name]) AS Item,
    t.batchid AS BatchNum,
    l.salesunit AS SalesUnit,
    l.qty AS Qty_sales,
    CASE WHEN bo.QtyOrder_sales-l.qty>0 THEN bo.QtyOrder_sales-l.qty ELSE 0 END AS QtyBO_sales,
    p.inventoryunit AS InvUnit,
    CASE WHEN p.inventoryunit=l.salesunit THEN l.qty ELSE l.qty*u1.factor END AS Qty_inv,
    CASE WHEN bo.QtyOrder_sales-l.qty>0 THEN (bo.QtyOrder_sales-l.qty)*ISNULL(u1.factor,1) ELSE 0 END AS QtyBO_inv,
    p.purchaseunit AS PurUnit,
    CASE WHEN p.purchaseunit=l.salesunit THEN l.qty  
        WHEN p.purchaseunit=p.inventoryunit THEN l.qty*u1.factor
        ELSE l.qty*ISNULL(u1.factor,1)/u2.factor END AS Qty_pur,
    CASE WHEN bo.QtyOrder_sales-l.qty>0 THEN (bo.QtyOrder_sales-l.qty)*ISNULL(u1.factor,1)/ISNULL(u2.factor,1) ELSE 0 END AS QtyBO_pur,
    l.qty*l.unitprice AS Sales,
    (t.costamountposted+t.costamountadjustment)*-1 AS Cost,
    l.qty*l.unitprice+t.costamountposted+t.costamountadjustment AS Margin,
    l.unitprice AS UnitPrice,
    CASE WHEN p.inventoryunit=l.salesunit THEN l.qty*l.unitprice/l.qty 
        ELSE l.qty*l.unitprice/(l.qty*u1.factor) END AS UnitPrice_inv,
    CASE WHEN p.purchaseunit=l.salesunit THEN l.qty*l.unitprice/l.qty  
        WHEN p.purchaseunit=p.inventoryunit THEN l.qty*l.unitprice/(l.qty*u1.factor)
        ELSE l.qty*l.unitprice/(l.qty*ISNULL(u1.factor,1)/u2.factor) END AS UnitPrice_pur,
    (t.costamountposted+t.costamountadjustment)*-1/CASE WHEN p.inventoryunit=l.salesunit THEN l.qty ELSE l.qty*u1.factor END AS UnitCost_inv,
    (t.costamountposted+t.costamountadjustment)*-1/CASE WHEN p.purchaseunit=l.salesunit THEN l.qty  
        WHEN p.purchaseunit=p.inventoryunit THEN l.qty*u1.factor
        ELSE l.qty*ISNULL(u1.factor,1)/u2.factor END AS UnitCost_pur,
    l.returndispositioncodeid AS ReturnDisposition,
   /*  original group mapping version:
   CASE WHEN fd.bannercode BETWEEN '0001' AND '0008' THEN 'National'
        WHEN fd.types='Food Service' THEN 'Food Service'
        WHEN fd.types='Seafood' THEN 'Seafood'
        ELSE fd.market END AS [Group],
        */
    
    ---Edited on 2026-11-10 to fix group mapping issue:  ------------------------
    CASE
    WHEN (
        CASE 
            WHEN w.title = 'Sales Manager' THEN c.employeeresponsible
            ELSE w.salesmanager
        END
    ) IN ('Anne Hui','Justin Hui','Kishore Kutty')
        THEN 'National'

    WHEN (
        CASE 
            WHEN w.title = 'Sales Manager' THEN c.employeeresponsible
            ELSE w.salesmanager
        END
    ) IN ('Eric Yuen','Lucy Hu','Hanieh Haghi',
          'Edmond Peng','Sophia Kang','Jonathan Kwan')
        THEN 'Retail'

    WHEN (
        CASE 
            WHEN w.title = 'Sales Manager' THEN c.employeeresponsible
            ELSE w.salesmanager
        END
    ) IN ('Kenneth Look','Eunhee Jung','Yan Liu','Joey Zhao')
        THEN 'Food Service'

    ELSE fd.market
END AS [Group],
   
    fd.market AS Market,
    fd.types AS [Types],
    fd.banner AS Banner
    --DENSE_RANK()OVER(PARTITION BY l.itemid,h.printmgmtsiteid ORDER BY f.fiscalyear*100+f.fiscalmonth DESC) AS Pick
    FROM master.customer_invoice_line l 
    INNER JOIN master.customer_invoice_header h ON h.invoicenumber=l.invoicenumber
    LEFT JOIN (	
		SELECT lotid,SUM(costamountposted) AS costamountposted,SUM(costamountadjustment) AS costamountadjustment,
        STRING_AGG(batchid,', ') WITHIN GROUP (ORDER BY batchid) AS batchid
		FROM master.inventory_transactions t
		GROUP BY  lotid
	) t ON t.lotid=l.inventtransid
    LEFT JOIN master.customers c ON c.accountnum=h.custaccount
    LEFT JOIN master.financial_dimension fd ON c.defaultdimension=fd.dimensionid
    LEFT JOIN master.products p ON p.itemnumber=l.itemid
    LEFT JOIN master.products_unit_conversion u1 ON u1.itemid=l.itemid AND u1.fromunit=l.salesunit AND u1.tounit=p.inventoryunit
    LEFT JOIN master.products_unit_conversion u2 ON u2.itemid=l.itemid AND u2.fromunit=p.purchaseunit AND u2.tounit=p.inventoryunit
    LEFT JOIN master.fiscal_period f ON f.startdate<=CAST(h.invoicedate AS DATE) AND CAST(h.invoicedate AS DATE)<=f.enddate
    LEFT JOIN master.workers w ON w.name=c.employeeresponsible AND w.status='Active'
    LEFT JOIN (
        SELECT h.ordernumber,l.itemid,l.inventtransid,
        SUM(salesqty) AS QtyOrder_sales,
        SUM(deliverremainsales) as QtyBO_sales,SUM(deliverremaininvent) AS QtyBO_inv
        FROM [master].[sales_orders_line] l
        INNER JOIN master.sales_orders_header h ON h.ordernumber=l.ordernumber
        GROUP BY h.ordernumber,l.itemid,l.inventtransid
    ) bo ON bo.ordernumber=h.ordernumber AND l.inventtransid=bo.inventtransid
    WHERE h.salestype IN ('Sales order','Returned order')

    UNION ALL   --Back Order Qty (not yet invoiced item qty)

    SELECT ih.printmgmtsiteid  AS [Site],                    --Sales order item that not be inviced (short of item, back order)
    --CASE WHEN c.custname like '%- A' OR c.custname like '%- B' OR h.custaccount='C003798' 
    --    THEN 'AB' ELSE ih.printmgmtsiteid END AS [Site],
    h.salestype AS SalesType,
    ih.invoicenumber AS InvoiceNum,
    f.fiscalyear AS FiscalYear,
    CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
    f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
    ih.invoicedate AS InvoiceDate,
    CASE WHEN w.title='Sales Manager' THEN h.salesresponsible ELSE w.salesmanager END AS SalesManager,
    CONCAT(h.custaccount,' - ',c.custname) AS Customer,
    h.ordernumber AS SalesOrder,
    ih.salesresponsible AS Salesperson,
    l.itemid AS ItemNo,
    CONCAT(l.itemid,' - ',p.name) AS Item,
    l.inventbatchid AS BatchNum,
    l.salesunit AS SalesUnit,
    0 AS Qty_sales,
    l.salesqty AS QtyBO_sales,
    p.inventoryunit AS InvUnit,
    0 AS Qty_inv,
    l.salesqty*ISNULL(u1.factor,1) AS QtyBO_inv,
    p.purchaseunit AS PurUnit,
    0 AS Qty_pur,
    l.salesqty*ISNULL(u1.factor,1)/ISNULL(u2.factor,1) AS QtyBO_pur,
    0 AS Sales,
    0 AS Cost,
    0 AS Margin,
    l.salesprice AS UnitPrice,
    l.salesprice/ISNULL(u1.factor,1) AS UnitPrice_inv,
    l.salesprice/ISNULL(u1.factor,1)*ISNULL(u2.factor,1) AS UnitPrice_pur,
    NULL AS UnitCost_inv,
    NULL AS UnitCost_pur,
    NULL AS ReturnDisposition,
    /*
    CASE WHEN fd.bannercode BETWEEN '0001' AND '0008' THEN 'National'
            WHEN fd.types='Food Service' THEN 'Food Service'
            WHEN fd.types='Seafood' THEN 'Seafood'
            ELSE fd.market END AS [Group],
    
    */
        ---Edited on 2026-11-10 to fix group mapping issue:  ------------------------
    CASE
    WHEN (
        CASE 
            WHEN w.title = 'Sales Manager' THEN c.employeeresponsible
            ELSE w.salesmanager
        END
    ) IN ('Anne Hui','Justin Hui','Kishore Kutty')
        THEN 'National'

    WHEN (
        CASE 
            WHEN w.title = 'Sales Manager' THEN c.employeeresponsible
            ELSE w.salesmanager
        END
    ) IN ('Eric Yuen','Lucy Hu','Hanieh Haghi',
          'Edmond Peng','Sophia Kang','Jonathan Kwan')
        THEN 'Retail'

    WHEN (
        CASE 
            WHEN w.title = 'Sales Manager' THEN c.employeeresponsible
            ELSE w.salesmanager
        END
    ) IN ('Kenneth Look','Eunhee Jung','Yan Liu','Joey Zhao')
        THEN 'Food Service'
    ELSE fd.market
END AS [Group],
    fd.market AS Market,
    fd.types AS [Types],
    fd.banner AS Banner
    --1 AS Pick
    FROM  [master].[sales_orders_line] l
    INNER JOIN master.sales_orders_header h ON l.ordernumber=h.ordernumber
    LEFT JOIN master.customer_invoice_header ih ON ih.ordernumber=l.ordernumber 
    LEFT JOIN master.customer_invoice_line i 
        ON i.salesorder=l.ordernumber AND i.itemid=l.itemid AND i.inventtransid=l.inventtransid
    LEFT JOIN master.products p ON p.itemnumber=l.itemid
    LEFT JOIN master.products_unit_conversion u1 ON u1.itemid=l.itemid AND u1.fromunit=l.salesunit AND u1.tounit=p.inventoryunit
    LEFT JOIN master.products_unit_conversion u2 ON u2.itemid=l.itemid AND u2.fromunit=p.purchaseunit AND u2.tounit=p.inventoryunit
    LEFT JOIN master.customers c ON c.accountnum=h.custaccount
    LEFT JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
    LEFT JOIN master.fiscal_period f ON f.startdate<=ih.invoicedate AND f.enddate>=ih.invoicedate
    LEFT JOIN master.workers w ON w.name=h.salesresponsible AND w.status='Active'
    WHERE h.documentstatus='Invoice'
    AND i.itemid is null

) AS Temp




-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

-- Sales History (Sage ON)

WITH WMSBatch AS (
    SELECT CLIENTNAME AS Site,PACKSLIP AS SalesOrder,PRODUCT AS  ItemNo,
    STRING_AGG(BATCHNUM ,', ') WITHIN GROUP (ORDER BY BATCHNUM) AS BatchNum
    FROM (
        SELECT DISTINCT CLIENTNAME,PACKSLIP,PRODUCT,
        CASE WHEN EXTENDED LIKE '%/__/%' THEN RTRIM(SUBSTRING(EXTENDED,105,15)) ELSE RTRIM(SUBSTRING(EXTENDED,102,15)) END AS BATCHNUM
        FROM wms.SHIPDETL_ALL
        WHERE PRODUCT NOT IN ('A1','A2','B1','B2')
    ) as tmp
    GROUP BY CLIENTNAME,PACKSLIP,PRODUCT
)
INSERT INTO Reporting.master.InventoryTurnoverReportSales (
    [Site],SalesType,InvoiceNum,FiscalYear,FiscalPeriod,FiscalPeriodOrder,InvoiceDate,SalesManager,Customer,
    SalesOrder,Salesperson,ItemNo,Item,BatchNum,SalesUnit,Qty_sales,QtyBO_sales,InvUnit,Qty_inv,QtyBO_inv,PurUnit,Qty_pur,QtyBO_pur,
    Sales,Cost,Margin,UnitPrice,UnitPrice_inv,UnitPrice_pur,UnitCost_inv,UnitCost_pur,
    ReturnDisposition,[Group],Market,Types,Banner,Pick
)
SELECT * 
FROM (
    SELECT 'ON' AS Site,
    'Sales order' AS SalesType,
    h.INVNUMBER AS InvoiceNum,
    f.fiscalyear AS FiscalYear,
    CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
    f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
    CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) AS InvoiceDate,
    CASE WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
		WHEN w2.title='Sales Manager' THEN w2.[name]
		ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager) END AS SalesManager,
    CASE WHEN cu.accountnum is not null THEN CONCAT(cu.accountnum ,' - ',cu.custname)
        ELSE CONCAT(RTRIM(h.CUSTOMER),' - ',cu2.NAMECUST) END AS Customer,
    h.ORDNUMBER AS SalesOrder,
    ISNULL(sp.name,sp1.NAMEEMPL) AS Salesperson,
    p.itemnumber AS ItemNo,
    CONCAT(p.itemnumber,' - ',p.name) AS Item,
    b.BatchNum AS BatchNum,
    l.INVUNIT AS SalesUnit,
    l.QTYORDERED-l.QTYBACKORD AS Qty_sales,
    l.QTYBACKORD AS QtyBO_sales,
    p.inventoryunit AS InvUnit,
    (l.QTYORDERED-l.QTYBACKORD)*ISNULL(u.factor,1) AS Qty_inv,
    l.QTYBACKORD*ISNULL(u.factor,1) AS QtyBO_inv,
    p.purchaseunit AS PurUnit,
    (l.QTYORDERED-l.QTYBACKORD)*ISNULL(u.factor,1)/ISNULL(u2.factor,1) AS Qty_pur,
    l.QTYBACKORD*ISNULL(u.factor,1)/ISNULL(u2.factor,1) AS QtyBO_pur,
    l.UNITPRICE*(l.QTYORDERED-l.QTYBACKORD) AS Sales,
    l.UNITCOST*(l.QTYORDERED-l.QTYBACKORD) AS Cost,
    (l.UNITPRICE-l.UNITCOST)*(l.QTYORDERED-l.QTYBACKORD) AS Margin,
    l.UNITPRICE AS UnitPrice,
    l.UNITPRICE/ISNULL(u.factor,1) AS UnitPrice_inv,
    l.UNITPRICE/ISNULL(u.factor,1)*ISNULL(u2.factor,1) AS UnitPrice_pur,
    CASE WHEN ((l.QTYORDERED-l.QTYBACKORD)*ISNULL(u.factor,1))!=0 THEN
    l.UNITCOST*(l.QTYORDERED-l.QTYBACKORD)/((l.QTYORDERED-l.QTYBACKORD)*ISNULL(u.factor,1))
    ELSE NULL END AS  UnitCost_inv,
    CASE WHEN ((l.QTYORDERED-l.QTYBACKORD)*ISNULL(u.factor,1)/ISNULL(u2.factor,1))!=0 THEN
    l.UNITCOST*(l.QTYORDERED-l.QTYBACKORD)/((l.QTYORDERED-l.QTYBACKORD)*ISNULL(u.factor,1)/ISNULL(u2.factor,1))
    ELSE NULL END AS UnitCost_pur,
    NULL AS ReturnDisposition,
    /*
    CASE WHEN cu.accountnum is null THEN 'Inacitve Customers'
        WHEN cu.bannercode BETWEEN '0001' AND '0008' THEN 'National'
        WHEN cu.types='Food Service' THEN 'Food Service'
        WHEN cu.types='Seafood' THEN 'Seafood'
        ELSE cu.market END AS [Group],
    */
    ---Edited on 2026-11-10 to fix group mapping issue:  ------------------------
    CASE
    WHEN (
        CASE 
            WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
            WHEN w2.title='Sales Manager' THEN w2.[name]
            ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager)
        END
    ) IN ('Anne Hui','Justin Hui','Kishore Kutty')
        THEN 'National'

    WHEN (
        CASE 
            WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
            WHEN w2.title='Sales Manager' THEN w2.[name]
            ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager)
        END
    ) IN ('Eric Yuen','Lucy Hu','Hanieh Haghi',
          'Edmond Peng','Sophia Kang','Jonathan Kwan')
        THEN 'Retail'

    WHEN (
        CASE 
            WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
            WHEN w2.title='Sales Manager' THEN w2.[name]
            ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager)
        END
    ) IN ('Kenneth Look','Eunhee Jung','Yan Liu','Joey Zhao')
        THEN 'Food Service'

    WHEN cu.accountnum IS NULL
        THEN 'Inactive Customers'

    ELSE 'Others'
END AS [Group],
    ISNULL(cu.market,'Inactive Customers') AS Market,
    ISNULL(cu.types,'Inactive Customers') AS [Types],
    ISNULL(cu.banner,'Inactive Customers') AS Banner,
    ISNULL(pk.lastPick,0) + DENSE_RANK()OVER(PARTITION BY p.itemnumber,'ON' ORDER BY f.fiscalyear*100+f.fiscalmonth DESC) AS Pick
    FROM sixnew.OEINVD l
    INNER JOIN sixnew.OEINVH h ON l.INVUNIQ=h.INVUNIQ
    INNER JOIN master.fiscal_period f ON 
        f.startdate<=CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) 
        AND f.enddate>=CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112)
    LEFT JOIN (SELECT * FROM sixnew.ICITEMO WHERE OPTFIELD='UNIQUECODE') i ON i.ITEMNO=l.ITEM
    INNER JOIN master.products p ON p.itemnumber=RTRIM(i.[VALUE])
    LEFT JOIN master.products_unit_conversion u ON u.itemid=p.itemnumber AND u.fromunit=l.INVUNIT AND u.tounit=p.inventoryunit
    LEFT JOIN master.products_unit_conversion u2 ON u2.itemid=p.itemnumber AND u2.fromunit=p.purchaseunit AND u2.tounit=p.inventoryunit
    LEFT JOIN (SELECT * FROM sixnew.ARCUSO WHERE OPTFIELD='UNIQUECUST') c ON c.IDCUST=h.CUSTOMER
    LEFT JOIN (
        SELECT c.accountnum,c.custname,fd.market,fd.types,fd.banner,fd.bannercode,c.inventsiteid,c.emprespnumber,c.employeeresponsible
        FROM master.customers c
        INNER JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
    ) cu ON cu.accountnum=RTRIM(c.[VALUE]) AND cu.inventsiteid='ON'
    LEFT JOIN sixnew.ARCUS cu2 ON cu2.IDCUST=h.CUSTOMER
    LEFT JOIN (
        SELECT ItemNo,Site,MAX(Pick) AS lastPick
        FROM Reporting.master.InventoryTurnoverReportSales
        WHERE FiscalPeriodOrder>=202507
        GROUP BY ItemNo,Site
    ) pk On pk.ItemNo=p.itemnumber AND pk.[Site]='ON'
    LEFT JOIN master.sage_salesperson_mapping sp ON sp.salesperson=h.SALESPER1 AND sp.site='ON'
	LEFT JOIN sixnew.ARSAP sp1 ON sp1.CODESLSP=h.SALESPER1
    LEFT JOIN master.workers w ON w.personnelnumber=cu.emprespnumber
	LEFT JOIN master.workers w2 ON w2.personnelnumber=sp.personnelnumber 
    LEFT JOIN WMSBatch b ON b.Site='ON' AND b.SalesOrder=h.ORDNUMBER AND b.ItemNo=p.itemnumber
) AS Temp
--WHERE Pick<=13

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

-- Sales History Returned Order (Sage ON)


WITH WMSBatch AS (
    SELECT CLIENTNAME AS Site,PACKSLIP AS SalesOrder,PRODUCT AS  ItemNo,
    STRING_AGG(BATCHNUM ,', ') WITHIN GROUP (ORDER BY BATCHNUM) AS BatchNum
    FROM (
        SELECT DISTINCT CLIENTNAME,PACKSLIP,PRODUCT,
        CASE WHEN EXTENDED LIKE '%/__/%' THEN RTRIM(SUBSTRING(EXTENDED,105,15)) ELSE RTRIM(SUBSTRING(EXTENDED,102,15)) END AS BATCHNUM
        FROM wms.SHIPDETL_ALL
        WHERE PRODUCT NOT IN ('A1','A2','B1','B2')
    ) as tmp
    GROUP BY CLIENTNAME,PACKSLIP,PRODUCT
)
INSERT INTO Reporting.master.InventoryTurnoverReportSales (
    [Site],SalesType,InvoiceNum,FiscalYear,FiscalPeriod,FiscalPeriodOrder,InvoiceDate,SalesManager,Customer,
    SalesOrder,Salesperson,ItemNo,Item,BatchNum,SalesUnit,Qty_sales,QtyBO_sales,InvUnit,Qty_inv,QtyBO_inv,PurUnit,Qty_pur,QtyBO_pur,
    Sales,Cost,Margin,UnitPrice,UnitPrice_inv,UnitPrice_pur,UnitCost_inv,UnitCost_pur,
    ReturnDisposition,[Group],Market,Types,Banner,Pick
)
SELECT * FROM (
    SELECT 'ON' AS Site,
    'Returned order' AS SalesType,
    h.CRDNUMBER AS InvoiceNum,
    f.fiscalyear AS FiscalYear,
    CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
    f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
    TRY_CONVERT(DATE, CAST(CAST(h.CRDDATE AS INT) AS CHAR(8)), 112) AS InvoiceDate,
    CASE WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
		WHEN w2.title='Sales Manager' THEN w2.[name]
		ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager) END AS SalesManager,
    CASE WHEN cu.accountnum is not null THEN CONCAT(cu.accountnum ,' - ',cu.custname)
        ELSE CONCAT(RTRIM(h.CUSTOMER),' - ',cu2.NAMECUST) END AS Customer,
    h.ORDNUMBER AS SalesOrder,
    ISNULL(sp.name,sp1.NAMEEMPL) AS Salesperson,
    p.itemnumber AS ItemNo,
    CONCAT(p.itemnumber,' - ',p.name) AS Item,
    b.BatchNum AS BatchNum,
    LTRIM(RTRIM(l.CRDUNIT)) AS SalesUnit,
    l.QTYRETURN*-1 AS Qty_sales,
    NULL AS QtyBO_sales,
    p.inventoryunit AS InvUnit,
    l.QTYRETURN*-1*ISNULL(u.factor,1) AS Qty_inv,
    NULL AS QtyBO_inv,
    p.purchaseunit AS PurUnit,
    l.QTYRETURN*-1*ISNULL(u.factor,1)/ISNULL(u2.factor,1) AS Qty_pur,
    NULL AS QtyBO_pur,
    l.UNITPRICE*l.QTYRETURN*-1 AS Sales,
    l.UNITCOST*l.QTYRETURN*-1 AS Cost,
    (l.UNITPRICE-l.UNITCOST)*l.QTYRETURN*-1 AS Margin,
    l.UNITPRICE*-1 AS UnitPrice,
    l.UNITPRICE/ISNULL(u.factor,1)*-1 AS UnitPrice_inv,
    l.UNITPRICE/ISNULL(u.factor,1)*ISNULL(u2.factor,1)*-1 AS UnitPrice_pur,
    CASE WHEN (l.QTYRETURN*ISNULL(u.factor,1))!=0 THEN
    (l.UNITCOST*l.QTYRETURN*-1)/((l.QTYRETURN*ISNULL(u.factor,1)))
    ELSE NULL END AS  UnitCost_inv,
    CASE WHEN (l.QTYRETURN*ISNULL(u.factor,1)/ISNULL(u2.factor,1))!=0 THEN
    l.UNITCOST*-1*(l.QTYRETURN/(l.QTYRETURN*ISNULL(u.factor,1)/ISNULL(u2.factor,1)))
    ELSE NULL END AS UnitCost_pur,
    NULL AS ReturnDisposition,
    /*
    CASE WHEN cu.accountnum is null THEN 'Inacitve Customers'
        WHEN cu.bannercode BETWEEN '0001' AND '0008' THEN 'National'
        WHEN cu.types='Food Service' THEN 'Food Service'
        WHEN cu.types='Seafood' THEN 'Seafood'
        ELSE cu.market END AS [Group],
    */
    ---Edited on 2026-11-10 to fix group mapping issue:  ------------------------
    CASE
    WHEN (
        CASE 
            WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
            WHEN w2.title='Sales Manager' THEN w2.[name]
            ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager)
        END
    ) IN ('Anne Hui','Justin Hui','Kishore Kutty')
        THEN 'National'

    WHEN (
        CASE 
            WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
            WHEN w2.title='Sales Manager' THEN w2.[name]
            ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager)
        END
    ) IN ('Eric Yuen','Lucy Hu','Hanieh Haghi',
          'Edmond Peng','Sophia Kang','Jonathan Kwan')
        THEN 'Retail'

    WHEN (
        CASE 
            WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
            WHEN w2.title='Sales Manager' THEN w2.[name]
            ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager)
        END
    ) IN ('Kenneth Look','Eunhee Jung','Yan Liu','Joey Zhao')
        THEN 'Food Service'

    WHEN cu.accountnum IS NULL
        THEN 'Inactive Customers'

    ELSE 'Others'
END AS [Group],
    ISNULL(cu.market,'Inactive Customers') AS Market,
    ISNULL(cu.types,'Inactive Customers') AS [Types],
    ISNULL(cu.banner,'Inactive Customers') AS Banner,
    1 AS Pick
    FROM sixnew.OECRDD l
    INNER JOIN sixnew.OECRDH h ON l.CRDUNIQ=h.CRDUNIQ
    INNER JOIN master.fiscal_period f ON 
        f.startdate<=TRY_CONVERT(DATE, CAST(CAST(h.CRDDATE AS INT) AS CHAR(8)), 112)
        AND f.enddate>=TRY_CONVERT(DATE, CAST(CAST(h.CRDDATE AS INT) AS CHAR(8)), 112)
    LEFT JOIN (SELECT * FROM sixnew.ICITEMO WHERE OPTFIELD='UNIQUECODE') i ON i.ITEMNO=l.ITEM
    INNER JOIN master.products p ON p.itemnumber=RTRIM(i.[VALUE])
    LEFT JOIN master.products_unit_conversion u ON u.itemid=p.itemnumber AND u.fromunit=LTRIM(RTRIM(l.CRDUNIT)) AND u.tounit=p.inventoryunit
    LEFT JOIN master.products_unit_conversion u2 ON u2.itemid=p.itemnumber AND u2.fromunit=p.purchaseunit AND u2.tounit=p.inventoryunit
    LEFT JOIN (SELECT * FROM sixnew.ARCUSO WHERE OPTFIELD='UNIQUECUST') c ON c.IDCUST=h.CUSTOMER
    LEFT JOIN (
        SELECT c.accountnum,c.custname,fd.market,fd.types,fd.banner,fd.bannercode,c.inventsiteid,c.emprespnumber,c.employeeresponsible
        FROM master.customers c
        INNER JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
    ) cu ON cu.accountnum=RTRIM(c.[VALUE]) AND cu.inventsiteid='ON'
    LEFT JOIN sixnew.ARCUS cu2 ON cu2.IDCUST=h.CUSTOMER
    INNER JOIN (
        SELECT ItemNo,Site,MIN(FiscalPeriodOrder) AS lastFP,MAX(Pick) AS lastPick
        FROM Reporting.master.InventoryTurnoverReportSales
        WHERE SalesType='Sales order'
        GROUP BY ItemNo,Site
    ) pk On pk.ItemNo=p.itemnumber AND pk.[Site]='ON' AND (f.fiscalyear*100+f.fiscalmonth)>=pk.lastFP
    LEFT JOIN master.sage_salesperson_mapping sp ON sp.salesperson=h.SALESPER1 AND sp.site='ON'
	LEFT JOIN sixnew.ARSAP sp1 ON sp1.CODESLSP=h.SALESPER1
    LEFT JOIN master.workers w ON w.personnelnumber=cu.emprespnumber
	LEFT JOIN master.workers w2 ON w2.personnelnumber=sp.personnelnumber 
	LEFT JOIN WMSBatch b ON b.Site='ON' AND b.SalesOrder=h.ORDNUMBER AND b.ItemNo=p.itemnumber
) AS Temp


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

-- Sales History (Sage BC/AB)


WITH WMSBatch AS (
    SELECT CLIENTNAME AS Site,PACKSLIP AS SalesOrder,PRODUCT AS  ItemNo,
    STRING_AGG(BATCHNUM ,', ') WITHIN GROUP (ORDER BY BATCHNUM) AS BatchNum
    FROM (
        SELECT DISTINCT CLIENTNAME,PACKSLIP,PRODUCT,
        CASE WHEN EXTENDED LIKE '%/__/%' THEN RTRIM(SUBSTRING(EXTENDED,105,15)) ELSE RTRIM(SUBSTRING(EXTENDED,102,15)) END AS BATCHNUM
        FROM wms.SHIPDETL_ALL
        WHERE PRODUCT NOT IN ('A1','A2','B1','B2')
    ) as tmp
    GROUP BY CLIENTNAME,PACKSLIP,PRODUCT
)
INSERT INTO Reporting.master.InventoryTurnoverReportSales (
    [Site],SalesType,InvoiceNum,FiscalYear,FiscalPeriod,FiscalPeriodOrder,InvoiceDate,SalesManager,Customer,
    SalesOrder,Salesperson,ItemNo,Item,BatchNum,SalesUnit,Qty_sales,QtyBO_sales,InvUnit,Qty_inv,QtyBO_inv,PurUnit,Qty_pur,QtyBO_pur,
    Sales,Cost,Margin,UnitPrice,UnitPrice_inv,UnitPrice_pur,UnitCost_inv,UnitCost_pur,
    ReturnDisposition,[Group],Market,Types,Banner,Pick
)
SELECT * FROM (
    SELECT RTRIM(s.[VALUE]) AS Site,
    'Sales order' AS SalesType,
    h.INVNUMBER AS InvoiceNum,
    f.fiscalyear AS FiscalYear,
    CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
    f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
    CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) AS InvoiceDate,
    CASE WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
		WHEN w2.title='Sales Manager' THEN w2.[name]
		ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager) END AS SalesManager,
    CASE WHEN cu.accountnum is not null THEN CONCAT(cu.accountnum ,' - ',cu.custname)
        ELSE CONCAT(RTRIM(h.CUSTOMER),' - ',cu2.NAMECUST) END AS Customer,
    h.ORDNUMBER AS SalesOrder,
    ISNULL(sp.name,sp1.NAMEEMPL) AS Salesperson,
    p.itemnumber AS ItemNo,
    CONCAT(p.itemnumber,' - ',p.name) AS Item,
    b.BatchNum AS BatchNum,
    l.INVUNIT AS SalesUnit,
    l.QTYORDERED-l.QTYBACKORD AS Qty_sales,
    l.QTYBACKORD AS QtyBO_sales,
    p.inventoryunit AS InvUnit,
    (l.QTYORDERED-l.QTYBACKORD)*ISNULL(u.factor,1) AS Qty_inv,
    l.QTYBACKORD*ISNULL(u.factor,1) AS QtyBO_inv,
    p.purchaseunit AS PurUnit,
    (l.QTYORDERED-l.QTYBACKORD)*ISNULL(u.factor,1)/ISNULL(u2.factor,1) AS Qty_pur,
    l.QTYBACKORD*ISNULL(u.factor,1)/ISNULL(u2.factor,1) AS QtyBO_pur,
    l.UNITPRICE*(l.QTYORDERED-l.QTYBACKORD) AS Sales,
    l.UNITCOST*(l.QTYORDERED-l.QTYBACKORD) AS Cost,
    (l.UNITPRICE-l.UNITCOST)*(l.QTYORDERED-l.QTYBACKORD) AS Margin,
    l.UNITPRICE AS UnitPrice,
    l.UNITPRICE/ISNULL(u.factor,1) AS UnitPrice_inv,
    l.UNITPRICE/ISNULL(u.factor,1)*ISNULL(u2.factor,1) AS UnitPrice_pur,
    CASE WHEN ((l.QTYORDERED-l.QTYBACKORD)*ISNULL(u.factor,1))!=0 THEN
    l.UNITCOST*(l.QTYORDERED-l.QTYBACKORD)/((l.QTYORDERED-l.QTYBACKORD)*ISNULL(u.factor,1))
    ELSE NULL END AS  UnitCost_inv,
    CASE WHEN ((l.QTYORDERED-l.QTYBACKORD)*ISNULL(u.factor,1)/ISNULL(u2.factor,1))!=0 THEN
    l.UNITCOST*(l.QTYORDERED-l.QTYBACKORD)/((l.QTYORDERED-l.QTYBACKORD)*ISNULL(u.factor,1)/ISNULL(u2.factor,1))
    ELSE NULL END AS UnitCost_pur,
    NULL AS ReturnDisposition,
    /*
    CASE WHEN cu.accountnum is null THEN 'Inacitve Customers'
        WHEN cu.bannercode BETWEEN '0001' AND '0008' THEN 'National'
        WHEN cu.types='Food Service' THEN 'Food Service'
        WHEN cu.types='Seafood' THEN 'Seafood'
        ELSE cu.market END AS [Group],
    */
    
---Edited on 2026-11-10 to fix group mapping issue:  ------------------------
    CASE
    WHEN (
        CASE 
            WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
            WHEN w2.title='Sales Manager' THEN w2.[name]
            ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager)
        END
    ) IN ('Anne Hui','Justin Hui','Kishore Kutty')
        THEN 'National'

    WHEN (
        CASE 
            WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
            WHEN w2.title='Sales Manager' THEN w2.[name]
            ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager)
        END
    ) IN ('Eric Yuen','Lucy Hu','Hanieh Haghi',
          'Edmond Peng','Sophia Kang','Jonathan Kwan')
        THEN 'Retail'

    WHEN (
        CASE 
            WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
            WHEN w2.title='Sales Manager' THEN w2.[name]
            ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager)
        END
    ) IN ('Kenneth Look','Eunhee Jung','Yan Liu','Joey Zhao')
        THEN 'Food Service'

    WHEN cu.accountnum IS NULL
        THEN 'Inactive Customers'

    ELSE 'Others'
END AS [Group],
    ISNULL(cu.market,'Inactive Customers') AS Market,
    ISNULL(cu.types,'Inactive Customers') AS [Types],
    ISNULL(cu.banner,'Inactive Customers') AS Banner,
    ISNULL(pk.lastPick,0) + DENSE_RANK()OVER(PARTITION BY p.itemnumber,RTRIM(s.[VALUE]) ORDER BY f.fiscalyear*100+f.fiscalmonth DESC) AS Pick
    FROM cannew.OEINVD l
    INNER JOIN cannew.OEINVH h ON l.INVUNIQ=h.INVUNIQ
    INNER JOIN master.fiscal_period f ON 
        f.startdate<=CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) 
        AND f.enddate>=CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112)
    LEFT JOIN (SELECT * FROM cannew.ICITEMO WHERE OPTFIELD='UNIQUECODE') i ON i.ITEMNO=l.ITEM
    INNER JOIN master.products p ON p.itemnumber=RTRIM(i.[VALUE])
    LEFT JOIN master.products_unit_conversion u ON u.itemid=p.itemnumber AND u.fromunit=l.INVUNIT AND u.tounit=p.inventoryunit
    LEFT JOIN master.products_unit_conversion u2 ON u2.itemid=RTRIM(i.[VALUE]) AND u2.fromunit=p.purchaseunit AND u2.tounit=p.inventoryunit
    LEFT JOIN (SELECT * FROM cannew.ARCUSO WHERE OPTFIELD='UNIQUECUST') c ON c.IDCUST=h.CUSTOMER
    LEFT JOIN (SELECT * FROM cannew.ARCUSO WHERE OPTFIELD='CLIENT') s ON s.IDCUST=h.CUSTOMER
    LEFT JOIN (
        SELECT c.accountnum,c.custname,fd.market,fd.types,fd.banner,fd.bannercode,c.inventsiteid,c.emprespnumber,c.employeeresponsible
        FROM master.customers c
        INNER JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
    ) cu ON cu.accountnum=RTRIM(c.[VALUE]) AND cu.inventsiteid=RTRIM(s.[VALUE])
    LEFT JOIN cannew.ARCUS cu2 ON cu2.IDCUST=h.CUSTOMER
    LEFT JOIN (
        SELECT ItemNo,Site,MAX(Pick) AS lastPick
        FROM Reporting.master.InventoryTurnoverReportSales
        WHERE FiscalPeriodOrder>=202507
        GROUP BY ItemNo,Site
    ) pk On pk.ItemNo=p.itemnumber AND pk.[Site]=RTRIM(s.[VALUE]) 
    LEFT JOIN master.sage_salesperson_mapping sp ON sp.salesperson=h.SALESPER1 AND sp.site='BC'
	LEFT JOIN cannew.ARSAP sp1 ON sp1.CODESLSP=h.SALESPER1 
    LEFT JOIN master.workers w ON w.personnelnumber=cu.emprespnumber
	LEFT JOIN master.workers w2 ON w2.personnelnumber=sp.personnelnumber 
    LEFT JOIN WMSBatch b ON b.Site IN ('BC','AB') AND b.SalesOrder=h.ORDNUMBER AND b.ItemNo=p.itemnumber         
) AS Temp
--WHERE Pick<=13

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

-- Sales History Returned Order (Sage BC/AB)


WITH WMSBatch AS (
    SELECT CLIENTNAME AS Site,PACKSLIP AS SalesOrder,PRODUCT AS  ItemNo,
    STRING_AGG(BATCHNUM ,', ') WITHIN GROUP (ORDER BY BATCHNUM) AS BatchNum
    FROM (
        SELECT DISTINCT CLIENTNAME,PACKSLIP,PRODUCT,
        CASE WHEN EXTENDED LIKE '%/__/%' THEN RTRIM(SUBSTRING(EXTENDED,105,15)) ELSE RTRIM(SUBSTRING(EXTENDED,102,15)) END AS BATCHNUM
        FROM wms.SHIPDETL_ALL
        WHERE PRODUCT NOT IN ('A1','A2','B1','B2')
    ) as tmp
    GROUP BY CLIENTNAME,PACKSLIP,PRODUCT
)
INSERT INTO Reporting.master.InventoryTurnoverReportSales (
    [Site],SalesType,InvoiceNum,FiscalYear,FiscalPeriod,FiscalPeriodOrder,InvoiceDate,SalesManager,Customer,
    SalesOrder,Salesperson,ItemNo,Item,BatchNum,SalesUnit,Qty_sales,QtyBO_sales,InvUnit,Qty_inv,QtyBO_inv,PurUnit,Qty_pur,QtyBO_pur,
    Sales,Cost,Margin,UnitPrice,UnitPrice_inv,UnitPrice_pur,UnitCost_inv,UnitCost_pur,
    ReturnDisposition,[Group],Market,Types,Banner,Pick
)
SELECT * FROM (
    SELECT RTRIM(s.[VALUE]) AS Site,
    'Returned order' AS SalesType,
    h.CRDNUMBER AS InvoiceNum,
    f.fiscalyear AS FiscalYear,
    CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
    f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
    TRY_CONVERT(DATE, CAST(CAST(h.CRDDATE AS INT) AS CHAR(8)), 112) AS InvoiceDate,
    CASE WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
		WHEN w2.title='Sales Manager' THEN w2.[name]
		ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager) END AS SalesManager,
    CASE WHEN cu.accountnum is not null THEN CONCAT(cu.accountnum ,' - ',cu.custname)
        ELSE CONCAT(RTRIM(h.CUSTOMER),' - ',cu2.NAMECUST) END AS Customer,
    h.ORDNUMBER AS SalesOrder,
    ISNULL(sp.name,sp1.NAMEEMPL) AS Salesperson,
    p.itemnumber AS ItemNo,
    CONCAT(p.itemnumber,' - ',p.name) AS Item,
    b.BatchNum AS BatchNum,
    LTRIM(RTRIM(l.CRDUNIT)) AS SalesUnit,
    l.QTYRETURN*-1 AS Qty_sales,
    NULL AS QtyBO_sales,
    p.inventoryunit AS InvUnit,
    l.QTYRETURN*-1*ISNULL(u.factor,1) AS Qty_inv,
    NULL AS QtyBO_inv,
    p.purchaseunit AS PurUnit,
    l.QTYRETURN*-1*ISNULL(u.factor,1)/ISNULL(u2.factor,1) AS Qty_pur,
    NULL AS QtyBO_pur,
    l.UNITPRICE*l.QTYRETURN*-1 AS Sales,
    l.UNITCOST*l.QTYRETURN*-1 AS Cost,
    (l.UNITPRICE-l.UNITCOST)*l.QTYRETURN*-1 AS Margin,
    l.UNITPRICE*-1 AS UnitPrice,
    l.UNITPRICE/ISNULL(u.factor,1)*-1 AS UnitPrice_inv,
    l.UNITPRICE/ISNULL(u.factor,1)*ISNULL(u2.factor,1)*-1 AS UnitPrice_pur,
    CASE WHEN (l.QTYRETURN*ISNULL(u.factor,1))!=0 THEN
    (l.UNITCOST*l.QTYRETURN*-1)/((l.QTYRETURN*ISNULL(u.factor,1)))
    ELSE NULL END AS  UnitCost_inv,
    CASE WHEN (l.QTYRETURN*ISNULL(u.factor,1)/ISNULL(u2.factor,1))!=0 THEN
    l.UNITCOST*-1*(l.QTYRETURN/(l.QTYRETURN*ISNULL(u.factor,1)/ISNULL(u2.factor,1)))
    ELSE NULL END AS UnitCost_pur,
    NULL AS ReturnDisposition,
    /*
    CASE WHEN cu.accountnum is null THEN 'Inacitve Customers'
        WHEN cu.bannercode BETWEEN '0001' AND '0008' THEN 'National'
        WHEN cu.types='Food Service' THEN 'Food Service'
        WHEN cu.types='Seafood' THEN 'Seafood'
        ELSE cu.market END AS [Group],
    */
    ---Edited on 2026-11-10 to fix group mapping issue:  ------------------------
    CASE
    WHEN (
        CASE 
            WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
            WHEN w2.title='Sales Manager' THEN w2.[name]
            ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager)
        END
    ) IN ('Anne Hui','Justin Hui','Kishore Kutty')
        THEN 'National'

    WHEN (
        CASE 
            WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
            WHEN w2.title='Sales Manager' THEN w2.[name]
            ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager)
        END
    ) IN ('Eric Yuen','Lucy Hu','Hanieh Haghi',
          'Edmond Peng','Sophia Kang','Jonathan Kwan')
        THEN 'Retail'

    WHEN (
        CASE 
            WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
            WHEN w2.title='Sales Manager' THEN w2.[name]
            ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager)
        END
    ) IN ('Kenneth Look','Eunhee Jung','Yan Liu','Joey Zhao')
        THEN 'Food Service'

    WHEN cu.accountnum IS NULL
        THEN 'Inactive Customers'

    ELSE 'Others'
END AS [Group],
    ISNULL(cu.market,'Inactive Customers') AS Market,
    ISNULL(cu.types,'Inactive Customers') AS [Types],
    ISNULL(cu.banner,'Inactive Customers') AS Banner,
    1 AS Pick
    FROM cannew.OECRDD l
    INNER JOIN cannew.OECRDH h ON l.CRDUNIQ=h.CRDUNIQ
    INNER JOIN master.fiscal_period f ON 
        f.startdate<=TRY_CONVERT(DATE, CAST(CAST(h.CRDDATE AS INT) AS CHAR(8)), 112)
        AND f.enddate>=TRY_CONVERT(DATE, CAST(CAST(h.CRDDATE AS INT) AS CHAR(8)), 112)
    LEFT JOIN (SELECT * FROM cannew.ICITEMO WHERE OPTFIELD='UNIQUECODE') i ON i.ITEMNO=l.ITEM
    INNER JOIN master.products p ON p.itemnumber=RTRIM(i.[VALUE])
    LEFT JOIN master.products_unit_conversion u ON u.itemid=p.itemnumber AND u.fromunit=LTRIM(RTRIM(l.CRDUNIT)) AND u.tounit=p.inventoryunit
    LEFT JOIN master.products_unit_conversion u2 ON u2.itemid=p.itemnumber AND u2.fromunit=p.purchaseunit AND u2.tounit=p.inventoryunit
    LEFT JOIN (SELECT * FROM cannew.ARCUSO WHERE OPTFIELD='UNIQUECUST') c ON c.IDCUST=h.CUSTOMER
    LEFT JOIN (SELECT * FROM cannew.ARCUSO WHERE OPTFIELD='CLIENT') s ON s.IDCUST=h.CUSTOMER
    LEFT JOIN (
        SELECT c.accountnum,c.custname,fd.market,fd.types,fd.banner,fd.bannercode,c.inventsiteid,c.emprespnumber,c.employeeresponsible
        FROM master.customers c
        INNER JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
    ) cu ON cu.accountnum=RTRIM(c.[VALUE]) AND cu.inventsiteid=RTRIM(s.[VALUE])
    LEFT JOIN cannew.ARCUS cu2 ON cu2.IDCUST=h.CUSTOMER
    INNER JOIN (
        SELECT ItemNo,Site,MIN(FiscalPeriodOrder) AS lastFP,MAX(Pick) AS lastPick
        FROM Reporting.master.InventoryTurnoverReportSales
        WHERE SalesType='Sales order'
        GROUP BY ItemNo,Site
    ) pk On pk.ItemNo=p.itemnumber AND pk.[Site]=RTRIM(s.[VALUE]) AND (f.fiscalyear*100+f.fiscalmonth)>=pk.lastFP
    LEFT JOIN master.sage_salesperson_mapping sp ON sp.salesperson=h.SALESPER1 AND sp.site='BC'
	LEFT JOIN sixnew.ARSAP sp1 ON sp1.CODESLSP=h.SALESPER1
    LEFT JOIN master.workers w ON w.personnelnumber=cu.emprespnumber
	LEFT JOIN master.workers w2 ON w2.personnelnumber=sp.personnelnumber 
	LEFT JOIN WMSBatch b ON b.Site IN ('BC','AB') AND b.SalesOrder=h.ORDNUMBER AND b.ItemNo=p.itemnumber 
) AS Temp

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Inbound Orders Weekly

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.InventoryTurnoverReportWeeklyOnOrdered;
DELETE FROM Reporting.master.InventoryTurnoverReportWeeklyOnOrdered;

DECLARE @CurrentFiscalWeekOrder INT;

SET @CurrentFiscalWeekOrder = (
    SELECT fc.fiscalyear*10000+fc.fiscalmonth*100+fc.fiscalweek
    FROM Reporting.master.FiscalWeek fc
    WHERE DATEADD(DAY, -0, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

WITH OnPORaw AS (
	
	SELECT *, ROW_NUMBER()OVER(PARTITION BY Site,ItemNo,FiscalWeekOrder ORDER BY ETA) AS Pick
	FROM (

        SELECT 'Purchase order' AS [Type],
        h.inventsiteid AS [Site],
        l.inventlocationid AS [Location],
        h.ordernumber AS OrderNum,
        '' AS GIT,
        CASE WHEN h.confirmeddlvdate='1900-01-01' THEN CAST(h.requestedreceiptdate AS DATE)
            ELSE CAST(h.confirmeddlvdate AS DATE) END AS ETA,
        CASE WHEN f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek>=@CurrentFiscalWeekOrder 
            THEN f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek
            ELSE @CurrentFiscalWeekOrder END AS FiscalWeekOrder,
        l.itemid AS ItemNo,--InventoryExpiringBatches$0
        l.purchqty AS OnOrdered_pur,
        l.qtyordered AS OnOrdered_inv
        FROM master.purchase_orders_header h
        INNER JOIN master.purchase_orders_line l ON h.ordernumber=l.ordernumber
        LEFT JOIN master.products p ON l.itemid=p.itemnumber 
        LEFT JOIN Reporting.master.FiscalWeek f 
            ON f.startdate<=CASE WHEN h.confirmeddlvdate='1900-01-01' THEN CAST(h.requestedreceiptdate AS DATE) ELSE CAST(h.confirmeddlvdate AS DATE) END
            AND f.enddate>=CASE WHEN h.confirmeddlvdate='1900-01-01' THEN CAST(h.requestedreceiptdate AS DATE) ELSE CAST(h.confirmeddlvdate AS DATE) END
        WHERE h.purchtype='Purchase order'
        AND CAST(h.requestedreceiptdate AS DATE)!='1900-01-01'
        AND h.purchstatus NOT IN ('Canceled')
        AND h.approvalstatus IN ('Confirmed','Approved')
        AND l.inventtransid IN (
            SELECT lotid
            FROM master.inventory_transactions
            WHERE type='Purchase order' 
            AND receipt='Ordered'
        )
        AND h.inventsiteid is not null
        
        UNION ALL

        -- adding GIT
        SELECT 'GIT' AS [Type],
        h.inventsiteid AS [Site],
        g.inventlocationid AS [Location],
        h.ordernumber AS OrderNum,
        g.gitid AS GIT,
        CASE WHEN h.confirmeddlvdate='1900-01-01' THEN CAST(h.requestedreceiptdate AS DATE)
        ELSE CAST(h.confirmeddlvdate AS DATE) END AS ETA,
        CASE WHEN f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek>=@CurrentFiscalWeekOrder 
            THEN f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek
            ELSE @CurrentFiscalWeekOrder END AS FiscalWeekOrder,
        g.itemid AS ItemNo,
        g.qty/ISNULL(u.factor,1) AS OnOrdered_pur,
        g.qty AS OnOrdered_inv
        FROM master.goods_in_transit_orders g 
        LEFT JOIN master.purchase_orders_header h ON g.transtype='Purchase order' AND g.transrefid=h.ordernumber
        LEFT JOIN master.products p ON g.itemid=p.itemnumber 
        LEFT JOIN Reporting.master.FiscalWeek f 
            ON f.startdate<=CASE WHEN h.confirmeddlvdate='1900-01-01' THEN CAST(h.requestedreceiptdate AS DATE) ELSE CAST(h.confirmeddlvdate AS DATE) END
            AND f.enddate>=CASE WHEN h.confirmeddlvdate='1900-01-01' THEN CAST(h.requestedreceiptdate AS DATE) ELSE CAST(h.confirmeddlvdate AS DATE) END
        LEFT JOIN master.products_unit_conversion u ON u.itemid=g.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
        WHERE g.status='In transit'
        AND CAST(h.requestedreceiptdate AS DATE)!='1900-01-01'
        AND h.purchstatus NOT IN ('Canceled')
        AND h.approvalstatus IN ('Confirmed','Approved')
        AND g.inventtransid IN (
            SELECT lotid
            FROM master.inventory_transactions
            WHERE type='Goods in transit' 
            AND receipt='Ordered'
        )
        AND h.inventsiteid is not null

        UNION ALL
        -- adding Transfer order
       
        SELECT 'Transfer order' AS [Type],
        h.tosite AS [Site],
        h.towarehouse AS [Location],
        h.transferid AS OrderNum,
        '' AS GIT,
        CAST(h.receivedate AS DATE) AS ETA,
        CASE WHEN f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek<=@CurrentFiscalWeekOrder THEN @CurrentFiscalWeekOrder
            ELSE f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek END AS FiscalPeriodOrder,
        l.itemid AS ItemNo,
        l.qtytransfer/ISNULL(u.factor,1) AS OnOrdered_pur,
        l.qtytransfer AS OnOrdered_inv
        FROM master.transfer_orders_header h
        INNER JOIN master.transfer_orders_line l ON h.transferid=l.transferid
        LEFT JOIN master.products p ON l.itemid=p.itemnumber 
        LEFT JOIN Reporting.master.FiscalWeek f ON f.startdate<=CAST(h.receivedate AS DATE) AND f.enddate>=CAST(h.receivedate AS DATE)
        LEFT JOIN master.products_unit_conversion u ON u.itemid=l.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
        WHERE h.transferstatus='Shipped'
        AND l.inventtransidreceive IN (
            SELECT lotid
            FROM master.inventory_transactions
            WHERE type='Transfer order receive' 
            AND receipt='Ordered'
        )
        AND h.tosite is not null

	) AS temp

)

INSERT INTO Reporting.master.InventoryTurnoverReportWeeklyOnOrdered(
    [Type],Site,[Location],OrderNum,GIT,ETA,ItemNo,Delayed,
    OnOrdered_pur,OnOrdered_inv,KeyWeekly
)    
SELECT [Type],Site,[Location],
OrderNum,
GIT,
ETA,
ItemNo,
CASE WHEN ETA<CAST(GETDATE() AS DATE) THEN 1 ELSE 0 END AS Delayed,
OnOrdered_pur,
OnOrdered_inv ,
CONCAT(r.FiscalWeekOrder,'/',ItemNo,'/',Site) AS KeyWeekly
--INTO Reporting.master.InventoryTurnoverReportWeeklyOnOrdered
FROM OnPORaw r
INNER JOIN (
    SELECT DISTINCT Pick,FiscalWeekOrder FROM Reporting.master.InventoryTurnoverReportWeeklyTemp
) p ON p.FiscalWeekOrder=r.FiscalWeekOrder
ORDER BY r.FiscalWeekOrder,ETA
    



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Period

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.InventoryTurnoverReportTemp;
DELETE FROM Reporting.master.InventoryTurnoverReportTemp;


DECLARE @MaxBalanceDate DATE;

/*
SELECT @MaxBalanceDate = MAX(CAST(datephysical AS DATE))
FROM Reporting.master.DailyInventoryBalanceBySiteMainThirdParty;
*/

--8.24.2026 rewrite to solve data entry issue:
/*SELECT @MaxBalanceDate = MAX(CAST(datephysical AS DATE))
FROM Reporting.master.DailyInventoryBalanceBySiteMainThirdParty
WHERE YEAR(datephysical) = YEAR(GETDATE());
*/

SELECT @MaxBalanceDate =MAX(CAST(datephysical AS DATE))
FROM Reporting.master.DailyInventoryBalanceBySiteMainThirdParty
WHERE CAST(datephysical AS DATE) <= CAST(GETDATE() AS DATE);


DECLARE @CurrentFiscalPeriodOrder INT;

SET @CurrentFiscalPeriodOrder = (
    SELECT fc.fiscalyear*100+fc.fiscalmonth
    FROM Reporting.master.FiscalWeek fc
    WHERE DATEADD(DAY, -0, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

WITH SalesHistory AS(
	SELECT f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
    (f.fiscalyear+1)*100+f.fiscalmonth AS NextYearFiscalPeriodOrder,
	s.ItemNo,
	s.Site,
	SUM(CASE WHEN Qty_inv<0 THEN Qty_inv ELSE 0.0 END) AS QtyRefund,
	SUM(CASE WHEN Qty_inv>0 THEN Qty_inv ELSE 0.0 END) AS QtySold,
	SUM(QtyBO_inv) AS QtyBO,
	SUM(CASE WHEN Qty_inv>0 THEN Qty_inv ELSE 0.0 END)+SUM(QtyBO_inv) AS QtyOrder
	FROM Reporting.master.InventoryTurnoverReportSales s
	INNER JOIN Reporting.master.FiscalWeek f ON f.startdate<=s.InvoiceDate AND f.enddate>=s.InvoiceDate
	WHERE f.fiscalyear>=2025
	GROUP BY f.fiscalyear,f.fiscalmonth,ItemNo,Site
),
OnPO AS (
    SELECT a.Site, b.NextArrival,
    LEFT(a.KeyWeekly,6) AS FiscalPeriodOrder,
    a.ItemNo,SUM(a.OnOrdered_pur) AS OnPO_pur,SUM(a.OnOrdered_inv) AS OnPO_inv
    FROM Reporting.master.InventoryTurnoverReportWeeklyOnOrdered a
    LEFT JOIN (
        SELECT ItemNo,Site,LEFT(KeyWeekly,6) AS FiscalPeriodOrder,CONCAT(OrderNum,' [',ETA,']') AS NextArrival,
        ROW_NUMBER()OVER(PARTITION BY Site,ItemNo,LEFT(KeyWeekly,6) ORDER BY ETA) AS Pick
        FROM Reporting.master.InventoryTurnoverReportWeeklyOnOrdered 
    ) b ON a.ItemNo=b.ItemNo AND a.Site=b.Site AND b.FiscalPeriodOrder=LEFT(a.KeyWeekly,6) AND b.Pick=1
    GROUP BY a.Site,b.NextArrival,LEFT(a.KeyWeekly,6),a.ItemNo 
	
),
Forecast AS (

    SELECT site AS Site,
    itemno AS ItemNo,
    fiscalyear*100+fiscalmonth AS FiscalPeriodOrder,
    SUM(qty_inv) AS Forecast_inv,
    SUM(qty_pur) AS Forecast_pur
    FROM Reporting.master.SalesDemandForecast f
    LEFT JOIN master.products p ON p.itemnumber=itemno
    LEFT JOIN master.products_unit_conversion u ON u.itemid=f.itemno AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
    GROUP BY site,itemno,fiscalyear,fiscalmonth
)

INSERT INTO Reporting.master.InventoryTurnoverReportTemp (
    
    [FiscalYear],[FiscalPeriod],[Period],[FiscalPeriodOrder],[EndDate],[PeriodDesc], 
    [Category],[Subcategory],[Brand],[Status],
    [ItemNo],[Item],[Region],[Site],[Planner],[LeadTime],
    [QtyStart_inv],[QtyStart_pur],[QtyEnd_inv],[QtyEnd_pur],
    [QtySold_inv],[QtySold_pur],[QtySoldLY_inv],[QtySoldLY_pur],
    [QtyBO_inv],[QtyBO_pur],[QtyOrder_inv],[QtyOrder_pur],
    [OnPO_inv],[OnPO_pur],[NextArrival],[Forecast_inv],[Forecast_pur],
    [Unit_inv],[Unit_pur],[Vendor],[VendorCostType],[Pick]

)

SELECT * 
--INTO Reporting.master.InventoryTurnoverReportTemp
FROM (
SELECT f.fiscalyear AS FiscalYear,
--CONCAT(f.fiscalyear,'-',f.fiscalmonth) AS FiscalPeriod,---11.1.2026 should not use this one causechange data type is text
CONCAT(
    f.fiscalyear,
    '-',
    RIGHT('00' + CAST(f.fiscalmonth AS VARCHAR(2)),2)
) AS FiscalPeriod,
CONCAT('P',RIGHT(CONCAT('0',f.fiscalmonth),2)) AS [Period],
f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
f.enddate AS EndDate,
CAST(CONCAT(FORMAT(f.startdate,'MMM dd'),' - ',FORMAT(f.enddate,'MMM dd')) AS VARCHAR(25)) AS PeriodDesc,
p.category AS Category,
p.subcategory AS Subcategory,
p.brand AS Brand,
CASE WHEN o.purchasestopped=0 AND o.salesstopped=0 THEN 'Active' ELSE 'DNO' END AS [Status],  
e.itemid AS ItemNo,
CONCAT(p.itemnumber,' - ',p.name) AS Item,
CASE WHEN e.inventsiteid='ON' THEN 'East' ELSE 'West' END AS Region,
e.inventsiteid AS Site,
ISNULL(v.planner,'VACANT') AS Planner,
CASE WHEN o.purchleadtime!=0 THEN o.purchleadtime
    WHEN v.itmcosttypegroupid like 'International%' THEN 120
    ELSE 30 END AS LeadTime,
ISNULL(s.qty,0.0) AS QtyStart_inv,
ISNULL(s.qty,0.0)/ISNULL(u.factor,1) AS QtyStart_pur,
e.qty AS QtyEnd_inv,
e.qty/ISNULL(u.factor,1) AS QtyEnd_pur,
ISNULL(h.QtySold,0.0) AS QtySold_inv,
ISNULL(h.QtySold,0.0)/ISNULL(u.factor,1) AS QtySold_pur,
l.QtySold AS QtySoldLY_inv,
l.QtySold/ISNULL(u.factor,1) AS QtySoldLY_pur,
h.QtyBO AS QtyBO_inv,
h.QtyBO/ISNULL(u.factor,1) AS QtyBO_pur,
h.QtyOrder AS QtyOrder_inv,
h.QtyOrder/ISNULL(u.factor,1) AS QtyOrder_pur,
po.OnPO_inv,
po.OnPO_pur,
po.NextArrival,
d.Forecast_inv,
d.Forecast_pur,
p.inventoryunit AS Unit_inv,
p.purchaseunit AS Unit_pur,
CONCAT(p.primaryvendorid,' - ',v.vendname) AS Vendor,
v.itmcosttypegroupid AS VendorCostType,
ROW_NUMBER()OVER(PARTITION BY e.itemid,e.inventsiteid ORDER BY f.fiscalyear*100+f.fiscalmonth DESC)*-1 AS Pick
FROM master.fiscal_period f   
INNER JOIN Reporting.master.DailyInventoryBalanceBySiteMainThirdParty e ON e.datephysical=f.enddate
LEFT JOIN Reporting.master.DailyInventoryBalanceBySiteMainThirdParty s ON s.datephysical=f.startdate AND s.itemid=e.itemid AND s.inventsiteid=e.inventsiteid
LEFT JOIN master.products p ON p.itemnumber=e.itemid
LEFT JOIN master.products_unit_conversion u ON u.itemid=e.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
LEFT JOIN master.products_order_setting o On o.itemnumber=e.itemid ANd o.site=e.inventsiteid
LEFT JOIN master.vendors v On p.primaryvendorid=v.vendnumber
LEFT JOIN SalesHistory h ON h.ItemNo=e.itemid AND h.Site=e.inventsiteid AND h.FiscalPeriodOrder=f.fiscalyear*100+f.fiscalmonth
LEFT JOIN SalesHistory l ON l.ItemNo=e.itemid AND l.Site=e.inventsiteid AND l.NextYearFiscalPeriodOrder=f.fiscalyear*100+f.fiscalmonth
LEFT JOIN OnPO po ON po.ItemNo=e.itemid AND po.Site=e.inventsiteid AND po.FiscalPeriodOrder=f.fiscalyear*100+f.fiscalmonth
LEFT JOIN Forecast d ON d.ItemNo=e.itemid AND d.Site=e.inventsiteid AND d.FiscalPeriodOrder=f.fiscalyear*100+f.fiscalmonth


UNION ALL


SELECT f.fiscalyear AS FiscalYear,
--CONCAT(f.fiscalyear,'-',f.fiscalmonth) AS FiscalPeriod,
CONCAT(
    f.fiscalyear,
    '-',
    RIGHT('00' + CAST(f.fiscalmonth AS VARCHAR(2)),2)
) AS FiscalPeriod,
CONCAT('P',RIGHT(CONCAT('0',f.fiscalmonth),2)) AS [Period],
f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
CASE WHEN f.fiscalyear*100+f.fiscalmonth=@CurrentFiscalPeriodOrder THEN @MaxBalanceDate ELSE f.enddate END AS EndDate,
CAST(CONCAT(FORMAT(f.startdate,'MMM dd'),' - ',FORMAT(f.enddate,'MMM dd')) AS VARCHAR(25)) AS PeriodDesc,
p.category AS Category,
p.subcategory AS Subcategory,
p.brand AS Brand,
CASE WHEN o.purchasestopped=0 AND o.salesstopped=0 THEN 'Active' ELSE 'DNO' END AS [Status],  
i.itemid AS ItemNo,
CONCAT(p.itemnumber,' - ',p.name) AS Item,
CASE WHEN i.inventsiteid='ON' THEN 'East' ELSE 'West' END AS Region,
i.inventsiteid AS Site,
ISNULL(v.planner,'VACANT') AS Planner,
CASE WHEN o.purchleadtime!=0 THEN o.purchleadtime
    WHEN v.itmcosttypegroupid like 'International%' THEN 120
    ELSE 30 END AS LeadTime,
ISNULL(s.qty,0.0) AS QtyStart_inv,
ISNULL(s.qty,0.0)/ISNULL(u.factor,1) AS QtyStart_pur,
CASE WHEN f.enddate>=@MaxBalanceDate AND f.startdate<=@MaxBalanceDate THEN i.qty ELSE NULL END AS QtyEnd_inv,
CASE WHEN f.enddate>=@MaxBalanceDate AND f.startdate<=@MaxBalanceDate THEN i.qty/ISNULL(u.factor,1) ELSE NULL END AS QtyEnd_pur,
CASE WHEN  f.fiscalyear*100+f.fiscalmonth=@CurrentFiscalPeriodOrder THEN ISNULL(h.QtySold,0.0) ELSE h.QtySold END AS QtySold_inv,
CASE WHEN  f.fiscalyear*100+f.fiscalmonth=@CurrentFiscalPeriodOrder THEN ISNULL(h.QtySold,0.0)/ISNULL(u.factor,1) ELSE h.QtySold/ISNULL(u.factor,1) END AS QtySold_pur,
l.QtySold AS QtySoldLY_inv,
l.QtySold/ISNULL(u.factor,1) AS QtySoldLY_pur,
h.QtyBO AS QtyBO_inv,
h.QtyBO/ISNULL(u.factor,1) AS QtyBO_pur,
h.QtyOrder AS QtyOrder_inv,
h.QtyOrder/ISNULL(u.factor,1) AS QtyOrder_pur,
po.OnPO_inv,
po.OnPO_pur,
po.NextArrival,
d.Forecast_inv,
d.Forecast_pur,
p.inventoryunit AS Unit_inv,
p.purchaseunit AS Unit_pur,
CONCAT(p.primaryvendorid,' - ',v.vendname) AS Vendor,
v.itmcosttypegroupid AS VendorCostType,
ROW_NUMBER()OVER(PARTITION BY i.itemid,i.inventsiteid ORDER BY f.fiscalyear*100+f.fiscalmonth)-1 AS Pick
FROM master.fiscal_period f  
CROSS JOIN (
        SELECT itemid,inventsiteid,qty
        FROM Reporting.master.DailyInventoryBalanceBySiteMainThirdParty
        WHERE datephysical=@MaxBalanceDate
    ) i
LEFT JOIN Reporting.master.DailyInventoryBalanceBySiteMainThirdParty s ON s.datephysical=f.startdate AND s.itemid=i.itemid AND s.inventsiteid=i.inventsiteid
LEFT JOIN master.products p ON p.itemnumber=i.itemid
LEFT JOIN master.products_unit_conversion u ON u.itemid=i.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
LEFT JOIN master.products_order_setting o On o.itemnumber=i.itemid ANd o.site=i.inventsiteid
LEFT JOIN master.vendors v On p.primaryvendorid=v.vendnumber
LEFT JOIN SalesHistory h ON h.ItemNo=i.itemid AND h.Site=i.inventsiteid AND h.FiscalPeriodOrder=f.fiscalyear*100+f.fiscalmonth
LEFT JOIN SalesHistory l ON l.ItemNo=i.itemid AND l.Site=i.inventsiteid AND l.NextYearFiscalPeriodOrder=f.fiscalyear*100+f.fiscalmonth
LEFT JOIN OnPO po ON po.ItemNo=i.itemid AND po.Site=i.inventsiteid AND po.FiscalPeriodOrder=f.fiscalyear*100+f.fiscalmonth
LEFT JOIN Forecast d ON d.ItemNo=i.itemid AND d.Site=i.inventsiteid AND d.FiscalPeriodOrder=f.fiscalyear*100+f.fiscalmonth
WHERE f.enddate>CAST(GETDATE() AS DATE)


) AS Temp
--Edited this period filter by request on 2026.11.10
/*WHERE Pick Between -3 AND 9
ORder BY FiscalPeriodOrder*/
WHERE Pick Between -6 AND 6
ORDER BY FiscalPeriodOrder

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.InventoryTurnoverReport;
DELETE FROM Reporting.master.InventoryTurnoverReport;

DECLARE @CurrentFiscalPeriodOrder INT;

SET @CurrentFiscalPeriodOrder = (
    SELECT fc.fiscalyear*100+fc.fiscalmonth
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -0, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

INSERT INTO Reporting.master.InventoryTurnoverReport(

    FiscalYear,FiscalPeriod,Period,FiscalPeriodOrder,PeriodDesc,EndDate, Category,Subcategory,Brand,Status,ItemNo,Item,Region,Site,
    Planner,LeadTime,WithinLead,Unit_inv,Unit_pur,
    QtyStart_inv,QtyStart_pur,QtyEnd_inv,QtyEnd_pur,
    QtySold_inv,QtySold_pur,QtySoldLY_inv,QtySoldLY_pur,
    QtyBO_inv,QtyBO_pur,QtyOrder_inv,QtyOrder_pur,OnPO_inv,OnPO_pur,NextArrival,
    EstQtyEnd_inv,EstQtyEnd_pur,Forecast_inv,Forecast_pur,
    VendorCostType,Vendor,AvgQtySold_inv,AvgQtySold_pur,Pick,[Key]

)

SELECT t.FiscalYear,t.FiscalPeriod,t.Period,t.FiscalPeriodOrder,t.PeriodDesc,t.EndDate,		
t.Category,t.Subcategory,t.Brand,t.Status,t.ItemNo,t.Item,t.Region,t.Site,t.Planner,t.LeadTime,
CASE WHEN t.FiscalPeriodOrder<@CurrentFiscalPeriodOrder THEN NULL
        WHEN t.FiscalPeriodOrder<=lw.fiscalyear*100+lw.fiscalmonth THEN 1 ELSE NULL END AS WithinLead,
	
t.Unit_inv,
t.Unit_pur,
t.QtyStart_inv,
t.QtyStart_pur,
t.QtyEnd_inv,
t.QtyEnd_pur,
t.QtySold_inv,
t.QtySold_pur,
t.QtySoldLY_inv,
t.QtySoldLY_pur,
t.QtyBO_inv,
t.QtyBO_pur,
t.QtyOrder_inv,
t.QtyOrder_pur,
t.OnPO_inv,
t.OnPO_pur,
t.NextArrival,
CASE WHEN t.Pick<0 THEN t.QtyEnd_inv 
	ELSE ISNULL(c.QtyEnd_inv,0.0)+ISNULL(c.QtySold_inv,0.0)
	-SUM(CASE WHEN t.Pick>=0 THEN Forecast_inv ELSE 0.0 END)OVER(PARTITION BY t.ItemNo,t.Site ORDER BY t.FiscalPeriodOrder)
	+SUM(ISNULL(OnPO_inv,0.0))OVER(PARTITION BY t.ItemNo,t.Site ORDER BY t.FiscalPeriodOrder)
	END AS EstQtyEnd_inv,
CASE WHEN t.Pick<0 THEN t.QtyEnd_pur 
	ELSE ISNULL(c.QtyEnd_pur,0.0)+ISNULL(c.QtySold_pur,0.0)
	-SUM(CASE WHEN t.Pick>=0 THEN Forecast_pur ELSE 0.0 END)OVER(PARTITION BY t.ItemNo,t.Site ORDER BY t.FiscalPeriodOrder)
	+SUM(ISNULL(OnPO_pur,0.0))OVER(PARTITION BY t.ItemNo,t.Site ORDER BY t.FiscalPeriodOrder)
	END AS EstQtyEnd_pur,
ISNULL(t.Forecast_inv,0.0) AS Forecast_inv,
ISNULL(t.Forecast_pur,0.0) AS Forecast_pur,
t.VendorCostType,
t.Vendor,
AVG(t.QtySold_inv*1.0)OVER(PARTITION BY t.Site,t.ItemNo 
	ORDER BY t.FiscalPeriodOrder 
	ROWS BETWEEN 6 PRECEDING AND 1 PRECEDING) AS AvgQtySold_inv,
AVG(t.QtySold_pur*1.0)OVER(PARTITION BY t.Site,t.ItemNo 
	ORDER BY t.FiscalPeriodOrder 
	ROWS BETWEEN 6 PRECEDING AND 1 PRECEDING) AS AvgQtySold_pur,
Pick,
CONCAT(t.FiscalPeriodOrder,'/',t.ItemNo,'/',t.Site) AS [Key]
--INTO Reporting.master.InventoryTurnoverReport
FROM Reporting.master.InventoryTurnoverReportTemp t
LEFT JOIN (
	SELECT  ItemNo,[Site],QtyEnd_inv,QtyEnd_pur,QtySold_inv,QtySold_pur
	FROM Reporting.master.InventoryTurnoverReportTemp
	WHERE Pick=0
) c ON t.ItemNo=c.ItemNo AND t.Site=c.Site AND t.Pick>=0
LEFT JOIN master.fiscal_period lw 			
	ON lw.startdate<=DATEADD(day,t.LeadTime,CAST(GETDATE() AS DATE))
	AND lw.enddate>=DATEADD(day,t.LeadTime,CAST(GETDATE() AS DATE)) 

Order by t.ItemNo,t.Site,t.Pick

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Periodic Demand

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.InventoryTurnoverReportDemand;
DELETE FROM Reporting.master.InventoryTurnoverReportDemand
WHERE Demand_inv is not null;

INSERT INTO Reporting.master.InventoryTurnoverReportDemand(
	FiscalYear,FiscalPeriod,FiscalPeriodOrder,Period,ItemNo,Site,Team,SalesManager,Demand_inv,Demand_pur,Actual_inv,Actual_pur,[Key],KeySalesManager
)
SELECT fiscalyear AS FiscalYear,
CONCAT(fiscalyear,'-',RIGHT(CONCAT('0',fiscalmonth),2)) AS FiscalPeriod,
fiscalyear*100+fiscalmonth AS FiscalPeriodOrder,
CONCAT('P',RIGHT(CONCAT('0',fiscalmonth),2)) AS Period,
itemno AS ItemNo,
site AS Site,
team AS Team,
salesmanager AS SalesManager,
qty_inv AS Demand_inv,
qty_pur AS Demand_pur,
NULL AS Actual_inv,
NULL AS Actual_pur,
CONCAT(fiscalyear*100+fiscalmonth,'/',itemno,'/',site) AS [Key],
CONCAT(
    fiscalyear*100+fiscalmonth,
    '/',
    itemno,
    '/',
    site,
    '/',
    salesmanager
) AS KeySalesManager
--INTO Reporting.master.InventoryTurnoverReportDemand
FROM Reporting.master.SalesDemandForecast
WHERE CONCAT(fiscalyear*100+fiscalmonth,itemno,site) IN (
	SELECT CONCAT(FiscalPeriodOrder,ItemNo,Site) FROM Reporting.master.InventoryTurnoverReport
)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DELETE FROM Reporting.master.InventoryTurnoverReportDemand
WHERE Actual_inv is not null;

INSERT INTO Reporting.master.InventoryTurnoverReportDemand(
	FiscalYear,FiscalPeriod,FiscalPeriodOrder,Period,ItemNo,Site,Team,SalesManager,Demand_inv,Demand_pur,Actual_inv,Actual_pur,[Key],KeySalesManager
)
SELECT FiscalYear,FiscalPeriod,FiscalPeriodOrder,
CONCAT('P',RIGHT(FiscalPeriod,2)) AS Period,
ItemNo, 
Site,
CASE WHEN [Group] IN ('National','Food Service') THEN [Group] ELSE 'Retail' END AS Team,
SalesManager,
NULL AS Demand_inv,NULL AS Demand_pur,
SUM(Qty_inv) AS Actual_inv,
SUM(Qty_pur) AS Actual_pur,
CONCAT(FiscalPeriodOrder,'/',ItemNo,'/',Site) AS [Key],
CONCAT(
    FiscalPeriodOrder,
    '/',
    ItemNo,
    '/',
    Site,
    '/',
    SalesManager
) AS KeySalesManager
FROM Reporting.master.InventoryTurnoverReportSales s
--LEFT JOIN master.customer_invoice_header h ON h.invoicenumber=s.InvoiceNum
WHERE FiscalYear>=2025
AND CONCAT(FiscalPeriodOrder,ItemNo,Site) IN (
	SELECT CONCAT(FiscalPeriodOrder,ItemNo,Site) FROM Reporting.master.InventoryTurnoverReport
)
GROUP BY ItemNo,Site,[Group],FiscalYear,FiscalPeriod,FiscalPeriodOrder,[Group],SalesManager


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

INSERT INTO Reporting.master.InventoryTurnoverReportDemand(
	FiscalYear,FiscalPeriod,FiscalPeriodOrder,Period,ItemNo,Site,Team,SalesManager,Demand_inv,Demand_pur,Actual_inv,Actual_pur,[Key],[KeySalesManager]
)
SELECT distinct a.FiscalYear,a.FiscalPeriod,a.FiscalPeriodOrder,a.Period,
b.*,NULL AS SalesManager,NULL AS Demand_inv,NULL AS Demand_pur,NULL AS Actual_inv,NULL AS Actual_pur,
CONCAT(a.FiscalPeriodOrder,'/',b.ItemNo,'/',b.Site) AS KeyWeekly, NULL AS [KeySalesManager]
FROM (SELECT distinct FiscalYear,FiscalPeriod,FiscalPeriodOrder,Period from Reporting.master.InventoryTurnoverReportDemand) a
CROSS JOIN (SELECT Distinct ItemNo,Site,Team FROM Reporting.master.InventoryTurnoverReportWeeklyDemand) b
WHERE CONCAT(a.FiscalPeriodOrder,b.ItemNo,b.Site,b.Team) NOT IN
(
	SELECT distinct CONCAT(FiscalPeriodOrder,ItemNo,Site,Team) 
	FROM Reporting.master.InventoryTurnoverReportDemand
)


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Weekly

-- CELL ********************

DROP TABLE IF EXISTS Reporting.master.InventoryTurnoverReportWeeklyTemp;

DECLARE @MaxBalanceDate DATE;

/*
SELECT @MaxBalanceDate = MAX(CAST(datephysical AS DATE))
FROM Reporting.master.DailyInventoryBalanceBySiteMainThirdParty;
*/
--change in 8.24.2026
SELECT @MaxBalanceDate =MAX(CAST(datephysical AS DATE))
FROM Reporting.master.DailyInventoryBalanceBySiteMainThirdParty
WHERE CAST(datephysical AS DATE) <= CAST(GETDATE() AS DATE);

DECLARE @CurrentFiscalWeekOrder INT;

SET @CurrentFiscalWeekOrder = (
    SELECT fc.fiscalyear*10000+fc.fiscalmonth*100+fc.fiscalweek
    FROM Reporting.master.FiscalWeek fc
    WHERE DATEADD(DAY, -0, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

WITH SalesHistory AS(

	SELECT f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek AS FiscalWeekOrder,
    (f.fiscalyear+1)*10000+f.fiscalmonth*100+f.fiscalweek AS NextYearFiscalWeekOrder,
	s.ItemNo,
	s.Site,
	SUM(CASE WHEN Qty_inv<0 THEN Qty_inv ELSE 0.0 END) AS QtyRefund,
	SUM(CASE WHEN Qty_inv>0 THEN Qty_inv ELSE 0.0 END) AS QtySold,
	SUM(QtyBO_inv) AS QtyBO,
	SUM(CASE WHEN Qty_inv>0 THEN Qty_inv ELSE 0.0 END)+SUM(QtyBO_inv) AS QtyOrder
	--SUM(CASE WHEN Qty_inv>0 THEN Cost ELSE 0.0 END) AS CostofSold
	FROM Reporting.master.InventoryTurnoverReportSales s
	INNER JOIN Reporting.master.FiscalWeek f ON f.startdate<=s.InvoiceDate AND f.enddate>=s.InvoiceDate
	WHERE f.fiscalyear>=2025
	GROUP BY f.fiscalyear,f.fiscalmonth,f.fiscalweek,ItemNo,Site

),
OnPORaw AS (
	
	SELECT *, ROW_NUMBER()OVER(PARTITION BY Site,ItemNo,FiscalWeekOrder ORDER BY ETA) AS Pick
	FROM (

        SELECT h.inventsiteid AS [Site],
        h.ordernumber AS OrderNum,
        CASE WHEN h.confirmeddlvdate='1900-01-01' THEN CAST(h.requestedreceiptdate AS DATE)
            ELSE CAST(h.confirmeddlvdate AS DATE) END AS ETA,
        CASE WHEN f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek>=@CurrentFiscalWeekOrder 
            THEN f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek
            ELSE @CurrentFiscalWeekOrder END AS FiscalWeekOrder,
        l.itemid AS ItemNo,
        l.purchqty AS OnOrdered_pur,
        l.qtyordered AS OnOrdered_inv
        FROM master.purchase_orders_header h
        INNER JOIN master.purchase_orders_line l ON h.ordernumber=l.ordernumber
        LEFT JOIN master.products p ON l.itemid=p.itemnumber 
        LEFT JOIN Reporting.master.FiscalWeek f 
            ON f.startdate<=CASE WHEN h.confirmeddlvdate='1900-01-01' THEN CAST(h.requestedreceiptdate AS DATE) ELSE CAST(h.confirmeddlvdate AS DATE) END
            AND f.enddate>=CASE WHEN h.confirmeddlvdate='1900-01-01' THEN CAST(h.requestedreceiptdate AS DATE) ELSE CAST(h.confirmeddlvdate AS DATE) END
        WHERE h.purchtype='Purchase order'
        AND CAST(h.requestedreceiptdate AS DATE)!='1900-01-01'
        AND h.purchstatus NOT IN ('Canceled')
        AND h.approvalstatus IN ('Confirmed','Approved')
        AND l.inventtransid IN (
            SELECT lotid
            FROM master.inventory_transactions
            WHERE type='Purchase order' 
            AND receipt='Ordered'
        )
        AND h.inventsiteid is not null
        
        UNION ALL

        -- adding GIT
        SELECT h.inventsiteid AS [Site],
        h.ordernumber AS OrderNum,
        CASE WHEN h.confirmeddlvdate='1900-01-01' THEN CAST(h.requestedreceiptdate AS DATE)
        ELSE CAST(h.confirmeddlvdate AS DATE) END AS ETA,
        CASE WHEN f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek>=@CurrentFiscalWeekOrder 
            THEN f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek
            ELSE @CurrentFiscalWeekOrder END AS FiscalWeekOrder,
        g.itemid AS ItemNo,
        g.qty/ISNULL(u.factor,1) AS OnOrdered_pur,
        g.qty AS OnOrdered_inv
        FROM master.goods_in_transit_orders g 
        LEFT JOIN master.purchase_orders_header h ON g.transtype='Purchase order' AND g.transrefid=h.ordernumber
        LEFT JOIN master.products p ON g.itemid=p.itemnumber 
        LEFT JOIN Reporting.master.FiscalWeek f 
            ON f.startdate<=CASE WHEN h.confirmeddlvdate='1900-01-01' THEN CAST(h.requestedreceiptdate AS DATE) ELSE CAST(h.confirmeddlvdate AS DATE) END
            AND f.enddate>=CASE WHEN h.confirmeddlvdate='1900-01-01' THEN CAST(h.requestedreceiptdate AS DATE) ELSE CAST(h.confirmeddlvdate AS DATE) END
        LEFT JOIN master.products_unit_conversion u ON u.itemid=g.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
        WHERE g.status='In transit'
        AND CAST(h.requestedreceiptdate AS DATE)!='1900-01-01'
        AND h.purchstatus NOT IN ('Canceled')
        AND h.approvalstatus IN ('Confirmed','Approved')
        AND g.inventtransid IN (
            SELECT lotid
            FROM master.inventory_transactions
            WHERE type='Goods in transit' 
            AND receipt='Ordered'
        )
        AND h.inventsiteid is not null

        UNION ALL
        -- adding Transfer order
       
        SELECT h.tosite AS [Site],
        h.transferid AS OrderNum,
        CAST(h.receivedate AS DATE) AS ETA,
        CASE WHEN f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek<=@CurrentFiscalWeekOrder THEN @CurrentFiscalWeekOrder
            ELSE f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek END AS FiscalPeriodOrder,
        l.itemid AS ItemNo,
        l.qtytransfer/ISNULL(u.factor,1) AS OnOrdered_pur,
        l.qtytransfer AS OnOrdered_inv
        FROM master.transfer_orders_header h
        INNER JOIN master.transfer_orders_line l ON h.transferid=l.transferid
        LEFT JOIN master.products p ON l.itemid=p.itemnumber 
        LEFT JOIN Reporting.master.FiscalWeek f ON f.startdate<=CAST(h.receivedate AS DATE) AND f.enddate>=CAST(h.receivedate AS DATE)
        LEFT JOIN master.products_unit_conversion u ON u.itemid=l.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
        WHERE h.transferstatus='Shipped'
        AND l.inventtransidreceive IN (
            SELECT lotid
            FROM master.inventory_transactions
            WHERE type='Transfer order receive' 
            AND receipt='Ordered'
        )
        AND h.tosite is not null

	) AS temp

),
OnPO AS (
    /* 
    SELECT a.Site,CONCAT(b.OrderNum,' [',b.ETA,']') AS NextArrival,
    a.FiscalWeekOrder,a.ItemNo,
    SUM(a.OnOrdered_pur) AS OnOrdered_pur,
    SUM(a.OnOrdered_inv) AS OnOrdered_inv
    FROM OnPORaw a
    LEFT JOIN (SELECT * FROM OnPORaw WHERE Pick=1) b ON a.ItemNo=b.ItemNo AND a.Site=b.Site AND a.FiscalWeekOrder=b.FiscalWeekOrder
    GROUP BY a.Site,b.OrderNum,b.ETA,a.FiscalWeekOrder,a.ItemNo
 */
 
    SELECT a.Site, b.NextArrival,
    LEFT(a.KeyWeekly,8) AS FiscalWeekOrder,
    a.ItemNo,SUM(a.OnOrdered_pur) AS OnOrdered_pur,SUM(a.OnOrdered_inv) AS OnOrdered_inv
    FROM Reporting.master.InventoryTurnoverReportWeeklyOnOrdered a
    LEFT JOIN (
        SELECT ItemNo,Site,KeyWeekly,CONCAT(OrderNum,' [',ETA,']') AS NextArrival,
        ROW_NUMBER()OVER(PARTITION BY Site,ItemNo,LEFT(KeyWeekly,8) ORDER BY ETA) AS Pick
        FROM Reporting.master.InventoryTurnoverReportWeeklyOnOrdered 
    ) b ON a.ItemNo=b.ItemNo AND a.Site=b.Site AND LEFT(b.KeyWeekly,8)=LEFT(a.KeyWeekly,8) AND b.Pick=1
    GROUP BY a.Site,b.NextArrival,LEFT(a.KeyWeekly,8),a.ItemNo   

),
Forecast AS (
    
    SELECT site AS Site,
    itemno AS ItemNo,
    fiscalyear*10000+fiscalmonth*100+fiscalweek AS FiscalWeekOrder,
    SUM(qty_inv) AS Forecast_inv,
    SUM(qty_pur) AS Forecast_pur
    FROM Reporting.master.SalesDemandForecast f
    LEFT JOIN master.products p ON p.itemnumber=itemno
    LEFT JOIN master.products_unit_conversion u ON u.itemid=f.itemno AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
    GROUP BY site,itemno,fiscalyear,fiscalmonth,fiscalweek
),
ItemVendor AS (

   SELECT p.itemnumber AS itemid,
   CONCAT(p.primaryvendorid,' - ',v.vendname) AS Vendor,
   v.itmcosttypegroupid AS VendorCostType,
   CASE WHEN v.itmcosttypegroupid like 'International%' THEN 'Overseas' ELSE 'Local' END AS DeliveryType,
   CASE WHEN v.itmcosttypegroupid like 'International%' THEN 120 ELSE 30 END AS LeadTime
   FROm master.products p
   LEFT JOIN master.vendors v ON p.primaryvendorid=v.vendnumber
   
)



SELECT * 
INTO Reporting.master.InventoryTurnoverReportWeeklyTemp
FROM (

    SELECT CONCAT(f.fiscalyear*100+f.fiscalmonth,'/',e.itemid,'/',e.inventsiteid) AS [Key],
    f.fiscalyear AS FiscalYear,
    CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('0',f.fiscalmonth),2)) AS FiscalPeriod,
    CONCAT(fiscalyear,'-P',RIGHT(CONCAT('0',f.fiscalmonth),2),'-W',f.fiscalweek) AS FiscalWeek,
    f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek AS FiscalWeekOrder,
    CONCAT('P',RIGHT(CONCAT('0',f.fiscalmonth),2),'-W',f.fiscalweek) AS [Week],
    CAST(CONCAT(FORMAT(f.startdate,'MMM dd'),' - ',FORMAT(f.enddate,'MMM dd')) AS VARCHAR(25)) AS WeekDesc,
    e.itemid AS ItemNo,
    e.inventsiteid AS Site,
    ISNULL(NULLIF(o.purchleadtime,0),v.LeadTime) AS LeadTime,
    ISNULL(s.qty,0.0) AS QtyStart_inv,
    ISNULL(s.qty,0.0)/ISNULL(u.factor,1) AS QtyStart_pur,
    e.qty AS QtyEnd_inv,
    e.qty/ISNULL(u.factor,1) AS QtyEnd_pur,
    ISNULL(h.QtySold,0.0) AS QtySold_inv,
    ISNULL(h.QtySold,0.0)/ISNULL(u.factor,1) AS QtySold_pur,
    l.QtySold AS QtySoldLY_inv,
    l.QtySold/ISNULL(u.factor,1) AS QtySoldLY_pur,
    h.QtyBO AS QtyBO_inv,
    h.QtyBO/ISNULL(u.factor,1) AS QtyBO_pur,
    h.QtyOrder AS QtyOrder_inv,
    h.QtyOrder/ISNULL(u.factor,1) AS QtyOrder_pur,
    po.OnOrdered_inv,
    po.OnOrdered_pur,
    po.NextArrival,
    d.Forecast_inv,
    d.Forecast_pur,
    ROW_NUMBER()OVER(PARTITION BY e.itemid,e.inventsiteid ORDER BY f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek DESC)*-1 AS Pick
    FROM Reporting.master.FiscalWeek f
    INNER JOIN Reporting.master.DailyInventoryBalanceBySiteMainThirdParty e ON e.datephysical=f.enddate
    LEFT JOIN Reporting.master.DailyInventoryBalanceBySiteMainThirdParty s ON s.datephysical=f.startdate AND s.itemid=e.itemid AND s.inventsiteid=e.inventsiteid
    LEFT JOIN master.products p ON p.itemnumber=e.itemid
    LEFT JOIN master.products_unit_conversion u ON u.itemid=e.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
    LEFT JOIN master.products_order_setting o On o.itemnumber=e.itemid ANd o.site=e.inventsiteid
    LEFT JOIN ItemVendor v On v.itemid=e.itemid
    LEFT JOIN SalesHistory h ON h.ItemNo=e.itemid AND h.Site=e.inventsiteid AND h.FiscalWeekOrder=f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek
    LEFT JOIN SalesHistory l ON l.ItemNo=e.itemid AND l.Site=e.inventsiteid AND l.NextYearFiscalWeekOrder=f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek
    LEFT JOIN OnPO po ON po.ItemNo=e.itemid AND po.Site=e.inventsiteid AND po.FiscalWeekOrder=f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek
    LEFT JOIN Forecast d ON d.ItemNo=e.itemid AND d.Site=e.inventsiteid AND d.FiscalWeekOrder=f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek


    UNION 



    SELECT CONCAT(f.fiscalyear*100+f.fiscalmonth,'/',i.itemid,'/',i.inventsiteid) AS [Key],
    f.fiscalyear AS FiscalYear,
    CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('0',f.fiscalmonth),2)) AS FiscalPeriod,
    CONCAT(fiscalyear,'-P',RIGHT(CONCAT('0',f.fiscalmonth),2),'-W',f.fiscalweek) AS FiscalWeek,
    f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek AS FiscalWeekOrder,
    CONCAT('P',RIGHT(CONCAT('0',f.fiscalmonth),2),'-W',f.fiscalweek) AS [Week],
    CAST(CONCAT(FORMAT(f.startdate,'MMM dd'),' - ',FORMAT(f.enddate,'MMM dd')) AS VARCHAR(25)) AS WeekDesc,
    i.itemid AS ItemNo,
    i.inventsiteid AS Site,
    ISNULL(NULLIF(o.purchleadtime,0),v.LeadTime) AS LeadTime,
    s.qty AS QtyStart_inv,
    s.qty/ISNULL(u.factor,1) AS QtyStart_pur,
    CASE WHEN f.enddate>=@MaxBalanceDate AND f.startdate<=@MaxBalanceDate THEN i.qty ELSE NULL END AS QtyEnd_inv,
    CASE WHEN f.enddate>=@MaxBalanceDate AND f.startdate<=@MaxBalanceDate THEN i.qty/ISNULL(u.factor,1) ELSE NULL END AS QtyEnd_pur,
    CASE WHEN  f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek=@CurrentFiscalWeekOrder THEN ISNULL(h.QtySold,0.0) ELSE h.QtySold END AS QtySold_inv,
    CASE WHEN  f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek=@CurrentFiscalWeekOrder THEN ISNULL(h.QtySold,0.0)/ISNULL(u.factor,1) ELSE h.QtySold/ISNULL(u.factor,1) END AS QtySold_pur,
    l.QtySold AS QtySoldLY_inv,
    l.QtySold/ISNULL(u.factor,1) AS QtySoldLY_pur,
    h.QtyBO AS QtyBO_inv,
    h.QtyBO/ISNULL(u.factor,1) AS QtyBO_pur,
    h.QtyOrder AS QtyOrder_inv,
    h.QtyOrder/ISNULL(u.factor,1) AS QtyOrder_pur,
    po.OnOrdered_inv,
    po.OnOrdered_pur,
    po.NextArrival,
    d.Forecast_inv,
    d.Forecast_pur,
    ROW_NUMBER()OVER(PARTITION BY i.itemid,i.inventsiteid ORDER BY f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek )-1 AS Pick
    FROM Reporting.master.FiscalWeek f
    CROSS JOIN (
        SELECT itemid,inventsiteid,qty
        FROM Reporting.master.DailyInventoryBalanceBySiteMainThirdParty
        WHERE datephysical=@MaxBalanceDate
    ) i
    LEFT JOIN Reporting.master.DailyInventoryBalanceBySiteMainThirdParty s 
        ON s.itemid=i.itemid AND s.inventsiteid=i.inventsiteid AND s.datephysical=f.startdate
    LEFT JOIN master.products p ON p.itemnumber=i.itemid
    LEFT JOIN master.products_unit_conversion u ON u.itemid=i.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
    LEFT JOIN master.products_order_setting o On o.itemnumber=i.itemid ANd o.site=i.inventsiteid
    LEFT JOIN ItemVendor v On v.itemid=i.itemid
    LEFT JOIN SalesHistory h ON h.ItemNo=i.itemid AND h.Site=i.inventsiteid AND h.FiscalWeekOrder=f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek
    LEFT JOIN SalesHistory l ON l.ItemNo=i.itemid AND l.Site=i.inventsiteid AND l.NextYearFiscalWeekOrder=f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek
    LEFT JOIN OnPO po ON po.ItemNo=i.itemid AND po.Site=i.inventsiteid AND po.FiscalWeekOrder=f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek
    LEFT JOIN Forecast d ON d.ItemNo=i.itemid AND d.Site=i.inventsiteid AND d.FiscalWeekOrder=f.fiscalyear*10000+f.fiscalmonth*100+f.fiscalweek
    WHERE f.enddate>CAST(GETDATE() AS DATE)

) AS temp
/*
WHERE Pick BETWEEN -9 AND 36
ORDER BY ItemNo,Site,FiscalWeekOrder 
*/
WHERE Pick BETWEEN -26 AND 26
ORDER BY ItemNo,Site,FiscalWeekOrder 

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DROP TABLE IF EXISTS Reporting.master.InventoryTurnoverReportWeekly;

With POWitinLead AS (
	SELECT t.ItemNo,t.Site,t.FiscalWeekOrder,t.Pick ,CEILING(t.LeadTime/7.0) AS LeadWeek,
	SUM(po.OnOrdered_inv) AS POinLead_inv,
	SUM(po.OnOrdered_pur) AS POinLead_pur
	FROM Reporting.master.InventoryTurnoverReportWeeklyTemp t
	LEFT JOIN Reporting.master.InventoryTurnoverReportWeeklyTemp po 
		ON t.ItemNo=po.ItemNo AND t.Site=po.Site 
		AND po.Pick-t.Pick BETWEEN 0 AND CEILING(t.LeadTime/7.0)
		AND t.Pick>=0 
	GROUP BY t.ItemNo,t.Site,t.FiscalWeekOrder,t.Pick,t.OnOrdered_pur,CEILING(t.LeadTime/7.0)
)

SELECT [Key],CONCAT(t.FiscalWeekOrder,'/',t.ItemNo,'/',t.[Site]) AS KeyWeekly,
FiscalYear,t.FiscalPeriod,
FiscalWeek,t.FiscalWeekOrder,[Week],WeekDesc,
t.ItemNo,t.[Site],
CASE WHEN t.Pick<0 THEN NULL
	WHEN t.FiscalWeekOrder<=lw.fiscalyear*10000+lw.fiscalmonth*100+lw.fiscalweek THEN 1 
	ELSE NULL END AS WithinLead,
QtyStart_inv,QtyStart_pur,
t.QtyEnd_inv,t.QtyEnd_pur,
t.QtySold_inv,t.QtySold_pur,
t.QtySoldLY_inv,t.QtySoldLY_pur,
QtyBO_inv,QtyBO_pur,
QtyOrder_inv,QtyOrder_pur,
OnOrdered_inv,OnOrdered_pur,NextArrival,
Forecast_inv,Forecast_pur,
CASE WHEN t.Pick<0 THEN t.QtyEnd_inv 
	ELSE ISNULL(c.QtyEnd_inv,0.0)+ISNULL(c.QtySold_inv,0.0)
	-SUM(CASE WHEN t.Pick>=0 THEN Forecast_inv ELSE 0.0 END)OVER(PARTITION BY t.ItemNo,t.Site ORDER BY t.FiscalWeekOrder)
	+SUM(ISNULL(OnOrdered_inv,0.0))OVER(PARTITION BY t.ItemNo,t.Site ORDER BY t.FiscalWeekOrder)
	END AS EstQtyEnd_inv,
CASE WHEN t.Pick<0 THEN t.QtyEnd_pur 
	ELSE ISNULL(c.QtyEnd_pur,0.0)+ISNULL(c.QtySold_pur,0.0)
	-SUM(CASE WHEN t.Pick>=0 THEN Forecast_pur ELSE 0.0 END)OVER(PARTITION BY t.ItemNo,t.Site ORDER BY t.FiscalWeekOrder)
	+SUM(ISNULL(OnOrdered_pur,0.0))OVER(PARTITION BY t.ItemNo,t.Site ORDER BY t.FiscalWeekOrder)
	END AS EstQtyEnd_pur,
CASE WHEN t.Pick<0 THEN t.QtyEnd_inv 
	ELSE ISNULL(c.QtyEnd_inv,0.0)+ISNULL(c.QtySold_inv,0.0)
	-SUM(CASE WHEN t.Pick>=0 THEN Forecast_inv ELSE 0.0 END)OVER(PARTITION BY t.ItemNo,t.Site ORDER BY t.FiscalWeekOrder)
	+SUM(ISNULL(OnOrdered_inv,0.0))OVER(PARTITION BY t.ItemNo,t.Site ORDER BY t.FiscalWeekOrder)
	+ISNULL(pl.POinLead_inv,0.0) END AS OnHandandPO_inv,
CASE WHEN t.Pick<0 THEN t.QtyEnd_pur 
	ELSE ISNULL(c.QtyEnd_pur,0.0)+ISNULL(c.QtySold_pur,0.0)
	-SUM(CASE WHEN t.Pick>=0 THEN Forecast_pur ELSE 0.0 END)OVER(PARTITION BY t.ItemNo,t.Site ORDER BY t.FiscalWeekOrder)
	+SUM(ISNULL(OnOrdered_pur,0.0))OVER(PARTITION BY t.ItemNo,t.Site ORDER BY t.FiscalWeekOrder)
	+ISNULL(pl.POinLead_pur,0.0) END AS OnHandandPO_pur,

t.Pick
INTO Reporting.master.InventoryTurnoverReportWeekly
FROM Reporting.master.InventoryTurnoverReportWeeklyTemp t
LEFT JOIN (
	SELECT  ItemNo,[Site],QtyEnd_inv,QtyEnd_pur,QtySold_inv,QtySold_pur
	FROM Reporting.master.InventoryTurnoverReportWeeklyTemp
	WHERE Pick=0
) c ON t.ItemNo=c.ItemNo AND t.Site=c.Site AND t.Pick>=0
LEFT JOIN master.products_order_setting o On o.itemnumber=t.ItemNo ANd o.site=t.[Site]
LEFT JOIN Reporting.master.FiscalWeek lw 
	ON lw.startdate<=DATEADD(day,t.LeadTime,CAST(GETDATE() AS DATE))
	AND lw.enddate>=DATEADD(day,t.LeadTime,CAST(GETDATE() AS DATE)) 
LEFT JOIN POWitinLead pl ON pl.ItemNo=t.ItemNo AND pl.Site=t.Site AND pl.FiscalWeekOrder=t.FiscalWeekOrder
WHERE t.Pick BETWEEN -26 AND 26
ORDER BY Pick


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Weekly Demand

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.InventoryTurnoverReportWeeklyDemand;
DELETE FROM Reporting.master.InventoryTurnoverReportWeeklyDemand
WHERE Demand_inv is not null;

INSERT INTO Reporting.master.InventoryTurnoverReportWeeklyDemand(
	FiscalYear,FiscalWeek,FiscalWeekOrder,[Week],ItemNo,Site,Team,SalesManager,Demand_inv,Demand_pur,Actual_inv,Actual_pur,KeyWeekly
)
SELECT fiscalyear AS FiscalYear,
CONCAT(fiscalyear,'-P',RIGHT(CONCAT('0',fiscalmonth),2),'-W',fiscalweek) AS FiscalWeek,
fiscalyear*10000+fiscalmonth*100+fiscalweek AS FiscalWeekOrder,
CONCAT('P',RIGHT(CONCAT('0',fiscalmonth),2),'-W',fiscalweek) AS [Week],
itemno AS ItemNo,
site AS Site,
team AS Team,
salesmanager AS SalesManager,
qty_inv AS Demand_inv,
qty_pur AS Demand_pur,
NULL AS Actual_inv,
NULL AS Actual_pur,
CONCAT(fiscalyear*10000+fiscalmonth*100+fiscalweek,'/',itemno,'/',site) AS KeyWeekly
--INTO Reporting.master.InventoryTurnoverReportWeeklyDemand
FROM Reporting.master.SalesDemandForecast
WHERE CONCAT(fiscalyear*10000+fiscalmonth*100+fiscalweek,itemno,site) IN (
	SELECT CONCAT(FiscalWeekOrder,ItemNo,Site) FROM Reporting.master.InventoryTurnoverReportWeekly
)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DELETE FROM Reporting.master.InventoryTurnoverReportWeeklyDemand
WHERE Actual_inv is not null;

INSERT INTO Reporting.master.InventoryTurnoverReportWeeklyDemand(
	FiscalYear,FiscalWeek,FiscalWeekOrder,[Week],ItemNo,Site,Team,SalesManager,Demand_inv,Demand_pur,Actual_inv,Actual_pur,KeyWeekly
)
SELECT FiscalYear,
CONCAT(fiscalyear,'-P',RIGHT(CONCAT('0',fiscalmonth),2),'-W',fiscalweek) AS FiscalWeek,
fiscalyear*10000+fiscalmonth*100+fiscalweek AS FiscalWeekOrder,
CONCAT('P',RIGHT(CONCAT('0',fiscalmonth),2),'-W',fiscalweek) AS [Week],
ItemNo, 
Site,
CASE WHEN [Group] IN ('National','Food Service') THEN [Group] ELSE 'Retail' END AS Team,SalesManager,
NULL AS Demand_inv,NULL AS Demand_pur,
SUM(Qty_inv) AS Actual_inv,SUM(Qty_pur) AS Actual_pur,
CONCAT(fiscalyear*10000+fiscalmonth*100+fiscalweek,'/',ItemNo,'/',Site) AS [Key]
FROM Reporting.master.InventoryTurnoverReportSales s
LEFT JOIN Reporting.master.FiscalWeek f ON s.InvoiceDate>=f.startdate AND s.InvoiceDate<=f.enddate
WHERE FiscalYear>=2025
AND CONCAT(fiscalyear*10000+fiscalmonth*100+fiscalweek,ItemNo,Site) IN (
	SELECT CONCAT(FiscalWeekOrder,ItemNo,Site) FROM Reporting.master.InventoryTurnoverReportWeekly
)
GROUP BY ItemNo,Site,[Group],FiscalYear,fiscalyear,fiscalmonth,fiscalweek,SalesManager


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

INSERT INTO Reporting.master.InventoryTurnoverReportWeeklyDemand(
	FiscalYear,FiscalWeek,FiscalWeekOrder,[Week],ItemNo,Site,Team,SalesManager,Demand_inv,Demand_pur,Actual_inv,Actual_pur,KeyWeekly
)
SELECT distinct a.FiscalYear,a.FiscalWeek,a.FiscalWeekOrder,a.Week,
b.*,NULL AS SalesManager,NULL AS Demand_inv,NULL AS Demand_pur,NULL AS Actual_inv,NULL AS Actual_pur,
CONCAT(a.FiscalWeekOrder,'/',b.ItemNo,'/',b.Site) AS KeyWeekly
FROM Reporting.master.InventoryTurnoverReportWeeklyDemand a
CROSS JOIN (SELECT Distinct ItemNo,Site,Team FROM Reporting.master.InventoryTurnoverReportWeeklyDemand) b
WHERE CONCAT(a.FiscalWeekOrder,b.ItemNo,b.Site,b.Team) NOT IN
(
	SELECT distinct CONCAT(FiscalWeekOrder,ItemNo,Site,Team) 
	FROM Reporting.master.InventoryTurnoverReportWeeklyDemand
)


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Expiring Batch

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.InventoryExpiringBatches;
DELETE FROM Reporting.master.InventoryExpiringBatches;

INSERT INTO Reporting.master.InventoryExpiringBatches(
    ItemNo,Item,Site,Warehouse,Planner,BatchNum,FinCost,Qty_inv,Qty_pur,InvUnit,PurUnit,
    BestBeforeDate,ExpiryDate,DaysToExpire,MonthsToExpire

)
SELECT i.itemid AS ItemNo,
CONCAT(i.itemid,' - ',p.name,' (',p.searchname,')') AS Item,
i.site AS Site,
i.location AS Warehouse,
ISNULL(v.planner,'VACANT') AS Planner,
i.inventbatchid AS BatchNum,
SUM(i.fincostamount) AS FinCost,
SUM(i.physicalinvent) AS Qty_inv,
SUM(i.physicalinvent/ISNULL(u.factor,1)) AS Qty_pur,
p.inventoryunit AS InvUnit,
p.purchaseunit AS PurUnit,
CAST(i.pdsbestbeforedate AS DATE) AS BestBeforeDate,
CAST(i.expdate AS DATE) AS ExpiryDate,
DATEDIFF(day,GETDATE(),i.expdate) AS DaysToExpire,
DATEDIFF(MONTH,GETDATE(),i.expdate) AS MonthsToExpire
--INTO Reporting.master.InventoryExpiringBatches
FROM master.inventory_onhand i
LEFT JOIN master.products p ON i.itemid=p.itemnumber
LEFT JOIN master.products_unit_conversion u ON u.itemid=i.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
LEFT JOIN master.vendors v ON p.primaryvendorid=v.vendnumber
WHERE i.physicalinvent!=0
GROUP BY i.itemid,p.name,p.searchname,i.site,i.location,ISNULL(v.planner,'VACANT'),i.inventbatchid,
    i.pdsbestbeforedate,i.expdate,p.inventoryunit,p.purchaseunit
ORDER BY inventbatchid




-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### ABC/XYZ Analysis

-- CELL ********************

-- ABC Group
/*SELECT * ,
SUM(CoGS)OVER(PARTITION BY FiscalYear,Region ORDER BY CoGS DESC,ItemNo) AS AccCoGS,
SUM(CoGS)OVER(PARTITION BY FiscalYear,Region) AS TotalCoGS,

CoGS/SUM(CoGS)OVER(PARTITION BY FiscalYear,Region) AS Perc,
SUM(CoGS)OVER(PARTITION BY FiscalYear,Region ORDER BY CoGS DESC,ItemNo) /SUM(CoGS)OVER(PARTITION BY FiscalYear,Region) AS AccPerc,
CASE WHEN SUM(CoGS)OVER(PARTITION BY FiscalYear,Region ORDER BY CoGS DESC,ItemNo) /SUM(CoGS)OVER(PARTITION BY FiscalYear,Region)<=0.8 THEN 'A' 
	WHEN SUM(CoGS)OVER(PARTITION BY FiscalYear,Region ORDER BY CoGS DESC,ItemNo) /SUM(CoGS)OVER(PARTITION BY FiscalYear,Region)<=0.95 THEN 'B'
ELSE 'C' END AS ABCGroup
FROM (
	SELECT FiscalYear,ItemNo,Item,Region,
	SUM(CoGS) AS CoGS
	FROm Reporting.master.InventoryTurnoverReport
	WHERE FiscalYear=2025
	GROUP BY FiscalYear,ItemNo,Item,Region

) AS Temp

ORDER BY Region,FiscalYear,CoGS DESC,ItemNo,Item
*/

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

-- XYZ Group (need to add 0 for no sales dates)
/*SELECT Region,ItemNo,STDEV(Qty_inv) AS [Stdev],AVG(Qty_inv) AS [Avg],
CASE WHEN AVG(Qty_inv)=0 THEN NULL ELSE STDEV(Qty_inv)/AVG(Qty_inv) ENd AS CV,
CASE WHEN CASE WHEN AVG(Qty_inv)=0 THEN NULL ELSE STDEV(Qty_inv)/AVG(Qty_inv) ENd<0.2 THEN 'X'
	WHEN CASE WHEN AVG(Qty_inv)=0 THEN NULL ELSE STDEV(Qty_inv)/AVG(Qty_inv) ENd<0.5 THEN 'Y'
	ELSE 'Z' END AS [XYZGroup]
FROM (
	SELECT CASE WHEN Site='ON' THEN 'East' ELSE 'West' END AS Region,
	ItemNo,InvoiceDate,SUM(Qty_inv+QtyBO_inv) AS Qty_inv
	FROm Reporting.master.InventoryTurnoverReportSales
	WHERE FiscalYear=2025 AND SalesType='Sales order'
	GROUP BY CASE WHEN Site='ON' THEN 'East' ELSE 'West' END,ItemNo,InvoiceDate
) AS Temp
--WHERE Region='East' ANd ItemNo='100526'
GROUP BY Region,ItemNo
ORDER BY CASE WHEN AVG(Qty_inv)=0 THEN NULL ELSE STDEV(Qty_inv)/AVG(Qty_inv) ENd DESC 
*/

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
