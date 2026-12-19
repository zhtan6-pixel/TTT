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

--DROP TABLE IF EXISTS Reporting.master.PromotionSalesReport;
DELETE FROM Reporting.master.PromotionSalesReport;
With ItemCost AS (
    SELECT CASE WHEN issue='Sold' THEN 'Sales order' WHEN receipt='Purchased' THEN 'Returned order' ELSE NULL END AS salestype,
    itemid,lotid,referenceid,SUM(qty) AS qty,
    SUM(costamountposted+costamountadjustment) AS cost,sum(costamountadjustment) as adj
    FROM master.inventory_transactions
    where type='Sales order' AND (issue='Sold' or receipt='Purchased')
    GROUP BY issue,receipt,itemid,lotid,referenceid
)

INSERT INTO Reporting.master.PromotionSalesReport(
    FiscalPeriod,FiscalPeriodOrder,InvoiceNumber,OrderNumber,SalesType,Salesperson,InvoiceDate,Site,CustomerCode,CustomerName,
    ItemCode,SearchName,ItemDesc,LotId,Qty,SalesUnit,SalesAmt,CostAmt,[Group],BusinessUnit,Department,Industry,Types,Market,Banner
)
SELECT CONCAT(f.fiscalyear,'-',f.fiscalmonth) AS FiscalPeriod,
f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
h.invoicenumber AS InvoiceNumber,
h.ordernumber AS OrderNumber,
h.salestype AS SalesType,
h.salesresponsible AS Salesperson,
CAST(h.invoicedate AS DATE) AS InvoiceDate,
CASE WHEN cu.custname like '% - A' OR cu.custname like '% - B' OR h.custaccount='C003798' THEN 'AB' ELSE h.printmgmtsiteid END AS Site,
h.custaccount AS CustomerCode,
cu.custname AS CustomerName,
l.itemid AS ItemCode,
p.searchname AS SearchName,
l.description AS ItemDesc,
l.inventtransid AS LotId,
l.qty AS Qty,
l.salesunit AS SalesUnit,
--CASE WHEN p.inventoryunit=l.salesunit THEN l.qty ELSE l.qty*u.factor END AS Qty_Inv,
--p.inventoryunit AS InvUnit,
l.lineamount AS SalesAmt,
c.cost*-1 AS CostAmt,
CASE WHEN fd.types='Food Service' THEN CONCAT(h.printmgmtsiteid,'FS')
    WHEN fd.types='Seafood' THEN CONCAT(h.printmgmtsiteid,'SF')
    WHEN fd.market='Mainstream' THEN CONCAT(h.printmgmtsiteid,'MM')
    WHEN fd.market='Asian' THEN CONCAT(h.printmgmtsiteid,'AM')
    ELSE '' END AS [Group],
CASE WHEN cu.custname like '% - A' OR cu.custname like '% - B' THEN 'AB' ELSE fd.businessunit END AS BusinessUnit,
fd.department AS Department,
fd.industry AS Industry,
fd.types AS Types,
fd.market AS Market,
fd.banner AS Banner
--INTO Reporting.master.PromotionSalesReport
FROM master.customer_invoice_header h
INNER JOIN master.customer_invoice_line l ON h.invoicenumber=l.invoicenumber
LEFT JOIN master.products p ON p.itemnumber=l.itemid
LEFT JOIN master.products_unit_conversion u ON u.itemid=l.itemid AND u.tounit=p.inventoryunit AND u.fromunit=l.salesunit
LEFT JOIN ItemCost c ON c.lotid=l.inventtransid
LEFT JOIN master.fiscal_period f ON CAST(f.startdate AS DATE)<=CAST(h.invoicedate AS DATE) AND CAST(f.enddate AS DATE)>=CAST(h.invoicedate AS DATE)
LEFT JOIN master.customers cu ON cu.accountnum=h.custaccount
LEFT JOIN master.financial_dimension fd ON fd.dimensionid=cu.defaultdimension
WHERE h.salestype!='Journal'

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
