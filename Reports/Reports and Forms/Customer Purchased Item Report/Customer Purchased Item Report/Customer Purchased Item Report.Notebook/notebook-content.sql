-- Fabric notebook source

-- METADATA ********************

-- META {
-- META   "kernel_info": {
-- META     "name": "sqldatawarehouse"
-- META   },
-- META   "dependencies": {
-- META     "lakehouse": {
-- META       "default_lakehouse": "29b8ff37-9540-4e15-ab51-ee7e8c34620b",
-- META       "default_lakehouse_name": "LH_CSF_D365_Insights",
-- META       "default_lakehouse_workspace_id": "40954703-5d4a-4ba0-a4b5-284c8857d90f",
-- META       "known_lakehouses": [
-- META         {
-- META           "id": "29b8ff37-9540-4e15-ab51-ee7e8c34620b"
-- META         }
-- META       ]
-- META     },
-- META     "warehouse": {
-- META       "default_warehouse": "bab79c5a-9e28-4d56-9143-a3a8d74d6c49",
-- META       "known_warehouses": [
-- META         {
-- META           "id": "bab79c5a-9e28-4d56-9143-a3a8d74d6c49",
-- META           "type": "Lakewarehouse"
-- META         },
-- META         {
-- META           "id": "ebce9a5a-4772-88cf-4219-d1795d4bcc61",
-- META           "type": "Datawarehouse"
-- META         }
-- META       ]
-- META     }
-- META   }
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.CustomerPurchasedItemReportRaw;

DELETE FROM Reporting.master.CustomerPurchasedItemReportRaw;

DECLARE @CurrentFiscalYear INT;

SET @CurrentFiscalYear = (
    SELECT fc.fiscalyear
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -0, GETDATE()) BETWEEN startdate AND enddate
);

DECLARE @CurrentFiscalMonth INT;

SET @CurrentFiscalMonth = (
    SELECT fc.fiscalmonth
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -0, GETDATE()) BETWEEN startdate AND enddate
);

With SalesInvoice AS (
    SELECT FiscalYear,FiscalMonth,CustomerCode,ItemCode,Sales,Qty,Unit,counter 
    FROM (
        SELECT CAST(left(s.[key],4) AS INT) AS FiscalYear,
        CAST(right(left(s.[key],6),2) AS INT) AS FiscalMonth,
        c.accountnum AS CustomerCode,
        p.itemnumber AS ItemCode,
        s.sales/s.qty AS Sales,
        s.qty AS Qty,
        p.purchaseunit AS Unit,
        s.[key] AS InveDate,
        1 AS counter,
        ROW_NUMBER()OVER(PARTITION BY CAST(left(s.[key],4) AS INT),CAST(right(left(s.[key],6),2) AS INT),c.accountnum,p.itemnumber ORDER BY s.[key] DESC) AS pick
        FROM [Reporting].[snapshots].[sagesalesinvoices] s
        INNER JOIN [LH_CSF_D365_Insights].[master].[customers] c ON (s.site IN ('BC','ON') AND s.searchcustomer=c.searchname AND s.site=c.inventsiteid) 
            OR (s.site IN ('AB') AND c.inventsiteid IN ('BC') AND s.searchcustomer=c.searchname)
        INNER JOIN [LH_CSF_D365_Insights].[master].[products] p ON s.searchitem=p.searchname
        WHERE s.qty>0
    ) AS Temp
    WHERE pick=1

    UNION

    SELECT FiscalYear,FiscalMonth,CustomerCode,ItemCode,Sales,Qty,Unit,counter
    FROM (
        SELECT f.fiscalyear AS FiscalYear,
        f.fiscalmonth AS FiscalMonth,
        ih.custaccount AS CustomerCode,
        il.itemid AS ItemCode,
        SUM(il.lineamount)/SUM(il.qty) AS Sales,
        SUM(il.qty) AS Qty,
        il.salesunit AS Unit,
        CONVERT(VARCHAR(10), MAX(il.invoicedate), 23) AS InveDate,
        1 AS counter,
        ROW_NUMBER()OVER(PARTITION BY f.fiscalyear,f.fiscalmonth,ih.custaccount,il.itemid ORDER BY MAX(il.invoicedate) DESC) AS pick
        FROM [LH_CSF_D365_Insights].[master].[customer_invoice_line] il
        INNER JOIN [LH_CSF_D365_Insights].[master].[customer_invoice_header] ih ON ih.invoicenumber=il.invoicenumber
        LEFT JOIN [LH_CSF_D365_Insights].[master].[fiscal_period] f ON il.invoicedate>=f.startdate AND il.invoicedate<=f.enddate
        WHERE il.invoicedate>='2025-06-15' AND il.itemid is not null 
        GROUP BY  f.fiscalyear,f.fiscalmonth,ih.custaccount,il.itemid,il.salesunit
        HAVING SUM(il.qty)>0
    ) AS Temp
    WHERE pick=1
),

CustomerItem AS (

    SELECT distinct CustomerCode,ItemCode
    FROM SalesInvoice s
    WHERE (s.FiscalYear=@CurrentFiscalYear AND s.FiscalMonth<=@CurrentFiscalMonth-1)
    OR (s.FiscalYear=@CurrentFiscalYear-1 AND s.FiscalMonth>=@CurrentFiscalMonth)


),
Last13Period AS (
    SELECT CONCAT(fiscalyear,'-',fiscalmonth) AS FiscalPeriod, 14-ROW_NUMBER()OVER(ORDER BY fiscalyear,fiscalmonth) AS seq
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] f
    WHERE (fiscalyear=@CurrentFiscalYear AND fiscalmonth<=@CurrentFiscalMonth-1)
    OR (fiscalyear=@CurrentFiscalYear-1 AND fiscalmonth>=@CurrentFiscalMonth)
)


INSERT INTO Reporting.master.CustomerPurchasedItemReportRaw (
    AsOfPeriod,FiscalPeriod,seq,Period,SalesRep,SalesManager,SalesRepEmail,SalesManagerEmail,CustomerCode,Customer,Item,Purchased,UnitPrice,Qty,Unit
)

SELECT CONCAT(@CurrentFiscalYear,'-',@CurrentFiscalMonth) AS AsOfPeriod,
f.FiscalPeriod,
f.seq,
CONCAT(-1*f.seq,' P') AS Period,
c.employeeresponsible AS SalesRep,
ISNULL(w.salesmanager,c.employeeresponsible) AS SalesManager,
e1.email AS SalesRepEmail,
e2.email AS SalesManagerEmail,
ci.CustomerCode AS CustomerCode,
c.custname AS Customer,
CONCAT(ci.ItemCode,' - ',p.name) AS Item,
CASE WHEN s.counter is null THEN 'O' ELSE 'X' END AS Purchased,
s.Sales AS UnitPrice,
s.Qty,
s.Unit
--INTO Reporting.master.CustomerPurchasedItemReportRaw
FROM Last13Period f
CROSS JOIN CustomerItem ci
INNER JOIN [LH_CSF_D365_Insights].[master].[customers] c ON c.accountnum=ci.CustomerCode
LEFT JOIN master.workers w On w.personnelnumber=c.emprespnumber
INNER JOIN [LH_CSF_D365_Insights].[master].[products] p ON p.itemnumber=ci.ItemCode
LEFT JOIN SalesInvoice s ON s.CustomerCode=ci.CustomerCode AND s.ItemCode=ci.ItemCode AND CONCAT(s.FiscalYear,'-',s.FiscalMonth)=f.FiscalPeriod
LEFT JOIN (SELECT DISTINCT accountnum,[locator] FROM [LH_CSF_D365_Insights].[master].[customers_contact_info] WHERE UPPER(description) = 'SALES MANAGER') s2 ON s2.accountnum=c.accountnum
LEFT JOIN (SELECT DISTINCT personnelnumber,LOWER(locator) AS email FROM [LH_CSF_D365_Insights].[master].[workers_contact_info] WHERE description='THL Email') e1 ON e1.personnelnumber=c.emprespnumber
LEFT JOIN (SELECT DISTINCT name,LOWER(locator) AS email FROM [LH_CSF_D365_Insights].[master].[workers_contact_info] WHERE description='THL Email') e2 ON e2.name=ISNULL(w.salesmanager,c.employeeresponsible)
WHERE employeeresponsible not like 'staff%' AND c.employeeresponsible!='Admin THL' AND e1.email is not null


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.CustomerPurchasedItemReport;

DELETE FROM Reporting.master.CustomerPurchasedItemReport;

INSERT INTO Reporting.master.CustomerPurchasedItemReport(
        AsOfPeriod,SalesRep,SalesManager,SalesRepEmail,SalesManagerEmail,CustomerCode,Customer,Item,
        [-1 P], [-2 P], [-3 P], [-4 P], [-5 P], [-6 P], [-7 P], [-8 P], [-9 P], [-10 P], [-11 P], [-12 P], [-13 P],
        Qty,Unit,UnitPrice,[order]
)

SELECT p1.AsOfPeriod,p1.SalesRep,p1.SalesManager,p1.SalesRepEmail,p1.SalesManagerEmail,p1.CustomerCode,p1.Customer,p1.Item,
p1.Purchased AS [-1 P],
p2.Purchased AS [-2 P],
p3.Purchased AS [-3 P],
p4.Purchased AS [-4 P],
p5.Purchased AS [-5 P],
p6.Purchased AS [-6 P],
p7.Purchased AS [-7 P],
p8.Purchased AS [-8 P],
p9.Purchased AS [-9 P],
p10.Purchased AS [-10 P],
p11.Purchased AS [-11 P],
p12.Purchased AS [-12 P],
p13.Purchased AS [-13 P],
ROUND(s.Qty,1) AS Qty,
s.Unit,
ROUND(s.UnitPrice,2) AS UnitPrice,
CASE WHEN p1.Customer like '%- A' or p1.Customer like '%- B' THEN CONCAT('1-',LEFT(p1.Item,6),p1.Customer) ELSE CONCAT('2-',p1.CustomerCode,LEFT(p1.Item,6)) END AS [order]
--INTO Reporting.master.CustomerPurchasedItemReport
FROM (SELECT * FROM Reporting.master.CustomerPurchasedItemReportRaw WHERE seq=1) p1
INNER JOIN (SELECT * FROM Reporting.master.CustomerPurchasedItemReportRaw WHERE seq=2) p2 ON p1.CustomerCode=p2.CustomerCode AND p1.Item=p2.Item
INNER JOIN (SELECT * FROM Reporting.master.CustomerPurchasedItemReportRaw WHERE seq=3) p3 ON p1.CustomerCode=p3.CustomerCode AND p1.Item=p3.Item
INNER JOIN (SELECT * FROM Reporting.master.CustomerPurchasedItemReportRaw WHERE seq=4) p4 ON p1.CustomerCode=p4.CustomerCode AND p1.Item=p4.Item
INNER JOIN (SELECT * FROM Reporting.master.CustomerPurchasedItemReportRaw WHERE seq=5) p5 ON p1.CustomerCode=p5.CustomerCode AND p1.Item=p5.Item
INNER JOIN (SELECT * FROM Reporting.master.CustomerPurchasedItemReportRaw WHERE seq=6) p6 ON p1.CustomerCode=p6.CustomerCode AND p1.Item=p6.Item
INNER JOIN (SELECT * FROM Reporting.master.CustomerPurchasedItemReportRaw WHERE seq=7) p7 ON p1.CustomerCode=p7.CustomerCode AND p1.Item=p7.Item
INNER JOIN (SELECT * FROM Reporting.master.CustomerPurchasedItemReportRaw WHERE seq=8) p8 ON p1.CustomerCode=p8.CustomerCode AND p1.Item=p8.Item
INNER JOIN (SELECT * FROM Reporting.master.CustomerPurchasedItemReportRaw WHERE seq=9) p9 ON p1.CustomerCode=p9.CustomerCode AND p1.Item=p9.Item
INNER JOIN (SELECT * FROM Reporting.master.CustomerPurchasedItemReportRaw WHERE seq=10) p10 ON p1.CustomerCode=p10.CustomerCode AND p1.Item=p10.Item
INNER JOIN (SELECT * FROM Reporting.master.CustomerPurchasedItemReportRaw WHERE seq=11) p11 ON p1.CustomerCode=p11.CustomerCode AND p1.Item=p11.Item
INNER JOIN (SELECT * FROM Reporting.master.CustomerPurchasedItemReportRaw WHERE seq=12) p12 ON p1.CustomerCode=p12.CustomerCode AND p1.Item=p12.Item
INNER JOIN (SELECT * FROM Reporting.master.CustomerPurchasedItemReportRaw WHERE seq=13) p13 ON p1.CustomerCode=p13.CustomerCode AND p1.Item=p13.Item
INNER JOIN (SELECT *, ROW_NUMBER()OVER(PARTITION BY CustomerCode,Item ORDER BY seq) AS pick
        FROM Reporting.master.CustomerPurchasedItemReportRaw
        WHERE Purchased = 'X' AND UnitPrice>0) s ON s.pick=1 AND p1.CustomerCode=s.CustomerCode AND p1.Item=s.Item




-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
