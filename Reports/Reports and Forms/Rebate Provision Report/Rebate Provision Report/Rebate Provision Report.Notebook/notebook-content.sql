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

-- ###### Rebate by Subsegment (Archive)

-- CELL ********************

BEGIN TRANSACTION;

DROP TABLE IF EXISTS Reporting.master.RebateProvisionReport;
/*DELETE FROM Reporting.master.RebateProvisionReport;
INSERT INTO Reporting.master.RebateProvisionReport(
    FiscalYear,FiscalPeriod,FiscalPeriodOrder,[Section],MainAcctCode,AcctDate,FinDimension,
	Sales,Rebate,BusinessUnit,Banner,
	RebateGroup,RebateRate,RebateTransId,
    InvNumber,InvAccount,Customer,Segment,Subsegment,recid
)*/
SELECT t.fiscalyear AS FiscalYear,
CONCAT(t.fiscalyear,'-',CAST(RIGHT(t.fiscalperiod,2) AS INT)) AS FiscalPeriod,
t.fiscalyear*100+CAST(RIGHT(t.fiscalperiod,2) AS INT) AS FiscalPeriodOrder,
l.mainaccount AS [Section],
l.mainaccountcode AS MainAcctCode,
t.accountingdate AS AcctDate,
t.ledgeraccount AS FinDimension,
NULL AS Sales,
CASE WHEN t.iscredit=1 THEN t.reportingcurrencyamount*-1 ELSE t.reportingcurrencyamount END AS Rebate,
l.businessunit AS BusinessUnit,
l.banner AS Banner,
rt.accountrelation AS RebateGroup,
rt.rebateamount AS RebateRate,
t.documentnumber AS RebateTransId,
rt.rebaterefid  AS InvNumber,
i2.invoiceaccount AS InvAccount,
CASE WHEN i2.custaccount is not null 
	THEN CONCAT(i2.custaccount,' - ',ci2.custname) 
	ELSE NULL END AS Customer,
ci2.segmentid AS Segment,
ci2.subsegment AS Subsegment,
t.recid
INTO Reporting.master.RebateProvisionReport
FROM master.ledger_voucher_transactions t
LEFT JOIN master.ledger_dimension l ON t.ledgerdimension=l.ledgerdimensionid
LEFT JOIN (
	SELECT DISTINCT rebatetransid,rebaterefid,l.rebateamount,d.accountrelation
	FROM master.customers_rebate_deals_details_transactions t
	LEFT JOIN master.customers_rebate_deals_details_line l ON t.rebateid=l.rebateid 
	LEFT JOIN master.customers_rebate_deals_details d ON d.rebateid=l.rebateid 
) rt ON rt.rebatetransid=t.documentnumber AND t.ledgeraccount like '200200%'
LEFT JOIN master.customer_invoice_header i2 ON i2.invoicenumber=rt.rebaterefid AND t.ledgeraccount like '200200%'
LEFT JOIN master.customers ci2 ON ci2.accountnum=i2.custaccount
WHERE ledgeraccount like '200200%' 
AND fiscalyear=2025
AND CAST(RIGHT(t.fiscalperiod,2) AS INT)>=7
AND rt.rebaterefid is not null
ORDER BY t.fiscalyear*100+CAST(RIGHT(t.fiscalperiod,2) AS INT)

COMMIT;


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

BEGIN TRANSACTION;

INSERT INTO Reporting.master.RebateProvisionReport(
    FiscalYear,FiscalPeriod,FiscalPeriodOrder,[Section],MainAcctCode,AcctDate,FinDimension,
    Sales,Rebate,BusinessUnit,Banner,
    RebateGroup,RebateRate,RebateTransId,
    InvNumber,InvAccount,Customer,Segment,Subsegment,recid
)

SELECT t.fiscalyear AS FiscalYear,
CONCAT(t.fiscalyear,'-',CAST(RIGHT(t.fiscalperiod,2) AS INT)) AS FiscalPeriod,
t.fiscalyear*100+CAST(RIGHT(t.fiscalperiod,2) AS INT) AS FiscalPeriodOrder,
l.mainaccount AS [Section],
l.mainaccountcode AS MainAcctCode,
t.accountingdate AS AcctDate,
t.ledgeraccount AS FinDimension,
t.reportingcurrencyamount*-1 AS Sales,
NULL AS Rebate,
l.businessunit AS BusinessUnit,
l.banner AS Banner,
r.RebateGroup,
r.RebateRate,
r.RebateTransId,
t.documentnumber AS InvNumber,
i.invoiceaccount AS InvAccount,
CASE WHEN i.custaccount is not null
	THEN CONCAT(i.custaccount,' - ',ci.custname) 
	ELSE NULL END AS Customer,
ci.segmentid AS Segment,
ci.subsegment AS Subsegment,
t.recid
FROM master.ledger_voucher_transactions t
LEFT JOIN master.ledger_dimension l ON t.ledgerdimension=l.ledgerdimensionid
LEFT JOIN master.customer_invoice_header i ON i.invoicenumber=t.documentnumber AND t.ledgeraccount like '200000%'
LEFT JOIN master.customers ci ON ci.accountnum=i.custaccount
LEFT JOIN (
    SELECT DISTINCT InvNumber,RebateGroup,RebateRate,RebateTransId
    FROM Reporting.master.RebateProvisionReport
    WHERE FinDimension like '200200%'
) r ON r.InvNumber=t.documentnumber
WHERE ledgeraccount like '200000%' 
AND fiscalyear=2025
AND CAST(RIGHT(t.fiscalperiod,2) AS INT)>=7
AND t.documentnumber IN (
    SELECT InvNumber 
    FROM Reporting.master.RebateProvisionReport
    WHERE FinDimension like '200200%'
)
ORDER BY accountingdate DESC

COMMIT;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

SELECT FiscalYear,
CONCAT(FiscalYear,'-',RIGHT(CONCAT('00',FiscalMonth),2)) AS FiscalPeriod,
FiscalYear*100+FiscalMonth AS FiscalPeriodOrder,
BusinessUnit,
CONCAT(BannerCode,'-',Banner) AS Banner,
SUM(Opening) AS Opening,
SUM(Sales) AS Sales,
SUM(Rebate) AS Rebate,
SUM(RebatePayable) AS RebatePayable,
SUM(Adjustment) AS Adjustment,
SUM(Ending) AS Ending
FROM Reporting.master.RebateProvisionHistory
WHERE Banner IS NOT NULL
GROUP BY FiscalYear,FiscalMonth,BusinessUnit,BannerCode,Banner


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Rebate by Banner

-- CELL ********************

BEGIN TRANSACTION;

DROP TABLE IF EXISTS Reporting.master.RebateProvisionReportBannerTmp;
--DELETE FROM Reporting.master.RebateProvisionReportBannerTmp;

With Trans AS (

    SELECT fiscalyear AS FiscalYear,
    CONCAT(fiscalyear,'-',RIGHT(CONCAT('00',RIGHT(fiscalperiod,LEN(fiscalperiod)-7)),2)) AS FiscalPeriod,
    fiscalyear*100+CAST(RIGHT(fiscalperiod,2)AS INT) AS FiscalPeriodOrder,
    d.businessunit AS BusinessUnit,
    CONCAT(d.bannercode,'-',d.banner) AS Banner,
    CASE WHEN d.mainaccountcode IN ('200000') THEN t.accountingcurrencyamount*-1 ELSE 0 END AS Sales,
    CASE WHEN d.mainaccountcode IN ('200200') THEN accountingcurrencyamount ELSE 0 END AS Rebate,
    CASE WHEN d.mainaccountcode IN ('120100') AND t.postingtype!='Ledger journal' THEN accountingcurrencyamount*-1 ELSE 0 END AS RebatePayable,
    CASE WHEN d.mainaccountcode IN ('120100') AND t.postingtype='Ledger journal' THEN accountingcurrencyamount*-1 ELSE 0 END AS Adjustment,
    t.documentnumber,
    t.description,
    t.createddatetime
    FROM master.ledger_voucher_transactions t
    LEFT JOIN master.ledger_dimension d ON d.ledgerdimensionid=t.ledgerdimension
    WHERE  fiscalyear*100+CAST(RIGHT(fiscalperiod,2)AS INT)>=202507 
    AND (d.mainaccountcode='200000' OR (d.mainaccountcode='200200' AND t.documentnumber like 'RTN%')
        OR (d.mainaccountcode='120100' AND (t.documentnumber not like 'RTN%' OR t.documentnumber is null)))
    /*AND fiscalperiod not like '%0'
    AND fiscalperiod not like '%14'
*/
AND CAST(RIGHT(fiscalperiod,2) AS INT) NOT IN (0, 14)
),
History AS (

	SELECT FiscalYear,
	CONCAT(FiscalYear,'-',RIGHT(CONCAT('00',FiscalMonth),2)) AS FiscalPeriod,
	FiscalYear*100+FiscalMonth AS FiscalPeriodOrder,
	BusinessUnit,
	CONCAT(BannerCode,'-',Banner) AS Banner,
	SUM(Opening) AS Opening,
	SUM(Sales) AS Sales,
	SUM(Rebate) AS Rebate,
	SUM(RebatePayable) AS RebatePayable,
	SUM(Adjustment) AS Adjustment,
	SUM(Ending) AS Ending
	FROM Reporting.master.RebateProvisionHistory
	WHERE Banner IS NOT NULL
	GROUP BY FiscalYear,FiscalMonth,BusinessUnit,BannerCode,Banner

),
TransSummary AS (

    SELECT t.FiscalYear,t.FiscalPeriod,t.FiscalPeriodOrder,t.BusinessUnit,t.Banner,
    SUM(t.Sales) AS Sales,SUM(t.Rebate) AS Rebate,SUM(t.RebatePayable) AS RebatePayable,SUM(t.Adjustment) AS Adjustment,
    MAX(t.createddatetime) AS createddatetime
    FROM Trans t
    GROUP BY t.FiscalYear,t.FiscalPeriod,t.FiscalPeriodOrder,t.BusinessUnit,t.Banner

)
/*
INSERT INTO Reporting.master.RebateProvisionReportBannerTmp(

    FiscalYear,FiscalPeriod,FiscalPeriodOrder,
    BusinessUnit,Banner,
    Sales,Rebate,RebatePayable,Adjustment,CreatedDate

)*/
SELECT * 
INTO Reporting.master.RebateProvisionReportBannerTmp
FROM (
    SELECT s.FiscalYear,s.FiscalPeriod,s.FiscalPeriodOrder,s.BusinessUnit,s.Banner,
    s.Sales,
    s.Rebate,
    s.RebatePayable,
    s.Adjustment,
    s.createddatetime AS CreatedDate
    FROM TransSummary s
    LEFT JOIN (SELECT * FROM History WHERE FiscalPeriodOrder=202506) h ON h.BusinessUnit=s.BusinessUnit AND h.Banner=s.Banner


    UNION ALL 

    SELECT FiscalYear,FiscalPeriod,FiscalPeriodOrder,BusinessUnit,Banner,Sales,Rebate,RebatePayable,Adjustment,NULL AS CreatedDate
    FROM History


) AS Temp
ORDER BY BusinessUnit,Banner,FiscalPeriodOrder

COMMIT;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

BEGIN TRANSACTION;

INSERT INTO Reporting.master.RebateProvisionReportBannerTmp(

    FiscalYear,FiscalPeriod,FiscalPeriodOrder,
    BusinessUnit,Banner,
    Sales,Rebate,RebatePayable,Adjustment,CreatedDate

)
SELECT DISTINCT a.FiscalYear,
a.FiscalPeriod,
a.FiscalPeriodOrder,
b.BusinessUnit,
b.Banner,
0 AS Sales,
0 AS Rebate,
0 As RebatePayable,
0 AS Adjustment,
NULL AS CreatedDate
FROM Reporting.master.RebateProvisionReportBannerTmp a
CROSS JOIN Reporting.master.RebateProvisionReportBannerTmp b
WHERE CONCAT(a.FiscalYear,a.FiscalPeriod,a.FiscalPeriodOrder,b.BusinessUnit,b.Banner) NOT IN (
    SELECT CONCAT(FiscalYear,FiscalPeriod,FiscalPeriodOrder,BusinessUnit,Banner) 
    FROM Reporting.master.RebateProvisionReportBannerTmp
)

COMMIT;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

BEGIN TRANSACTION;

--DROP TABLE IF EXISTS Reporting.master.RebateProvisionReportBanner;
DELETE FROM Reporting.master.RebateProvisionReportBanner;
With History AS (

	SELECT FiscalYear,
	CONCAT(FiscalYear,'-',RIGHT(CONCAT('00',FiscalMonth),2)) AS FiscalPeriod,
	FiscalYear*100+FiscalMonth AS FiscalPeriodOrder,
	BusinessUnit,
	CONCAT(BannerCode,'-',Banner) AS Banner,
	SUM(Opening) AS Opening,
	SUM(Sales) AS Sales,
	SUM(Rebate) AS Rebate,
	SUM(RebatePayable) AS RebatePayable,
	SUM(Adjustment) AS Adjustment,
	SUM(Ending) AS Ending
	FROM Reporting.master.RebateProvisionHistory
	WHERE Banner IS NOT NULL
	GROUP BY FiscalYear,FiscalMonth,BusinessUnit,BannerCode,Banner

)
INSERT INTO Reporting.master.RebateProvisionReportBanner(

    FiscalYear,FiscalPeriod,FiscalPeriodOrder,
    BusinessUnit,Banner,Opening,
    Sales,Rebate,RebatePayable,Adjustment,Ending,CreatedDate

)
SELECT s.FiscalYear,s.FiscalPeriod,s.FiscalPeriodOrder,s.BusinessUnit,s.Banner,
    ISNULL(h.Opening,0)+SUM(s.Rebate+s.RebatePayable+s.Adjustment)OVER(PARTITION BY s.BusinessUnit,s.Banner ORDER BY s.FiscalPeriodOrder)-s.Rebate-s.RebatePayable-s.Adjustment AS Opening,
    s.Sales,
    s.Rebate,
    s.RebatePayable,
    s.Adjustment AS Adjustment,
    ISNULL(h.Opening,0)+SUM(s.Rebate+s.RebatePayable+s.Adjustment)OVER(PARTITION BY s.BusinessUnit,s.Banner ORDER BY s.FiscalPeriodOrder) AS Ending,
	s.CreatedDate
--INTO Reporting.master.RebateProvisionReportBanner
FROM Reporting.master.RebateProvisionReportBannerTmp s
LEFT JOIN (SELECT * FROM History WHERE FiscalPeriodOrder=202501) h ON h.BusinessUnit=s.BusinessUnit AND h.Banner=s.Banner
ORDER BY BusinessUnit DESC,Banner,FiscalPeriod

COMMIT;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
