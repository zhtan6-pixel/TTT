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

/*
--DROP TABLE IF EXISTS Reporting.master.PeriodicCustomerAgingReport;

DECLARE @CurrentFiscalYear INT;

SET @CurrentFiscalYear = (
    SELECT fc.fiscalyear
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -0, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

DECLARE @CurrentFiscalMonth INT;

SET @CurrentFiscalMonth = (
    SELECT fc.fiscalmonth
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -0, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

DELETE FROM Reporting.master.PeriodicCustomerAgingReport;

INSERT INTO Reporting.master.PeriodicCustomerAgingReport(
    FiscalPeriod,FiscalPeriodOrder,PeriodEndDate,Customer,TransType,
    Voucher,TransDate,[Range],RangeOrder,Closed,ClosedDate,DueDate,Document,TransAmt,SettleAmt,OpenAmt,
    BusinessUnit,BusinessUnitOrder,Industry,Types,Market,Banner,[Group],GroupOrder,Segment,Subsegment,BadDebtBU,BadDebtBUOrder,BadDebtDivision,recid
)
SELECT  CONCAT(fiscalyear,'-',RIGHT(CONCAT('00',fiscalmonth),2)) AS FiscalPeriod,
fiscalyear*100+fiscalmonth AS FiscalPeriodOrder,
CASE WHEN enddate>CAST(DATEADD(day,0,GETDATE()) AS DATE) THEN CAST(DATEADD(day,0,GETDATE()) AS DATE)
ELSE CAST(enddate AS DATE) END AS PeriodEndDate,
CONCAT(t.accountnum,' - ',c.custname) AS Customer,
t.transtype AS TransType,
t.voucher AS Voucher,
CAST(t.transdate AS DATE) AS TransDate,
--DATEDIFF(day,t.transdate,enddate) AS Days,
CASE WHEN DATEDIFF(day,t.transdate,enddate)<=0 THEN 'Current'
    WHEN DATEDIFF(day,t.transdate,enddate)<=28 THEN '1-28 days'
    WHEN DATEDIFF(day,t.transdate,enddate)<=56 THEN '29-56 days'
    WHEN DATEDIFF(day,t.transdate,enddate)<=84 THEN '57-84 days'
    WHEN DATEDIFF(day,t.transdate,enddate)<=112 THEN '85-112 days'
    WHEN DATEDIFF(day,t.transdate,enddate)>112 THEN '113+ days'
    ELSE NULL END AS [Range],
CASE WHEN DATEDIFF(day,t.transdate,enddate)<=0 THEN 1
    WHEN DATEDIFF(day,t.transdate,enddate)<=28 THEN 2
    WHEN DATEDIFF(day,t.transdate,enddate)<=56 THEN 3
    WHEN DATEDIFF(day,t.transdate,enddate)<=84 THEN 4
    WHEN DATEDIFF(day,t.transdate,enddate)<=112 THEN 5
    WHEN DATEDIFF(day,t.transdate,enddate)>112 THEN 6
    ELSE NULL END AS [RangeOrder],
CASE WHEN t.transamt=s.settleamt THEN 1 ELSE 0 END AS Closed,
CAST(t.closeddate AS DATE) AS ClosedDate,
CAST(t.duedate AS DATE) AS DueDate,
t.documentnum AS Document,
t.transamt AS TransAmt,
ISNULL(s.settleamt,0) AS SettleAmt,
t.transamt-ISNULL(s.settleamt,0) AS OpenAmt,
CASE WHEN fd.bannercode BETWEEN ('0001') AND ('0008') THEN 'National'
    WHEN c.custname like '%- B' OR c.custname like '%- A' OR c.accountnum='C003798' THEN 'AB' 
    ELSE fd.businessunit END AS BusinessUnit,
CASE WHEN fd.bannercode BETWEEN ('0001') AND ('0008') THEN 1
    WHEN c.custname like '%- B' OR c.custname like '%- A' OR c.accountnum='C003798' THEN 4
    WHEN  fd.businessunit ='AB'  THEN 4
    WHEN  fd.businessunit ='BC'  THEN 2
    WHEN  fd.businessunit ='ON'  THEN 3
    ELSE NULL END AS BusinessUnitOrder,
fd.industry AS Industry,
fd.types AS Types,
fd.market AS Market,
fd.banner AS Banner,
CASE WHEN fd.bannercode BETWEEN ('0001') AND ('0008') THEN 'National'
    WHEN fd.types='Food Service' THEN 'Food Service'
    WHEN fd.types='Seafood' THEN 'Seafood'
    WHEN fd.market='Mainstream' THEN 'Mainstream'
    WHEN fd.market='Asian' THEN 'Asian'
    ELSE NULL END AS [Group],
CASE WHEN fd.bannercode BETWEEN ('0001') AND ('0008') THEN 1
    WHEN fd.types='Food Service' THEN 4
    WHEN fd.types='Seafood' THEN 5
    WHEN fd.market='Mainstream' THEN 2
    WHEN fd.market='Asian' THEN 3
    ELSE NULL END AS [GroupOrder],
c.segmentid AS Segment,
c.subsegment AS Subsegment,
CASE WHEN fd.bannercode BETWEEN ('0001') AND ('0008') AND (c.custname like '%- B' OR c.custname like '%- A' OR c.accountnum='C003798') THEN 'AB'
    WHEN fd.bannercode BETWEEN ('0001') AND ('0008') THEN c.inventsiteid
    WHEN c.custname like '%- B' OR c.custname like '%- A' OR c.accountnum='C003798' THEN 'AB' 
    ELSE fd.businessunit END AS [BadDebtBU],
CASE WHEN fd.bannercode BETWEEN ('0001') AND ('0008') AND (c.custname like '%- B' OR c.custname like '%- A' OR c.accountnum='C003798') THEN 3
    WHEN fd.bannercode BETWEEN ('0001') AND ('0008') AND c.inventsiteid='BC' THEN 1
    WHEN fd.bannercode BETWEEN ('0001') AND ('0008') AND c.inventsiteid='ON' THEN 2
    WHEN c.custname like '%- B' OR c.custname like '%- A' OR c.accountnum='C003798' THEN 3
    WHEN fd.businessunit='AB' THEN 3
    WHEN fd.businessunit='ON' THEN 2
    WHEN fd.businessunit='BC' THEN 1
    ELSE NULL END AS [BadDebtBUOrder],
CASE WHEN c.segmentid='LOBLAW' THEN 'Loblaw'
    WHEN fd.bannercode BETWEEN ('0001') AND ('0008') THEN CONCAT('NT-',fd.banner)
    WHEN fd.types='Food Service' THEN 'Food Service'
    WHEN fd.types='Seafood' THEN 'Seafood'
    WHEN fd.market='Mainstream' THEN 'Mainstream'
    WHEN fd.market='Asian' THEN 'Asian'
    ELSE NULL END AS [BadDebtDivision],
t.recid
--INTO Reporting.master.PeriodicCustomerAgingReport
FROM master.fiscal_period f
LEFT JOIN master.customer_transactions t ON CAST(t.transdate AS DATE)<=CAST(enddate AS DATE)
LEFT JOIN master.customers c ON c.accountnum=t.accountnum
LEFT JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
LEFT JOIN (
    SELECT CONCAT(f.fiscalyear,'-',f.fiscalmonth) AS fiscalperiod,s.transrecid,
    --transdate as settledate,
    SUM(settleamountcur) AS settleamt
    FROM master.customer_settlement s
    LEFT JOIN master.fiscal_period f 
        ON CAST(s.transdate AS DATE)<=CAST(enddate AS DATE) 
    GROUP BY f.fiscalyear,f.fiscalmonth,transrecid--,transdate 
) s ON s.transrecid=t.recid AND s.fiscalperiod=CONCAT(fiscalyear,'-',fiscalmonth)
WHERE fiscalyear<=@CurrentFiscalYear
AND CAST(enddate AS DATE)>='2025-06-15'
AND CAST(startdate AS DATE)<=DATEADD(day,0,GETDATE())
ORDER BY DATEDIFF(day,t.transdate,enddate) 
*/

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.PeriodicCustomerAgingReport;
DELETE FROM Reporting.master.PeriodicCustomerAgingReport;
DECLARE @CurrentFiscalYear INT;

SET @CurrentFiscalYear = (
    SELECT fc.fiscalyear
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -0, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

DECLARE @CurrentFiscalMonth INT;

SET @CurrentFiscalMonth = (
    SELECT fc.fiscalmonth
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -0, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

WITH VoucherCustomer AS (

    SELECT voucher,
    STRING_AGG(CONCAT(custaccount,' - ',c.custname),', ') WITHIN GROUP(ORDER BY custaccount) AS customer,
    STRING_AGG(c.defaultdimension,', ') WITHIN GROUP(ORDER BY custaccount) AS defaultdimension,
    STRING_AGG(c.segmentid,', ') WITHIN GROUP(ORDER BY custaccount) AS segment,
    STRING_AGG(h.invoicenumber,', ') WITHIN GROUP(ORDER BY custaccount) AS invoicenumber
    FROM [LH_CSF_D365_Insights].[master].customer_invoice_header h
    LEFT JOIN master.customers c ON c.accountnum=h.custaccount
    GROUP BY voucher
),
InvoiceCustomer AS (

SELECT i.INVNUMBER,
CASE WHEN c.accountnum is not null 
    THEN CONCAT(c.accountnum,' - ',c.custname)
    WHEN o.CUSTOMER is not null 
    THEN CONCAT(RTRIM(c2.IDCUST),' - ',c2.NAMECUST)
    ELSE NULL END AS Customer,
c.defaultdimension,
c.segmentid 
FROM cannew.OEINVH i 
LEFT JOIN cannew.OEORDH o ON i.ORDNUMBER=o.ORDNUMBER
LEFT JOIN cannew.ARCUSO co ON co.IDCUST=o.CUSTOMER AND co.OPTFIELD='UNIQUECUST'
LEFT JOIN master.customers c ON c.accountnum=co.[VALUE]
LEFT JOIN cannew.ARCUS c2 ON c2.IDCUST=o.CUSTOMER

UNION 

SELECT i.INVNUMBER,
CASE WHEN c.accountnum is not null 
    THEN CONCAT(c.accountnum,' - ',c.custname)
    WHEN o.CUSTOMER is not null 
    THEN CONCAT(RTRIM(c2.IDCUST),' - ',c2.NAMECUST)
    ELSE NULL END AS Customer,
c.defaultdimension,
c.segmentid
FROM sixnew.OEINVH i 
LEFT JOIN sixnew.OEORDH o ON i.ORDNUMBER=o.ORDNUMBER
LEFT JOIN sixnew.ARCUSO co ON co.IDCUST=o.CUSTOMER AND co.OPTFIELD='UNIQUECUST'
LEFT JOIN master.customers c ON c.accountnum=co.[VALUE]
LEFT JOIN sixnew.ARCUS c2 ON c2.IDCUST=o.CUSTOMER

UNION 

SELECT i.CRDNUMBER AS INVNUMBER,
CASE WHEN c.accountnum is not null 
    THEN CONCAT(c.accountnum,' - ',c.custname)
    WHEN o.CUSTOMER is not null 
    THEN CONCAT(RTRIM(c2.IDCUST),' - ',c2.NAMECUST)
    ELSE NULL END AS Customer,
c.defaultdimension,
c.segmentid 
FROM cannew.OECRDH i 
LEFT JOIN cannew.OEORDH o ON i.ORDNUMBER=o.ORDNUMBER
LEFT JOIN cannew.ARCUSO co ON co.IDCUST=o.CUSTOMER AND co.OPTFIELD='UNIQUECUST'
LEFT JOIN master.customers c ON c.accountnum=co.[VALUE]
LEFT JOIN cannew.ARCUS c2 ON c2.IDCUST=o.CUSTOMER

UNION 

SELECT i.CRDNUMBER AS INVNUMBER,
CASE WHEN c.accountnum is not null 
    THEN CONCAT(c.accountnum,' - ',c.custname)
    WHEN o.CUSTOMER is not null 
    THEN CONCAT(RTRIM(c2.IDCUST),' - ',c2.NAMECUST)
    ELSE NULL END AS Customer,
c.defaultdimension,
c.segmentid 
FROM sixnew.OECRDH i 
LEFT JOIN sixnew.OEORDH o ON i.ORDNUMBER=o.ORDNUMBER
LEFT JOIN sixnew.ARCUSO co ON co.IDCUST=o.CUSTOMER AND co.OPTFIELD='UNIQUECUST'
LEFT JOIN master.customers c ON c.accountnum=co.[VALUE]
LEFT JOIN sixnew.ARCUS c2 ON c2.IDCUST=o.CUSTOMER
)




INSERT INTO Reporting.master.PeriodicCustomerAgingReport(
    FiscalPeriod,FiscalPeriodOrder,PeriodEndDate,Customer,OrderCustomer,OrderBanner,OrderSegment,TransType,
    Voucher,TransDate,[Range],RangeOrder,Closed,ClosedDate,DueDate,Document,TransAmt,SettleAmt,OpenAmt,
    BusinessUnit,BusinessUnitOrder,Industry,Types,Market,Banner,[Group],GroupOrder,Segment,Subsegment,BadDebtBU,BadDebtBUOrder,BadDebtDivision,recid
)
SELECT  CONCAT(fiscalyear,'-',RIGHT(CONCAT('00',fiscalmonth),2)) AS FiscalPeriod,
fiscalyear*100+fiscalmonth AS FiscalPeriodOrder,
CASE WHEN enddate>CAST(DATEADD(day,0,GETDATE()) AS DATE) THEN CAST(DATEADD(day,0,GETDATE()) AS DATE)
ELSE CAST(enddate AS DATE) END AS PeriodEndDate,
CONCAT(t.accountnum,' - ',c.custname) AS Customer,
ISNULL(ISNULL(vc.customer,ic.Customer),CONCAT(t.accountnum,' - ',c.custname)) AS OrderCustomer,
fd2.banner AS OrderBanner,
ISNULL(ISNULL(vc.segment,ic.segmentid),c.segmentid) AS OrderSegment,
--ISNULL(ISNULL(vc.defaultdimension,ic.defaultdimension),c.defaultdimension) AS OrderFD,
t.transtype AS TransType,
t.voucher AS Voucher,
CAST(t.transdate AS DATE) AS TransDate,
--DATEDIFF(day,t.transdate,enddate) AS Days,
CASE WHEN DATEDIFF(day,t.transdate,enddate)<=0 THEN 'Current'
    WHEN DATEDIFF(day,t.transdate,enddate)<=28 THEN '1-28 days'
    WHEN DATEDIFF(day,t.transdate,enddate)<=56 THEN '29-56 days'
    WHEN DATEDIFF(day,t.transdate,enddate)<=84 THEN '57-84 days'
    WHEN DATEDIFF(day,t.transdate,enddate)<=112 THEN '85-112 days'
    WHEN DATEDIFF(day,t.transdate,enddate)>112 THEN '113+ days'
    ELSE NULL END AS [Range],
CASE WHEN DATEDIFF(day,t.transdate,enddate)<=0 THEN 1
    WHEN DATEDIFF(day,t.transdate,enddate)<=28 THEN 2
    WHEN DATEDIFF(day,t.transdate,enddate)<=56 THEN 3
    WHEN DATEDIFF(day,t.transdate,enddate)<=84 THEN 4
    WHEN DATEDIFF(day,t.transdate,enddate)<=112 THEN 5
    WHEN DATEDIFF(day,t.transdate,enddate)>112 THEN 6
    ELSE NULL END AS [RangeOrder],
CASE WHEN t.transamt=s.settleamt THEN 1 ELSE 0 END AS Closed,
CAST(t.closeddate AS DATE) AS ClosedDate,
CAST(t.duedate AS DATE) AS DueDate,
t.documentnum AS Document,
t.transamt AS TransAmt,
ISNULL(s.settleamt,0) AS SettleAmt,
t.transamt-ISNULL(s.settleamt,0) AS OpenAmt,
CASE WHEN fd.bannercode BETWEEN ('0001') AND ('0008') THEN 'National'
    WHEN c.custname like '%- B' OR c.custname like '%- A' OR c.accountnum='C003798' THEN 'AB' 
    ELSE fd.businessunit END AS BusinessUnit,
CASE WHEN fd.bannercode BETWEEN ('0001') AND ('0008') THEN 1
    WHEN c.custname like '%- B' OR c.custname like '%- A' OR c.accountnum='C003798' THEN 4
    WHEN  fd.businessunit ='AB'  THEN 4
    WHEN  fd.businessunit ='BC'  THEN 2
    WHEN  fd.businessunit ='ON'  THEN 3
    ELSE NULL END AS BusinessUnitOrder,
fd.industry AS Industry,
fd.types AS Types,
fd.market AS Market,
fd.banner AS Banner,
CASE WHEN fd.bannercode BETWEEN ('0001') AND ('0008') THEN 'National'
    WHEN fd.types='Food Service' THEN 'Food Service'
    WHEN fd.types='Seafood' THEN 'Seafood'
    WHEN fd.market='Mainstream' THEN 'Mainstream'
    WHEN fd.market='Asian' THEN 'Asian'
    ELSE NULL END AS [Group],
CASE WHEN fd.bannercode BETWEEN ('0001') AND ('0008') THEN 1
    WHEN fd.types='Food Service' THEN 4
    WHEN fd.types='Seafood' THEN 5
    WHEN fd.market='Mainstream' THEN 2
    WHEN fd.market='Asian' THEN 3
    ELSE NULL END AS [GroupOrder],
c.segmentid AS Segment,
c.subsegment AS Subsegment,
CASE WHEN fd.bannercode BETWEEN ('0001') AND ('0008') AND (c.custname like '%- B' OR c.custname like '%- A' OR c.accountnum='C003798') THEN 'AB'
    WHEN fd.bannercode BETWEEN ('0001') AND ('0008') THEN c.inventsiteid
    WHEN c.custname like '%- B' OR c.custname like '%- A' OR c.accountnum='C003798' THEN 'AB' 
    ELSE fd.businessunit END AS [BadDebtBU],
CASE WHEN fd.bannercode BETWEEN ('0001') AND ('0008') AND (c.custname like '%- B' OR c.custname like '%- A' OR c.accountnum='C003798') THEN 3
    WHEN fd.bannercode BETWEEN ('0001') AND ('0008') AND c.inventsiteid='BC' THEN 1
    WHEN fd.bannercode BETWEEN ('0001') AND ('0008') AND c.inventsiteid='ON' THEN 2
    WHEN c.custname like '%- B' OR c.custname like '%- A' OR c.accountnum='C003798' THEN 3
    WHEN fd.businessunit='AB' THEN 3
    WHEN fd.businessunit='ON' THEN 2
    WHEN fd.businessunit='BC' THEN 1
    ELSE NULL END AS [BadDebtBUOrder],
CASE WHEN c.segmentid='LOBLAW' THEN 'Loblaw'
    WHEN fd.bannercode BETWEEN ('0001') AND ('0008') THEN CONCAT('NT-',fd.banner)
    WHEN fd.types='Food Service' THEN 'Food Service'
    WHEN fd.types='Seafood' THEN 'Seafood'
    WHEN fd.market='Mainstream' THEN 'Mainstream'
    WHEN fd.market='Asian' THEN 'Asian'
    ELSE NULL END AS [BadDebtDivision],
t.recid
--INTO Reporting.master.PeriodicCustomerAgingReport
FROM master.fiscal_period f
LEFT JOIN master.customer_transactions t ON CAST(t.transdate AS DATE)<=CAST(enddate AS DATE)
LEFT JOIN master.customers c ON c.accountnum=t.accountnum
LEFT JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
LEFT JOIN (
    SELECT CONCAT(f.fiscalyear,'-',f.fiscalmonth) AS fiscalperiod,s.transrecid,
    --transdate as settledate,
    SUM(settleamountcur) AS settleamt
    FROM master.customer_settlement s
    LEFT JOIN master.fiscal_period f 
        ON CAST(s.transdate AS DATE)<=CAST(enddate AS DATE) 
    GROUP BY f.fiscalyear,f.fiscalmonth,transrecid--,transdate 
) s ON s.transrecid=t.recid AND s.fiscalperiod=CONCAT(fiscalyear,'-',fiscalmonth)
LEFT JOIN VoucherCustomer vc ON vc.voucher=t.voucher AND t.transtype NOT IN ('General journal')
LEFT JOIN InvoiceCustomer ic ON ic.INVNUMBER=t.documentnum AND t.transtype IN ('General journal')
LEFT JOIN master.financial_dimension fd2 ON fd2.dimensionid=ISNULL(ISNULL(vc.defaultdimension,ic.defaultdimension),c.defaultdimension)
WHERE fiscalyear<=@CurrentFiscalYear
AND CAST(enddate AS DATE)>='2025-06-15'
AND CAST(startdate AS DATE)<=DATEADD(day,0,GETDATE())
ORDER BY DATEDIFF(day,t.transdate,enddate) 


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

INSERT INTO Reporting.master.PeriodicCustomerAgingReport(
    FiscalPeriod,FiscalPeriodOrder,PeriodEndDate,Customer,OrderCustomer,OrderBanner,OrderSegment,TransType,
    Voucher,TransDate,[Range],RangeOrder,Closed,ClosedDate,DueDate,Document,TransAmt,SettleAmt,OpenAmt,
    BusinessUnit,BusinessUnitOrder,Industry,Types,Market,Banner,[Group],GroupOrder,Segment,Subsegment,BadDebtBU,BadDebtBUOrder,BadDebtDivision,recid
)
SELECT FiscalPeriod,FiscalPeriodOrder,PeriodEndDate,Customer,
OrderCustomer,OrderBanner,OrderSegment,
'' AS TransType,
'' AS Voucher,
NULL AS TransDate,
[Range],RangeOrder,
0 AS Closed,
NULL AS ClosedDate,
NULL AS DueDate,
NULL AS Document,
0 AS TransAmt, 0 AS SettleAmt,0 AS OpenAmt,
BusinessUnit,BusinessUnitOrder,Industry,Types,Market,
Banner,[Group],GroupOrder,Segment,Subsegment,
BadDebtBU,BadDebtBUOrder,BadDebtDivision,NULL AS recid
FROM (
    SELECT Distinct FiscalPeriod,FiscalPeriodOrder,PeriodEndDate,Customer,OrderCustomer,OrderBanner,OrderSegment,
    BusinessUnit,BusinessUnitOrder,Industry,Types,Market,Banner,[Group],GroupOrder,Segment,Subsegment,BadDebtDivision,BadDebtBU,BadDebtBUOrder
    FROM Reporting.master.PeriodicCustomerAgingReport
) c
CROSS JOIN (
    SELECT Distinct [Range],RangeOrder
    FROM Reporting.master.PeriodicCustomerAgingReport
) r


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
