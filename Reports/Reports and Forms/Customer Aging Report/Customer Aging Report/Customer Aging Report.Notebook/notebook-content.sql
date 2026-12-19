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

-- ###### Customer Aging Report

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.CustomerAgingReport;
DELETE FROM Reporting.master.CustomerAgingReport WHERE Voucher is not null;


WITH VoucherCustomer AS (

    SELECT voucher,ordernumber,
    STRING_AGG(c.inventsiteid,', ') WITHIN GROUP(ORDER BY custaccount) AS site,
    STRING_AGG(custaccount,', ') WITHIN GROUP(ORDER BY custaccount) AS customercode,
    STRING_AGG(CONCAT(custaccount,' - ',c.custname),', ') WITHIN GROUP(ORDER BY custaccount) AS customer,
    STRING_AGG(c.defaultdimension,', ') WITHIN GROUP(ORDER BY custaccount) AS defaultdimension,
    STRING_AGG(c.segmentid,', ') WITHIN GROUP(ORDER BY custaccount) AS segment,
    STRING_AGG(c.subsegment,', ') WITHIN GROUP(ORDER BY custaccount) AS subsegment,
    STRING_AGG(h.invoicenumber,', ') WITHIN GROUP(ORDER BY custaccount) AS invoicenumber
    FROM [LH_CSF_D365_Insights].[master].customer_invoice_header h
    LEFT JOIN master.customers c ON c.accountnum=h.custaccount
    GROUP BY voucher,ordernumber
),
InvoiceCustomer AS (

SELECT c.inventsiteid AS Site,i.INVNUMBER,i.ORDNUMBER,
c.accountnum AS CustomerCode,
CASE WHEN c.accountnum is not null 
    THEN CONCAT(c.accountnum,' - ',c.custname)
    ELSE NULL END AS Customer,
c.defaultdimension,
c.segmentid,
c.subsegment
FROM cannew.OEINVH i 
LEFT JOIN cannew.OEORDH o ON i.ORDNUMBER=o.ORDNUMBER
LEFT JOIN cannew.ARCUSO co ON co.IDCUST=o.CUSTOMER AND co.OPTFIELD='UNIQUECUST'
LEFT JOIN master.customers c ON c.accountnum=co.[VALUE]
LEFT JOIN cannew.ARCUS c2 ON c2.IDCUST=o.CUSTOMER

UNION 

SELECT c.inventsiteid AS Site,i.INVNUMBER,i.ORDNUMBER,
c.accountnum AS CustomerCode,
CASE WHEN c.accountnum is not null 
    THEN CONCAT(c.accountnum,' - ',c.custname)
    ELSE NULL END AS Customer,
c.defaultdimension,
c.segmentid,
c.subsegment
FROM sixnew.OEINVH i 
LEFT JOIN sixnew.OEORDH o ON i.ORDNUMBER=o.ORDNUMBER
LEFT JOIN sixnew.ARCUSO co ON co.IDCUST=o.CUSTOMER AND co.OPTFIELD='UNIQUECUST'
LEFT JOIN master.customers c ON c.accountnum=co.[VALUE]
LEFT JOIN sixnew.ARCUS c2 ON c2.IDCUST=o.CUSTOMER

UNION 

SELECT c.inventsiteid AS Site,i.CRDNUMBER AS INVNUMBER,i.ORDNUMBER,
c.accountnum AS CustomerCode,
CASE WHEN c.accountnum is not null 
    THEN CONCAT(c.accountnum,' - ',c.custname)
    ELSE NULL END AS Customer,
c.defaultdimension,
c.segmentid,
c.subsegment
FROM cannew.OECRDH i 
LEFT JOIN cannew.OEORDH o ON i.ORDNUMBER=o.ORDNUMBER
LEFT JOIN cannew.ARCUSO co ON co.IDCUST=o.CUSTOMER AND co.OPTFIELD='UNIQUECUST'
LEFT JOIN master.customers c ON c.accountnum=co.[VALUE]
LEFT JOIN cannew.ARCUS c2 ON c2.IDCUST=o.CUSTOMER

UNION 

SELECT c.inventsiteid AS Site,i.CRDNUMBER AS INVNUMBER,i.ORDNUMBER,
c.accountnum AS CustomerCode,
CASE WHEN c.accountnum is not null 
    THEN CONCAT(c.accountnum,' - ',c.custname)
    ELSE NULL END AS Customer,
c.defaultdimension,
c.segmentid,
c.subsegment
FROM sixnew.OECRDH i 
LEFT JOIN sixnew.OEORDH o ON i.ORDNUMBER=o.ORDNUMBER
LEFT JOIN sixnew.ARCUSO co ON co.IDCUST=o.CUSTOMER AND co.OPTFIELD='UNIQUECUST'
LEFT JOIN master.customers c ON c.accountnum=co.[VALUE]
LEFT JOIN sixnew.ARCUS c2 ON c2.IDCUST=o.CUSTOMER
),
CustLastPaymDate AS (

    SELECT accountnum AS CustomerNo,MAX(CAST(transdate AS DATE)) AS LastPaymDate
    FROM master.customer_transactions
    WHERE transtype='Payment'
    GROUP BY accountnum

)



INSERT INTO Reporting.master.CustomerAgingReport(
    Site,InvAccount,CustomerCode,OrderCustomer,OrderNumber,SalesRep,SalesRep_order,SalesManager,Segment,Subsegment,
    PaymTerm,CreditLimit,LastPaymDate,TransDate,DaysAging,DaysAgingOrder,
    DueDate,DaysPastDue,DaysPastDueOrder,TransAmt,SettleAmt,OpenAmt,
    Voucher,Invoice,Banner,[Group],GroupOrder
)
SELECT CASE WHEN ISNULL(ISNULL(vc.customer,ic.Customer),CONCAT(t.accountnum,' - ',c.custname)) like '% - B' OR ISNULL(ISNULL(vc.customer,ic.Customer),CONCAT(t.accountnum,' - ',c.custname)) like 'C003798%'
    THEN 'AB' ELSE ISNULL(ISNULL(vc.site,ic.Site),c.inventsiteid) END AS Site,
CONCAT(t.accountnum,' - ',c.custname) AS InvAccount,
ISNULL(ISNULL(vc.customercode,ic.CustomerCode),t.accountnum) AS CustomerCode,
ISNULL(ISNULL(vc.customer,ic.Customer),CONCAT(t.accountnum,' - ',c.custname)) AS OrderCustomer,
ISNULL(vc.ordernumber,ic.ORDNUMBER) AS OrderNumber,
c.employeeresponsible AS SalesRep,
c2.employeeresponsible AS SalesRep_order,
ISNULL(w.salesmanager,c.employeeresponsible) AS SalesManager,
ISNULL(ISNULL(vc.segment,ic.segmentid),c.segmentid) AS Segment,
ISNULL(ISNULL(vc.subsegment,ic.subsegment),c.subsegment) AS Subsegment,
c.paymtermid AS PaymTerm,
c.creditmax AS CreditLimit,
p.LastPaymDate,
CAST(t.transdate AS DATE) AS TransDate,
CASE WHEN DATEDIFF(day,t.transdate,GETDATE())<=0 THEN 'Current'
	WHEN DATEDIFF(day,t.transdate,GETDATE())<=30 THEN '0-30 Days'
	WHEN DATEDIFF(day,t.transdate,GETDATE())<=60 THEN '31-60 Days'
	WHEN DATEDIFF(day,t.transdate,GETDATE())<=90 THEN '61-90 Days'
	WHEN DATEDIFF(day,t.transdate,GETDATE())<=120 THEN '91-120 Days'
	WHEN DATEDIFF(day,t.transdate,GETDATE())>=121 THEN '121+ Days'
	ELSE NULL END AS DaysAging,
CASE WHEN DATEDIFF(day,t.transdate,GETDATE())<=0 THEN 1
	WHEN DATEDIFF(day,t.transdate,GETDATE())<=30 THEN 2
	WHEN DATEDIFF(day,t.transdate,GETDATE())<=60 THEN 3
	WHEN DATEDIFF(day,t.transdate,GETDATE())<=90 THEN 4
	WHEN DATEDIFF(day,t.transdate,GETDATE())<=120 THEN 5
	WHEN DATEDIFF(day,t.transdate,GETDATE())>=121 THEN 6
	ELSE NULL END AS DaysAgingOrder,
CAST(t.duedate AS DATE) AS DueDate,
CASE WHEN DATEDIFF(day,t.duedate,GETDATE())<=0 THEN 'Current'
	WHEN DATEDIFF(day,t.duedate,GETDATE())<=30 THEN '0-30 Days'
	WHEN DATEDIFF(day,t.duedate,GETDATE())<=60 THEN '31-60 Days'
	WHEN DATEDIFF(day,t.duedate,GETDATE())<=90 THEN '61-90 Days'
	WHEN DATEDIFF(day,t.duedate,GETDATE())<=120 THEN '91-120 Days'
	WHEN DATEDIFF(day,t.duedate,GETDATE())>=121 THEN '121+ Days'
	ELSE NULL END AS DaysPastDue,
CASE WHEN DATEDIFF(day,t.duedate,GETDATE())<=0 THEN 1
	WHEN DATEDIFF(day,t.duedate,GETDATE())<=30 THEN 2
	WHEN DATEDIFF(day,t.duedate,GETDATE())<=60 THEN 3
	WHEN DATEDIFF(day,t.duedate,GETDATE())<=90 THEN 4
	WHEN DATEDIFF(day,t.duedate,GETDATE())<=120 THEN 5
	WHEN DATEDIFF(day,t.duedate,GETDATE())>=121 THEN 6
	ELSE NULL END AS DaysPastDueOrder,
t.transamt AS TransAmt,
t.settleamt AS SettleAmt,
t.transamt-t.settleamt AS OpenAmt,
t.voucher AS Voucher,
t.invoice AS Invoice,
fd.banner AS Banner,
CASE WHEN fd.bannercode BETWEEN '0001' AND '0008' THEN 'National'
    WHEN fd.types='Food Service' THEN 'Food Service'
    WHEN fd.types='Seafood' THEN 'Seafood'
    ELSE fd.market END AS [Group],
CASE WHEN fd.bannercode BETWEEN '0001' AND '0008' THEN 1
    WHEN fd.types='Food Service' THEN 4
    WHEN fd.types='Seafood' THEN 5
    WHEN fd.market = 'Asian' THEN 3
    WHEN fd.market = 'Mainstream' THEN 2
    ELSE NULL END AS [GroupOrder]
--INTO Reporting.master.CustomerAgingReport
FROM master.customer_transactions t
LEFT JOIN master.customers c On c.accountnum=t.accountnum
LEFT JOIN VoucherCustomer vc ON vc.voucher=t.voucher AND t.transtype NOT IN ('General journal')
LEFT JOIN InvoiceCustomer ic ON ic.INVNUMBER=t.documentnum AND t.transtype IN ('General journal')
LEFT JOIN master.customers c2 On c2.accountnum=LEFT(ISNULL(ISNULL(vc.customer,ic.Customer),CONCAT(t.accountnum,' - ',c.custname)),7)
LEFT JOIN master.workers w ON w.personnelnumber=c.emprespnumber
LEFT JOIN master.financial_dimension fd on fd.dimensionid=c.defaultdimension
LEFT JOIN CustLastPaymDate p ON p.CustomerNo=t.accountnum
WHERE t.closed=0



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DELETE FROM Reporting.master.CustomerAgingReport
WHERE Voucher is null;

INSERT INTO Reporting.master.CustomerAgingReport(
    Site,InvAccount,CustomerCode,OrderCustomer,OrderNumber,SalesRep,SalesRep_order,SalesManager,Segment,Subsegment,
    PaymTerm,CreditLimit,LastPaymDate,TransDate,DaysAging,DaysAgingOrder,
    DueDate,DaysPastDue,DaysPastDueOrder,TransAmt,SettleAmt,OpenAmt,
    Voucher,Invoice,Banner,[Group],GroupOrder
)
SELECT DISTINCT a.Site,
NULL AS InvAccount,
NULL AS CustomerCode,
NULL AS OrderCustomer,
NULL AS OrderNumber,
NULL AS SalesRep,
NULL AS SalesRep_order,
a.SalesManager,
NULL AS Segment,
NULL AS Subsegment,
NULL AS PaymTerm,
NULL AS CreditLimit,
NULL AS LastPaymDate,
NULL AS TransDate,
b.DaysAging,
CASE WHEN b.DaysAging='Current' THEN 1
	WHEN b.DaysAging='0-30 Days' THEN 2
	WHEN b.DaysAging='31-60 Days' THEN 3
	WHEN b.DaysAging='61-90 Days' THEN 4
	WHEN b.DaysAging='91-120 Days' THEN 5
	WHEN b.DaysAging='121+ Days' THEN 6 
	ELSE NULL END AS DaysAgingOrder,
NULL AS DueDate,
b.DaysPastDue,
CASE WHEN b.DaysPastDue='Current' THEN 1
	WHEN b.DaysPastDue='0-30 Days' THEN 2
	WHEN b.DaysPastDue='31-60 Days' THEN 3
	WHEN b.DaysPastDue='61-90 Days' THEN 4
	WHEN b.DaysPastDue='91-120 Days' THEN 5
	WHEN b.DaysPastDue='121+ Days' THEN 6 
	ELSE NULL END AS DaysPastDueOrder,
NULL AS TransAmt,
NULL AS SettleAmt,
NULL AS OpenAmt,
NULL AS Voucher,
NULL AS Invoice,
NULL AS Banner,
c.[Group],
CASE WHEN c.[Group]='National' THEN 1
    WHEN c.[Group]='Food Service' THEN 4
    WHEN c.[Group]='Seafood' THEN 5
    WHEN c.[Group] = 'Asian' THEN 3
    WHEN c.[Group] = 'Mainstream' THEN 2
    ELSE NULL END AS [GroupOrder]
FROM (SELECT distinct Site,SalesManager FROM Reporting.master.CustomerAgingReport) a
CROSS JOIN (SELECT distinct DaysAging, DaysPastDue FROM Reporting.master.CustomerAgingReport) b
CROSS JOIN (SELECT distinct [Group] FROM Reporting.master.CustomerAgingReport) c



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Customer Aging Credit Hold

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.CustomerAgingReportCreditHold;
DELETE FROM Reporting.master.CustomerAgingReportCreditHold;

INSERT INTO Reporting.master.CustomerAgingReportCreditHold(
    Site,CustomerCode,InvAccount,OrderCustomer,OrderNumber,SalesRep,SalesManager,
    DueDate,GraceDueDate,TransAmt,SettleAmt,OpenAmt,Voucher,Invoice,CredManGroup,[Group]
)
SELECT c.inventsiteid AS Site,a.CustomerCode,a.InvAccount,a.OrderCustomer,a.OrderNumber,a.SalesRep,a.SalesManager,
a.DueDate,DATEADD(day,r.gracevalue,DueDate) AS GraceDueDate,a.TransAmt,a.SettleAmt,a.OpenAmt,a.Voucher,a.Invoice,
c.credmangroupid AS CredManGroup,
CASE WHEN fd.bannercode BETWEEN '0001' AND '0008' THEN 'National'
    WHEN fd.types='Food Service' THEN 'Food Service'
    WHEN fd.types='Seafood' THEN 'Seafood'
    ELSE fd.market END AS [Group]
--INTO Reporting.master.CustomerAgingReportCreditHold
FROM Reporting.master.CustomerAgingReport a
LEFT JOIN master.customers c ON c.accountnum=LEFT(a.InvAccount,7)
LEFT JOIN master.credit_blocking_rules r ON r.custrelation=c.credmangroupid AND ruleid='Days overdue'
LEFT JOIN master.financial_dimension fd ON fd.dimensionid=c.defaultdimension
WHERE Voucher is not null
AND c.credmangroupid is not null
AND DATEADD(day,r.gracevalue,DueDate)<CAST(GETDATE() AS DATE)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DELETE FROM Reporting.master.CustomerAgingReportCreditHold
WHERE InvAccount IN (

    SELECT InvAccount
    FROM Reporting.master.CustomerAgingReportCreditHold 
    GROUP BY InvAccount
    HAVING sum(OpenAmt)<0

);

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Periodic Customer Aging

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.CustomerAgingReportPeriodic;

DECLARE @CurrentFiscalOrder INT =
(
	SELECT fiscalyear*100+fiscalmonth
	FROM master.fiscal_period
	WHERE startdate<=DATEADD(day,-3,CAST(GETDATE() AS DATE))
	AND enddate>=DATEADD(day,-3,CAST(GETDATE() AS DATE))
);

DELETE FROM Reporting.master.CustomerAgingReportPeriodic
WHERE FiscalPeriodOrder>=@CurrentFiscalOrder;

WITH VoucherCustomer AS (

    SELECT voucher,ordernumber,
    STRING_AGG(h.invoicenumber,', ') WITHIN GROUP(ORDER BY custaccount) AS invoicenumber
    FROM [LH_CSF_D365_Insights].[master].customer_invoice_header h
    LEFT JOIN master.customers c ON c.accountnum=h.custaccount
    GROUP BY voucher,ordernumber
)

INSERT INTO Reporting.master.CustomerAgingReportPeriodic
SELECT a.FiscalPeriod,a.FiscalPeriodOrder,
CASE WHEN co.custname like '% - B' or co.accountnum='C003798' THEN 'AB' ELSE co.inventsiteid END AS Site,
ISNULL(w.salesmanager,w.name) AS SalesManager,
chi.employeeresponsible AS SalesRep_invoice,
cho.employeeresponsible AS SalesRep_order,
a.Customer AS InvoiceAccount,
a.OrderCustomer,
a.TransDate,
a.Voucher,
ISNULL(vc.invoicenumber,a.Document) AS InvNumber,
vc.ordernumber AS OrderNumber,
CASE WHEN DATEDIFF(day,a.TransDate,a.PeriodEndDate)<=0 THEN 'Current'
	WHEN DATEDIFF(day,a.TransDate,a.PeriodEndDate)<=30 THEN '0-30 Days'
	WHEN DATEDIFF(day,a.TransDate,a.PeriodEndDate)<=60 THEN '31-60 Days'
	WHEN DATEDIFF(day,a.TransDate,a.PeriodEndDate)<=90 THEN '61-90 Days'
	WHEN DATEDIFF(day,a.TransDate,a.PeriodEndDate)<=120 THEN '91-120 Days'
	WHEN DATEDIFF(day,a.TransDate,a.PeriodEndDate)>=121 THEN '121+ Days'
	ELSE NULL END AS DaysAging,
CASE WHEN DATEDIFF(day,a.TransDate,a.PeriodEndDate)<=0 THEN 1
	WHEN DATEDIFF(day,a.TransDate,a.PeriodEndDate)<=30 THEN 2
	WHEN DATEDIFF(day,a.TransDate,a.PeriodEndDate)<=60 THEN 3
	WHEN DATEDIFF(day,a.TransDate,a.PeriodEndDate)<=90 THEN 4
	WHEN DATEDIFF(day,a.TransDate,a.PeriodEndDate)<=120 THEN 5
	WHEN DATEDIFF(day,a.TransDate,a.PeriodEndDate)>=121 THEN 6
	ELSE NULL END AS DaysAgingOrder,

a.OpenAmt,a.[Group],a.Banner,a.Segment,a.Subsegment,
CASE WHEN a.Segment='LOBLAW' or a.Banner IN ('SOBEYS','OVERWAITEA','WALMART','GEORGIAMAINFOODGRP','COMPASSGRP','GFS','SYSCO','LONDONDRUGS')  THEN 'Yes' ELSE 'No' END AS BigBanner,
a.recid
--INTO Reporting.master.CustomerAgingReportPeriodic
FROM Reporting.master.PeriodicCustomerAgingReport a
LEFT JOIN master.customers ci ON ci.accountnum=LEFT(a.Customer,7)
LEFT JOIN master.customers co ON co.accountnum=LEFT(a.OrderCustomer,7)
LEFT JOIN VoucherCustomer vc ON vc.voucher=a.Voucher
LEFT JOIN master.workers w ON w.personnelnumber=ci.emprespnumber
LEFT JOIN Reporting.snapshots.customershist cho ON cho.yearperiod=a.FiscalPeriodOrder AND cho.accountnum=LEFT(a.OrderCustomer,7)
LEFT JOIN Reporting.snapshots.customershist chi ON chi.yearperiod=a.FiscalPeriodOrder AND chi.accountnum=LEFT(a.Customer,7)
WHERE a.recid is not null
AND Closed=0
AND FiscalPeriodOrder>=@CurrentFiscalOrder




-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
