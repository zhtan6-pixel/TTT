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

-- ###### Products

-- CELL ********************

-- Products
--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportProducts;
DELETE FROM Reporting.master.ItemSearchReportProducts;

With ArticleNumber AS (
    SELECT itemid,
    ISNULL(STRING_AGG(CASE WHEN banner='LOBLAW' THEN externalitemid ELSE NULL END,', '),'') AS LCLArticleNumber,
    ISNULL(STRING_AGG(CASE WHEN banner='WALMART' THEN externalitemid ELSE NULL END,', '),'') AS WalmartArticleNumber,
    ISNULL(STRING_AGG(CASE WHEN banner='SOBEYS' THEN externalitemid ELSE NULL END,', '),'') AS SobeysArticleNumber,
    ISNULL(STRING_AGG(CASE WHEN banner='TNT' THEN externalitemid ELSE NULL END,', '),'') AS  TNTItemNumber,
    ISNULL(STRING_AGG(CASE WHEN banner='OVERWAITEA' THEN externalitemid ELSE NULL END,', '),'') AS  OverwaiteaItemNumber
    FROM (

        SELECT distinct d.[itemid],
        f.banner,	
        d.[externalitemid]        
        FROM [LH_CSF_D365_Insights].[master].[products_customer_external_description] d
        INNER JOIN [LH_CSF_D365_Insights].[master].[customers] c ON c.accountnum = d.custrelation
        LEFT JOIN [LH_CSF_D365_Insights].[master].[financial_dimension] f ON c.defaultdimension=f.dimensionid
        WHERE banner in ('LOBLAW','SOBEYS','WALMART','TNT','OVERWAITEA')
        --AND itemid ='100008'
        --ORDER BY itemid
    
    ) as tmp
    GROUP BY itemid
),
ProductUPC AS (
    SELECT [itemid],
	MAX(CASE WHEN unit = inventoryunit THEN upc ELSE '' END) AS ProductUPC,
	MAX(CASE WHEN unit = purchaseunit THEN upc ELSE '' END) AS CaseUPC,
    MAX(CASE WHEN type = 'Inner Pack UPC' THEN upc ELSE '' END) AS InnerUPC
    FROM [LH_CSF_D365_Insights].[master].[products_upc] u
    INNER JOIN [LH_CSF_D365_Insights].[master].[products] p ON p.itemnumber = u.itemid
    GrOUP BY itemid
)

INSERT INTO Reporting.master.ItemSearchReportProducts(
    productinfo,productname,ItemNo,ItemName,Item,SearchName,ItemChineseDescription,BrandEnglishName,BrandChineseName,Country,
    SpecialHandling,PickingSequence,Category,Subcategory,PopulateCatalogBC,PopulateCatalogON,PopulateCatalogAB,
    Pallet,NetWeight,Duty,CUFT,MasterCaseUnit,CaseUPC,InnerUPC,ProductUPC,IOR,LCLArticleNumber,WalmartArticleNumber,SobeysArticleNumber,TNTItemNumber,OverwaiteaItemNumber,
    PurchaseTaxGroup,SalesTaxGroup,CWProduct,ProductionType,CostGroup,ShelfLife,UnitDimensionWHD,SFCRLicense,HSCode,EncorpReg,AbcrcReg
)

SELECT  'PRODUCT INFO' AS productinfo,
'PRODUCT NAME' AS productname,
p.itemnumber AS ItemNo,
name AS ItemName,
CASE WHEN searchname is not null THEN CONCAT(p.itemnumber,' - ',name,' (',searchname,')') ELSE CONCAT(p.itemnumber,' - ',name) END AS Item,
searchname AS SearchName,
prodnamechi AS ItemChineseDescription,
brand AS BrandEnglishName,
ISNULL(chibrand,'') AS BrandChineseName,
origcountryid AS Country,
ISNULL(specialhandling,'N/A') AS SpecialHandling,
pickingseq AS PickingSequence,
category AS Category,
subcategory AS Subcategory,
ISNULL(populateincatalogbc,'no') AS PopulateCatalogBC,
ISNULL(populateincatalogon,'no') AS PopulateCatalogON,
ISNULL(populateincatalogab,'no') AS PopulateCatalogAB,
CONCAT(palletti,' X ',pallethi) AS Pallet,
netweight AS NetWeight,
CAST(p.duty AS float) AS Duty,
unitvolume AS CUFT,
ISNULL(mastercaseunit,'') AS MasterCaseUnit,
ISNULL(u.CaseUPC,'') AS CaseUPC,
ISNULL(u.InnerUPC,'') AS InnerUPC,
ISNULL(u.ProductUPC,'') AS ProductUPC,
ISNULL(ior,'no') AS IOR,
ISNULL(a.LCLArticleNumber,'') AS LCLArticleNumber,
ISNULL(a.WalmartArticleNumber,'') AS WalmartArticleNumber,
ISNULL(a.SobeysArticleNumber,'') AS SobeysArticleNumber,
ISNULL(a.TNTItemNumber,'') AS TNTItemNumber,
ISNULL(a.OverwaiteaItemNumber,'') AS OverwaiteaItemNumber,
purchasetaxgroup AS PurchaseTaxGroup,
salestaxgroup AS SalesTaxGroup,
CASE WHEN iscwproduct=1 THEN 'yes' ELSE 'no' END AS CWProduct,
p.productiontype AS ProductionType,
CASE WHEN p.costgroupid='SP' THEN 'SP - Selling products'
    WHEN p.costgroupid='PM' THEN 'PM - Packing material'
    WHEN p.costgroupid='RM' THEN 'RM - Raw material'
    WHEN p.costgroupid='MM' THEN 'MM - Marketing material'
    ELSE p.costgroupid END AS CostGroup,
p.shelflife AS ShelfLife,
CAST(CONCAT(FORMAT(grosswidth,'0.00'),' x ',FORMAT(grossheight,'0.00'),' x ',FORMAT(grossdepth,'0.00'),' inch') AS VARCHAR(300)) AS UnitDimensionWHD,
p.sfcrlicense AS SFCRLicense,
p.hscode AS HSCode,
p.encorpreg AS EncorpReg,
p.abcrcreg AS AbcrcReg
---p.buyer AS Buyer, ---added on 8.25
--vv.planner AS Planner
--INTO Reporting.master.ItemSearchReportProducts
FROM LH_CSF_D365_Insights.master.products p
LEFT JOIN ArticleNumber a ON a.itemid = p.itemnumber
LEFT JOIN ProductUPC u ON u.itemid = p.itemnumber
/*---added on 8.25

LEFT JOIN LH_CSF_D365_Insights.master.products_approved_vendor v
ON p.itemnumber = v.itemid
LEFT JOIN LH_CSF_D365_Insights.master.vendors vv
ON v.vendorid = vv.vendnumber
*/
order by p.itemnumber


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Unit Conversion

-- CELL ********************

-- Unit Conversion
--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportUOM;

DELETE FROM Reporting.master.ItemSearchReportUOM;

INSERT INTO Reporting.master.ItemSearchReportUOM(
    ItemNo,Unit,Factor,InvUnit,PurUnit,SalesUnit
)

SELECT *
--INTO Reporting.master.ItemSearchReportUOM
FROM (
    SELECT p.itemnumber AS ItemNo,
    p.inventoryunit AS Unit,
    1 AS Factor,
    1 AS InvUnit,
    CASE WHEN p.inventoryunit=p.purchaseunit THEN 1 ELSE NULL END AS PurUnit, 
    CASE WHEN p.inventoryunit=p.salesunit THEN 1 ELSE NULL END AS SalesUnit
    FROM master.products p

    UNION ALL

    SELECT u.itemid AS ItemNo,
    u.fromunit AS Unit,
    u.factor AS Factor,
    NULL AS InvUnit,
    CASE WHEN u.fromunit=p.purchaseunit THEN 1 ELSE NULL END AS PurUnit, 
    CASE WHEN u.fromunit=p.salesunit THEN 1 ELSE NULL END AS SalesUnit
    FROM master.products_unit_conversion u
    INNER JOIN master.products p ON u.itemid=p.itemnumber AND u.tounit=p.inventoryunit
) AS tmp
ORDER BY ItemNo,Factor

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Product Images

-- CELL ********************

-- Products images

--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportImages;
DELETE FROM Reporting.master.ItemSearchReportImages;
INSERT INTO Reporting.master.ItemSearchReportImages(
    ItemNo,ImgChopped,[Order]
)
SELECT itemcode AS ItemNo,image AS ImgChopped,[order] AS [Order] 
--INTO Reporting.master.ItemSearchReportImages
FROM master.products_images_sharepoint
WHERE itemcode IN (
	SELECT ItemNo FROM Reporting.master.ItemSearchReportProducts
)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

INSERT INTO Reporting.master.ItemSearchReportImages(
    ItemNo,ImgChopped,[Order]
)
SELECT p.ItemNo,i.image AS ImgChopped,i.[order] AS [Order] 
FROM Reporting.master.ItemSearchReportProducts p
CROSS JOIN (
	SELECT * FROM master.products_images_sharepoint
	WHERE itemcode='999999'
) i
WHERE ItemNo NOT IN (
	SELECT distinct itemcode FROM master.products_images_sharepoint
)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Vendors

-- CELL ********************

-- Vendors
--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportVendors;

DELETE FROM Reporting.master.ItemSearchReportVendors;

INSERT INTO Reporting.master.ItemSearchReportVendors(
    vendorinfo,ItemNo,Buyer,Planner_bc,Planner_on,Planner_ab,Replenisher_bc,Replenisher_on,Replenisher_ab,
    StopPurchase_bc,StopPurchase_on,StopPurchase_ab,
    StopSales_bc,StopSales_on,StopSales_ab,
    Status_bc,Status_on,Status_ab,
    VendorCode,VendorName
    
)
SELECT 'VENDOR INFO' AS vendorinfo,
p.itemnumber AS ItemNo,
ISNULL(p.buyer,'VACANT') AS Buyer,
ISNULL(UPPER(v.planner),'VACANT') AS Planner_bc,
ISNULL(UPPER(v.planner),'VACANT') AS Planner_on,
ISNULL(UPPER(v.planner),'VACANT') AS Planner_ab,
ISNULL(UPPER(s1.replenisher),'VACANT') AS Replenisher_bc,
ISNULL(UPPER(s2.replenisher),'VACANT') AS Replenisher_on,
ISNULL(UPPER(s3.replenisher),'VACANT') AS Replenisher_ab,
CASE WHEN s1.purchasestopped=0  THEN 'No' 
    WHEN s1.purchasestopped=1 THEN 'Yes'
    ELSE NULL END AS StopPurchase_bc,
CASE WHEN s2.purchasestopped=0  THEN 'No' 
    WHEN s2.purchasestopped=1 THEN 'Yes'
    ELSE NULL END AS StopPurchase_on,
CASE WHEN s3.purchasestopped=0  THEN 'No' 
    WHEN s3.purchasestopped=1 THEN 'Yes'
    ELSE NULL END AS StopPurchase_ab,
CASE WHEN s1.salesstopped=0  THEN 'No' 
    WHEN s1.salesstopped=1 THEN 'Yes'
    ELSE NULL END AS StopSales_bc,
CASE WHEN s2.salesstopped=0  THEN 'No' 
    WHEN s2.salesstopped=1 THEN 'Yes'
    ELSE NULL END AS StopSales_on,
CASE WHEN s3.salesstopped=0  THEN 'No' 
    WHEN s3.salesstopped=1 THEN 'Yes'
    ELSE NULL END AS StopSales_ab,
CASE WHEN s1.purchasestopped=0 AND s1.salesstopped=0 THEN 'Active' ELSE 'DNO' END AS Status_bc,
CASE WHEN s2.purchasestopped=0 AND s2.salesstopped=0 THEN 'Active' ELSE 'DNO' END AS Status_on,
CASE WHEN s3.purchasestopped=0 AND s3.salesstopped=0 THEN 'Active' ELSE 'DNO' END AS Status_ab,
p.primaryvendorid AS VendorCode,
v.vendname AS VendorName
--INTO Reporting.master.ItemSearchReportVendors
FROM master.products p 
LEFT JOIN master.vendors v ON p.primaryvendorid=v.vendnumber
LEFT JOIN master.products_order_setting s1 ON s1.site='BC' AND s1.itemnumber=p.itemnumber
LEFT JOIN master.products_order_setting s2 ON s2.site='ON' AND s2.itemnumber=p.itemnumber
LEFT JOIN master.products_order_setting s3 ON s3.site='AB' AND s3.itemnumber=p.itemnumber

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Price List

-- CELL ********************

-- Price list

--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportPrice;
DELETE FROM Reporting.master.ItemSearchReportPrice;
INSERT INTO Reporting.master.ItemSearchReportPrice(
    Site,PriceList,ItemNo,Price,Unit,FromDate,ToDate,BottomPrice
)
SELECT * 
--INTO Reporting.master.ItemSearchReportPrice
FROM (

    SELECT left(accountrelation,2) AS Site,
    accountrelation AS PriceList,
    itemrelation AS ItemNo,
    amount AS Price,unitid AS Unit,
    CASE WHEN fromdate='1900-01-01' THEN NULL ELSE fromdate END AS FromDate,
    CASE WHEN todate='1900-01-01' THEN NULL ELSE todate END AS ToDate,
    b.bottomprice AS BottomPrice
    FROM master.products_sales_price_list
    LEFT JOIN (
        SELECT o.itemnumber,o.site,o.bottomprice,p.salesunit
        FROM master.products_order_setting o
        INNER JOIN master.products p  ON p.itemnumber=o.itemnumber 
    ) b ON b.itemnumber=itemrelation AND left(accountrelation,2)=b.site AND unitid=b.salesunit
    WHERE todate='1900-01-01'
    AND left(accountrelation,2) IN ('AB','BC','ON')


    UNION ALL

    SELECT 'BC' AS Site,
    accountrelation AS PriceList,
    itemrelation AS ItemNo,
    amount AS Price,unitid AS Unit,
    CASE WHEN fromdate='1900-01-01' THEN NULL ELSE fromdate END AS FromDate,
    CASE WHEN todate='1900-01-01' THEN NULL ELSE todate END AS ToDate,
     b.bottomprice AS BottomPrice
    FROM master.products_sales_price_list
    LEFT JOIN (
        SELECT o.itemnumber,o.site,o.bottomprice,p.salesunit
        FROM master.products_order_setting o
        INNER JOIN master.products p  ON p.itemnumber=o.itemnumber 
    ) b ON b.itemnumber=itemrelation AND b.site='BC' AND unitid=b.salesunit
    WHERE left(accountrelation,2) NOT IN ('AB','BC','ON')

    UNION ALL

    SELECT 'AB' AS Site,
    accountrelation AS PriceList,
    itemrelation AS ItemNo,
    amount AS Price,unitid AS Unit,
    CASE WHEN fromdate='1900-01-01' THEN NULL ELSE fromdate END AS FromDate,
    CASE WHEN todate='1900-01-01' THEN NULL ELSE todate END AS ToDate,
     b.bottomprice AS BottomPrice
    FROM master.products_sales_price_list
    LEFT JOIN (
        SELECT o.itemnumber,o.site,o.bottomprice,p.salesunit
        FROM master.products_order_setting o
        INNER JOIN master.products p  ON p.itemnumber=o.itemnumber 
    ) b ON b.itemnumber=itemrelation AND b.site='AB' AND unitid=b.salesunit
    WHERE left(accountrelation,2) NOT IN ('AB','BC','ON')

    UNION ALL

    SELECT 'ON' AS Site,
    accountrelation AS PriceList,
    itemrelation AS ItemNo,
    amount AS Price,unitid AS Unit,
    CASE WHEN fromdate='1900-01-01' THEN NULL ELSE fromdate END AS FromDate,
    CASE WHEN todate='1900-01-01' THEN NULL ELSE todate END AS ToDate,
     b.bottomprice AS BottomPrice 
    FROM master.products_sales_price_list
    LEFT JOIN (
        SELECT o.itemnumber,o.site,o.bottomprice,p.salesunit
        FROM master.products_order_setting o
        INNER JOIN master.products p  ON p.itemnumber=o.itemnumber 
    ) b ON b.itemnumber=itemrelation AND b.site='BC' AND unitid=b.salesunit
    WHERE left(accountrelation,2) NOT IN ('AB','BC','ON')

) AS temp

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Sales History (D365)

-- CELL ********************

-- Sales History
--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportSalesTmp;
DELETE FROM Reporting.master.ItemSearchReportSalesTmp;

INSERT INTO Reporting.master.ItemSearchReportSalesTmp (
    [Site],SalesType,InvoiceNum,FiscalYear,FiscalPeriod,FiscalPeriodOrder,InvoiceDate,SalesManager,Customer,
    SalesOrder,Salesperson,ItemNo,Item,BatchNum,SalesUnit,Qty_sales,QtyBO_sales,InvUnit,Qty_inv,QtyBO_inv,PurUnit,Qty_pur,QtyBO_pur,
    Sales,Cost,Margin,UnitPrice,UnitPrice_inv,UnitPrice_pur,UnitCost_inv,UnitCost_pur,
    ReturnDisposition,[Group],Market,Types,Banner,Pick
)
SELECT * , DENSE_RANK()OVER(PARTITION BY ItemNo,[Site] ORDER BY FiscalPeriodOrder DESC) AS Pick
--INTO Reporting.master.ItemSearchReportSalesTmp
FROM (
    SELECT CASE WHEN c.custname like '%- A' OR c.custname like '%- B' OR h.custaccount='C003798' THEN 'AB' ELSE h.printmgmtsiteid END AS [Site],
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
    --CASE WHEN p.iscwproduct=1 THEN p.cwunit ELSE p.purchaseunit END AS PurUnit,
    p.purchaseunit AS PurUnit,

    /*CASE WHEN p.iscwproduct=1 THEN l.pdscwqty
        WHEN p.purchaseunit=l.salesunit THEN l.qty  
        WHEN p.purchaseunit=p.inventoryunit THEN l.qty*u1.factor
        ELSE l.qty*ISNULL(u1.factor,1)/u2.factor END AS Qty_pur,*/

    
    CASE WHEN p.purchaseunit=l.salesunit THEN l.qty  
        WHEN p.purchaseunit=p.inventoryunit THEN l.qty*u1.factor
        ELSE l.qty*ISNULL(u1.factor,1)/u2.factor END AS Qty_pur,

    /*CASE WHEN p.iscwproduct=1 AND bo.QtyOrder_cw-l.pdscwqty >0 THEN bo.QtyOrder_cw-l.pdscwqty
        WHEN p.iscwproduct=0 AND bo.QtyOrder_sales-l.qty>0 THEN (bo.QtyOrder_sales-l.qty)*ISNULL(u1.factor,1)/ISNULL(u2.factor,1) 
        ELSE 0 END AS QtyBO_pur,*/
     
     CASE WHEN bo.QtyOrder_sales-l.qty>0 THEN (bo.QtyOrder_sales-l.qty)*ISNULL(u1.factor,1)/ISNULL(u2.factor,1) 
        ELSE 0 END AS QtyBO_pur,

    l.qty*l.unitprice AS Sales,
    (t.costamountposted+t.costamountadjustment)*-1 AS Cost,
    l.qty*l.unitprice+t.costamountposted+t.costamountadjustment AS Margin,

    l.unitprice AS UnitPrice,

    CASE WHEN p.inventoryunit=l.salesunit THEN l.qty*l.unitprice/l.qty 
        ELSE l.qty*l.unitprice/(l.qty*u1.factor) END AS UnitPrice_inv,

    /*CASE WHEN p.iscwproduct=1 THEN l.qty*l.unitprice/l.pdscwqty  
        WHEN p.purchaseunit=l.salesunit THEN l.qty*l.unitprice/l.qty  
        WHEN p.purchaseunit=p.inventoryunit THEN l.qty*l.unitprice/(l.qty*u1.factor)
        ELSE l.qty*l.unitprice/(l.qty*ISNULL(u1.factor,1)/u2.factor) END AS UnitPrice_pur,*/

    CASE WHEN p.purchaseunit=l.salesunit THEN l.qty*l.unitprice/l.qty  
        WHEN p.purchaseunit=p.inventoryunit THEN l.qty*l.unitprice/(l.qty*u1.factor)
        ELSE l.qty*l.unitprice/(l.qty*ISNULL(u1.factor,1)/u2.factor) END AS UnitPrice_pur,
        
    (t.costamountposted+t.costamountadjustment)*-1/CASE WHEN p.inventoryunit=l.salesunit THEN l.qty ELSE l.qty*u1.factor END AS UnitCost_inv,
    
    /*(t.costamountposted+t.costamountadjustment)*-1/CASE WHEN p.iscwproduct=1 THEN l.pdscwqty
        WHEN p.purchaseunit=l.salesunit THEN l.qty  
        WHEN p.purchaseunit=p.inventoryunit THEN l.qty*u1.factor
        ELSE l.qty*ISNULL(u1.factor,1)/u2.factor END AS UnitCost_pur,*/

    (t.costamountposted+t.costamountadjustment)*-1/CASE WHEN p.purchaseunit=l.salesunit THEN l.qty  
        WHEN p.purchaseunit=p.inventoryunit THEN l.qty*u1.factor
        ELSE l.qty*ISNULL(u1.factor,1)/u2.factor END AS UnitCost_pur,

    l.returndispositioncodeid AS ReturnDisposition,
    CASE WHEN fd.bannercode BETWEEN '0001' AND '0008' THEN 'National'
        WHEN fd.types='Food Service' THEN 'Food Service'
        WHEN fd.types='Seafood' THEN 'Seafood'
        ELSE fd.market END AS [Group],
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
    LEFT JOIN master.workers w ON w.personnelnumber=c.emprespnumber 
    LEFT JOIN (
        SELECT h.ordernumber,l.itemid,l.inventtransid,
        SUM(salesqty) AS QtyOrder_sales,
        SUM(cwqty) AS QtyOrder_cw
        --SUM(deliverremainsales) as QtyBO_sales,SUM(deliverremaininvent) AS QtyBO_inv
        FROM [master].[sales_orders_line] l
        INNER JOIN master.sales_orders_header h ON h.ordernumber=l.ordernumber
        GROUP BY h.ordernumber,l.itemid,l.inventtransid
    ) bo ON bo.ordernumber=h.ordernumber AND l.inventtransid=bo.inventtransid
    WHERE h.salestype IN ('Sales order','Returned order')

    UNION ALL

    SELECT CASE WHEN c.custname like '%- A' OR c.custname like '%- B' OR h.custaccount='C003798' 
        THEN 'AB' ELSE ih.printmgmtsiteid END AS [Site],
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
    --CASE WHEN p.iscwproduct=1 THEN p.cwunit ELSE p.purchaseunit END AS PurUnit,
    p.purchaseunit AS PurUnit,
    0 AS Qty_pur,
    /*CASE WHEN p.iscwproduct=1 THEN l.cwqty
        ELSE l.salesqty*ISNULL(u1.factor,1)/ISNULL(u2.factor,1) END AS QtyBO_pur,*/
    l.salesqty*ISNULL(u1.factor,1)/ISNULL(u2.factor,1) AS QtyBO_pur,
    0 AS Sales,
    0 AS Cost,
    0 AS Margin,
    l.salesprice AS UnitPrice,
    l.salesprice/ISNULL(u1.factor,1) AS UnitPrice_inv,
    /*CASE WHEN p.iscwproduct=1 THEN l.salesprice*l.salesqty/l.cwqty
        ELSE l.salesprice/ISNULL(u1.factor,1)*ISNULL(u2.factor,1) END AS UnitPrice_pur,*/
    l.salesprice/ISNULL(u1.factor,1)*ISNULL(u2.factor,1) AS UnitPrice_pur,
    NULL AS UnitCost_inv,
    NULL AS UnitCost_pur,
    NULL AS ReturnDisposition,
    CASE WHEN fd.bannercode BETWEEN '0001' AND '0008' THEN 'National'
            WHEN fd.types='Food Service' THEN 'Food Service'
            WHEN fd.types='Seafood' THEN 'Seafood'
            ELSE fd.market END AS [Group],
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
    LEFT JOIN master.workers w ON w.personnelnumber=c.emprespnumber
    WHERE h.documentstatus='Invoice'
    AND i.itemid is null

) AS Temp


DELETE FROM Reporting.master.ItemSearchReportSalesTmp WHERE Pick>14;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Sales History (Sage)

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
INSERT INTO Reporting.master.ItemSearchReportSalesTmp (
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
    CASE WHEN cu.accountnum is null THEN 'Inacitve Customers'
        WHEN cu.bannercode BETWEEN '0001' AND '0008' THEN 'National'
        WHEN cu.types='Food Service' THEN 'Food Service'
        WHEN cu.types='Seafood' THEN 'Seafood'
        ELSE cu.market END AS [Group],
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
        FROM Reporting.master.ItemSearchReportSales
        WHERE FiscalPeriodOrder>=202507
        GROUP BY ItemNo,Site
    ) pk On pk.ItemNo=p.itemnumber AND pk.[Site]='ON'
    LEFT JOIN master.sage_salesperson_mapping sp ON sp.salesperson=h.SALESPER1 AND sp.site='ON'
	LEFT JOIN sixnew.ARSAP sp1 ON sp1.CODESLSP=h.SALESPER1
    LEFT JOIN master.workers w ON w.personnelnumber=cu.emprespnumber
	LEFT JOIN master.workers w2 ON w2.personnelnumber=sp.personnelnumber 
    LEFT JOIN WMSBatch b ON b.Site='ON' AND b.SalesOrder=h.ORDNUMBER AND b.ItemNo=p.itemnumber
) AS Temp
WHERE Pick<=14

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
INSERT INTO Reporting.master.ItemSearchReportSalesTmp (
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
    CASE WHEN cu.accountnum is null THEN 'Inacitve Customers'
        WHEN cu.bannercode BETWEEN '0001' AND '0008' THEN 'National'
        WHEN cu.types='Food Service' THEN 'Food Service'
        WHEN cu.types='Seafood' THEN 'Seafood'
        ELSE cu.market END AS [Group],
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
        FROM Reporting.master.ItemSearchReportSales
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
INSERT INTO Reporting.master.ItemSearchReportSalesTmp (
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
    CASE WHEN cu.accountnum is null THEN 'Inacitve Customers'
        WHEN cu.bannercode BETWEEN '0001' AND '0008' THEN 'National'
        WHEN cu.types='Food Service' THEN 'Food Service'
        WHEN cu.types='Seafood' THEN 'Seafood'
        ELSE cu.market END AS [Group],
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
        FROM Reporting.master.ItemSearchReportSales
        WHERE FiscalPeriodOrder>=202507
        GROUP BY ItemNo,Site
    ) pk On pk.ItemNo=p.itemnumber AND pk.[Site]=RTRIM(s.[VALUE]) 
    LEFT JOIN master.sage_salesperson_mapping sp ON sp.salesperson=h.SALESPER1 AND sp.site='BC'
	LEFT JOIN cannew.ARSAP sp1 ON sp1.CODESLSP=h.SALESPER1 
    LEFT JOIN master.workers w ON w.personnelnumber=cu.emprespnumber
	LEFT JOIN master.workers w2 ON w2.personnelnumber=sp.personnelnumber 
    LEFT JOIN WMSBatch b ON b.Site IN ('BC','AB') AND b.SalesOrder=h.ORDNUMBER AND b.ItemNo=p.itemnumber         
) AS Temp
WHERE Pick<=14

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
INSERT INTO Reporting.master.ItemSearchReportSalesTmp (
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
    CASE WHEN cu.accountnum is null THEN 'Inacitve Customers'
        WHEN cu.bannercode BETWEEN '0001' AND '0008' THEN 'National'
        WHEN cu.types='Food Service' THEN 'Food Service'
        WHEN cu.types='Seafood' THEN 'Seafood'
        ELSE cu.market END AS [Group],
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
        FROM Reporting.master.ItemSearchReportSales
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

-- CELL ********************

DELETE FROM Reporting.master.ItemSearchReportSales;
INSERT INTO Reporting.master.ItemSearchReportSales (
    [Site],SalesType,InvoiceNum,FiscalYear,FiscalPeriod,FiscalPeriodOrder,InvoiceDate,SalesManager,Customer,
    SalesOrder,Salesperson,ItemNo,Item,BatchNum,SalesUnit,Qty_sales,QtyBO_sales,InvUnit,Qty_inv,QtyBO_inv,PurUnit,Qty_pur,QtyBO_pur,
    Sales,Cost,Margin,UnitPrice,UnitPrice_inv,UnitPrice_pur,UnitCost_inv,UnitCost_pur,
    ReturnDisposition,[Group],Market,Types,Banner,Pick
)
SELECT * FROM (
    SELECT [Site],SalesType,InvoiceNum,FiscalYear,FiscalPeriod,FiscalPeriodOrder,InvoiceDate,SalesManager,Customer,
    SalesOrder,Salesperson,ItemNo,Item,BatchNum,SalesUnit,Qty_sales,QtyBO_sales,InvUnit,Qty_inv,QtyBO_inv,PurUnit,Qty_pur,QtyBO_pur,
    Sales,Cost,Margin,UnitPrice,UnitPrice_inv,UnitPrice_pur,UnitCost_inv,UnitCost_pur,
    ReturnDisposition,[Group],Market,Types,Banner,
    DENSE_RANK()OVER(PARTITION BY ItemNo,[Site] ORDER BY FiscalPeriodOrder DESC) AS Pick
    From Reporting.master.ItemSearchReportSalesTmp
) AS tmp
WHERE Pick<=14



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

-- added a new column: inventsiteid on June 24, 2026
update s
set s.inventsiteid = coalesce(c.inventsiteid,'') 
from Reporting.master.ItemSearchReportSales s
left join [LH_CSF_D365_Insights].[master].[customers] c
	on left(s.Customer,7) = c.accountnum

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Transfer Order

-- CELL ********************

-- Transfer order
--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportTO;

DELETE FROM Reporting.master.ItemSearchReportTO
WHERE PurchaseType='TO receive';

INSERT INTO Reporting.master.ItemSearchReportTO(
    Site,Warehouse,PurchaseType,OrderNumber,PurchaseStatus,Vendor,Reference,ShipDate,ReceiptDate,FiscalPeriod,FiscalPeriodOrder,OrderDate,
    Orderer,Voyage,ItemArrival,ItemNo,Item,BatchNum,LotNum,Qty_pur,PurUnit,Qty_inv,InvUnit,Currency
)
SELECT  h.tosite AS [Site],
h.towarehouse AS Warehouse,
'TO receive' AS PurchaseType,
h.transferid AS OrderNumber,
h.transferstatus AS PurchaseStatus,
h.fromaddressname AS Vendor,
h.description_custom AS Reference,
h.shipdate AS ShipDate,
h.receivedate AS ReceiptDate,
CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
h.createddatetime AS OrderDate,
h.createdby AS Orderer,
vl.voyageid AS Voyage,
arr.ItemArrival,
l.itemid AS ItemNo,
CONCAT(l.itemid,' - ',p.name) AS Item,
l.inventbatchid AS BatchNum,
l.inventtransid AS LotNum,
CASE WHEN p.iscwproduct=1 THEN l.pdscwqtytransfer ELSE l.qtytransfer/ISNULL(u.factor,1) END AS Qty_pur,
CASE WHEN p.iscwproduct=1 THEN  p.cwunit ELSE p.purchaseunit END AS PurUnit,
l.qtytransfer AS Qty_inv,
p.inventoryunit AS InvUnit,
'CAD' AS Currency
--INTO Reporting.master.ItemSearchReportTO
FROM master.transfer_orders_header h
INNER JOIN master.transfer_orders_line l ON h.transferid=l.transferid
LEFT JOIN master.voyages_line vl ON vl.inventtransid=l.inventtransidreceive
LEFT JOIN master.products p ON l.itemid=p.itemnumber 
LEFT JOIN master.products_unit_conversion u ON u.itemid=l.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
LEFT JOIN master.fiscal_period f ON f.startdate<=CAST(h.createddatetime AS DATE) AND f.enddate>=CAST(h.createddatetime AS DATE)
LEFT JOIN (
	SELECT itemid AS ItemNo,inventtransid AS LotId,STRING_AGG(journalid,', ') AS ItemArrival
	FROM(
	SELECT  DISTINCT l.itemid,l.inventtransid, h.journalid ,CASE WHEN h.posted=1 THEN 'received' ELSE 'pending' END AS posted
	FROM master.item_arrival_line l
	INNER JOIN master.item_arrival_header h ON l.journalid=h.journalid
	)  AS tm 
	GROUP BY itemid,inventtransid
) arr ON arr.ItemNo=l.itemid AND arr.LotId=l.inventtransidreceive
WHERE  l.inventlocationid!=h.towarehouse


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DELETE FROM Reporting.master.ItemSearchReportTO
WHERE PurchaseType='TO shipment';

INSERT INTO Reporting.master.ItemSearchReportTO(
    Site,Warehouse,PurchaseType,OrderNumber,PurchaseStatus,Vendor,Reference,ShipDate,ReceiptDate,FiscalPeriod,FiscalPeriodOrder,OrderDate,
    Orderer,Voyage,ItemArrival,ItemNo,Item,BatchNum,LotNum,Qty_pur,PurUnit,Qty_inv,InvUnit,Currency
)
SELECT  h.fromsite AS [Site],
h.fromwarehouse AS Warehouse,
'TO shipment' AS PurchaseType,
h.transferid AS OrderNumber,
h.transferstatus AS PurchaseStatus,
h.fromaddressname AS Vendor,
h.description_custom AS Reference,
h.shipdate AS ShipDate,
h.receivedate AS ReceiptDate,
CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
h.createddatetime AS OrderDate,
h.createdby AS Orderer,
vl.voyageid AS Voyage,
arr.ItemArrival,
l.itemid AS ItemNo,
CONCAT(l.itemid,' - ',p.name) AS Item,
l.inventbatchid AS BatchNum,
l.inventtransid AS LotNum,
CASE WHEN p.iscwproduct=1 THEN l.pdscwqtytransfer ELSE l.qtytransfer/ISNULL(u.factor,1) END AS Qty_pur,
CASE WHEN p.iscwproduct=1 THEN p.cwunit ELSE p.purchaseunit END AS PurUnit,
l.qtytransfer AS Qty_inv,
p.inventoryunit AS InvUnit,
'CAD' AS Currency
--INTO Reporting.master.ItemSearchReportTO
FROM master.transfer_orders_header h
INNER JOIN master.transfer_orders_line l ON h.transferid=l.transferid
LEFT JOIN master.voyages_line vl ON vl.inventtransid=l.inventtransidreceive
LEFT JOIN master.products p ON l.itemid=p.itemnumber 
LEFT JOIN master.products_unit_conversion u ON u.itemid=l.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
LEFT JOIN master.fiscal_period f ON f.startdate<=CAST(h.createddatetime AS DATE) AND f.enddate>=CAST(h.createddatetime AS DATE)
LEFT JOIN (
	SELECT itemid AS ItemNo,inventtransid AS LotId,STRING_AGG(journalid,', ') AS ItemArrival
	FROM(
	SELECT  DISTINCT l.itemid,l.inventtransid, h.journalid ,CASE WHEN h.posted=1 THEN 'received' ELSE 'pending' END AS posted
	FROM master.item_arrival_line l
	INNER JOIN master.item_arrival_header h ON l.journalid=h.journalid
	)  AS tm 
	GROUP BY itemid,inventtransid
) arr ON arr.ItemNo=l.itemid AND arr.LotId=l.inventtransidreceive
WHERE  l.inventlocationid!=h.towarehouse


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### BOM & Production

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportBOMProduction;
DELETE FROM Reporting.master.ItemSearchReportBOMProduction
WHERE JournalType='BOM';

INSERT INTO Reporting.master.ItemSearchReportBOMProduction(
    ItemNo,JournalType,JournalNum,Posted,PostedBy,PostedDate,Site,Warehouse,
    TransDate,CostGroup,Cost,Unit,Qty,Unit_inv,Qty_inv,Unit_pur,Qty_pur,
    LotId,BatchNum,FinishedItem,FinishedItemArrival,FinishedItemReceivedDate,RawMaterialItem
)
SELECT l.itemid AS ItemNo,
h.journaltype AS JournalType,
h.journalid AS JournalNum,
h.posted AS Posted,
h.posteduserid AS PostedBy,
h.posteddatetime AS PostedDate,
l.inventsiteid AS [Site],
l.inventlocationid AS [Warehouse],
CAST(l.transdate AS DATE) AS [TransDate],
CASE WHEN p.costgroupid='SP' THEN 'SP - Selling Products'
	WHEN p.costgroupid='RM' THEN 'RM - Raw Material'
	WHEN p.costgroupid='PM' THEN 'PM - Packaging Material' END AS CostGroup,
CASE WHEN h.posted=0 THEN NULL ELSE t.cost END AS Cost,
l.unit AS Unit,
l.qty AS Qty,
p.inventoryunit AS Unit_inv,
t.qtyinvent AS Qty_inv,
p.purchaseunit AS Unit_pur,
t.qtyinvent /ISNULL(u2.factor,1) AS Qty_pur,
l.lotid AS LotId,
l.inventbatchid AS BatchNum,
CONCAT(f.itemid,' [',f.batchid,']') AS FinishedItem,
a.journalid AS FinishedItemArrival,
a.posteddatetime AS FinishedItemReceivedDate,
r.rawitemid AS RawMaterialItem
--INTO Reporting.master.ItemSearchReportBOMProduction
FROM master.inventory_journal_header h
INNER JOIN master.inventory_journal_line l ON h.journalid=l.journalid
LEFT JOIN master.products p ON p.itemnumber=l.itemid
LEFT JOIN master.products_unit_conversion u2 ON u2.itemid=l.itemid AND u2.fromunit=p.purchaseunit AND u2.tounit=p.inventoryunit
LEFT JOIN(
	SELECT itemid,lotid, STRING_AGG(batchid,', ') WITHIN GROUP (ORDER BY batchid) AS batchid,
	SUM(costamountposted+costamountadjustment) AS cost,
    SUM(qty) AS qtyinvent
	FROm master.inventory_transactions
	group by itemid,lotid
) t ON t.lotid=l.lotid
LEFT JOIN (
	SELECT itemid,lotid, STRING_AGG(batchid,', ') WITHIN GROUP (ORDER BY batchid) AS batchid,
	SUM(costamountposted+costamountadjustment) AS cost
	FROm master.inventory_transactions
	group by itemid,lotid
) f ON f.lotid=ISNULL(l.finisheditemlot,l.lotid)
LEFT JOIN (
	SELECT inventtransid,itemid,
	STRING_AGG(journalid,' ,') WITHIN GROUP (ORDER BY journalid) AS journalid,
	STRING_AGG(CONVERT(varchar(10),posteddatetime,23),' ,') WITHIN GROUP (ORDER BY journalid) AS posteddatetime
	FROM (
	SELECT DISTINCT l.inventtransid,l.itemid,h.journalid,h.posteddatetime
	FROm master.item_arrival_header h
	INNER JOIN master.item_arrival_line l ON h.journalid=l.journalid
	) as tmp
	GROUP BY inventtransid,itemid
) a ON a.itemid=f.itemid AND f.lotid=a.inventtransid
LEFT JOIN (
	
	SELECT l.finisheditemlot,
	STRING_AGG(CONCAT(l.itemid,' [',l.inventbatchid,']'),', ') WITHIN GROUP (ORDER BY l.itemid) AS rawitemid
	FROM master.inventory_journal_line l
	INNER JOIN master.inventory_journal_header h ON l.journalid=h.journalid
	WHERE l.bomline=1
	GROUP BY l.finisheditemlot
) r ON r.finisheditemlot=f.lotid
WHERE h.journaltype='BOM' 

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DELETE FROM Reporting.master.ItemSearchReportBOMProduction
WHERE JournalType='Production';

INSERT INTO Reporting.master.ItemSearchReportBOMProduction(
    ItemNo,JournalType,JournalNum,Posted,PostedBy,PostedDate,Site,Warehouse,
    TransDate,CostGroup,Cost,Unit,Qty,Unit_inv,Qty_inv,Unit_pur,Qty_pur,
    LotId,BatchNum,FinishedItem,FinishedItemArrival,FinishedItemReceivedDate,RawMaterialItem
)
SELECT l.itemid AS ItemNo,
'Production' AS JournalType,
l.prodid AS JournalNum,
h.posted AS Posted,
h.posteduserid AS PostedBy,
h.posteddatetime AS PostedDate,
l.inventsiteid AS [Site],
l.inventlocationid AS Warehouse,
l.transdate AS TransDate,
CASE WHEN p.costgroupid='SP' THEN 'SP - Selling products'
	WHEN p.costgroupid='RM' THEN 'RM - Raw material'
	WHEN p.costgroupid='PM' THEN 'PM - Packaging material'
	WHEN p.costgroupid='MM' THEN 'MM - Marketing material'
	ELSE p.costgroupid END AS CostGroup,
CASE WHEN h.posted=1 THEN t.unitcost*ISNULL(l.qtygood,l.bomconsump*-1)
ELSE NULL END AS Cost,
l.unit AS Unit,
ISNULL(l.qtygood,l.bomconsump*-1) AS Qty,
l.unit AS Unit_inv,
ISNULL(l.qtygood,l.bomconsump*-1) AS Qty_inv,
CASE WHEN p.iscwproduct=1 THEN p.cwunit ELSE l.unit END AS Unit_pur,
CASE WHEN p.iscwproduct=1 THEN ISNULL(l.cwqtygood,l.bomconsump*-1) ELSE ISNULL(l.qtygood,l.bomconsump*-1) END AS Qty_pur,
l.inventtransid AS LotId,
l.inventbatchid AS BatchNum,
CONCAT(o.itemid,' [',o.inventbatchid,']') AS FinishedItem,
a.journalid AS FinishedItemArrival,
a.posteddatetime AS FinishedItemReceivedDate,
r.rawitem AS RawMaterialItem
FROM master.production_journal_header h
INNER JOIN master.production_journal_line l ON h.journalid=l.journalid
LEFT JOIN master.production_orders o ON o.prodid=l.prodid
LEFT JOIN master.products p ON p.itemnumber=l.itemid
LEFT JOIN(
	SELECT itemid,lotid, STRING_AGG(batchid,', ') WITHIN GROUP (ORDER BY batchid) AS batchid,
	SUM(costamountposted+costamountadjustment) AS cost,
    CASE WHEN SUM(qty)!=0 THEN SUM(costamountposted+costamountadjustment)/SUM(qty)
		ELSE 0 END AS unitcost
	FROm master.inventory_transactions
	group by itemid,lotid
) t ON t.itemid=l.itemid AND t.lotid=l.inventtransid  
LEFT JOIN (
	SELECT prodid,
	STRING_AGG(
		CASE WHEN inventbatchid is not null THEN CONCAT(itemid,' [',inventbatchid,']')
		ELSE itemid END 
		,', ')WITHIN GROUP(ORDER BY itemid) AS rawitem 
	FROM (
		SELECT DISTINCT prodid,inventbatchid,itemid
		FROM master.production_journal_line
		WHERE qtygood is null
	) AS tmp
	GROUP BY prodid
) r ON r.prodid=o.prodid
LEFT JOIN (
	SELECT inventtransid,itemid,
	STRING_AGG(journalid,' ,') WITHIN GROUP (ORDER BY journalid) AS journalid,
	STRING_AGG(CONVERT(varchar(10),posteddatetime,23),' ,') WITHIN GROUP (ORDER BY journalid) AS posteddatetime
	FROM (
	SELECT DISTINCT l.inventtransid,l.itemid,h.journalid,h.posteddatetime
	FROm master.item_arrival_header h
	INNER JOIN master.item_arrival_line l ON h.journalid=l.journalid
	) as tmp
	GROUP BY inventtransid,itemid
) a ON a.itemid=o.itemid AND o.inventtransid=a.inventtransid


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Purchase Order

-- CELL ********************

-- Purchase Orders
--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportPO;
DELETE FROM Reporting.master.ItemSearchReportPO;

WITH ItemArrival AS(
SELECT itemid AS ItemNo,inventtransid AS LotId,STRING_AGG(journalid,', ') AS ItemArrival
	FROM(
	SELECT  DISTINCT l.itemid,l.inventtransid, h.journalid ,CASE WHEN h.posted=1 THEN 'received' ELSE 'pending' END AS posted
	FROM master.item_arrival_line l
	INNER JOIN master.item_arrival_header h ON l.journalid=h.journalid
	)  AS tm 
	GROUP BY itemid,inventtransid
)
INSERT INTO Reporting.master.ItemSearchReportPO(
    Site,Warehouse,PurchaseType,OrderNumber,PurchaseStatus,ApprovalStatus,DeliveryTerm,Vendor,Reference,CustomerReq,OnBoardDate,ETADate,ETAConfirmedDate,ETADateforSales,FiscalPeriod,FiscalPeriodOrder,OrderDate,
    Orderer,Voyage,Container,ContainerType,GIT,GITStatus,ItemArrival,ItemNo,Item,BatchNum,LotNum,Qty_pur,PurUnit,Qty_inv,InvUnit,Currency,Cost,UnitPrice_pur,UnitPrice_inv, dlvmode, customerref
)
SELECT  h.inventsiteid AS [Site],
l.inventlocationid AS Warehouse,
h.purchtype AS PurchaseType,
h.ordernumber AS OrderNumber,
h.purchstatus AS PurchaseStatus,
h.approvalstatus AS ApprovalStatus,
h.dlvterm AS DeliveryTerm,
h.orderaccount AS Vendor,
h.customerref AS Reference,
h.custrequisition AS CustomerReq,
h.onboarddate AS OnBoardDate,
h.requestedreceiptdate AS ETADate,
h.confirmeddlvdate AS ETAConfirmedDate,
CASE WHEN h.confirmeddlvdate='1900-01-01' THEN h.requestedreceiptdate ELSE h.confirmeddlvdate END AS ETADateforSales,
CONCAT(f.fiscalyear,'-',f.fiscalmonth) AS FiscalPeriod,
f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
h.createddatetime AS OrderDate,
h.orderer AS Orderer,
vl.voyageid AS Voyage,
vl.shipcontainerid AS Container,
vl.shipcontainertypeid AS ContainerType,
gt.gitid AS GIT,
gt.status AS GITStatus,
ISNULL(arr.ItemArrival,arr2.ItemArrival) AS ItemArrival,
l.itemid AS ItemNo,
CONCAT(l.itemid,' - ',p.name) AS Item,
l.inventbatchid AS BatchNum,
l.inventtransid AS LotNum,
--CASE WHEN p.iscwproduct=1 THEN l.cwqty ELSE l.purchqty END AS Qty_pur,
l.purchqty AS Qty_pur,
--CASE WHEN p.iscwproduct=1 THEN p.cwunit ELSE l.purchunit END AS PurUnit,
l.purchunit AS PurUnit,
l.qtyordered AS Qty_inv,
p.inventoryunit AS InvUnit,
h.currencycode AS Currency,
l.lineamount AS Cost,
CASE WHEN l.purchqty!=0 THEN l.lineamount/l.purchqty ELSE NULL END AS UnitPrice_pur,
CASE WHEN l.qtyordered!=0 THEN l.lineamount/l.qtyordered ELSE NULL END AS UnitPrice_inv
, coalesce(h.dlvmode,'') AS dlvmode -- added on Dec 4, 2026
--, h.[customerref]					-- added on Dec 4, 2026
, h.[customerreferences_custom]		-- added on Dec 4, 2026
--INTO Reporting.master.ItemSearchReportPO
FROM master.purchase_orders_header h
INNER JOIN master.purchase_orders_line l ON h.ordernumber=l.ordernumber
LEFT JOIN master.voyages_line vl ON vl.inventtransid=l.inventtransid
LEFT JOIN master.goods_in_transit_orders gt ON gt.inventtransidref=l.inventtransid
LEFT JOIN master.vendors v ON v.vendnumber=h.orderaccount
LEFT JOIN master.products p ON l.itemid=p.itemnumber 
LEFT JOIN master.fiscal_period f ON f.startdate<=CAST(h.createddatetime AS DATE) AND f.enddate>=CAST(h.createddatetime AS DATE)
LEFT JOIN ItemArrival arr ON arr.ItemNo=l.itemid AND arr.LotId=l.inventtransid
LEFT JOIN ItemArrival arr2 ON arr2.ItemNo=l.itemid AND arr2.LotId=gt.inventtransid
WHERE l.itemid is not null 


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Sales Order

-- CELL ********************

-- Sales Orders
--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportSO;
DELETE FROM Reporting.master.ItemSearchReportSO;
INSERT INTO Reporting.master.ItemSearchReportSO(
    Site,OrderNum,SalesStatus,DocStatus,SalesType,SalesManager,Customer,Reference,RequestedShippingDate,FiscalPeriod,FiscalPeriodOrder,OrderDate,
    SalesRep,ItemNo,Item,Warehouse,BatchNum,Sales,Cost,Margin,
    Qty_sales,UnitPrice_sales,UnitCost_sales,Unit_sales,
    Qty_inv,UnitPrice_inv,UnitCost_inv,Unit_inv,
    Qty_pur,UnitPrice_pur,UnitCost_pur,Unit_pur

)
SELECT * 
--INTO Reporting.master.ItemSearchReportSO
FROM (
SELECT CASE WHEN c.custname like '% - A' OR c.custname like '% - B'  OR h.custaccount='C003798' THEN 'AB' ELSE h.inventsiteid END AS Site,
h.ordernumber AS OrderNum,
h.salesstatus AS SalesStatus,
h.documentstatus AS DocStatus,
h.salestype AS SalesType,
CASE WHEN w.title='Sales Manager' THEN c.employeeresponsible ELSE w.salesmanager END  AS SalesManager,
CONCAT(h.custaccount,' - ',c.custname) AS Customer,
h.customerref AS Reference,
h.shippingdaterequested AS RequestedShippingDate,
CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
h.createddatetime AS OrderDate,
h.salesresponsible AS SalesRep,
l.itemid AS ItemNo,
CONCAT(l.itemid,' - ',p.name) AS Item,
h.inventlocationid AS Warehouse,
l.inventbatchid AS BatchNum,
l.netamount AS Sales,

CASE WHEN h.salesstatus!='Invoiced' AND cs.cost=0 THEN l.cost ELSE cs.cost*-1 END AS Cost,
--CASE WHEN l.estmarginpercent=-9999999999999999.000000 THEN l.cost
--	ELSE l.netamount*(100-l.estmarginpercent)/100 END AS Cost,

l.netamount + CASE WHEN h.salesstatus!='Invoiced' AND cs.cost=0 THEN l.cost*-1 ELSE cs.cost END AS Margin,
--l.netamount - CASE WHEN l.estmarginpercent=-9999999999999999.000000 THEN l.cost ELSE l.netamount*(100-l.estmarginpercent)/100 END AS Margin,


l.salesqty AS Qty_sales,
l.salesprice AS UnitPrice_sales,

CASE WHEN l.salesqty!=0 THEN
	CASE WHEN h.salesstatus!='Invoiced' AND cs.cost=0 THEN l.cost ELSE cs.cost*-1 END/l.salesqty 
	ELSE NULL END AS UnitCost_sales,
--CASE WHEN l.salesqty!=0 THEN
--	CASE WHEN l.estmarginpercent=-9999999999999999.000000 THEN l.cost ELSE l.netamount*(100-l.estmarginpercent)/100 END/l.salesqty 
--	ELSE NULL END AS UnitCost_sales,

l.salesunit AS Unit_sales,

l.invqty AS Qty_inv,
CASE WHEN l.invqty!=0 THEN l.netamount/l.invqty ELSE NULL END AS UnitPrice_inv,



CASE WHEN l.invqty!=0 THEN 
	CASE WHEN h.salesstatus!='Invoiced' AND cs.cost=0 THEN l.cost ELSE cs.cost*-1 END/l.invqty
	ELSE NULL END AS UnitCost_inv,

--CASE WHEN l.invqty!=0 THEN 
--	CASE WHEN l.estmarginpercent=-9999999999999999.000000 THEN l.cost ELSE l.netamount*(100-l.estmarginpercent)/100 END/l.invqty
--	ELSE NULL END AS UnitCost_inv,

p.inventoryunit AS Unit_inv,

CASE WHEN p.iscwproduct=1 THEN l.cwqty ELSE l.invqty/ISNULL(u.factor,1) END AS Qty_pur,

CASE WHEN p.iscwproduct=1 AND l.cwqty!=0 THEN l.netamount/l.cwqty
	WHEN l.invqty!=0 THEN l.netamount/l.invqty*ISNULL(u.factor,1) 
	ELSE NULL END AS UnitPrice_pur,

CASE WHEN p.iscwproduct=1 AND l.cwqty!=0 THEN 
	CASE WHEN h.salesstatus!='Invoiced' AND cs.cost=0 THEN l.cost ELSE cs.cost*-1 END/l.cwqty
	WHEN l.invqty!=0 THEN 
	CASE WHEN h.salesstatus!='Invoiced' AND cs.cost=0 THEN l.cost ELSE cs.cost*-1 END/l.invqty*ISNULL(u.factor,1)
	ELSE NULL END AS UnitCost_pur,

--CASE WHEN l.invqty!=0 THEN 
--	CASE WHEN l.estmarginpercent=-9999999999999999.000000 THEN l.cost ELSE l.netamount*(100-l.estmarginpercent)/100 END/l.invqty*ISNULL(u.factor,1)
--	ELSE NULL END AS UnitCost_pur,

CASE WHEN p.iscwproduct=1 THEN p.cwunit ELSE p.purchaseunit END AS Unit_pur

FROM master.sales_orders_header h
INNER JOIN master.sales_orders_line l ON h.ordernumber=l.ordernumber
LEFT JOIN master.fiscal_period f ON f.startdate<=CAST(h.createddatetime AS DATE) AND f.enddate>=CAST(h.createddatetime AS DATE)
LEFT JOIN master.customers c ON c.accountnum=h.custaccount
LEFT JOIN master.products p ON p.itemnumber=l.itemid
LEFT JOIN master.products_unit_conversion u ON u.itemid=l.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
LEFT JOIN (
	SELECT itemid,lotid, SUM(costamountposted+costamountadjustment) AS cost
	FROM master.inventory_transactions
	WHERE type='Sales order'
	GROUP BY itemid,lotid
) cs ON cs.itemid=l.itemid AND cs.lotid=l.inventtransid
LEFT JOIN master.workers w ON w.personnelnumber=c.emprespnumber
WHERE h.documentstatus!='Invoice'
AND h.salesstatus!='Canceled'
) AS Temp


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Location

-- CELL ********************

-- Location
--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportLocation;
DELETE FROM Reporting.master.ItemSearchReportLocation;

With NextArrival AS (
    SELECT * ,
    ROW_NUMBER()OVER(
        PARTITION BY ItemNo,Site,Warehouse
        ORDER BY CASE WHEN Type NOT IN ('Purchase order','Goods in transit') THEN DATEADD(year,1,ETADate) ELSE ETADate END
    ) AS Pick
    FROM (

    
        SELECT t.itemid AS ItemNo,
        CASE WHEN h.confirmeddlvdate!='1900-01-01' AND type='Purchase order'
            THEN h.confirmeddlvdate
            WHEN h.requestedreceiptdate!='1900-01-01' AND type='Purchase order' 
            THEN h.requestedreceiptdate
            WHEN t.type='Goods in transit' AND g.transtype='Purchase order' AND po.confirmeddlvdate!='1900-01-01'
            THEN po.confirmeddlvdate
            WHEN t.type='Goods in transit' AND g.transtype='Purchase order'
            THEN po.requestedreceiptdate
            ELSE t.dateexpected END AS ETADate,
        t.type AS Type,
        CASE WHEN t.type='Goods in transit' AND g.transtype='Purchase order'
        THEN g.transrefid ELSE t.referenceid END AS OrderNum,
        t.inventsiteid AS Site,
        t.inventlocationid AS Warehouse,
        t.qty AS Ordered,
        t.cwqty AS Ordered_cw
        FROM master.inventory_transactions t
        LEFT JOIN master.purchase_orders_header h ON h.ordernumber=t.referenceid
        LEFT JOIN master.goods_in_transit_orders g On g.inventtransid=t.lotid
        LEFT JOIN master.purchase_orders_header po ON po.ordernumber=g.transrefid AND g.transtype='Purchase order'
        WHERE receipt IN ('Ordered') 
        AND referenceid NOT IN (
            SELECT ordernumber
            FROM master.purchase_orders_header
            WHERE purchstatus='Canceled'
            OR approvalstatus IN ('Draft','Rejected','In review')
        )
        
        UNION ALL

        -- GIT
        SELECT t.itemid AS ItemNo,
        CASE WHEN type='Goods in transit' AND g.transtype='Purchase order' AND po.confirmeddlvdate!='1900-01-01'
        THEN po.confirmeddlvdate
        WHEN type='Goods in transit' AND g.transtype='Purchase order'
        THEN po.requestedreceiptdate ELSE t.dateexpected END AS ETADate,
        t.type AS Type,
        CASE WHEN type='Goods in transit' AND g.transtype='Purchase order'
        THEN g.transrefid ELSE t.referenceid END AS OrderNum,
        t.inventsiteid AS Site,
        t.inventlocationid AS Warehouse,
        t.qty AS Ordered,
        t.cwqty AS Ordered_cw
        FROM master.inventory_transactions t
        LEFT JOIN master.products p ON t.itemid=p.itemnumber
        LEFT JOIN master.products_unit_conversion u ON u.itemid=t.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
        LEFT JOIN master.goods_in_transit_orders g On g.inventtransid=t.lotid
        LEFT JOIN master.purchase_orders_header po ON po.ordernumber=g.transrefid AND g.transtype='Purchase order'
        WHERE t.issue='Reserved physical'
    
    ) AS Temp
    



),
RecentCost AS (
    SELECT * FROM (
        SELECT t.itemid AS ItemNo,
        t.inventsiteid AS Site,
        t.inventlocationid AS Warehouse,
        t.costamountposted+t.costamountadjustment AS Cost,

        t.qty AS Qty_inv,

        CASE WHEN p.iscwproduct=1 THEN t.cwqty ELSE t.qty/ISNULL(u.factor,1) END AS Qty_pur,
        --t.qty/ISNULL(u.factor,1) AS Qty_pur,

        (t.costamountposted+t.costamountadjustment)/t.qty AS RecentCost_inv,

        CASE WHEN p.iscwproduct=1 THEN (t.costamountposted+t.costamountadjustment)/t.cwqty 
            ELSE (t.costamountposted+t.costamountadjustment)/t.qty*ISNULL(u.factor,1) END AS RecentCost_pur,
        --(t.costamountposted+t.costamountadjustment)/t.qty*ISNULL(u.factor,1) AS RecentCost_pur,
        t.recid,
        ROW_NUMBER()OVER(PARTITION BY t.itemid,t.inventsiteid,t.inventlocationid ORDER BY  t.recid DESC) AS Pick
        FROM master.inventory_transactions t
        LEFT JOIN master.products p ON t.itemid=p.itemnumber
        LEFT JOIN master.products_unit_conversion u ON u.itemid=t.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
        WHERE t.datefinancial!='1900-01-01' AND ((p.iscwproduct=0 AND t.qty>0) OR (p.iscwproduct=1 AND t.cwqty>0))
    ) AS Temp
    WHERE Pick=1
),
OnOrderAdj AS (
   SELECT t.inventsiteid AS [Site],
    t.inventlocationid AS [Warehouse],
    t.itemid AS [ItemNo],
    t.[type] AS [TransType],
    t.referenceid AS [TransRefId],
    t.batchid AS [BatchId],
    t.lotid AS [LotId],
    CASE WHEN t.type='Sales order' THEN s.documentstatus 
        WHEN t.type='Transfer order shipment' THEN toh.transferstatus
        WHEN t.type='Purchase order' THEN poh.purchstatus
        WHEN t.type IN ('Transaction','BOM line','Transfer') AND inv.posted=0 THEN 'Not posted'
    ELSE NULL END AS DocStatus,
    CASE WHEN t.type='Sales order' AND s.documentstatus IN ('Invoice') THEN 0
        WHEN t.type='Sales order' AND s.salesstatus IN ('Canceled') THEN 0
        WHEN t.type='Purchase order' AND poh.purchstatus IN ('Canceled') THEN 0
        ELSE t.qty*-1 END AS OnOrderAdj_inv,
    CASE WHEN t.type='Sales order' AND s.documentstatus IN ('Invoice') THEN t.qty*-1
        WHEN t.type='Sales order' AND s.salesstatus IN ('Canceled') THEN t.qty*-1
        WHEN t.type='Purchase order' AND poh.purchstatus IN ('Canceled') THEN t.qty*-1
        ELSE 0 END AS InvBO_inv,
    CASE WHEN t.type='Sales order' AND s.documentstatus IN ('Invoice') THEN 0
        WHEN t.type='Sales order' AND s.salesstatus IN ('Canceled') THEN 0
        WHEN t.type='Purchase order' AND poh.purchstatus IN ('Canceled') THEN 0
        ELSE t.cwqty*-1 END AS OnOrderAdj_cw,
    CASE WHEN t.type='Sales order' AND s.documentstatus IN ('Invoice') THEN t.cwqty*-1
        WHEN t.type='Sales order' AND s.salesstatus IN ('Canceled') THEN t.cwqty*-1
        WHEN t.type='Purchase order' AND poh.purchstatus IN ('Canceled') THEN t.cwqty*-1
        ELSE 0 END AS InvBO_cw
    FROM master.inventory_transactions t
    LEFT JOIN master.sales_orders_header s ON t.referenceid=s.ordernumber AND t.type='Sales order'
    LEFT JOIN master.transfer_orders_header toh ON toh.transferid=t.referenceid AND t.type='Transfer order shipment'
    LEFT JOIN master.purchase_orders_header poh ON poh.ordernumber=t.referenceid AND t.type='Purchase order'
    LEFt JOIN master.inventory_journal_header inv ON inv.journalid=t.referenceid
    WHERE issue='On order'
)
INSERT INTO Reporting.master.ItemSearchReportLocation(
    Site,Warehouse,WHName,ItemNo,Item,Cost,
    ReservePhysical_inv,AvailPhysical_inv,
    OnOrdered_inv,OnOrder_inv,OnOrderAdj_inv,InvBO_inv,RecentCost_inv,InvUnit,
    ReservePhysical_pur,AvailPhysical_pur,
    OnOrdered_pur,OnOrder_pur,OnOrderAdj_pur,InvBO_pur,RecentCost_pur,PurUnit,
    ModifiedOn,NextArrival
)
SELECT i.site AS Site,
i.location AS Warehouse,
w.name AS WHName,
i.itemid AS ItemNo,
CONCAT(i.itemid,' - ',p.name) AS Item, 
SUM(i.fincostamount) AS Cost,

SUM(i.reservphysical) AS ReservePhysical_inv,
SUM(i.availphysical) AS AvailPhysical_inv,
SUM(ordered) AS OnOrdered_inv,
SUM(onorder) AS OnOrder_inv,
ISNULL(a.OnOrderAdj_inv,0) AS OnOrderAdj_inv,
ISNULL(a.InvBO_inv,0) AS InvBO_inv,
c.RecentCost_inv,
p.inventoryunit AS InvUnit,

CASE WHEN p.iscwproduct=1 then SUM(i.pdscwreservphysical) ELSE SUM(i.reservphysical)/ISNULL(u.factor,1) END AS ReservePhysical_pur,
CASE WHEN p.iscwproduct=1 then SUM(i.pdscwavailphysical) ELSE SUM(i.availphysical)/ISNULL(u.factor,1) END AS AvailPhysical_pur,
CASE WHEN p.iscwproduct=1 then SUM(i.pdscwordered) ELSE SUM(ordered)/ISNULL(u.factor,1) END AS OnOrdered_pur,
CASE WHEN p.iscwproduct=1 then SUM(i.pdscwonorder) ELSE SUM(onorder)/ISNULL(u.factor,1) END AS OnOrder_pur,
CASE WHEN p.iscwproduct=1 then ISNULL(a.OnOrderAdj_cw,0) ELSE ISNULL(a.OnOrderAdj_inv,0)/ISNULL(u.factor,1) END AS OnOrderAdj_pur,
CASE WHEN p.iscwproduct=1 then ISNULL(a.InvBO_cw,0) ELSE ISNULL(a.InvBO_inv,0)/ISNULL(u.factor,1) END AS InvBO_pur,
c.RecentCost_pur,
CASE WHEN p.iscwproduct=1 then p.cwunit ELSE p.purchaseunit END AS PurUnit,

MAX(i.modifiedon) AS ModifiedOn,
CASE WHEN n.OrderNum is not null THEN CONCAT(n.OrderNum, ' [',CAST(n.ETADate AS DATE),']') ELSE NULL END AS NextArrival
--INTO Reporting.master.ItemSearchReportLocation
FROM master.inventory_onhand i
LEFT JOIN (
    SELECT Site,Warehouse,ItemNo,
    SUM(OnOrderAdj_inv) AS OnOrderAdj_inv,SUM(InvBO_inv) AS InvBO_inv,
    SUM(OnOrderAdj_cw) AS OnOrderAdj_cw,SUM(InvBO_cw) AS InvBO_cw
    FROM OnOrderAdj
    GROUP BY Site,Warehouse,ItemNo
) a ON a.ItemNo=i.itemid AND a.Site=i.site AND a.Warehouse=i.location
LEFT JOIN master.warehouses w ON w.inventlocationid=i.location
LEFT JOIN NextArrival n ON n.Site=i.site AND n.Warehouse=i.location AND i.itemid=n.ItemNo AND n.Pick=1
LEFt JOIN RecentCost c ON c.ItemNo=i.itemid AND c.Warehouse=i.location AND i.site=c.Site
LEFT JOIN master.products p ON i.itemid=p.itemnumber
LEFT JOIN master.products_unit_conversion u ON u.itemid=i.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
WHERE i.inventstatusid='Available' 
GROUP BY i.[site],i.location,w.name,i.itemid,p.inventoryunit,p.purchaseunit,p.name,a.OnOrderAdj_inv,a.InvBO_inv,a.OnOrderAdj_cw,a.InvBO_cw,
CASE WHEN n.OrderNum is not null THEN CONCAT(n.OrderNum, ' [',CAST(n.ETADate AS DATE),']') ELSE NULL END,
ISNULL(u.factor,1),
c.RecentCost_inv,
c.RecentCost_pur,
p.cwunit,p.iscwproduct
HAVING SUM(i.fincostamount)!=0 OR SUM(i.availphysical)!=0 OR SUM(ordered)!=0 OR SUM(onorder)!=0 OR SUM(i.reservphysical)!=0


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### On Order Transactions

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportOnOrderTrans;
DELETE FROM Reporting.master.ItemSearchReportOnOrderTrans;

INSERT INTO Reporting.master.ItemSearchReportOnOrderTrans(
    Site,Warehouse,ItemNo,TransType,TransRefId,BatchId,LotId,DocStatus,Qty_inv,Unit_inv,Qty_pur,Unit_pur,DateExpected,CreatedDate,CreatedBy
)
SELECT t.inventsiteid AS [Site],
    t.inventlocationid AS [Warehouse],
    t.itemid AS [ItemNo],
    t.[type] AS [TransType],
    t.referenceid AS [TransRefId],
    t.batchid AS [BatchId],
    t.lotid AS [LotId],
    CASE WHEN t.type='Sales order' AND s.salesstatus='Canceled' THEN CONCAT(s.documentstatus,' (',s.salesstatus,')') 
        WHEN t.type='Sales order' THEN s.documentstatus
        WHEN t.type='Transfer order shipment' THEN toh.transferstatus
        WHEN t.type='Purchase order' THEN poh.purchstatus
        WHEN t.type IN ('Transaction','BOM line','Transfer') AND inv.posted=0 THEN 'Not posted'
    ELSE NULL END AS DocStatus,
    t.qty*-1 AS Qty_inv,
    p.inventoryunit AS Unit_inv,
    CASE WHEN p.iscwproduct=1 THEN t.cwqty*-1 ELSE t.qty*-1/(ISNULL(u.factor,1)) END AS Qty_pur,
    CASE WHEN p.iscwproduct=1 THEN p.cwunit ELSE p.purchaseunit END AS Unit_pur,
    t.dateexpected AS DateExpected,
    t.dateexpected AS CreatedDate,
    ISNULL(ISNULL(ISNULL(s.salesresponsible,toh.createdby),poh.createdby),NULL) AS CreatedBy
    --INTO Reporting.master.ItemSearchReportOnOrderTrans
    FROM master.inventory_transactions t
    LEFT JOIN master.sales_orders_header s ON t.referenceid=s.ordernumber AND t.type='Sales order'
    LEFT JOIN master.transfer_orders_header toh ON toh.transferid=t.referenceid AND t.type='Transfer order shipment'
    LEFT JOIN master.purchase_orders_header poh ON poh.ordernumber=t.referenceid AND t.type='Purchase order'
    LEFt JOIN master.inventory_journal_header inv ON inv.journalid=t.referenceid
    LEFT JOIN master.products p ON t.itemid=p.itemnumber
    LEFt JOIN master.products_unit_conversion u ON u.itemid=t.itemid AND u.fromunit=p.purchaseunit ANd u.tounit=p.inventoryunit
    WHERE issue='On order'


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Bin Location

-- CELL ********************

-- Bin Location
--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportBinLocation;
DELETE FROM Reporting.master.ItemSearchReportBinLocation;


INSERT INTO Reporting.master.ItemSearchReportBinLocation (
    Site,Warehouse,WHName,BinLable,ItemNo,Item,BatchNumber,PONumber,WMSExpiryDate,D365ExpiryDate,D365BestBeforeDate,Qty_inv,InvUnit,Qty_pur,PurchUnit
)
SELECT RIGHT(LEFT(w.EXTENDED,CHARINDEX('/',w.EXTENDED)+2),2) AS [Site],
	w.WAREHOUSE AS Warehouse,
    wh.name AS WHName,
	w.[BINLABEL] AS BinLable,
	w.[PRODUCT] AS ItemNo,
	CONCAT(w.[PRODUCT],' - ',p.[name]) AS Item,
	CASE WHEN LEN(w.EXTENDED)-LEN(REPLACE(w.EXTENDED, '/', ''))=2 THEN RIGHT(w.[EXTENDED],CHARINDEX('/',REVERSE(EXTENDED))-1) ELSE '' END AS BatchNumber,
	w.[PO_NUM] AS PONumber,
	CAST(w.[DATECREATE] AS DATE) AS WMSExpiryDate,
	CAST(b.expdate AS DATE) AS D365ExpiryDate,
	CAST(b.bestbeforedate AS DATE) AS D365BestBeforeDate,
	QUANTITY*PACKSIZE AS Qty_inv,
	p.inventoryunit AS InvUnit,
	QUANTITY*PACKSIZE/ISNULL(u.factor,1) AS Qty_pur,
	p.purchaseunit AS PurchUnit
--INTO Reporting.master.ItemSearchReportBinLocation
FROM [LH_CSF_D365_Insights].[wms].[BINLOCAT] w
INNER JOIN [LH_CSF_D365_Insights].[master].[products] p ON w.PRODUCT=p.itemnumber
LEFT JOIN [LH_CSF_D365_Insights].[master].[inventory_batches] b ON b.itemid=w.PRODUCT ANd b.batchid=RIGHT(w.[EXTENDED],CHARINDEX('/',REVERSE(EXTENDED))-1)
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] u ON u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit AND u.itemid=w.[PRODUCT]
LEFT JOIN [LH_CSF_D365_Insights].[master].[warehouses] wh ON wh.inventlocationid=w.WAREHOUSE

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Batch Location

-- CELL ********************

-- Batch Location

--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportBatchLocation;
DELETE FROM Reporting.master.ItemSearchReportBatchLocation;

With BatchOrigin AS (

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
OnOrderAdj AS (
   SELECT  t.inventsiteid AS [Site],
    t.inventlocationid AS [Warehouse],
    t.itemid AS [ItemNo],
    t.[type] AS [TransType],
    t.referenceid AS [TransRefId],
    t.batchid AS [BatchId],
    t.lotid AS [LotId],
    CASE WHEN t.type='Sales order' THEN s.documentstatus 
        WHEN t.type='Transfer order shipment' THEN toh.transferstatus
        WHEN t.type='Purchase order' THEN poh.purchstatus
        WHEN t.type IN ('Transaction','BOM line','Transfer') AND inv.posted=0 THEN 'Not posted'
    ELSE NULL END AS DocStatus,
    CASE WHEN t.type='Sales order' AND s.documentstatus IN ('Invoice') THEN 0
        WHEN t.type='Sales order' AND s.salesstatus IN ('Canceled') THEN 0
        WHEN t.type='Purchase order' AND poh.purchstatus IN ('Canceled') THEN 0
        ELSE t.qty*-1 END AS OnOrderAdj_inv,
    CASE WHEN t.type='Sales order' AND s.documentstatus IN ('Invoice') THEN t.qty*-1
        WHEN t.type='Sales order' AND s.salesstatus IN ('Canceled') THEN t.qty*-1
        WHEN t.type='Purchase order' AND poh.purchstatus IN ('Canceled') THEN t.qty*-1
        ELSE 0 END AS InvBO_inv,
    CASE WHEN t.type='Sales order' AND s.documentstatus IN ('Invoice') THEN 0
        WHEN t.type='Sales order' AND s.salesstatus IN ('Canceled') THEN 0
        WHEN t.type='Purchase order' AND poh.purchstatus IN ('Canceled') THEN 0
        ELSE t.cwqty*-1 END AS OnOrderAdj_cw,
    CASE WHEN t.type='Sales order' AND s.documentstatus IN ('Invoice') THEN t.cwqty*-1
        WHEN t.type='Sales order' AND s.salesstatus IN ('Canceled') THEN t.cwqty*-1
        WHEN t.type='Purchase order' AND poh.purchstatus IN ('Canceled') THEN t.cwqty*-1
        ELSE 0 END AS InvBO_cw
    FROM master.inventory_transactions t
    LEFT JOIN master.sales_orders_header s ON t.referenceid=s.ordernumber AND t.type='Sales order'
    LEFT JOIN master.transfer_orders_header toh ON toh.transferid=t.referenceid AND t.type='Transfer order shipment'
    LEFT JOIN master.purchase_orders_header poh ON poh.ordernumber=t.referenceid AND t.type='Purchase order'
    LEFt JOIN master.inventory_journal_header inv ON inv.journalid=t.referenceid
    WHERE issue='On order'
)

INSERT INTO Reporting.master.ItemSearchReportBatchLocation (
    Site,Warehouse,WHName,ItemNo,Item,BatchNumber,PONumber,Vendor,ExpiryDate,BestBeforeDate,Cost,
    ReservePhysical_inv,AvailPhysical_inv,OnOrdered_inv,OnOrder_inv,OnOrderAdj_inv,InvBO_inv,InvUnit,
    ReservePhysical_pur,AvailPhysical_pur,OnOrdered_pur,OnOrder_pur,OnOrderAdj_pur,InvBO_pur,PurUnit
)
SELECT i.site AS Site,
i.location AS Warehouse,
w.name AS WHName,
i.itemid AS ItemNo,
CONCAT(i.itemid,' - ',p.name) AS Item,
i.inventbatchid AS BatchNumber,
bo.referenceid AS PONumber,
iv.OrderAccount AS Vendor,
b.expdate AS ExpiryDate,
b.bestbeforedate AS BestBeforeDate,
SUM(i.fincostamount) AS Cost,

SUM(i.reservphysical) AS ReservePhysical_inv,
SUM(i.availphysical) AS AvailPhysical_inv,
SUM(ordered) AS OnOrdered_inv,
SUM(onorder) AS OnOrder_inv,
ISNULL(a.OnOrderAdj_inv,0) AS OnOrderAdj_inv,
ISNULL(a.InvBO_inv,0) AS InvBO_inv,
p.inventoryunit AS InvUnit,

CASE WHEN p.iscwproduct=1 THEN SUM(i.pdscwreservphysical) ELSE SUM(i.reservphysical)/ISNULL(u.factor,1) END AS ReservePhysical_pur,
CASE WHEN p.iscwproduct=1 THEN SUM(i.pdscwavailphysical) ELSE SUM(i.availphysical)/ISNULL(u.factor,1) END AS AvailPhysical_pur,
CASE WHEN p.iscwproduct=1 THEN SUM(i.pdscwordered) ELSE SUM(ordered)/ISNULL(u.factor,1) END AS OnOrdered_pur,
CASE WHEN p.iscwproduct=1 THEN SUM(i.pdscwonorder) ELSE SUM(onorder)/ISNULL(u.factor,1) END AS OnOrder_pur,
CASE WHEN p.iscwproduct=1 THEN SUM(ISNULL(a.OnOrderAdj_cw,0)) ELSE ISNULL(a.OnOrderAdj_inv,0)/ISNULL(u.factor,1) END AS OnOrderAdj_pur,
CASE WHEN p.iscwproduct=1 THEN SUM(ISNULL(a.InvBO_cw,0)) ELSE ISNULL(a.InvBO_inv,0)/ISNULL(u.factor,1) END AS InvBO_pur,
CASE WHEN p.iscwproduct=1 THEN p.cwunit ELSE p.purchaseunit END AS PurUnit

--INTO Reporting.master.ItemSearchReportBatchLocation
FROM master.inventory_onhand i
LEFT JOIN (
	SELECT Site,Warehouse,ItemNo,BatchId,
        SUM(OnOrderAdj_inv) AS OnOrderAdj_inv,SUM(InvBO_inv) AS InvBO_inv,
        SUM(OnOrderAdj_cw) AS OnOrderAdj_cw,SUM(InvBO_cw) AS InvBO_cw
	FROM OnOrderAdj
	GROUP BY Site,Warehouse,ItemNo,BatchId
) a ON i.itemid=a.ItemNo AND i.site=a.Site AND i.location=a.Warehouse AND ISNULL(i.inventbatchid,'BLANK')=ISNULL(a.BatchId,'BLANK')
LEFT JOIN master.products p ON i.itemid=p.itemnumber
LEFT JOIN master.warehouses w ON w.inventlocationid=i.location
LEFT JOIN master.inventory_batches b ON b.itemid=i.itemid AND b.batchid=i.inventbatchid
LEFT JOIN master.products_unit_conversion u ON u.itemid=i.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
LEFT JOIN BatchOrigin bo ON bo.itemid=i.itemid AND bo.batchid=i.inventbatchid
LEFT JOIN Reporting.master.InventoryBatchVendor iv ON iv.ItemNo=i.itemid AND iv.BatchId=i.inventbatchid
GROUP BY i.[site],i.location,w.name,i.itemid,p.inventoryunit,p.purchaseunit,p.name,ISNULL(u.factor,1),i.inventbatchid,b.expdate,bo.referenceid,b.bestbeforedate,
a.OnOrderAdj_inv,a.InvBO_inv,iv.OrderAccount,p.iscwproduct,p.cwunit
HAVING SUM(i.fincostamount)!=0 OR SUM(i.availphysical)!=0 OR SUM(ordered)!=0 OR SUM(onorder)!=0 OR SUM(i.reservphysical)!=0


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Similar Product

-- CELL ********************

-- Similar Products
--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportSimilar;
DELETE FROM Reporting.master.ItemSearchReportSimilar;
INSERT INTO Reporting.master.ItemSearchReportSimilar(
    Site,ItemNo_org,ItemNo,ItemName,ChineseName,Country,Brand,ChineseBrand,AvailPhysical,OnOrder,Unit,NextArrival
)
SELECT s.Site,p1.itemnumber AS ItemNo_org,p2.itemnumber AS ItemNo,p2.name AS ItemName,
p2.prodnamechi AS ChineseName,p2.origcountryid AS Country,p2.brand AS Brand,p2.chibrand AS ChineseBrand,
ISNULL(i.AvailPhysical,0) AS AvailPhysical,ISNULL(i.OnOrder,0) AS OnOrder,p2.purchaseunit AS Unit,ISNULL(i.NextArrival,'') AS NextArrival
--INTO Reporting.master.ItemSearchReportSimilar
FROM master.products p1
LEFT JOIN master.products p2 ON p1.subcategory=p2.subcategory AND p1.brand=p2.brand
CROSS JOIN (SELECT distinct inventsiteid AS Site FROM master.warehouses) s
LEFT JOIN (
	SELECT Site,ItemNo,
	SUM(AvailPhysical_pur) AS AvailPhysical,
	SUM(OnOrder_pur) AS OnOrder,
	RIGHT(MIN(CASE WHEN RIGHT(Warehouse,3) = '01A' THEN CONCAT('1-',NextArrival) ELSE CONCAT('2-',NextArrival) END),
	LEN(MIN(CASE WHEN RIGHT(Warehouse,3) = '01A' THEN CONCAT('1-',NextArrival)  ELSE CONCAT('2-',NextArrival) END))-2) AS NextArrival
	FROM Reporting.master.ItemSearchReportLocation
	GROUP BY Site,ItemNo
) i ON i.ItemNo=p2.itemnumber AND i.Site=s.Site
WHERE p1.itemnumber!=p2.itemnumber 
ORDER BY p2.itemnumber



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Similar Product Image

-- CELL ********************

-- Similar Products Images

--DROP TABLE IF EXISTS Reporting.master.ItemSearchReportSimilarImages;
DELETE FROM Reporting.master.ItemSearchReportSimilarImages;
INSERT INTO Reporting.master.ItemSearchReportSimilarImages(
    ItemNo,ImgChopped,[Order]
)
SELECT itemcode AS ItemNo,image AS ImgChopped,[order] AS [Order] 
--INTO Reporting.master.ItemSearchReportSimilarImages
FROM master.products_images_sharepoint
WHERE itemcode IN (SELECT itemnumber FROM master.products)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
