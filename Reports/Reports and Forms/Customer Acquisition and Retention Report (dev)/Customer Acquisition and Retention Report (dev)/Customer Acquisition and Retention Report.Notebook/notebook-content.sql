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

-- ###### Retention

-- CELL ********************

DROP TABLE IF EXISTS Reporting.master.CustomerAcquisitionRetentionReport;

DECLARE @CurrentFiscalPeriodOrder INT;

SET @CurrentFiscalPeriodOrder = (
    SELECT fc.fiscalyear*100+fc.fiscalmonth
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -0, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

DECLARE @CurrentFiscalYear INT;

SET @CurrentFiscalYear = (
    SELECT fc.fiscalyear
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -0, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

WITH FiscalPeriod AS (
    SELECT *,ROW_NUMBER()OVER(ORDER BY fiscalperiod) AS Seq
    FROM (
        SELECT fiscalyear,
        CONCAT(fiscalyear,'-',RIGHT(CONCAT('00',fiscalmonth),2)) AS fiscalperiod,
        fiscalyear*100+fiscalmonth AS fiscalperiodorder,
        CAST(startdate AS DATE) AS startdate,
        CAST(enddate AS DATE) AS enddate
        FROM master.fiscal_period

        UNION ALL

        SELECT FSCYEAR,
        CONCAT(FSCYEAR,'-',RIGHT(CONCAT('00',FSCPER),2)) AS fiscalperiod,
        FSCYEAR*100+FSCPER AS fiscalperiodorder,
        BGNDATE,
        CASE WHEN FSCYEAR=2022 AND FSCPER=13 THEN '2022-10-30' ELSE ENDDATE END AS ENDDATE
        FROM cannew.VCANDA_CSFSC_PERIODS
        WHERE FSCYEAR<2023 AND FSCYEAR>=1995

        UNION ALL 

        SELECT 2022,'2022-14',202214, '2022-10-31','2022-11-27'

        UNION ALL 
        SELECT 2022,'2022-15',202215, '2022-11-28','2023-01-01'
    ) AS Temp
),
SalesInvoice AS (

SELECT h.INVFISCYR AS FiscalYear,
CASE WHEN h.INVFISCYR=2022 AND h.INVFISCPER=13 
    AND CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) BETWEEN '2022-10-31' AND '2022-11-27'
    THEN CONCAT(h.INVFISCYR,'-14')
    WHEN h.INVFISCYR=2022 AND h.INVFISCPER=13 
    AND CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) BETWEEN '2022-11-28' AND '2023-01-01'
    THEN CONCAT(h.INVFISCYR,'-15')
    ELSE CONCAT(h.INVFISCYR,'-',RIGHT(CONCAT('00',h.INVFISCPER),2)) END AS FiscalPeriod,
CASE WHEN h.INVFISCYR=2022 AND h.INVFISCPER=13 
    AND CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) BETWEEN '2022-10-31' AND '2022-11-27'
    THEN h.INVFISCYR*100+14
    WHEN h.INVFISCYR=2022 AND h.INVFISCPER=13 
    AND CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) BETWEEN '2022-11-28' AND '2023-01-01'
    THEN h.INVFISCYR*100+15
    ELSE h.INVFISCYR*100+h.INVFISCPER END AS FiscalPeriodOrder,
CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) AS invoicedate,
 h.INVNUMBER AS invoicenumber,
 h.ORDNUMBER AS ordernumber,
 CASE WHEN cu.accountnum is not null THEN cu.accountnum
        ELSE h.CUSTOMER END AS custaccount,
h.INVITMTOT AS salesbalance
FROM cannew.OEINVH h
INNER JOIN (SELECT * FROM cannew.ARCUSO WHERE OPTFIELD='UNIQUECUST') c ON c.IDCUST=h.CUSTOMER
INNER JOIN (
    SELECT c.accountnum,c.custname,fd.market,fd.types,fd.banner,fd.bannercode,c.inventsiteid,c.emprespnumber,c.employeeresponsible
    FROM master.customers c
    INNER JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
) cu ON cu.accountnum=RTRIM(c.[VALUE]) AND cu.inventsiteid!='ON'


UNION ALL 

SELECT h.INVFISCYR AS FiscalYear,
CASE WHEN h.INVFISCYR=2022 AND h.INVFISCPER=13 
    AND CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) BETWEEN '2022-10-31' AND '2022-11-27'
    THEN CONCAT(h.INVFISCYR,'-14')
    WHEN h.INVFISCYR=2022 AND h.INVFISCPER=13 
    AND CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) BETWEEN '2022-11-28' AND '2023-01-01'
    THEN CONCAT(h.INVFISCYR,'-15')
    ELSE CONCAT(h.INVFISCYR,'-',RIGHT(CONCAT('00',h.INVFISCPER),2)) END AS FiscalPeriod,
CASE WHEN h.INVFISCYR=2022 AND h.INVFISCPER=13 
    AND CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) BETWEEN '2022-10-31' AND '2022-11-27'
    THEN h.INVFISCYR*100+14
    WHEN h.INVFISCYR=2022 AND h.INVFISCPER=13 
    AND CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) BETWEEN '2022-11-28' AND '2023-01-01'
    THEN h.INVFISCYR*100+15
    ELSE h.INVFISCYR*100+h.INVFISCPER END AS FiscalPeriodOrder,
CONVERT(DATE, CONVERT(CHAR(8), CAST(h.INVDATE AS INT)), 112) AS invoicedate,
 h.INVNUMBER AS invoicenumber,
 h.ORDNUMBER AS ordernumber,
 CASE WHEN cu.accountnum is not null THEN cu.accountnum
        ELSE h.CUSTOMER END AS custaccount,
h.INVITMTOT AS salesbalance
FROM sixnew.OEINVH h
INNER JOIN (SELECT * FROM sixnew.ARCUSO WHERE OPTFIELD='UNIQUECUST') c ON c.IDCUST=h.CUSTOMER
INNER JOIN (
    SELECT c.accountnum,c.custname,fd.market,fd.types,fd.banner,fd.bannercode,c.inventsiteid,c.emprespnumber,c.employeeresponsible
    FROM master.customers c
    INNER JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
) cu ON cu.accountnum=RTRIM(c.[VALUE]) AND cu.inventsiteid='ON'


UNION ALL

SELECT f.fiscalyear AS FiscalYear,
CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
CAST(invoicedate AS DATE) AS invoicedate,
invoicenumber,
ordernumber,
custaccount,
salesbalance
FROM master.customer_invoice_header h
LEFT JOIN master.fiscal_period f ON f.startdate<=CAST(invoicedate AS DATE) AND f.enddate>=CAST(invoicedate AS DATE)
WHERE salestype='Sales order'
) ,
CustomerStart AS (

    SELECT custaccount,
    LEFT(MIN(FiscalPeriodOrder),4) AS FirstPeriodYear,
    CONCAT(LEFT(MIN(FiscalPeriodOrder),4) ,'-',RIGHT(MIN(FiscalPeriodOrder),2)) AS FirstPeriod,
    MIN(FiscalPeriodOrder) AS FirstPeriodOrder,
    MIN(invoicedate) AS FirstInvDate,
    MIN(f.Seq) AS FirstPeriodSeq
    FROM SalesInvoice i
    LEFT JOIN FiscalPeriod f ON i.FiscalPeriodOrder=f.fiscalperiodorder
    GROUP BY custaccount
),
CustomerSummary AS (

    SELECT custaccount,FiscalYear,FiscalPeriod,FiscalPeriodOrder,Seq,
    MIN(LastInvDate) AS LastInvDate,MIN(LastInvPeriod) AS LastInvPeriod,MIN(LastInvSeq) AS LastInvSeq
    FROM (
        SELECT custaccount,FiscalYear,FiscalPeriod,FiscalPeriodOrder,f1.Seq,
        LAG(invoicedate)OVER(PARTITION BY custaccount ORDER BY invoicedate) AS LastInvDate,
        LAG(FiscalPeriodOrder)OVER(PARTITION BY custaccount ORDER BY invoicedate) AS LastInvPeriod,
        LAG(f1.Seq)OVER(PARTITION BY custaccount ORDER BY invoicedate) AS LastInvSeq
        FROM SalesInvoice s
        LEFT JOIN FiscalPeriod f1 On f1.fiscalperiodorder=FiscalPeriodOrder
    ) AS tmp
    GROUP BY custaccount,FiscalYear,FiscalPeriod,FiscalPeriodOrder,Seq
   -- ORDER BY custaccount,FiscalPeriod
)



SELECT c.FirstPeriodYear, 
c.FirstPeriod,
c.FirstPeriodOrder,
c.FirstInvDate,
f.Seq-c.FirstPeriodSeq AS [Period], 
CASE WHEN c.FirstPeriodOrder=f.fiscalperiodorder THEN 1 ELSE 0 END AS NewCustomer,
c.custaccount AS CustomerCode,
cu.custname AS CustomerName,
cu.segmentid AS Segment,
CONCAT(cu.subsegmentid,' - ',cu.subsegment) AS Subsegment,
fd.industry AS Industry,
fd.market AS Market,
fd.types AS Types,
CASE WHEN fd.types IN ('Food Service','Seafood') THEN fd.types
ELSE fd.market END AS [Group],
f.fiscalperiod AS FiscalPeriod,
CASE WHEN f.fiscalperiodorder>@CurrentFiscalPeriodOrder
    THEN NULL
    WHEN s.custaccount is not null then 1 else 0 END as Retain
INTO Reporting.master.CustomerAcquisitionRetentionReport
FROM FiscalPeriod f
CROSS JOIN CustomerStart c 
LEFT JOIN CustomerSummary s ON s.custaccount=c.custaccount ANd f.fiscalperiodorder=s.FiscalPeriodOrder
LEFT JOIN master.customers cu ON c.custaccount=cu.accountnum
LEFT JOIN master.financial_dimension fd ON fd.dimensionid=cu.defaultdimension
WHERE c.FirstPeriodOrder<=f.fiscalperiodorder AND f.Seq-c.FirstPeriodSeq<=13
AND fd.industry NOT IN ('Staff','Nonprofit')
AND c.FirstPeriodYear>=@CurrentFiscalYear-3
ORDER BY fd.industry,c.FirstInvDate DESC,c.custaccount,f.fiscalperiodorder




-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************


--RFM Metrics
/*
SELECT c.accountnum,c.custname,i.FirstPeriod,i.LastPeriod,i.LastInvDate,i.FirstInvDate,i.OrderCount,
DATEDIFF(day,i.FirstInvDate,GETDATE()) AS DaysSinceFirstOrder,
DATEDIFF(day,i.LastInvDate,GETDATE()) AS DaysSinceLastOrder,
ROUND(DATEDIFF(day,i.FirstInvDate,GETDATE())*1.0/i.OrderCount,2) AS OneOrderPerDays,
i.AvgAmtPerOrder
FROM master.customers c
LEFT JOIN (
    SELECT custaccount,
    MIN(FiscalPeriodOrder) AS FirstPeriod,MAX(FiscalPeriodOrder) AS LastPeriod,
    MAX(invoicedate) AS LastInvDate,MIN(invoicedate) AS FirstInvDate,
     count(*) AS OrderCount,
     AVG(salesbalance) AS AvgAmtPerOrder
    FROM SalesInvoice
    GROUP BY custaccount
) i ON i.custaccount=c.accountnum
ORDER BY i.LastInvDate
*/




-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
