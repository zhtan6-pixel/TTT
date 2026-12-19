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

--DROP TABLE IF EXISTS Reporting.master.ActualEstimateExpenseByDepartment2027;
DELETE FROM Reporting.master.ActualEstimateExpenseByDepartment2027;

INSERT INTO Reporting.master.ActualEstimateExpenseByDepartment2027(
    AccountCategory,Category,FiscalYear,FiscalPeriod,FiscalPeriodOrder,
    Date,MainAccount,BusinessUnit,Department,DepartmentMgt,Budget,Actual,Description,CreatedDate,
    industry, industrycode, types, typescode -- added on Dec 15
)
SELECT * 
-- INTO Reporting.master.ActualEstimateExpenseByDepartment2027
FROM (

    SELECT CONCAT(a.accountcategory,' (',a.categorydesc,')') AS AccountCategory,
    CASE WHEN a.accountcategory is not null THEN a.categorydesc ELSE ld.mainaccount END AS Category,
    f.fiscalyear AS FiscalYear,
    CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
    f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
    b.date AS Date,
    CONCAT(ld.mainaccountcode,' : ',ld.mainaccount) AS MainAccount,
    CASE WHEN ld.businessunitcode is null then '99 - No Business Unit'
        ELSE CONCAT(ld.businessunitcode,' - ',ld.businessunit) END AS BusinessUnit,
    CASE WHEN ld.departmentcode IS NULL THEN '999 - No Department'
        ELSE CONCAT(ld.departmentcode,' - ',ld.department) END AS Department,
    CASE WHEN a.accountcategory IN ('SALARYEXP','OTHEREMPEXP') THEN 'Human Resources - Payroll'
        WHEN ld.departmentcode IS NULL THEN 'No Department'
        ELSE ld.department END AS DepartmentMgt,
    b.accountingcurrencyamount AS Budget,
    NULL AS Actual,
    b.comment AS Description,
    b.date AS CreatedDate,
    ld.industry, ld.industrycode, ld.types, ld.typescode -- added on Dec 15
    FROM master.budget_line b
    LEFT JOIN master.ledger_dimension ld ON ld.ledgerdimensionid=b.ledgerdimension
    LEFt JOiN master.main_accounts a On ld.mainaccountcode=a.mainaccountid
    LEFT JOIN master.fiscal_period f On f.startdate<=b.date AND f.enddate>=b.date
    WHERE b.budgetmodelid  IN ('FY2025','FY2026','FY2027')
    AND a.accounttype='Expense'
    AND ld.mainaccountcode>=230000 
    AND ld.mainaccountcode<400000
    


    UNION ALL

    SELECT CONCAT(a.accountcategory,' (',a.categorydesc,')') AS AccountCategory,
    CASE WHEN a.accountcategory is not null THEN a.categorydesc ELSE ld.mainaccount END AS Category,
    f.fiscalyear AS FiscalYear,
    CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
    f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
    CAST(v.accountingdate AS DATE) AS Date,
    CONCAT(ld.mainaccountcode,' : ',ld.mainaccount) AS MainAccount,
    CASE WHEN ld.businessunitcode is null then '99 - No Business Unit'
        ELSE CONCAT(ld.businessunitcode,' - ',ld.businessunit) END AS BusinessUnit,
    CASE WHEN ld.departmentcode IS NULL THEN '999 - No Department'
        ELSE CONCAT(ld.departmentcode,' - ',ld.department) END AS Department,
    CASE WHEN a.accountcategory IN ('SALARYEXP','OTHEREMPEXP')  THEN 'Human Resources - Payroll'
        WHEN ld.departmentcode IS NULL THEN 'No Department'
        ELSE ld.department END AS DepartmentMgt,
    NULL AS Budget,
    v.accountingcurrencyamount AS Actual,
    CASE WHEN ld.mainaccountcode='200200' AND v.documentnumber like 'RTN%'
       THEN CONCAT('Rebate for ',ld.banner,' [',v.documentnumber,']')
       ELSE v.description END AS Description,
    v.createddatetime AS CreatedDate, 
    ld.industry, ld.industrycode, ld.types, ld.typescode -- added on Dec 15
    FROM master.ledger_voucher_transactions v
    LEFT JOIN master.ledger_dimension ld ON ld.ledgerdimensionid=v.ledgerdimension
    LEFt JOiN master.main_accounts a On ld.mainaccountcode=a.mainaccountid
    LEFT JOIN master.fiscal_period f On f.startdate<=v.accountingdate AND f.enddate>=v.accountingdate
    WHERE a.accounttype='Expense' 
    AND v.fiscalperiod!='Period 14'
    AND v.fiscalperiod!='Period 0'
    AND f.fiscalyear >= 2025
    AND ld.mainaccountcode>=230000 
    AND ld.mainaccountcode<400000
    

) AS Temp

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************


INSERT INTO Reporting.master.ActualEstimateExpenseByDepartment2027(
    AccountCategory,Category,FiscalYear,FiscalPeriod,FiscalPeriodOrder,
    Date,MainAccount,BusinessUnit,Department,DepartmentMgt,Budget,Actual,Description,CreatedDate,
    industry, industrycode, types, typescode -- added on Dec 15
)
SELECT a.AccountCategory,
a.Category,
a.FiscalYear,
CONCAT(a.FiscalYear,'-',RIGHT(CONCAT('00',b.Mon),2)) AS FiscalMonth,
a.FiscalYear*100+b.Mon AS FiscalPeriodOrder,
NULL AS Date,
a.MainAccount,
a.BusinessUnit,
a.Department,
a.DepartmentMgt,
NULL AS Budget,
NULL AS Actual,
NULL AS Description,
NULL AS CreatedDate,
a.industry, a.industrycode, a.types, a.typescode -- added on Dec 15
FROM Reporting.master.ActualEstimateExpenseByDepartment2027 a
CROSS JOIN (
	SELECT TOP 13 ROW_NUMBER()OVER(ORDER BY (SELECT NULL)) AS Mon
	FROM Reporting.master.ActualEstimateExpenseByDepartment2027
) b



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
