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

-- ###### Customers

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.CustomerInformationCustomers;
DELETE FROM Reporting.master.CustomerInformationCustomers;
INSERT INTO Reporting.master.CustomerInformationCustomers(
	CustomerCode,Customer,CustomerName,InvAcct,CustomerSince,
	SalesRep,SalesManager,PaymentTerm,PaymMethod,CreditLimit,Site,
	BusinessUnit,Market,Industry,Types,Banner,[Group],Segment,Subsegment,
	SalesDistrict,LineOfBusiness,
	DeliveryMode,SalesTax,PriceList,RebateGroup,CashDiscount,TotalDiscount
)
SELECT c.accountnum AS CustomerCode,
CONCAT(c.accountnum,' - ', c.custname,' (',c.searchname,')') AS Customer,
c.custname AS CustomerName,
CASE WHEN c.invoiceaccount is not null 
	THEN CONCAT(c.invoiceaccount,' - ',ci.custname)
	ELSE CONCAT(c.accountnum,' - ', c.custname) END AS InvAcct,
c.customersince AS CustomerSince,
c.employeeresponsible AS SalesRep,
CASE WHEN w.title='Sales Manager' THEN c.employeeresponsible ELSE w.salesmanager END AS SalesManager,
CONCAT(c.paymtermid,' - ',c.paymterm) AS PaymentTerm,
c.paymmode AS PaymMethod,
c.creditmax AS CreditLimit,
CASE WHEN c.accountnum='C003798' OR c.custname like '%- B' THEN 'AB' ELSE c.inventsiteid END AS Site,
CONCAT(fd.businessunitcode,' - ',fd.businessunit) BusinessUnit,
CONCAT(fd.marketcode,' - ',fd.market) AS Market,
CONCAT(fd.industrycode,' - ',fd.industry) AS Industry,
CONCAT(fd.typescode,' - ',fd.types) AS Types,
CONCAT(fd.bannercode,' - ',fd.banner) AS Banner,
CASE WHEN fd.bannercode BETWEEN '0001' AND '0008' THEN 'National'
    WHEN fd.types='Food Service' THEN 'Food Service'
    WHEN fd.types='Seafood' THEN 'Seafood'
    ELSE fd.market END AS [Group],
c.segmentid AS Segment,
CONCAT(c.subsegmentid,' - ',c.subsegment) AS Subsegment,
c.salesdistrict AS SalesDistrict,
CONCAT(c.lineofbusinessid,' - ',c.lineofbusiness) AS LineOfBusiness,
c.dlvmode AS DeliveryMode,
c.taxgroup AS SalesTax,
c.pricegroup AS PriceList,
r.rebategroup AS RebateGroup,
c.cashdisc AS CashDiscount,
c.totaldisc AS TotalDiscount
--INTO Reporting.master.CustomerInformationCustomers
FROM master.customers c 
LEFT JOIN master.customers ci ON ci.accountnum=c.invoiceaccount
LEFT JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
LEFT JOIN (
	SELECT accountnum,
	STRING_AGG(rebategroupid,', ') WITHIN GROUP (ORDER BY rebategroupid) AS rebategroup
	FROM master.customers_rebate_group
	GROUP BY accountnum
) r ON r.accountnum=c.accountnum
LEFT JOIN master.workers w ON w.personnelnumber=c.emprespnumber


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Price List

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.CustomerInformationPriceList;
DELETE FROM Reporting.master.CustomerInformationPriceList;
INSERT INTO Reporting.master.CustomerInformationPriceList(
    Site,PriceList,Item,ItemNameChi,Amount,Unit,FromDate,ToDate,BottomPrice
)
SELECT CASE WHEN LEFT(accountrelation,2) IN ('BC','AB','ON') THEN LEFT(accountrelation,2)
    ELSE '' END AS Site,
accountrelation AS PriceList,
CONCAT(itemrelation,' - ',p.name,' (',p.searchname,')') AS Item,
p.prodnamechi AS ItemNameChi,
amount AS Amount,
unitid AS Unit,
CASE WHEN fromdate='1900-01-01' THEN NULL ELSE fromdate END AS FromDate,
CASE WHEN todate='1900-01-01' THEN NULL ELSE todate END AS ToDate,
b.bottomprice AS BottomPrice
--INTO Reporting.master.CustomerInformationPriceList
FROM master.products_sales_price_list s
LEFT JOIN master.products p ON s.itemrelation=p.itemnumber
LEFT JOIN (
        SELECT o.itemnumber,o.site,o.bottomprice,p.salesunit
        FROM master.products_order_setting o
        INNER JOIN master.products p  ON p.itemnumber=o.itemnumber 
    ) b ON b.itemnumber=itemrelation AND unitid=b.salesunit
        AND (b.site=LEFT(accountrelation,2) OR (b.site='BC' AND LEFT(accountrelation,2) NOT IN ('AB','BC','ON')))


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Customer Invoices (D365)

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.CustomerInformationInvoicesTemp;
DELETE FROM Reporting.master.CustomerInformationInvoicesTemp;

INSERT INTO Reporting.master.CustomerInformationInvoicesTemp (
    [Site],SalesType,InvoiceNum,FiscalYear,FiscalPeriod,FiscalPeriodOrder,InvoiceDate,SalesManager,CustomerCode,
    SalesOrder,Salesperson,ItemNo,Item,BatchNum,ExpiryDate,SalesUnit,Qty_sales,QtyBO_sales,InvUnit,Qty_inv,QtyBO_inv,PurUnit,Qty_pur,QtyBO_pur,
    Sales,Cost,Margin,UnitPrice,UnitPrice_inv,UnitPrice_pur,UnitCost_inv,UnitCost_pur,
    ReturnDisposition--,Pick
)
SELECT * --,DENSE_RANK()OVER(PARTITION BY CustomerCode ORDER BY FiscalPeriodOrder DESC) AS Pick
--INTO Reporting.master.CustomerInformationInvoicesTemp
FROM (
    SELECT CASE WHEN c.custname like '%- A' OR c.custname like '%- B' OR h.custaccount='C003798' THEN 'AB' ELSE h.printmgmtsiteid END AS [Site],
    h.salestype AS SalesType,
    h.invoicenumber AS InvoiceNum,
    f.fiscalyear AS FiscalYear,
    CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
    f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
    CAST(h.invoicedate AS DATE) AS InvoiceDate,
    CASE WHEN w.title='Sales Manager' THEN c.employeeresponsible ELSE w.salesmanager END AS SalesManager,
    h.custaccount AS CustomerCode,
    h.ordernumber AS SalesOrder,
    h.salesresponsible AS Salesperson,
    l.itemid AS ItemNo,
    CONCAT(l.itemid,' - ',p.[name],' (',p.searchname,')') AS Item,
    t.batchid AS BatchNum,
    CAST(t.expiry AS VARCHAR(150)) AS ExpiryDate,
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
    l.returndispositioncodeid AS ReturnDisposition--,
    --DENSE_RANK()OVER(PARTITION BY h.custaccount ORDER BY f.fiscalyear*100+f.fiscalmonth DESC) AS Pick
    FROM master.customer_invoice_header h
    INNER JOIN master.customer_invoice_line l ON h.invoicenumber=l.invoicenumber
    LEFT JOIN (	
		SELECT lotid,SUM(costamountposted) AS costamountposted,SUM(costamountadjustment) AS costamountadjustment,
        STRING_AGG(batchid,', ') WITHIN GROUP (ORDER BY batchid) AS batchid,
        STRING_AGG(CAST(t.expdate AS DATE),', ') WITHIN GROUP (ORDER BY batchid) AS expiry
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
        SUM(deliverremainsales) as QtyBO_sales,
        SUM(deliverremaininvent) AS QtyBO_inv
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
    h.custaccount AS CustomerCode,
    h.ordernumber AS SalesOrder,
    ih.salesresponsible AS Salesperson,
    l.itemid AS ItemNo,
    CONCAT(l.itemid,' - ',p.[name],' (',p.searchname,')') AS Item,
    l.inventbatchid AS BatchNum,
    NULL AS ExpiryDate,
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
    0 AS UnitCost_inv,
    0 AS UnitCost_pur,
    NULL AS ReturnDisposition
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

--DELETE FROM Reporting.master.CustomerInformationInvoices
--WHERE Pick>13;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Customer Invoices (Sage)

-- CELL ********************

-- Sales Invoice (ON)

WITH WMSBatch AS (
    SELECT CLIENTNAME AS Site,PACKSLIP AS SalesOrder,PRODUCT AS  ItemNo,
    STRING_AGG(BATCHNUM ,', ') WITHIN GROUP (ORDER BY BATCHNUM) AS BatchNum,
    STRING_AGG(EXPIRY ,', ') WITHIN GROUP (ORDER BY BATCHNUM) AS Expiry
    FROM (
        SELECT DISTINCT CLIENTNAME,PACKSLIP,PRODUCT,
        CASE WHEN EXTENDED LIKE '%/__/%' THEN RTRIM(SUBSTRING(EXTENDED,105,15)) ELSE RTRIM(SUBSTRING(EXTENDED,102,15)) END AS BATCHNUM,
        CAST(FIFO_DATE AS DATE) AS EXPIRY
        FROM wms.SHIPDETL_ALL
        WHERE PRODUCT NOT IN ('A1','A2','B1','B2')
    ) as tmp
    GROUP BY CLIENTNAME,PACKSLIP,PRODUCT
)
INSERT INTO Reporting.master.CustomerInformationInvoicesTemp (
    [Site],SalesType,InvoiceNum,FiscalYear,FiscalPeriod,FiscalPeriodOrder,InvoiceDate,SalesManager,CustomerCode,
    SalesOrder,Salesperson,ItemNo,Item,BatchNum,ExpiryDate,SalesUnit,Qty_sales,QtyBO_sales,InvUnit,Qty_inv,QtyBO_inv,PurUnit,Qty_pur,QtyBO_pur,
    Sales,Cost,Margin,UnitPrice,UnitPrice_inv,UnitPrice_pur,UnitCost_inv,UnitCost_pur,
    ReturnDisposition--,Pick
)
SELECT * FROM (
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
    CASE WHEN cu.accountnum is not null THEN cu.accountnum
        ELSE h.CUSTOMER END AS CustomerCode,
    h.ORDNUMBER AS SalesOrder,
    ISNULL(sp.name,sp1.NAMEEMPL) AS Salesperson,
    CASE WHEN p.itemnumber is not null 
        THEN p.itemnumber
        ELSE RTRIM(l.ITEM) END AS ItemNo,
    CASE WHEN p.itemnumber is not null 
        THEN CONCAT(p.itemnumber,' - ',p.name,' (',p.searchname,')')
        ELSE CONCAT(RTRIM(l.ITEM),' - ',it.[DESC]) END AS Item,
    b.BatchNum AS BatchNum,
    b.Expiry AS ExpiryDate,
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
    NULL AS ReturnDisposition/*,
    pk.lastPick + DENSE_RANK()OVER(PARTITION BY CASE WHEN cu.accountnum is not null THEN cu.accountnum ELSE h.CUSTOMER END 
        ORDER BY f.fiscalyear*100+f.fiscalmonth DESC) AS Pick*/
    FROM sixnew.OEINVD l
    INNER JOIN sixnew.OEINVH h ON l.INVUNIQ=h.INVUNIQ
    INNER JOIN master.fiscal_period f ON 
        f.startdate<=CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) 
        AND f.enddate>=CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112)
    LEFT JOIN sixnew.ICITEM it ON it.ITEMNO=l.ITEM
    LEFT JOIN (SELECT * FROM sixnew.ICITEMO WHERE OPTFIELD='UNIQUECODE') i ON i.ITEMNO=l.ITEM
    LEFT JOIN master.products p ON p.itemnumber=RTRIM(i.[VALUE])
    LEFT JOIN master.products_unit_conversion u ON u.itemid=p.itemnumber AND u.fromunit=l.INVUNIT AND u.tounit=p.inventoryunit
    LEFT JOIN master.products_unit_conversion u2 ON u2.itemid=p.itemnumber AND u2.fromunit=p.purchaseunit AND u2.tounit=p.inventoryunit
    INNER JOIN (SELECT * FROM sixnew.ARCUSO WHERE OPTFIELD='UNIQUECUST') c ON c.IDCUST=h.CUSTOMER
    INNER JOIN (
        SELECT c.accountnum,c.custname,fd.market,fd.types,fd.banner,fd.bannercode,c.inventsiteid,c.emprespnumber,c.employeeresponsible
        FROM master.customers c
        INNER JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
    ) cu ON cu.accountnum=RTRIM(c.[VALUE]) AND cu.inventsiteid='ON'
    LEFT JOIN (
        SELECT CustomerCode,Site,MAX(Pick) AS lastPick
        FROM Reporting.master.CustomerInformationInvoices
        WHERE FiscalPeriodOrder>=202507
        GROUP BY CustomerCode,Site
    ) pk On pk.CustomerCode=CASE WHEN cu.accountnum is not null THEN cu.accountnum ELSE h.CUSTOMER END 
        AND pk.[Site]='ON'
    LEFT JOIN master.sage_salesperson_mapping sp ON sp.salesperson=h.SALESPER1 AND sp.site='ON'
	LEFT JOIN sixnew.ARSAP sp1 ON sp1.CODESLSP=h.SALESPER1
    LEFT JOIN master.workers w ON w.personnelnumber=cu.emprespnumber
	LEFT JOIN master.workers w2 ON w2.personnelnumber=sp.personnelnumber 
    LEFT JOIN WMSBatch b ON b.Site='ON' AND b.SalesOrder=h.ORDNUMBER AND b.ItemNo=p.itemnumber
    WHERE l.ITEM!='' 
) AS Temp
--WHERE Pick<=13


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

-- Return (ON)
WITH WMSBatch AS (
    SELECT CLIENTNAME AS Site,PACKSLIP AS SalesOrder,PRODUCT AS  ItemNo,
   STRING_AGG(BATCHNUM ,', ') WITHIN GROUP (ORDER BY BATCHNUM) AS BatchNum,
   STRING_AGG(EXPIRY ,', ') WITHIN GROUP (ORDER BY BATCHNUM) AS Expiry
    FROM (
       SELECT DISTINCT CLIENTNAME,PACKSLIP,PRODUCT,
       CASE WHEN EXTENDED LIKE '%/__/%' THEN RTRIM(SUBSTRING(EXTENDED,105,15)) ELSE RTRIM(SUBSTRING(EXTENDED,102,15)) END AS BATCHNUM,
       CAST(FIFO_DATE AS DATE) AS EXPIRY
       FROM wms.SHIPDETL_ALL
       WHERE PRODUCT NOT IN ('A1','A2','B1','B2')
   ) as tmp
   GROUP BY CLIENTNAME,PACKSLIP,PRODUCT
)
INSERT INTO Reporting.master.CustomerInformationInvoicesTemp (
    [Site],SalesType,InvoiceNum,FiscalYear,FiscalPeriod,FiscalPeriodOrder,InvoiceDate,SalesManager,CustomerCode,
    SalesOrder,Salesperson,ItemNo,Item,BatchNum,ExpiryDate,SalesUnit,Qty_sales,QtyBO_sales,InvUnit,Qty_inv,QtyBO_inv,PurUnit,Qty_pur,QtyBO_pur,
    Sales,Cost,Margin,UnitPrice,UnitPrice_inv,UnitPrice_pur,UnitCost_inv,UnitCost_pur,
    ReturnDisposition--,Pick
)
SELECT * FROM (
    SELECT 'ON' AS Site,
    'Returned order' AS SalesType,
    h.CRDNUMBER AS InvoiceNum,
    f.fiscalyear AS FiscalYear,
    CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
    f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
    TRY_CONVERT(DATE, CAST(CAST(h.INVDATE AS INT) AS CHAR(8)), 112) AS InvoiceDate,
    CASE WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
		WHEN w2.title='Sales Manager' THEN w2.[name]
		ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager) END AS SalesManager,
    CASE WHEN cu.accountnum is not null THEN cu.accountnum 
        ELSE RTRIM(h.CUSTOMER) END AS CustomerCode,
    h.ORDNUMBER AS SalesOrder,
    ISNULL(sp.name,sp1.NAMEEMPL) AS Salesperson,
     CASE WHEN p.itemnumber is not null 
        THEN p.itemnumber
        ELSE RTRIM(l.ITEM) END AS ItemNo,
    CASE WHEN p.itemnumber IS NOT NULL
        THEN CONCAT(p.itemnumber,' - ',p.name,' (',p.searchname,')')
        ELSE CONCAT(RTRIM(l.ITEM),' - ',it.[DESC]) END AS Item,
    b.BatchNum AS BatchNum,
    b.Expiry AS ExpiryDate,
    LTRIM(RTRIM(l.CRDUNIT)) AS SalesUnit,
    l.QTYRETURN*-1 AS Qty_sales,
    0 AS QtyBO_sales,
    p.inventoryunit AS InvUnit,
    l.QTYRETURN*-1*ISNULL(u.factor,1) AS Qty_inv,
    0 AS QtyBO_inv,
    p.purchaseunit AS PurUnit,
    l.QTYRETURN*-1*ISNULL(u.factor,1)/ISNULL(u2.factor,1) AS Qty_pur,
    0 AS QtyBO_pur,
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
    NULL AS ReturnDisposition/*,
    1 AS Pick*/
    FROM sixnew.OECRDD l
    INNER JOIN sixnew.OECRDH h ON l.CRDUNIQ=h.CRDUNIQ
    INNER JOIN master.fiscal_period f ON 
        f.startdate<=TRY_CONVERT(DATE, CAST(CAST(h.INVDATE AS INT) AS CHAR(8)), 112)
        AND f.enddate>=TRY_CONVERT(DATE, CAST(CAST(h.INVDATE AS INT) AS CHAR(8)), 112)
    LEFT JOIN sixnew.ICITEM it ON it.ITEMNO=l.ITEM
    LEFT JOIN (SELECT * FROM sixnew.ICITEMO WHERE OPTFIELD='UNIQUECODE') i ON i.ITEMNO=l.ITEM
    LEFT JOIN master.products p ON p.itemnumber=RTRIM(i.[VALUE])
    LEFT JOIN master.products_unit_conversion u ON u.itemid=p.itemnumber AND u.fromunit=LTRIM(RTRIM(l.CRDUNIT)) AND u.tounit=p.inventoryunit
    LEFT JOIN master.products_unit_conversion u2 ON u2.itemid=p.itemnumber AND u2.fromunit=p.purchaseunit AND u2.tounit=p.inventoryunit
    INNER JOIN (SELECT * FROM sixnew.ARCUSO WHERE OPTFIELD='UNIQUECUST') c ON c.IDCUST=h.CUSTOMER
    INNER JOIN (
        SELECT c.accountnum,c.custname,fd.market,fd.types,fd.banner,fd.bannercode,c.inventsiteid,c.emprespnumber,c.employeeresponsible
        FROM master.customers c
        INNER JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
    ) cu ON cu.accountnum=RTRIM(c.[VALUE]) AND cu.inventsiteid='ON'
    INNER JOIN (
        SELECT CustomerCode,Site,MIN(FiscalPeriodOrder) AS lastFP,MAX(Pick) AS lastPick
        FROM Reporting.master.CustomerInformationInvoices
        WHERE SalesType='Sales order'
        GROUP BY CustomerCode,Site
    ) pk On pk.CustomerCode=CASE WHEN cu.accountnum is not null THEN cu.accountnum ELSE RTRIM(h.CUSTOMER) END 
        AND pk.[Site]='ON' AND (f.fiscalyear*100+f.fiscalmonth)>=pk.lastFP
    LEFT JOIN master.sage_salesperson_mapping sp ON sp.salesperson=h.SALESPER1 AND sp.site='ON'
	LEFT JOIN sixnew.ARSAP sp1 ON sp1.CODESLSP=h.SALESPER1
    LEFT JOIN master.workers w ON w.personnelnumber=cu.emprespnumber
	LEFT JOIN master.workers w2 ON w2.personnelnumber=sp.personnelnumber 
	LEFT JOIN WMSBatch b ON b.Site='ON' AND b.SalesOrder=h.ORDNUMBER AND b.ItemNo=p.itemnumber
    WHERE l.ITEM!=''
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
    STRING_AGG(BATCHNUM ,', ') WITHIN GROUP (ORDER BY BATCHNUM) AS BatchNum,
    STRING_AGG(EXPIRY ,', ') WITHIN GROUP (ORDER BY BATCHNUM) AS Expiry
    FROM (
       SELECT DISTINCT CLIENTNAME,PACKSLIP,PRODUCT,
       CASE WHEN EXTENDED LIKE '%/__/%' THEN RTRIM(SUBSTRING(EXTENDED,105,15)) ELSE RTRIM(SUBSTRING(EXTENDED,102,15)) END AS BATCHNUM,
       CAST(FIFO_DATE AS DATE) AS EXPIRY
       FROM wms.SHIPDETL_ALL
       WHERE PRODUCT NOT IN ('A1','A2','B1','B2')
   ) as tmp
   GROUP BY CLIENTNAME,PACKSLIP,PRODUCT
)
INSERT INTO Reporting.master.CustomerInformationInvoicesTemp (
    [Site],SalesType,InvoiceNum,FiscalYear,FiscalPeriod,FiscalPeriodOrder,InvoiceDate,SalesManager,CustomerCode,
    SalesOrder,Salesperson,ItemNo,Item,BatchNum,ExpiryDate,SalesUnit,Qty_sales,QtyBO_sales,InvUnit,Qty_inv,QtyBO_inv,PurUnit,Qty_pur,QtyBO_pur,
    Sales,Cost,Margin,UnitPrice,UnitPrice_inv,UnitPrice_pur,UnitCost_inv,UnitCost_pur,
    ReturnDisposition--,Pick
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
    CASE WHEN cu.accountnum is not null THEN cu.accountnum
        ELSE RTRIM(h.CUSTOMER) END AS CustomerCode,
    h.ORDNUMBER AS SalesOrder,
    ISNULL(sp.name,sp1.NAMEEMPL) AS Salesperson,
     CASE WHEN p.itemnumber is not null 
        THEN p.itemnumber
        ELSE RTRIM(l.ITEM) END AS ItemNo,
    CASE WHEN p.itemnumber is not null
        THEN CONCAT(p.itemnumber,' - ',p.name,' (',p.searchname,')')
        ELSE CONCAT(RTRIM(l.ITEM),' - ',it.[DESC]) END AS Item,
    b.BatchNum AS BatchNum,
    b.Expiry AS ExpiryDate,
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
    NULL AS ReturnDisposition/*,
    pk.lastPick + DENSE_RANK()OVER(PARTITION BY CASE WHEN cu.accountnum is not null THEN cu.accountnum
        ELSE RTRIM(h.CUSTOMER) END,RTRIM(s.[VALUE]) ORDER BY f.fiscalyear*100+f.fiscalmonth DESC) AS Pick*/
    FROM cannew.OEINVD l
    INNER JOIN cannew.OEINVH h ON l.INVUNIQ=h.INVUNIQ
    INNER JOIN master.fiscal_period f ON 
        f.startdate<=CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) 
        AND f.enddate>=CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112)
    LEFT JOIN sixnew.ICITEM it ON it.ITEMNO=l.ITEM
    LEFT JOIN (SELECT * FROM cannew.ICITEMO WHERE OPTFIELD='UNIQUECODE') i ON i.ITEMNO=l.ITEM
    LEFT JOIN master.products p ON p.itemnumber=RTRIM(i.[VALUE])
    LEFT JOIN master.products_unit_conversion u ON u.itemid=p.itemnumber AND u.fromunit=l.INVUNIT AND u.tounit=p.inventoryunit
    LEFT JOIN master.products_unit_conversion u2 ON u2.itemid=RTRIM(i.[VALUE]) AND u2.fromunit=p.purchaseunit AND u2.tounit=p.inventoryunit
    INNER JOIN (SELECT * FROM cannew.ARCUSO WHERE OPTFIELD='UNIQUECUST') c ON c.IDCUST=h.CUSTOMER
    LEFT JOIN (SELECT * FROM cannew.ARCUSO WHERE OPTFIELD='CLIENT') s ON s.IDCUST=h.CUSTOMER
    INNER JOIN (
        SELECT c.accountnum,c.custname,fd.market,fd.types,fd.banner,fd.bannercode,c.inventsiteid,c.emprespnumber,c.employeeresponsible
        FROM master.customers c
        INNER JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
    ) cu ON cu.accountnum=RTRIM(c.[VALUE]) AND cu.inventsiteid=RTRIM(s.[VALUE])
    LEFT JOIN cannew.ARCUS cu2 ON cu2.IDCUST=h.CUSTOMER
    LEFT JOIN (
        SELECT CustomerCode,Site,MAX(Pick) AS lastPick
        FROM Reporting.master.CustomerInformationInvoices
        WHERE FiscalPeriodOrder>=202507
        GROUP BY CustomerCode,Site
    ) pk On pk.CustomerCode=CASE WHEN cu.accountnum is not null THEN cu.accountnum ELSE RTRIM(h.CUSTOMER) END 
        AND pk.[Site]=RTRIM(s.[VALUE]) 
    LEFT JOIN master.sage_salesperson_mapping sp ON sp.salesperson=h.SALESPER1 AND sp.site='BC'
	LEFT JOIN cannew.ARSAP sp1 ON sp1.CODESLSP=h.SALESPER1 
    LEFT JOIN master.workers w ON w.personnelnumber=cu.emprespnumber
	LEFT JOIN master.workers w2 ON w2.personnelnumber=sp.personnelnumber 
    LEFT JOIN WMSBatch b ON b.Site IN ('BC','AB') AND b.SalesOrder=h.ORDNUMBER AND b.ItemNo=p.itemnumber 
    WHERE l.ITEM!=''        
) AS Temp
--WHERE Pick<=13

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

-- Return (BC, AB)


WITH WMSBatch AS (
    SELECT CLIENTNAME AS Site,PACKSLIP AS SalesOrder,PRODUCT AS  ItemNo,
    STRING_AGG(BATCHNUM ,', ') WITHIN GROUP (ORDER BY BATCHNUM) AS BatchNum,
    STRING_AGG(EXPIRY ,', ') WITHIN GROUP (ORDER BY BATCHNUM) AS Expiry
    FROM (
       SELECT DISTINCT CLIENTNAME,PACKSLIP,PRODUCT,
       CASE WHEN EXTENDED LIKE '%/__/%' THEN RTRIM(SUBSTRING(EXTENDED,105,15)) ELSE RTRIM(SUBSTRING(EXTENDED,102,15)) END AS BATCHNUM,
       CAST(FIFO_DATE AS DATE) AS EXPIRY
       FROM wms.SHIPDETL_ALL
       WHERE PRODUCT NOT IN ('A1','A2','B1','B2')
    ) as tmp
    GROUP BY CLIENTNAME,PACKSLIP,PRODUCT
)
INSERT INTO Reporting.master.CustomerInformationInvoicesTemp (
    [Site],SalesType,InvoiceNum,FiscalYear,FiscalPeriod,FiscalPeriodOrder,InvoiceDate,SalesManager,CustomerCode,
    SalesOrder,Salesperson,ItemNo,Item,BatchNum,ExpiryDate,SalesUnit,Qty_sales,QtyBO_sales,InvUnit,Qty_inv,QtyBO_inv,PurUnit,Qty_pur,QtyBO_pur,
    Sales,Cost,Margin,UnitPrice,UnitPrice_inv,UnitPrice_pur,UnitCost_inv,UnitCost_pur,
    ReturnDisposition--,Pick
)
SELECT * FROM (
    SELECT RTRIM(s.[VALUE]) AS Site,
    'Returned order' AS SalesType,
    h.CRDNUMBER AS InvoiceNum,
    f.fiscalyear AS FiscalYear,
    CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
    f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
    TRY_CONVERT(DATE, CAST(CAST(h.INVDATE AS INT) AS CHAR(8)), 112) AS InvoiceDate,
    CASE WHEN w.title='Sales Manager' THEN cu.employeeresponsible 
		WHEN w2.title='Sales Manager' THEN w2.[name]
		ELSE ISNULL(ISNULL(w.salesmanager,sp.salesmanager),w2.salesmanager) END AS SalesManager,
    CASE WHEN cu.accountnum is not null THEN cu.accountnum
        ELSE RTRIM(h.CUSTOMER) END AS CustomerCode,
    h.ORDNUMBER AS SalesOrder,
    ISNULL(sp.name,sp1.NAMEEMPL) AS Salesperson,
     CASE WHEN p.itemnumber is not null 
        THEN p.itemnumber
        ELSE RTRIM(l.ITEM) END AS ItemNo,
    CASE WHEN p.itemnumber is not null 
        THEN CONCAT(p.itemnumber,' - ',p.name,' (',p.searchname,')')
        ELSE CONCAT(RTRIM(l.ITEM),' - ',it.[DESC]) END AS Item,
    b.BatchNum AS BatchNum,
    b.Expiry AS ExpiryDate,
    LTRIM(RTRIM(l.CRDUNIT)) AS SalesUnit,
    l.QTYRETURN*-1 AS Qty_sales,
    0 AS QtyBO_sales,
    p.inventoryunit AS InvUnit,
    l.QTYRETURN*-1*ISNULL(u.factor,1) AS Qty_inv,
    0 AS QtyBO_inv,
    p.purchaseunit AS PurUnit,
    l.QTYRETURN*-1*ISNULL(u.factor,1)/ISNULL(u2.factor,1) AS Qty_pur,
    0 AS QtyBO_pur,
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
    NULL AS ReturnDisposition/*,
    1 AS Pick*/
    FROM cannew.OECRDD l
    INNER JOIN cannew.OECRDH h ON l.CRDUNIQ=h.CRDUNIQ
    INNER JOIN master.fiscal_period f ON 
        f.startdate<=TRY_CONVERT(DATE, CAST(CAST(h.INVDATE AS INT) AS CHAR(8)), 112)
        AND f.enddate>=TRY_CONVERT(DATE, CAST(CAST(h.INVDATE AS INT) AS CHAR(8)), 112)
    LEFT JOIN cannew.ICITEM it ON it.ITEMNO=l.ITEM
    LEFT JOIN (SELECT * FROM cannew.ICITEMO WHERE OPTFIELD='UNIQUECODE') i ON i.ITEMNO=l.ITEM
    LEFT JOIN master.products p ON p.itemnumber=RTRIM(i.[VALUE])
    LEFT JOIN master.products_unit_conversion u ON u.itemid=p.itemnumber AND u.fromunit=LTRIM(RTRIM(l.CRDUNIT)) AND u.tounit=p.inventoryunit
    LEFT JOIN master.products_unit_conversion u2 ON u2.itemid=p.itemnumber AND u2.fromunit=p.purchaseunit AND u2.tounit=p.inventoryunit
    INNER JOIN (SELECT * FROM cannew.ARCUSO WHERE OPTFIELD='UNIQUECUST') c ON c.IDCUST=h.CUSTOMER
    LEFT JOIN (SELECT * FROM cannew.ARCUSO WHERE OPTFIELD='CLIENT') s ON s.IDCUST=h.CUSTOMER
    INNER JOIN (
        SELECT c.accountnum,c.custname,fd.market,fd.types,fd.banner,fd.bannercode,c.inventsiteid,c.emprespnumber,c.employeeresponsible
        FROM master.customers c
        INNER JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
    ) cu ON cu.accountnum=RTRIM(c.[VALUE]) AND cu.inventsiteid=RTRIM(s.[VALUE])
    INNER JOIN (
        SELECT CustomerCode,Site,MIN(FiscalPeriodOrder) AS lastFP,MAX(Pick) AS lastPick
        FROM Reporting.master.CustomerInformationInvoices
        WHERE SalesType='Sales order'
        GROUP BY CustomerCode,Site
    ) pk On pk.CustomerCode=CASE WHEN cu.accountnum is not null THEN cu.accountnum ELSE RTRIM(h.CUSTOMER) END
        AND pk.[Site]=RTRIM(s.[VALUE]) AND (f.fiscalyear*100+f.fiscalmonth)>=pk.lastFP
    LEFT JOIN master.sage_salesperson_mapping sp ON sp.salesperson=h.SALESPER1 AND sp.site='BC'
	LEFT JOIN sixnew.ARSAP sp1 ON sp1.CODESLSP=h.SALESPER1
    LEFT JOIN master.workers w ON w.personnelnumber=cu.emprespnumber
	LEFT JOIN master.workers w2 ON w2.personnelnumber=sp.personnelnumber 
	LEFT JOIN WMSBatch b ON b.Site IN ('BC','AB') AND b.SalesOrder=h.ORDNUMBER AND b.ItemNo=p.itemnumber 
    WHERE l.ITEM!=''
) AS Temp

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.CustomerInformationInvoices;
DELETE FROM Reporting.master.CustomerInformationInvoices;

INSERT INTO Reporting.master.CustomerInformationInvoices (
    [Site],SalesType,InvoiceNum,FiscalYear,FiscalPeriod,FiscalPeriodOrder,InvoiceDate,SalesManager,CustomerCode,
    SalesOrder,Salesperson,ItemNo,Item,BatchNum,ExpiryDate,SalesUnit,Qty_sales,QtyBO_sales,InvUnit,Qty_inv,QtyBO_inv,PurUnit,Qty_pur,QtyBO_pur,
    Sales,Cost,Margin,UnitPrice,UnitPrice_inv,UnitPrice_pur,UnitCost_inv,UnitCost_pur,
    ReturnDisposition,Pick
)
SELECT * 
--INTO Reporting.master.CustomerInformationInvoices
FROM (
    SELECT *,DENSE_RANK()OVER(PARTITION BY CustomerCode ORDER BY FiscalPeriodOrder DESC) AS Pick   
    FROM Reporting.master.CustomerInformationInvoicesTemp
) AS Temp
WHERE Pick<=13

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Address

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.CustomerInformationAddress;
DELETE FROM Reporting.master.CustomerInformationAddress;

INSERT INTO Reporting.master.CustomerInformationAddress(
    
    CustomerCode,LocationId,[Primary],Roles,[Desc],Street,City,[State],Zipcode,
    SalesTax,DOW,Route,PrimaryEmail,PrimaryPhone

)
SELECT a.accountnum AS CustomerCode,
a.locationid AS LocationId,
a.isprimary AS [Primary],
a.roles AS Roles,
a.description AS [Desc],
a.street AS Street,
a.city AS City,
a.state AS [State],
a.zipcode AS Zipcode,
a.salestax AS SalesTax,
a.dayofweek AS DOW,
CASE WHEN a.routeid is not null
	THEN CONCAT(a.routeid,' - ',a.route)
	ELSE NULL END AS [Route],
e.PrimaryEmail,
p.PrimaryPhone
--INTO Reporting.master.CustomerInformationAddress
FROm master.customers_address a
LEFT JOIN (
	SELECT locationid,accountnum,
	CASE WHEN [type] ='Email address' THEN number ELSE NULL END AS PrimaryEmail,
	ROW_NUMBER()OVER(PARTITION BY locationid,accountnum ORDER BY recid DESC) AS pick
	FROM master.customers_address_contact 
	WHERE isprimary=1 AND type IN ('Email address') 
) e ON e.locationid=a.locationid AND e.accountnum=a.accountnum AND e.pick=1
LEFT JOIN (
	SELECT locationid,accountnum,
	CASE WHEN [type] ='Phone' THEN number ELSE NULL END AS PrimaryPhone,
	ROW_NUMBER()OVER(PARTITION BY locationid,accountnum ORDER BY recid DESC) AS pick
	FROM master.customers_address_contact 
	WHERE isprimary=1 AND type IN ('Phone') 
) p ON p.locationid=a.locationid AND p.accountnum=a.accountnum AND p.pick=1
WHERE a.valid=1 AND a.accountnum in (

	SELECT CustomerCode FROM Reporting.master.CustomerInformationCustomers
)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Sales Order

-- CELL ********************

-- Sales Orders
--DROP TABLE IF EXISTS Reporting.master.CustomerInformationSO;
DELETE FROM Reporting.master.CustomerInformationSO;
INSERT INTO Reporting.master.CustomerInformationSO(
    CustomerCode,OrderNum,SalesStatus,DocStatus,SalesType,SalesManager,Reference,RequestedShippingDate,FiscalPeriod,FiscalPeriodOrder,OrderDate,
    SalesRep,Item,Warehouse,BatchNum,Sales,Cost,Margin,
    Qty_sales,UnitPrice_sales,UnitCost_sales,Unit_sales,
    Qty_inv,UnitPrice_inv,UnitCost_inv,Unit_inv,
    Qty_pur,UnitPrice_pur,UnitCost_pur,Unit_pur,
    Pick

)
SELECT * 
--INTO Reporting.master.CustomerInformationSO
FROM (
SELECT h.custaccount AS CustomerCode,
h.ordernumber AS OrderNum,
h.salesstatus AS SalesStatus,
h.documentstatus AS DocStatus,
h.salestype AS SalesType,
CASE WHEN w.title='Sales Manager' THEN c.employeeresponsible ELSE w.salesmanager END  AS SalesManager,
h.customerref AS Reference,
h.shippingdaterequested AS RequestedShippingDate,
CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
h.createddatetime AS OrderDate,
h.salesresponsible AS SalesRep,
CONCAT(l.itemid,' - ',p.name,' (',p.searchname,')') AS Item,
h.inventlocationid AS Warehouse,
l.inventbatchid AS BatchNum,
l.netamount AS Sales,

CASE WHEN h.salesstatus!='Invoiced' AND cs.cost=0 THEN l.cost ELSE cs.cost*-1 END AS Cost,
l.netamount + CASE WHEN h.salesstatus!='Invoiced' AND cs.cost=0 THEN l.cost*-1 ELSE cs.cost END AS Margin,

l.salesqty AS Qty_sales,
l.salesprice AS UnitPrice_sales,
CASE WHEN l.salesqty!=0 THEN
	CASE WHEN h.salesstatus!='Invoiced' AND cs.cost=0 THEN l.cost ELSE cs.cost*-1 END/l.salesqty 
	ELSE NULL END AS UnitCost_sales,
l.salesunit AS Unit_sales,

l.invqty AS Qty_inv,
CASE WHEN l.invqty!=0 THEN l.netamount/l.invqty ELSE NULL END AS UnitPrice_inv,
CASE WHEN l.invqty!=0 THEN 
	CASE WHEN h.salesstatus!='Invoiced' AND cs.cost=0 THEN l.cost ELSE cs.cost*-1 END/l.invqty
	ELSE NULL END AS UnitCost_inv,
p.inventoryunit AS Unit_inv,

l.invqty/ISNULL(u.factor,1) AS Qty_pur,
CASE WHEN l.invqty!=0 THEN l.netamount/l.invqty*ISNULL(u.factor,1) ELSE NULL END AS UnitPrice_pur,
CASE WHEN l.invqty!=0 THEN 
	CASE WHEN h.salesstatus!='Invoiced' AND cs.cost=0 THEN l.cost ELSE cs.cost*-1 END/l.invqty*ISNULL(u.factor,1)
	ELSE NULL END AS UnitCost_pur,
p.purchaseunit AS Unit_pur,
DENSE_RANK()OVER(PARTITION BY l.itemid,h.inventsiteid ORDER BY f.fiscalyear*100+f.fiscalmonth DESC) AS Pick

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
) AS Temp
WHERE Pick<=2 
AND CustomerCode in (

	SELECT CustomerCode FROM Reporting.master.CustomerInformationCustomers
) 

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Contact Information

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.CustomerInformationContact;
DELETE FROM Reporting.master.CustomerInformationContact;
INSERT INTO Reporting.master.CustomerInformationContact(
    CustomerCode,Type,[Desc],Info,Purpose,[Primary]
)
SELECT accountnum AS CustomerCode,
type AS [Type],
description AS [Desc],
locator AS Info,
purpose AS Purpose,
isprimary AS [Primary]
--INTO Reporting.master.CustomerInformationContact
FROM master.customers_contact_info
WHERE accountnum in (

	SELECT CustomerCode FROM Reporting.master.CustomerInformationCustomers
)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Top Item Sold

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.CustomerInformationTopItem;
DELETE FROM Reporting.master.CustomerInformationTopItem;
INSERT INTO Reporting.master.CustomerInformationTopItem(
    CustomerCode,ItemNo,Item,ItemNameChi,Times,Sales,Cost,Margin,Qty_pur,PurUnit,Ranking
)
SELECT * 
--INTO Reporting.master.CustomerInformationTopItem
FROM (
SELECT CustomerCode,
LEFT(Item,6) AS ItemNo,
Item,
p.prodnamechi AS ItemNameChi,
count(*) AS Times,
sum(Sales) AS Sales,
sum(Cost) AS Cost,
sum(Margin) AS Margin,
SUM(Qty_pur) AS Qty_pur,
PurUnit,
DENSE_RANK()OVER(PARTITION BY CustomerCode ORDER BY count(*) DESC,sum(Sales) DESC) AS Ranking
FROM Reporting.master.CustomerInformationInvoices
LEFT JOIN master.products p ON p.itemnumber=LEFT(Item,6)
WHERE SalesType!='Returned order' AND Qty_sales !=0 AND PurUnit is not null
AND InvoiceDate>= DATEADD(day,-180,GETDATE())
GROUP BY CustomerCode,Item,PurUnit,p.prodnamechi
) as temp
WHERE Ranking<11
AND CustomerCode in (

	SELECT CustomerCode FROM Reporting.master.CustomerInformationCustomers
)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************


--DROP TABLE IF EXISTS Reporting.master.CustomerInformationTopItemImages;
DELETE FROM Reporting.master.CustomerInformationTopItemImages;
INSERT INTO Reporting.master.CustomerInformationTopItemImages(
    ItemNo,ImgChopped,[Order]
)
SELECT itemcode AS ItemNo,image AS ImgChopped,[order] AS [Order] 
--INTO Reporting.master.CustomerInformationTopItemImages
FROM master.products_images_sharepoint
WHERE itemcode IN (SELECT ItemNo FROM Reporting.master.CustomerInformationTopItem)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### AR Collection

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.CustomerInformationARCollect;
DELETE FROM Reporting.master.CustomerInformationARCollect;


WITH ClosedInv AS(
    /*SELECT accountnum,
    DATETRUNC(month,closeddate) AS transmonth,
    --CASE WHEN DATEDIFF(day,transdate,closeddate)=0 THEN NULL ELSE DATEDIFF(day,transdate,closeddate) END AS days
    DATEDIFF(day,transdate,closeddate) AS days
    FROM master.customer_transactions 
    WHERE closed=1 AND invoice is not null and approved=1 AND transtype!='Customer'*/

    SELECT t.accountnum,DATETRUNC(MONTH,t.transdate) AS transmonth,DATEDIFF(day,ti.transdate,t.transdate) AS days
    FROM master.customer_transactions t
    LEFT JOIN master.customer_settlement s ON t.voucher=s.offsettransvoucher
    LEFT JOIN master.customer_transactions ti ON ti.recid=s.transrecid
    WHERE  t.transtype='Payment'
    AND t.closed=1
    AND ti.transtype!='Customer'
    AND ti.invoice is not null
)
INSERT INTO Reporting.master.CustomerInformationARCollect(
    [CustomerCode],
    [Section],
    [SectionOrder],
    [StartDate],
    [EndDate],
    [Invoice],
    [InvoiceAmt],
    [Payment],
    [PaymentAmt],
    [PaymentDays] 
)
SELECT * 
--INTO Reporting.master.CustomerInformationARCollect
FROM (
    SELECT c.accountnum AS CustomerCode,
    'This Month' AS Section,
    1 AS SectionOrder,
    DATETRUNC(MONTH,transdate) AS StartDate,
    DATEADD(day,-1,DATEADD(month,1,DATETRUNC(MONTH,transdate))) AS EndDate,
    SUM(CASE WHEN invoice is not null AND approved=1 THEN 1 ELSE 0 END) AS Invoice,
    SUM(CASE WHEN invoice is not null AND approved=1 THEN t.transamt ELSE 0.0 END ) AS InvoiceAmt,
    SUM(CASE WHEN transtype='Payment' THEN 1 ELSE 0 END) AS Payment,
    SUM(CASE WHEN transtype='Payment' THEN t.transamt*-1 ELSE 0.0 END) AS PaymentAmt,
    ISNULL(p.PaymentDays,0) AS PaymentDays
    FROM master.customer_transactions t
    LEFT JOIN master.customers c ON c.accountnum=t.accountnum
    LEFT JOIN (
        SELECT accountnum,avg(days) AS PaymentDays
        FROM ClosedInv
        WHERE transmonth=DATETRUNC(MONTH,GETDATE())
        GROUP BY accountnum
    ) p ON p.accountnum=t.accountnum
    WHERE DATETRUNC(MONTH,transdate)= DATETRUNC(MONTH,GETDATE())
    GROUP BY c.accountnum,DATETRUNC(MONTH,transdate),p.PaymentDays


    UNION ALL


    SELECT c.accountnum AS CustomerCode,
    'Last Month' AS Section,
    2 AS SectionOrder,
    DATETRUNC(MONTH,transdate) AS StartDate,
    DATEADD(day,-1,DATEADD(month,1,DATETRUNC(MONTH,transdate))) AS EndDate,
    SUM(CASE WHEN invoice is not null AND approved=1 THEN 1 ELSE 0 END) AS Invoice,
    SUM(CASE WHEN invoice is not null AND approved=1 THEN t.transamt ELSE 0.0 END ) AS InvoiceAmt,
    SUM(CASE WHEN transtype='Payment' THEN 1 ELSE 0 END) AS Payment,
    SUM(CASE WHEN transtype='Payment' THEN t.transamt*-1 ELSE 0.0 END) AS PaymentAmt,
    ISNULL(p.PaymentDays,0) AS PaymentDays
    FROM master.customer_transactions t
    LEFT JOIN master.customers c ON c.accountnum=t.accountnum
    LEFT JOIN (
        SELECT accountnum,avg(days) AS PaymentDays
        FROM ClosedInv
        WHERE transmonth=DATETRUNC(MONTH,DATEADD(month,-1,GETDATE()))
        GROUP BY accountnum
    ) p ON p.accountnum=t.accountnum
    WHERE DATETRUNC(MONTH,transdate)= DATETRUNC(MONTH,DATEADD(month,-1,GETDATE()))
    GROUP BY c.accountnum,DATETRUNC(MONTH,transdate),p.PaymentDays

    UNION ALL

    SELECT c.accountnum AS CustomerCode,
    'This Year' AS Section,
    3 AS SectionOrder,
    DATETRUNC(year,transdate) AS StartDate,
    CAST(GETDATE() AS DATE) AS EndDate,
    SUM(CASE WHEN invoice is not null AND approved=1 THEN 1 ELSE 0 END) AS Invoice,
    SUM(CASE WHEN invoice is not null AND approved=1 THEN t.transamt ELSE 0.0 END ) AS InvoiceAmt,
    SUM(CASE WHEN transtype='Payment' THEN 1 ELSE 0 END) AS Payment,
    SUM(CASE WHEN transtype='Payment' THEN t.transamt*-1 ELSE 0.0 END) AS PaymentAmt,
    ISNULL(p.PaymentDays,0) AS PaymentDays
    FROM master.customer_transactions t
    LEFT JOIN master.customers c ON c.accountnum=t.accountnum
    LEFT JOIN (
        SELECT accountnum,avg(days) AS PaymentDays
        FROM ClosedInv
        WHERE DATETRUNC(year,transmonth)=DATETRUNC(year,GETDATE())
        GROUP BY accountnum
    ) p ON p.accountnum=t.accountnum
    WHERE DATETRUNC(year,transdate)= DATETRUNC(year,GETDATE())
    GROUP BY c.accountnum,DATETRUNC(Year,transdate),p.PaymentDays


    UNION ALL


    SELECT c.accountnum AS CustomerCode,
    'Last Year' AS Section,
    4 AS SectionOrder,
    DATETRUNC(year,transdate) AS StartDate,
    DATEADD(day,-1,DATEADD(year,1,DATETRUNC(year,transdate))) AS EndDate,
    SUM(CASE WHEN invoice is not null AND approved=1 THEN 1 ELSE 0 END) AS Invoice,
    SUM(CASE WHEN invoice is not null AND approved=1 THEN t.transamt ELSE 0.0 END ) AS InvoiceAmt,
    SUM(CASE WHEN transtype='Payment' THEN 1 ELSE 0 END) AS Payment,
    SUM(CASE WHEN transtype='Payment' THEN t.transamt*-1 ELSE 0.0 END) AS PaymentAmt,
    ISNULL(p.PaymentDays,0) AS PaymentDays
    FROM master.customer_transactions t
    LEFT JOIN master.customers c ON c.accountnum=t.accountnum
    LEFT JOIN (
        SELECT accountnum,avg(days) AS PaymentDays
        FROM ClosedInv
        WHERE DATETRUNC(year,transmonth)=DATETRUNC(year,DATEADD(year,-1,GETDATE()))
        GROUP BY accountnum
    ) p ON p.accountnum=t.accountnum
    WHERE DATETRUNC(Year,transdate)= DATETRUNC(year,DATEADD(year,-1,GETDATE()))
    GROUP BY c.accountnum,DATETRUNC(Year,transdate),p.PaymentDays

    UNION ALL

    SELECT c.accountnum AS CustomerCode,
    'All Time' AS Section,
    5 AS SectionOrder,
    NULL AS StartDate,
    CAST(GETDATE() AS DATE) AS EndDate,
    SUM(CASE WHEN invoice is not null AND approved=1 THEN 1 ELSE 0 END) AS Invoice,
    SUM(CASE WHEN invoice is not null AND approved=1 THEN t.transamt ELSE 0.0 END ) AS InvoiceAmt,
    SUM(CASE WHEN transtype='Payment' THEN 1 ELSE 0 END) AS Payment,
    SUM(CASE WHEN transtype='Payment' THEN t.transamt*-1 ELSE 0.0 END) AS PaymentAmt,
    ISNULL(p.PaymentDays,0) AS PaymentDays
    FROM master.customer_transactions t
    LEFT JOIN master.customers c ON c.accountnum=t.accountnum
    LEFT JOIN (
        SELECT accountnum,avg(days) AS PaymentDays
        FROM ClosedInv
        GROUP BY accountnum
    ) p ON p.accountnum=t.accountnum
    GROUP BY c.accountnum,p.PaymentDays

) AS Temp

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
