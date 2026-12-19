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

--DROP TABLE IF EXISTS Reporting.master.WalmartSalesPerformanceInvoices;
DELETE FROM Reporting.master.WalmartSalesPerformanceInvoices;


DECLARE @CurrentFiscalYear INT;

SET @CurrentFiscalYear = (
    SELECT fc.fiscalyear
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -0, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

INSERT INTO Reporting.master.WalmartSalesPerformanceInvoices(
    Region,RegionOrder,Site,SalesType,InvoiceNum,SalesOrder,
    FiscalYear,FiscalPeriod,FiscalPeriodOrder,Period,
    FiscalWeek,WeekDesc,WeekStart,InvoiceDate,InvoiceYear,DateOrder,SalesManager,Salesperson,
    CustomerCode,CustomerName,WalmartArticleNumber,ItemNo,ItemName,SearchName,
    QtyOrder,QtyShipped,QtyBO,SalesLoss,Unit,Sales,Cost,Margin,UnitPrice,UnitCost,CustomerRef
)
SELECT Region,RegionOrder,Site,SalesType,InvoiceNum,SalesOrder,
FiscalYear,FiscalPeriod,FiscalPeriodOrder,CONCAT('P',RIGHT(FiscalPeriod,2)) AS Period,
FiscalWeek,
CONCAT('Week ',FiscalWeek,' (',CAST(FORMAT(WeekStart,'yyyy MMM dd') AS VARCHAR(15)),' - ',CAST(FORMAT(WeekEnd,'MMM dd') AS VARCHAR(10)),')') AS WeekDesc,
CAST(WeekStart AS DATE) AS WeekStart,
InvoiceDate,
InvoiceYear,
DateOrder,
SalesManager,
Salesperson,
CustomerCode,
CustomerName,
WalmartArticleNumber,
ItemNo,
ItemName,
SearchName,
QtyOrder,
QtyShipped,
QtyBO,
SalesLoss,
Unit,
Sales,
Cost,
Margin,
UnitPrice,
UnitCost,
CustomerRef
--INTO Reporting.master.WalmartSalesPerformanceInvoices
FROM (

    SELECT CASE WHEN i.Site='ON' THEN 'East' ELSE 'West' ENd AS Region,
    CASE WHEN i.Site='ON' THEN 2 ELSE 1 ENd AS RegionOrder,
    i.Site,i.SalesType,i.InvoiceNum,i.SalesOrder,
    i.FiscalYear,i.FiscalPeriod,i.FiscalPeriodOrder,
    CASE WHEN RIGHT(FiscalPeriod,2)='01' THEN DATEPART(WEEK,DATEADD(DAY,7-DATEPART(WEEKDAY,i.InvoiceDate),i.InvoiceDate)) 
        ELSE DATEPART(WEEK,DATEADD(DAY,DATEPART(WEEKDAY,i.InvoiceDate)*-1+1,i.InvoiceDate)) END-DATEPART(WEEK,DATEADD(DAY,6,y.yearstart))+1 AS FiscalWeek,
    DATEADD(DAY,DATEPART(WEEKDAY,i.InvoiceDate)*-1+1,i.InvoiceDate) AS WeekStart,
    DATEADD(DAY,7-DATEPART(WEEKDAY,i.InvoiceDate),i.InvoiceDate) AS WeekEnd,
    CAST(i.InvoiceDate AS DATE) AS InvoiceDate,
    DATEPART(YEAR, i.InvoiceDate) AS InvoiceYear,
    DATEPART(MONTH,i.InvoiceDate)*100+DATEPART(DAY,i.InvoiceDate) AS DateOrder, 
    i.SalesManager,
    i.Salesperson,
    i.CustomerCode,
    c.CustomerName,
    p.WalmartArticleNumber,
    i.ItemNo,
    p.ItemName,
    p.SearchName,
    i.Qty_pur+i.QtyBO_pur AS QtyOrder,
    i.Qty_pur AS QtyShipped,
    i.QtyBO_pur AS QtyBO,
    i.QtyBO_pur*i.UnitPrice_pur AS SalesLoss,
    i.PurUnit AS Unit,
    i.Sales,
    i.Cost,
    i.Margin,
    i.UnitPrice_pur As UnitPrice,
    i.UnitCost_pur AS UnitCost,
    h.customerref AS CustomerRef
    FROM Reporting.master.CustomerInformationInvoicesTemp i 
    LEFt JOIN Reporting.master.CustomerInformationCustomers c ON i.CustomerCode=c.CustomerCode
    LEFT JOIN Reporting.master.ItemSearchReportProducts p ON i.ItemNo=p.ItemNo
    LEFT JOIN master.sales_orders_header h ON h.ordernumber=i.SalesOrder
    LEFT JOIN master.fiscal_period f ON f.startdate<=i.InvoiceDate AND f.enddate>=i.InvoiceDate
    LEFT JOIN (
      SELECT fiscalyear,MIN(startdate) as yearstart
      FROM master.fiscal_period f 
      GROUP BY fiscalyear 
    ) y ON y.fiscalyear=i.FiscalYear

) AS Temp
WHERE SalesManager='Kishore Kutty'
AND FiscalYear>=@CurrentFiscalYear-1


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
