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
-- META         }
-- META       ]
-- META     }
-- META   }
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.KPIReport;
--DELETE FROM Reporting.master.KPIReport WHERE Budget is not null;

DELETE FROM Reporting.master.KPIReport 
WHERE Version = 'Original'
AND Actual is not null
AND [Section] IN ('CoGS','Sales')
AND FiscalOrder>=202507;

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


With VoucherCustomer AS (
    -- customer invoice

    SELECT voucher, STRING_AGG(custaccount,', ') WITHIN GROUP(ORDER BY custaccount) AS customer 
    FROM [LH_CSF_D365_Insights].[master].customer_invoice_header 
    GROUP BY voucher

    UNION

    -- packing slip
    SELECT ledgervoucher AS voucher,STRING_AGG(orderaccount,', ')WITHIN GROUP(ORDER BY orderaccount) AS customer
    FROM [LH_CSF_D365_Insights].[master].packing_slip_header
    group by ledgervoucher

    UNION 

    -- customer transactions
    SELECT voucher,STRING_AGG(accountnum,', ')WITHIN GROUP(ORDER BY accountnum) AS customer
    FROM (SELECT DISTINCT voucher,accountnum FROM [LH_CSF_D365_Insights].[master].customer_transactions) c
    WHERE voucher not in (
        SELECT voucher 
        FROM [LH_CSF_D365_Insights].[master].customer_invoice_header 
    )
    group by voucher

    UNION

    -- customer rebate
    SELECT g.voucher,STRING_AGG(r.rebaterefsoldtoaccount,', ') WITHIN GROUP(ORDER BY r.rebaterefsoldtoaccount) AS customer
    FROM (SELECT DISTINCT rebatetransid,rebaterefsoldtoaccount FROM [LH_CSF_D365_Insights].[master].customers_rebate_deals_details_transactions) r
    INNER JOIN (SELECT DISTINCT voucher,documentnum FROM [LH_CSF_D365_Insights].[master].general_ledger_line) g ON g.documentnum=r.rebatetransid
    group by g.voucher

),

AllData AS (

    SELECT CONCAT(RIGHT(LEFT(b.budgetmodelid,6),4),'-',RIGHT(b.budgetmodelid,LEN(b.budgetmodelid)-8)) AS FiscalPeriod,
    CONCAT(RIGHT(LEFT(b.budgetmodelid,6),4),'-',RIGHT(b.budgetmodelid,LEN(b.budgetmodelid)-8)) AS FiscalPeriod2,
    RIGHT(LEFT(b.budgetmodelid,6),4) AS FiscalYear,
    RIGHT(b.budgetmodelid,LEN(b.budgetmodelid)-8) AS FiscalMonth,
    RIGHT(LEFT(b.budgetmodelid,6),4)*100+RIGHT(b.budgetmodelid,LEN(b.budgetmodelid)-8) AS FiscalOrder,
    RIGHT(LEFT(b.budgetmodelid,6),4)*100+RIGHT(b.budgetmodelid,LEN(b.budgetmodelid)-8) AS FiscalOrder2,
    b.ledgerdimension,
    b.dimensionvalue AS Dimension,
    sum(b.accountingcurrencyamount) AS Budget,
    NULL AS Actual,
    NULL AS TransDate,
    NULL AS Customer,
    NULL AS Voucher,
    '' AS Description
    FROM LH_CSF_D365_Insights.master.budget_line b
    INNER JOIN LH_CSF_D365_Insights.master.ledger_dimension l ON l.ledgerdimensionid=b.ledgerdimension
    WHERE b.budgetmodelid like '%P%'
    GROUP BY b.budgetmodelid,b.ledgerdimension,b.dimensionvalue

    UNION ALL

    SELECT CONCAT(v.fiscalyear,'-',TRIM(RIGHT(v.fiscalperiod,2))) AS FiscalPeriod,
    CASE WHEN v.fiscalyear='2025' AND TRIM(RIGHT(v.fiscalperiod,2))=13 AND v.accountingdate>'2025-12-27'
        THEN '2025-14'
        ELSE CONCAT(v.fiscalyear,'-',TRIM(RIGHT(v.fiscalperiod,2))) END AS FiscalPeriod2,
    v.fiscalyear AS FiscalYear,
    TRIM(RIGHT(v.fiscalperiod,2)) AS FiscalMonth,
    v.fiscalyear*100+TRIM(RIGHT(v.fiscalperiod,2)) AS FiscalOrder,
    CASE WHEN v.fiscalyear='2025' AND TRIM(RIGHT(v.fiscalperiod,2))=13 AND v.accountingdate>'2025-12-27'
        THEN 202514
        ELSE v.fiscalyear*100+TRIM(RIGHT(v.fiscalperiod,2)) END AS FiscalOrder2,
    v.ledgerdimension,
    v.ledgeraccount AS Dimension,
    NULL AS Budget,
    v.accountingcurrencyamount AS Actual,
    v.accountingdate AS TransDate,
    vc.customer AS Customer,
    v.voucher AS Voucher,
    v.description AS Description
    FROM LH_CSF_D365_Insights.master.ledger_voucher_transactions v
    INNER JOIN LH_CSF_D365_Insights.master.ledger_dimension l ON l.ledgerdimensionid=v.ledgerdimension
    LEFT JOIN VoucherCustomer vc ON vc.voucher=v.voucher
    --GROUP BY v.fiscalyear,v.fiscalperiod,v.ledgerdimension,v.ledgeraccount,v.voucher,vc.customer
)


-- Sales & COGS

INSERT INTO Reporting.master.KPIReport (
    WeekP13,Version,FiscalPeriod,FiscalPeriod2,FiscalYear,FiscalMonth,FiscalOrder,FiscalOrder2,
    [Section],SectionOrder,Site,Region,Type,TypeOrder,
    Dimension,DimensionValue,MainAccount,BusinessUnit,
    Department,Market,Industry,Types,Banner,ItemGroup,
    Budget,Actual,TransDate,Customer,CustomerName,
    Voucher,Description,AllocationGroup
)

SELECT '5 Weeks' AS WeekP13,'Original' AS Version,d.FiscalPeriod,d.FiscalPeriod2,d.FiscalYear,d.FiscalMonth,d.FiscalOrder,d.FiscalOrder2,
CASE WHEN a.accountcategory IN ('SALES','SALERETDIS','SELLEXP-AGENT') OR l.mainaccountcode IN ('200200','200220','200240','200260') THEN 'Sales'
    WHEN l.mainaccountcode BETWEEN '210000' AND '210780' THEN 'CoGS'
    ELSE NULL END AS [Section],
CASE WHEN a.accountcategory IN ('SALES','SALERETDIS','SELLEXP-AGENT') OR l.mainaccountcode IN ('200200','200220','200240','200260') THEN 1
    WHEN l.mainaccountcode BETWEEN '210000' AND '210780' THEN 2
    ELSE NULL END AS [SectionOrder],
l.businessunit AS [Site],
CASE WHEN l.bannercode BETWEEN '0001' AND '0008' THEN '01 - National'
    ELSE CONCAT(l.businessunitcode,' - ',l.businessunit) END AS Region,
CASE WHEN l.bannercode BETWEEN '0001' AND '0008' AND l.businessunitcode IN ('02') THEN 'National - BC'
    WHEN l.bannercode BETWEEN '0001' AND '0008' AND l.businessunitcode IN ('03') THEN 'National - ON'
    WHEN l.bannercode BETWEEN '0001' AND '0008' AND l.businessunitcode IN ('04') THEN 'National - AB'
    WHEN l.bannercode BETWEEN '0001' AND '0008' AND l.businessunitcode IN ('01') THEN 'National'
    WHEN l.marketcode IN ('100') AND l.typescode IN ('100') AND (l.bannercode not BETWEEN '0001' AND '0008' OR l.bannercode is null) THEN 'Mainstream'
    WHEN l.marketcode IN ('200') AND (l.typescode IN ('100','200') OR l.typescode is null) AND l.bannercode in ('0019') THEN 'Asian Market - T&T'
    WHEN l.marketcode IN ('200') AND l.typescode IN ('100') AND (l.bannercode not in ('0019') OR l.bannercode is null) THEN 'Asian Market - Others'
    WHEN l.typescode IN ('200') AND (l.bannercode not in ('0019') OR l.bannercode not BETWEEN '0001' AND '0008' OR l.bannercode is null) THEN 'Food Service'
    WHEN l.typescode IN ('300') AND (l.bannercode not BETWEEN '0001' AND '0008' OR l.bannercode is null) THEN 'Seafood Service'
    WHEN l.businessunitcode IN ('02') THEN 'Others - BC'
    WHEN l.businessunitcode IN ('03') THEN 'Others - ON'
    WHEN l.businessunitcode IN ('04') THEN 'Others - AB'
    WHEN l.businessunitcode IN ('01') THEN 'Others - National'
    ELSE NULL END AS [Type],
CASE WHEN l.bannercode BETWEEN '0001' AND '0008' AND l.businessunitcode IN ('02') THEN 1
    WHEN l.bannercode BETWEEN '0001' AND '0008' AND l.businessunitcode IN ('03') THEN 2
    WHEN l.bannercode BETWEEN '0001' AND '0008' AND l.businessunitcode IN ('04') THEN 3
    WHEN l.bannercode BETWEEN '0001' AND '0008' AND l.businessunitcode IN ('01') THEN 4
    WHEN l.marketcode IN ('100') AND l.typescode IN ('100') AND (l.bannercode not BETWEEN '0001' AND '0008' OR l.bannercode is null) THEN 5
    WHEN l.marketcode IN ('200') AND (l.typescode IN ('100','200') OR l.typescode is null) AND l.bannercode in ('0019') THEN 6
    WHEN l.marketcode IN ('200') AND l.typescode IN ('100') AND (l.bannercode not in ('0019') OR l.bannercode is null) THEN 7
    WHEN l.typescode IN ('200') AND (l.bannercode not in ('0019') OR l.bannercode not BETWEEN '0001' AND '0008' OR l.bannercode is null) THEN 8
    WHEN l.typescode IN ('300') AND (l.bannercode not BETWEEN '0001' AND '0008' OR l.bannercode is null) THEN 9
    WHEN l.businessunitcode IN ('02') THEN 10
    WHEN l.businessunitcode IN ('03') THEN 11
    WHEN l.businessunitcode IN ('04') THEN 12
    WHEN l.businessunitcode IN ('01') THEN 13
    ELSE NULL END AS [TypeOrder],
d.Dimension,
CONCAT(l.mainaccount,'-',l.businessunit,'-',l.department,'-',l.market,'-',l.industry,'-',l.types,'-',l.banner,'-',itemgroup) AS DimensionValue,
CONCAT(l.mainaccountcode,'-',l.mainaccount) AS MainAccount,
CONCAT(l.businessunitcode,'-',l.businessunit) AS BusinessUnit,
CONCAT(l.departmentcode,'-',l.department) AS Department,
CONCAT(l.marketcode,'-',l.market) AS Market,
CONCAT(l.industrycode,'-',l.industry) AS Industry,
CONCAT(l.typescode,'-',l.types) AS Types,
CONCAT(l.bannercode,'-',l.banner) AS Banner,
CONCAT(l.itemgroupcode,'-',l.itemgroup) AS ItemGroup,
CASE WHEN a.accountcategory IN ('SALES','SALERETDIS','SELLEXP-AGENT') OR l.mainaccountcode IN ('200200','200220','200240','200260') THEN d.Budget*-1 ELSE d.Budget END AS Budget,
CASE WHEN a.accountcategory IN ('SALES','SALERETDIS','SELLEXP-AGENT') OR l.mainaccountcode IN ('200200','200220','200240','200260') THEN d.Actual*-1 ELSE d.Actual END AS Actual,
d.TransDate,
d.Customer,
c.custname AS CustomerName,
d.Voucher,
d.Description,
CASE WHEN l.bannercode BETWEEN '0001' AND '0008' THEN CONCAT(l.bannercode,'-',l.banner)
ELSE CONCAT(l.typescode,'-',l.types) END AS AllocationGroup
--INTO Reporting.master.KPIReport
FROM AllData d
INNER JOIN LH_CSF_D365_Insights.master.ledger_dimension l ON l.ledgerdimensionid=d.ledgerdimension
LEFT JOIN LH_CSF_D365_Insights.master.main_accounts a ON a.mainaccountid=l.mainaccountcode
LEFT JOIN LH_CSF_D365_Insights.master.customers c ON c.accountnum=d.Customer
WHERE (a.accountcategory IN ('SALES','SALERETDIS','SELLEXP-AGENT') OR l.mainaccountcode IN ('200200','200220','200240','200260')
OR l.mainaccountcode BETWEEN '210000' AND '210780')
AND d.FiscalOrder>=202507
AND Actual is not null



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--- Gross Profit
DELETE FROM Reporting.master.KPIReport 
WHERE [Section] IN ('Gross Profit')
AND Version='Original'
AND WeekP13='5 Weeks'
AND Actual is not null;

INSERT INTO Reporting.master.KPIReport (
    WeekP13,Version,FiscalPeriod,FiscalPeriod2,FiscalYear,FiscalMonth,FiscalOrder,FiscalOrder2,
    [Section],SectionOrder,Site,Region,Type,TypeOrder,
    Dimension,DimensionValue,MainAccount,BusinessUnit,
    Department,Market,Industry,Types,Banner,ItemGroup,
    Budget,Actual,TransDate,Customer,CustomerName,
    Voucher,Description,AllocationGroup
)
SELECT '5 Weeks' AS WeekP13,
'Original' AS Version,
FiscalPeriod,FiscalPeriod2,FiscalYear,FiscalMonth,FiscalOrder,FiscalOrder2,
'Gross Profit' AS [Section],
3 AS [SectionOrder],
Site,
Region,
Type,
TypeOrder,
Dimension,
DimensionValue,
MainAccount,
BusinessUnit,
Department,
Market,
Industry,
Types,
Banner,
ItemGroup,
CASE WHEN [Section]='Sales' THEN Budget ELSE -1*Budget END AS Budget,
CASE WHEN [Section]='Sales' THEN Actual ELSE -1*Actual END AS Actual,
TransDate,
Customer,
CustomerName,
Voucher,
Description,
AllocationGroup
FROM Reporting.master.KPIReport
WHERE Version='Original'
AND WeekP13='5 Weeks'
ANd Actual is not null


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

/*

INSERT INTO Reporting.master.KPIReport (
    Version,FiscalPeriod,FiscalYear,FiscalMonth,FiscalOrder,
    [Section],SectionOrder,Site,Region,Type,TypeOrder,
    Dimension,DimensionValue,MainAccount,BusinessUnit,
    Department,Market,Industry,Types,Banner,ItemGroup,
    Budget,Actual,TransDate,Customer,CustomerName,
    Voucher,Description
)

SELECT 'Original' AS Version,
CONCAT(FiscalYear,'-',FiscalMonth) AS FiscalPeriod,
CAST(FiscalYear AS Decimal) AS FiscalYear,
CAST(FiscalMonth AS Decimal) AS FiscalMonth,
CAST(FiscalYear*100+FiscalMonth AS INT) AS FiscalOrder,
[Section],
CAST(SectionOrder AS INT) AS SectionOrder,
Site,
Region,
Type,
CAST(TypeOrder AS INT) AS TypeOrder,
'' AS Dimension,
'' AS DimensionValue,
'' AS MainAccount,
'' AS BusinessUnit,
'' AS Department,
'' AS Market,
'' AS Industry,
'' AS Types,
'' AS Banner,
'' AS ItemGroup,
Budget,
Actual,
'' AS TransDate,
'' AS Customer,
'' AS CustomerName,
'' AS Voucher,
'' AS Description
FROM Reporting.master.KPIReportLegacy
--WHERE FiscalYear='2024';
*/

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

SELECT FiscalPeriod,SUM(CASE WHEN Customer is null then 1 else 0 END) AS CannotFindCust,
count(*) AS TotalRecord,
ROUND(SUM(CASE WHEN Customer is null then 1 else 0 END)/CAST(count(*) AS FLOAT),4) AS PctCannotFindCust
FROM Reporting.master.KPIReport
WHERE Budget is NULL AND FiscalPeriod IN ('2025-7','2025-8','2025-9') 
GROUP BY FiscalPeriod

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
