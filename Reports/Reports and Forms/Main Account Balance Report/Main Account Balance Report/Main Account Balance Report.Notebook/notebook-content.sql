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

--DROP TABLE IF EXISTS Reporting.master.MainAccountBalanceReportBUDepartment;
DELETE FROM Reporting.master.MainAccountBalanceReportBUDepartment;

WITH Opening AS(

SELECT t.fiscalyear,
f.enddate,
SUM(t.reportingcurrencyamount) AS opening,
d.mainaccountcode,
d.mainaccount,
d.businessunitcode,
d.businessunit,
d.departmentcode,
d.department,
CONCAT(d.mainaccountcode,'-',d.businessunitcode,'-',d.departmentcode) AS ledgerkey
FROM master.ledger_voucher_transactions t
LEFT JOIN master.ledger_dimension d ON t.ledgerdimension=d.recid
LEFT JOIN master.fiscal_period f ON f.fiscalyear=t.fiscalyear AND f.fiscalmonth=1
WHERE t.fiscalyear>=2024 AND fiscalperiod='Period 0' 
GROUP BY t.fiscalyear,t.fiscalperiod,d.mainaccountcode,
d.mainaccount,d.businessunitcode,
d.businessunit,
d.departmentcode,
d.department,f.enddate

),
Transactions AS (

SELECT t.fiscalyear,CAST(RIGHT(t.fiscalperiod,2) AS INT) AS fiscalperiod,fd.enddate,
SUM(CASE WHEN t.iscredit=0 THEN ISNULL(t.reportingcurrencyamount,0) ELSE 0 END) AS debit,
SUM(CASE WHEN t.iscredit=1 THEN ISNULL(t.reportingcurrencyamount*-1,0) ELSE 0 END) AS credit,
d.mainaccountcode,
d.mainaccount,
d.businessunitcode,
d.businessunit,
d.departmentcode,
d.department,
CONCAT(d.mainaccountcode,'-',d.businessunitcode,'-',d.departmentcode) AS ledgerkey
FROM master.ledger_voucher_transactions t
LEFT JOIN master.ledger_dimension d ON t.ledgerdimension=d.recid
LEFT JOIN master.fiscal_period fd ON fd.fiscalyear=t.fiscalyear AND fd.fiscalmonth=CAST(RIGHT(t.fiscalperiod,2) AS INT)
WHERE t.fiscalyear>=2024 AND fiscalperiod!='Period 0'
GROUP BY t.fiscalyear,t.fiscalperiod,d.mainaccountcode,fd.enddate,d.mainaccount,d.businessunitcode,
d.businessunit,
d.departmentcode,
d.department

),
FullLedger AS (

SELECT DISTINCT f.fiscalyear AS fiscalyear,
f.fiscalmonth,
f.enddate,
d.mainaccountcode,
d.mainaccount,
m.accountcategory,
CASE WHEN m.accountcategory is not null THEN CONCAT(m.accountcategory,' (',m.categorydesc,')')
ELSE 'No Category' END AS categorysearchname,
d.businessunitcode,
d.businessunit,
d.departmentcode,
d.department,
CONCAT(d.mainaccountcode,'-',d.businessunitcode,'-',d.departmentcode) AS ledgerkey
FROM master.ledger_dimension d
CROSS JOIN master.fiscal_period f 
LEFT JOIN  master.main_accounts m ON m.mainaccountid=d.mainaccountcode
WHERE f.fiscalyear>=2024 

)

INSERT INTO Reporting.master.MainAccountBalanceReportBUDepartment(
    FiscalYear,FiscalPeriod,FiscalPeriodOrder,EndDate,
    AccountCategory,AccountCategoryName,MainAccount,
    BusinessUnit,Department,
    Opening,Debit,Credit,[Difference],Closing,LedgerKey

)
SELECT f.fiscalyear AS FiscalYear,
CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
f.enddate AS EndDate,
f.accountcategory AS AccountCategory,
f.categorysearchname AS AccountCategoryName,
CONCAT(f.mainaccountcode,' : ',f.mainaccount)  AS MainAccount,
CASE WHEN f.businessunitcode IS NOT NULL THEN CONCAT(f.businessunitcode,' - ',f.businessunit) ELSE NULL END AS BusinessUnit,
CASE WHEN f.departmentcode IS NOT NULL THEN CONCAT(f.departmentcode,' - ',f.department) ELSE NULL END AS Department,
ISNULL(o.opening,0) 
- SUM(ISNULL(t.credit,0))OVER(PARTITION BY f.ledgerkey,f.fiscalyear ORDER BY f.fiscalyear*100+f.fiscalmonth)
+ SUM(ISNULL(t.debit,0))OVER(PARTITION BY f.ledgerkey,f.fiscalyear ORDER BY f.fiscalyear*100+f.fiscalmonth)
-ISNULL(t.debit,0)
+ISNULL(t.credit,0) AS Opening,
ISNULL(t.debit,0) AS Debit,
ISNULL(t.credit,0) AS Credit,
ISNULL(t.debit,0)-ISNULL(t.credit,0) AS Difference,
ISNULL(o.opening,0) 
- SUM(ISNULL(t.credit,0))OVER(PARTITION BY f.ledgerkey,f.fiscalyear ORDER BY f.fiscalyear*100+f.fiscalmonth)
+ SUM(ISNULL(t.debit,0))OVER(PARTITION BY f.ledgerkey,f.fiscalyear ORDER BY f.fiscalyear*100+f.fiscalmonth) AS Closing,
f.ledgerkey AS LedgerKey
--INTO Reporting.master.MainAccountBalanceReportBUDepartment
FROM FullLedger f
LEFT JOIN Opening o ON f.ledgerkey=o.ledgerkey AND f.fiscalyear=o.fiscalyear 
LEFT JOIN Transactions t ON t.ledgerkey=f.ledgerkey AND f.fiscalyear=t.fiscalyear AND f.fiscalmonth=t.fiscalperiod
WHERE  (o.opening is not null OR  t.credit is not null OR t.debit is not null)
AND CAST(f.enddate AS DATE)<CAST(GETDATE() AS DATE)
ORDER BY f.ledgerkey,f.fiscalyear*100+f.fiscalmonth






-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Archive

-- CELL ********************

/*
--DROP TABLE IF EXISTS Reporting.master.MainAccountBalanceReport;

DELETE FROM Reporting.master.MainAccountBalanceReport;

WITH Opening AS(

SELECT t.fiscalyear,
SUM(t.reportingcurrencyamount) AS opening,
d.mainaccountcode,
d.mainaccount
FROM master.ledger_voucher_transactions t
LEFT JOIN master.ledger_dimension d ON t.ledgerdimension=d.recid
WHERE t.fiscalyear=2025 AND fiscalperiod='Period 0'
GROUP BY t.fiscalyear,t.fiscalperiod,d.mainaccountcode,
d.mainaccount

),
Transactions AS (

SELECT t.fiscalyear,CAST(RIGHT(t.fiscalperiod,2) AS INT) AS fiscalperiod,fd.enddate,
SUM(CASE WHEN t.iscredit=0 THEN ISNULL(t.reportingcurrencyamount,0) ELSE 0 END) AS debit,
SUM(CASE WHEN t.iscredit=1 THEN ISNULL(t.reportingcurrencyamount*-1,0) ELSE 0 END) AS credit,
d.mainaccountcode,
d.mainaccount
FROM master.ledger_voucher_transactions t
LEFT JOIN master.ledger_dimension d ON t.ledgerdimension=d.recid
LEFT JOIN master.fiscal_period fd ON fd.fiscalyear=t.fiscalyear AND fd.fiscalmonth=CAST(RIGHT(t.fiscalperiod,2) AS INT)
WHERE t.fiscalyear=2025 AND fiscalperiod!='Period 0'
GROUP BY t.fiscalyear,t.fiscalperiod,d.mainaccountcode,fd.enddate,d.mainaccount

),
FullLedger AS (

SELECT distinct '2025' AS fiscalyear,
d.mainaccountcode,d.mainaccount,
m.accountcategory,
CASE WHEN m.accountcategory is not null THEN CONCAT(m.accountcategory,' (',m.categorydesc,')')
ELSE 'No Category' END AS categorysearchname
FROM master.ledger_dimension d
LEFT JOIN  master.main_accounts m ON m.mainaccountid=d.mainaccountcode
AND d.mainaccountcode is not null

)

INSERT INTO Reporting.master.MainAccountBalanceReport(
    FiscalPeriod,FiscalPeriodOrder,EndDate,AccountCategory,AccountCategoryName,MainAccount,
    OpeningBalance,Debit,Credit,[Difference],ClosingBalance

)
SELECT CONCAT(f.fiscalyear,'-',ISNULL(t.fiscalperiod,0)) AS FiscalPeriod,
f.fiscalyear*100+ISNULL(t.fiscalperiod,0) AS FiscalPeriodOrder,
t.enddate AS EndDate,
f.accountcategory AS AccountCategory,
f.categorysearchname AS AccountCategoryName,
CONCAT(f.mainaccountcode,' : ',f.mainaccount)  AS MainAccount,
ISNULL(o.opening,0)
+SUM(debit)OVER(PARTITION BY f.mainaccountcode ORDER BY t.fiscalyear,t.fiscalperiod)
-SUM(credit)OVER(PARTITION BY f.mainaccountcode ORDER BY t.fiscalyear,t.fiscalperiod)
-t.debit+t.credit AS OpeningBalance,
t.debit AS Debit,
t.credit AS Credit,
t.debit-t.credit AS [Difference],
ISNULL(o.opening,0)
+SUM(debit)OVER(PARTITION BY f.mainaccountcode ORDER BY t.fiscalyear,t.fiscalperiod)
-SUM(credit)OVER(PARTITION BY f.mainaccountcode ORDER BY t.fiscalyear,t.fiscalperiod) AS ClosingBalance
--INTO Reporting.master.MainAccountBalanceReport
FROM FullLedger f
LEFT JOIN Opening o ON f.mainaccountcode=o.mainaccountcode AND f.fiscalyear=o.fiscalyear
LEFT JOIN Transactions t ON t.mainaccountcode=f.mainaccountcode AND t.fiscalyear=f.fiscalyear
WHERE t.credit is not null AND t.debit is not null
AND CAST(t.enddate AS DATE)<CAST(GETDATE() AS DATE)
*/

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
