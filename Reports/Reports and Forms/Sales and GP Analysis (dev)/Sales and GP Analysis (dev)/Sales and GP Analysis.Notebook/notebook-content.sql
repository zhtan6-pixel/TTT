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

-- - Revenue
-- 1. SALES : Sales
-- 1. SALERETDIS : Sales returns and discounts
-- 1. SELLEXP-AGENT : Agency Expense
-- - Expense
-- 1. SELLEXP (Rebate On Sales)
-- 1. SELLEXP (Deal Sheet Bill Back)
-- 1. SALERETDIS (Discount)
-- - Cost of Goods Sold
-- 1. COGS : Cost of goods sold
-- 1. COGSCV : Cost Variance
-- 1. SELLEXP : Selling expense
-- - Other Income
-- 1. OTHERINC : Other income
-- - Other Expenses
-- 1. SG&A
-- 1. DEPREXP : Depreciation expense (Amortization)
-- 1. INTEXP : Interest expense
-- 1. TAXEXP : Tax expense

-- CELL ********************

DROP TABLE IF EXISTS Reporting.master.SalesAndGPAnalysis;
With SalesGPRaw AS(

	SELECT 'Actual' AS AmountType,
	t.fiscalyear AS FiscalYear,
	CONCAT(t.fiscalyear,'-',RIGHT(CONCAT('0',CAST(RIGHT(t.fiscalperiod,2) AS INT)),2)) AS FiscalPeriod,
	CAST(t.accountingdate AS DATE) AS TransDate,
	CASE WHEN RIGHT(CONCAT('0',CAST(RIGHT(t.fiscalperiod,2) AS INT)),2)='01' THEN DATEPART(WEEK,DATEADD(DAY,7-DATEPART(WEEKDAY,t.accountingdate),t.accountingdate)) 
			ELSE DATEPART(WEEK,DATEADD(DAY,DATEPART(WEEKDAY,t.accountingdate)*-1+1,t.accountingdate)) END-DATEPART(WEEK,DATEADD(DAY,6,y.yearstart))+1 AS FiscalWeek,
	DATEADD(DAY,DATEPART(WEEKDAY,t.accountingdate)*-1+1,t.accountingdate) AS WeekStart,
	DATEADD(DAY,7-DATEPART(WEEKDAY,t.accountingdate),t.accountingdate) AS WeekEnd,
	ld.businessunit AS BusinessUnit,
	CASE WHEN ld.mainaccountcode IN ('200000','200020','200040','200060') THEN 'Sales'
		WHEN ld.mainaccountcode IN ('200080','200100') THEN 'Sales Return'
		WHEN ld.mainaccountcode IN ('200280','200300','200320','200340') THEN 'Agency Expense'
		WHEN ld.mainaccountcode IN ('200120','200140','200160','200180','200240','200260') THEN 'Deal Sheet & Discount'
		WHEN ld.mainaccountcode IN ('200200','200220') THEN 'Rebate'
		WHEN ld.mainaccountcode BETWEEN '210000' AND '210020' THEN 'Cost of Goods Sold'
		WHEN ld.mainaccountcode IN ('210200','210240','210260','210280','210300','210320','210340','210360',
			'210380','210400','210540','210560','210580','210600','210700','210720','210760','210780') THEN 'Cost Variance'
		WHEN ld.mainaccountcode BETWEEN '210040' AND '210060' THEN 'Cost Variance'
		WHEN ld.mainaccountcode IN ('210220') THEN 'MMBC'
		WHEN ld.mainaccountcode IN ('210460','210520') THEN 'Expired Goods & Discard'
		WHEN ld.mainaccountcode BETWEEN '210620' AND '210680' THEN 'Expired Goods & Discard'
		WHEN ld.mainaccountcode BETWEEN '210080' AND '210100' THEN 'Freight & Loading'
		WHEN ld.mainaccountcode BETWEEN '210120' AND '210140' THEN 'Freight & Loading'
		WHEN ld.mainaccountcode BETWEEN '210160' AND '210190' THEN 'Freight & Loading'
		WHEN ld.mainaccountcode IN ('210480','210500','210740') THEN 'Inventory Adjustment'
		WHEN ld.mainaccountcode BETWEEN '210420' AND '210440' THEN 'Inventory Adjustment'
		ELSE NULL END AS Category,
	CONCAT(ld.mainaccountcode,' : ',ld.mainaccount) AS MainAccount,
	CASE WHEN ld.itemgroup is not null THEN CONCAT(ld.itemgroupcode,' - ',ld.itemgroup) ELSe NULL END AS ItemGroup,
	SUM(t.accountingcurrencyamount*-1) AS Amount
	FROM master.ledger_voucher_transactions t
	LEFT JOIN master.ledger_dimension ld ON t.ledgerdimension=ledgerdimensionid
	LEFT JOIN master.main_accounts a On a.mainaccountid=ld.mainaccountcode
	LEFT JOIN (
		  SELECT fiscalyear,MIN(startdate) as yearstart
		  FROM master.fiscal_period f 
		  GROUP BY fiscalyear 
		) y ON y.fiscalyear=t.fiscalyear
	WHERE (ld.mainaccountcode like '200%' OR ld.mainaccountcode like '210%')
	AND CAST(RIGHT(t.fiscalperiod,2) AS INT) NOT IN (0,14)
	AND t.fiscalyear>=2025
	GROUP BY t.fiscalyear,t.fiscalperiod,t.accountingdate,ld.businessunit,ld.mainaccountcode,ld.mainaccount,y.yearstart,ld.itemgroup,itemgroupcode

	UNION ALL
	
	SELECT 'Budget' AS AmountType,
	f.fiscalyear AS FiscalYear,
	CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('00',f.fiscalmonth),2)) AS FiscalPeriod,
	CAST(f.startdate AS DATE) AS TransDate,
	CASE WHEN RIGHT(CONCAT('00',f.fiscalmonth),2)='01' THEN DATEPART(WEEK,DATEADD(DAY,7-DATEPART(WEEKDAY,f.startdate),f.startdate)) 
		ELSE DATEPART(WEEK,DATEADD(DAY,DATEPART(WEEKDAY,f.startdate)*-1+1,f.startdate)) END-DATEPART(WEEK,DATEADD(DAY,6,y.yearstart))+1 AS FiscalWeek,
	DATEADD(DAY,DATEPART(WEEKDAY,f.startdate)*-1+1,f.startdate) AS WeekStart,
	DATEADD(DAY,7-DATEPART(WEEKDAY,f.startdate),f.startdate) AS WeekEnd,
	ld.businessunit AS BusinessUnit,
	CASE WHEN ld.mainaccountcode IN ('200000','200020','200040','200060') THEN 'Sales'
			WHEN ld.mainaccountcode IN ('200080','200100') THEN 'Sales Return'
			WHEN ld.mainaccountcode IN ('200280','200300','200320','200340') THEN 'Agency Expense'
			WHEN ld.mainaccountcode IN ('200120','200140','200160','200180','200240','200260') THEN 'Deal Sheet & Discount'
			WHEN ld.mainaccountcode IN ('200200','200220') THEN 'Rebate'
			WHEN ld.mainaccountcode BETWEEN '210000' AND '210020' THEN 'Cost of Goods Sold'
			WHEN ld.mainaccountcode IN ('210200','210240','210260','210280','210300','210320','210340','210360',
				'210380','210400','210540','210560','210580','210600','210700','210720','210760','210780') THEN 'Cost Variance'
			WHEN ld.mainaccountcode BETWEEN '210040' AND '210060' THEN 'Cost Variance'
			WHEN ld.mainaccountcode IN ('210220') THEN 'MMBC'
			WHEN ld.mainaccountcode IN ('210460','210520') THEN 'Expired Goods & Discard'
			WHEN ld.mainaccountcode BETWEEN '210620' AND '210680' THEN 'Expired Goods & Discard'
			WHEN ld.mainaccountcode BETWEEN '210080' AND '210100' THEN 'Freight & Loading'
			WHEN ld.mainaccountcode BETWEEN '210120' AND '210140' THEN 'Freight & Loading'
			WHEN ld.mainaccountcode BETWEEN '210160' AND '210190' THEN 'Freight & Loading'
			WHEN ld.mainaccountcode IN ('210480','210500','210740') THEN 'Inventory Adjustment'
			WHEN ld.mainaccountcode BETWEEN '210420' AND '210440' THEN 'Inventory Adjustment'
			ELSE NULL END AS Category,
	CONCAT(ld.mainaccountcode,' : ',ld.mainaccount) AS MainAccount,
	CASE WHEN ld.itemgroup is not null THEN CONCAT(ld.itemgroupcode,' - ',ld.itemgroup) ELSe NULL END AS ItemGroup,
	b.accountingcurrencyamount*-1 AS Amount
	FROM master.budget_line b
	LEFT JOIN master.fiscal_period f ON f.startdate<=b.date AND f.enddate>=b.date
	LEFT JOIN master.ledger_dimension ld ON ld.ledgerdimensionid=b.ledgerdimension
	LEFT JOIN (
			SELECT fiscalyear,MIN(startdate) as yearstart
			FROM master.fiscal_period f 
			GROUP BY fiscalyear 
			) y ON y.fiscalyear=f.fiscalyear
	WHERE budgetmodelid not like '%P%'
	AND f.fiscalyear>=2025
	AND (ld.mainaccountcode like '200%' OR ld.mainaccountcode like '210%')

)

SELECT AmountType,FiscalYear,FiscalPeriod,FiscalWeek,
CONCAT('Week ',FiscalWeek,' (',CAST(FORMAT(WeekStart,'yyyy MMM dd') AS VARCHAR(15)),' - ',CAST(FORMAT(WeekEnd,'MMM dd') AS VARCHAR(10)),')') AS WeekDesc,
CASE WHEN Category IN ('Sales','Deal Sheet & Discount','Sales Return','Agency Expense','Rebate') THEN 'Sales' 
	ELSE 'Cost of Goods Sold' END AS Section,
CASE WHEN Category IN ('Sales','Deal Sheet & Discount','Sales Return','Agency Expense','Rebate') THEN 1 
	ELSE 2 END AS SectionOrder,
CASE WHEN Category IN ('Sales') THEN 'Sales'
	WHEN Category IN ('Deal Sheet & Discount','Sales Return','Agency Expense','Rebate') THEN 'Adjustment'
	WHEN Category IN ('Cost of Goods Sold') THEN 'Cost of Goods Sold'
	ELSE 'Adjustment' ENd AS Part,
CASE WHEN Category IN ('Sales') THEN 1
	WHEN Category IN ('Deal Sheet & Discount','Sales Return','Agency Expense','Rebate') THEN 3
	WHEN Category IN ('Cost of Goods Sold') THEN 2
	ELSE 3 ENd AS PartOrder,
CASE WHEN Category IN ('Sales') THEN 'Gross GP'
	WHEN Category IN ('Deal Sheet & Discount','Sales Return','Agency Expense','Rebate') THEN 'Adjustment'
	WHEN Category IN ('Cost of Goods Sold') THEN 'Gross GP'
	ELSE 'Adjustment' ENd AS Part2,
CASE WHEN Category IN ('Sales') THEN 1
	WHEN Category IN ('Deal Sheet & Discount','Sales Return','Agency Expense','Rebate') THEN 2
	WHEN Category IN ('Cost of Goods Sold') THEN 1
	ELSE 2 ENd AS PartOrder2,	
BusinessUnit,
ItemGroup,
Category,
CASE WHEN Category='Sales' THEN 1
	WHEN Category='Cost of Goods Sold' THEN 2
	WHEN Category='Rebate' THEN 3
	WHEN Category='Deal Sheet & Discount' THEN 4
	--WHEN Category='Cost of Goods Sold' THEN 4
	WHEN Category='Freight & Loading' THEN 5
	WHEN Category='Expired Goods & Discard' THEN 6
	WHEN Category='Inventory Adjustment' THEN 7
	WHEN Category='Cost Variance' THEN 8
	WHEN Category='MMBC' THEN 9
	ELSE 10 END AS CategoryOrder,
MainAccount,
SUM(Amount) AS Amount,
MAX(TransDate) AS DateAsOf
INTO Reporting.master.SalesAndGPAnalysis
FROM SalesGPRaw
GROUP BY AmountType,FiscalYear,FiscalPeriod,FiscalWeek,WeekStart,WeekEnd,BusinessUnit,Category,MainAccount,ItemGroup

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
