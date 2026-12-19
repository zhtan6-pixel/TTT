-- Fabric notebook source

-- METADATA ********************

-- META {
-- META   "kernel_info": {
-- META     "name": "sqldatawarehouse"
-- META   },
-- META   "dependencies": {
-- META     "warehouse": {
-- META       "default_warehouse": "ebce9a5a-4772-88cf-4219-d1795d4bcc61",
-- META       "known_warehouses": [
-- META         {
-- META           "id": "ebce9a5a-4772-88cf-4219-d1795d4bcc61",
-- META           "type": "Datawarehouse"
-- META         }
-- META       ]
-- META     }
-- META   }
-- META }

-- CELL ********************

DECLARE @CurrentFiscalYear INT;

SET @CurrentFiscalYear = (
    SELECT fc.fiscalyear
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -7, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

DECLARE @CurrentFiscalMonth INT;

SET @CurrentFiscalMonth = (
    SELECT fc.fiscalmonth
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -7, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

DECLARE @CurrentFiscalOrder INT;

SET @CurrentFiscalOrder = (
    SELECT fc.fiscalyear*100+fc.fiscalmonth
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -7, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

--- AB customers group to AB

DELETE FROM Reporting.master.KPIReport
WHERE Version='Adjustment'
AND FiscalOrder>=202507
AND Actual is not null
AND [Section] IN ('Sales','CoGS')
AND WeekP13='5 Weeks';


INSERT INTO Reporting.master.KPIReport (
    WeekP13,Version,FiscalPeriod,FiscalPeriod2,FiscalYear,FiscalMonth,FiscalOrder,FiscalOrder2,
    [Section],SectionOrder,Site,Region,Type,TypeOrder,
    Dimension,DimensionValue,MainAccount,BusinessUnit,
    Department,Market,Industry,Types,Banner,ItemGroup,
    Budget,Actual,TransDate,Customer,CustomerName,
    Voucher,Description,AllocationGroup
)

SELECT '5 Weeks' AS WeekP13,
'Adjustment' AS Version,
FiscalPeriod,FiscalPeriod2,FiscalYear,FiscalMonth,FiscalOrder,FiscalOrder2,
[Section],SectionOrder,
CASE WHEN CustomerName like '%- A' or CustomerName like '%- B' or Customer='C003798' THEN 'AB' ELSE Site END AS Site,

CASE WHEN (CustomerName like '%- A' or CustomerName like '%- B') AND LEFT(Banner,4) BETWEEN '0001' AND '0008' THEN '01 - National' 
    WHEN (CustomerName like '%- A' or CustomerName like '%- B') AND Region!='01 - National' THEN '04 - AB' 
    WHEN Customer='C003798' THEN '01 - National'
    ELSE Region END AS Region,

CASE WHEN (CustomerName like '%- A' or CustomerName like '%- B' or Customer='C003798') AND Type like 'National%' THEN 'National - AB'
WHEN CustomerName like '%- A' or CustomerName like '%- B' THEN REPLACE(Type,'BC','AB') 
ELSE Type END AS Type,

CASE WHEN CASE WHEN CustomerName like '%- A' or CustomerName like '%- B'  or Customer='C003798' THEN REPLACE(Type,'BC','AB') ELSE Type END='National - BC' THEN 1
    WHEN CASE WHEN CustomerName like '%- A' or CustomerName like '%- B' THEN REPLACE(Type,'BC','AB') ELSE Type END='National - ON' THEN 2
    WHEN CASE WHEN (CustomerName like '%- A' or CustomerName like '%- B' or Customer='C003798') AND Type like 'National%' THEN 'National - AB' ELSE NULL END='National - AB' THEN 3
    WHEN CASE WHEN CustomerName like '%- A' or CustomerName like '%- B'  or Customer='C003798' THEN REPLACE(Type,'BC','AB') ELSE Type END='National - AB' THEN 3
    WHEN CASE WHEN CustomerName like '%- A' or CustomerName like '%- B' THEN REPLACE(Type,'BC','AB') ELSE Type END='National' THEN 4
    WHEN CASE WHEN CustomerName like '%- A' or CustomerName like '%- B' THEN REPLACE(Type,'BC','AB') ELSE Type END='Mainstream' THEN 5
    WHEN CASE WHEN CustomerName like '%- A' or CustomerName like '%- B' THEN REPLACE(Type,'BC','AB') ELSE Type END='Aisan Market - T&T' THEN 6
    WHEN CASE WHEN CustomerName like '%- A' or CustomerName like '%- B' THEN REPLACE(Type,'BC','AB') ELSE Type END='Aisan Market - Others' THEN 7
    WHEN CASE WHEN CustomerName like '%- A' or CustomerName like '%- B' THEN REPLACE(Type,'BC','AB') ELSE Type END='Food Service' THEN 8
    WHEN CASE WHEN CustomerName like '%- A' or CustomerName like '%- B' THEN REPLACE(Type,'BC','AB') ELSE Type END='Seafood Service' THEN 9
    WHEN CASE WHEN CustomerName like '%- A' or CustomerName like '%- B' THEN REPLACE(Type,'BC','AB') ELSE Type END='Others - BC' THEN 10
    WHEN CASE WHEN CustomerName like '%- A' or CustomerName like '%- B' THEN REPLACE(Type,'BC','AB') ELSE Type END='Others - ON' THEN 11
    WHEN CASE WHEN CustomerName like '%- A' or CustomerName like '%- B' THEN REPLACE(Type,'BC','AB') ELSE Type END='Others - AB' THEN 12
    
    ELSE TypeOrder END AS TypeOrder,
Dimension,DimensionValue,MainAccount,
CASE WHEN CustomerName like '%- A' or CustomerName like '%- B' or Customer='C003798'THEN '04 - AB' ELSE BusinessUnit END AS BusinessUnit,
Department,Market,Industry,Types,Banner,ItemGroup,
Budget,Actual,TransDate,Customer,CustomerName,
Voucher,Description,AllocationGroup
FROM Reporting.master.KPIReport
WHERE [Section] IN ('Sales','CoGS') 
AND Actual is not null
AND Version='Original'
AND FiscalOrder>=202507
AND FiscalOrder<=@CurrentFiscalOrder
AND WeekP13='5 Weeks'
ORDER BY FiscalYear,FiscalMonth,Region,Market,Types

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DECLARE @CurrentFiscalYear INT;

SET @CurrentFiscalYear = (
    SELECT fc.fiscalyear
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -7, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

DECLARE @CurrentFiscalMonth INT;

SET @CurrentFiscalMonth = (
    SELECT fc.fiscalmonth
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -7, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

DECLARE @CurrentFiscalOrder INT;

SET @CurrentFiscalOrder = (
    SELECT fc.fiscalyear*100+fc.fiscalmonth
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -7, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

--DROP TABLE IF EXISTS Reporting.master.KPIReportAllocationRate;

DELETE FROM Reporting.master.KPIReportAllocationRate;

INSERT INTO Reporting.master.KPIReportAllocationRate(
    FiscalYear,FiscalMonth,Site,Market_origin,Types_origin,Market,Types,Banner,Sales,TotalSales,AllocationRate
)

SELECT * 
--INTO Reporting.master.KPIReportAllocationRate
FROM(
SELECT distinct FiscalYear,FiscalMonth,[Site],Market AS Market_origin,'-' AS Types_origin,
Market,Types,CASE WHEN AllocationGroup!=Types THEN AllocationGroup ELSE '-' END AS Banner,
SUM(Actual)OVER(PARTITION BY FiscalYear,FiscalMonth,Site,Market,AllocationGroup) AS Sales,
SUM(Actual)OVER(PARTITION BY FiscalYear,FiscalMonth,Site,Market) AS TotalSales,
iif(SUM(Actual)OVER(PARTITION BY FiscalYear,FiscalMonth,Site,Market)<>0, 
    SUM(Actual)OVER(PARTITION BY FiscalYear,FiscalMonth,Site,Market,AllocationGroup)/SUM(Actual)OVER(PARTITION BY FiscalYear,FiscalMonth,Site,Market),
    0) AS AllocationRate
FROM Reporting.master.KPIReport
WHERE [Section]='Sales' AND Actual is not null
AND Version = 'Adjustment'
AND FiscalOrder>=202507
AND FiscalOrder<=@CurrentFiscalOrder
AND WeekP13='5 Weeks'
--ORDER BY Site,Market

UNION ALL


SELECT distinct FiscalYear,FiscalMonth,Site,'-' AS Market_origin,'-' AS Types_origin,
Market,Types,CASE WHEN AllocationGroup!=Types THEN AllocationGroup ELSE '-' END AS Banner,
SUM(Actual)OVER(PARTITION BY FiscalYear,FiscalMonth,Site,Market,Types,AllocationGroup) AS Sales,
SUM(Actual)OVER(PARTITION BY FiscalYear,FiscalMonth,Site) AS TotalSales,
iif(SUM(Actual)OVER(PARTITION BY FiscalYear,FiscalMonth,Site) <> 0, 
    SUM(Actual)OVER(PARTITION BY FiscalYear,FiscalMonth,Site,Market,Types,AllocationGroup)/SUM(Actual)OVER(PARTITION BY FiscalYear,FiscalMonth,Site),
    0) AS AllocationRate
FROM Reporting.master.KPIReport
WHERE [Section]='Sales' AND Actual is not null 
AND Version = 'Adjustment'
AND FiscalOrder>=202507
AND FiscalOrder<=@CurrentFiscalOrder
AND WeekP13='5 Weeks'
--ORDER BY Site,Market

UNION ALL

SELECT distinct FiscalYear,FiscalMonth,
CONCAT('National',' - ',Site) AS Site,
--CASE WHEN Site='National' THEN  'National' ELSE CONCAT('National',' - ',Site) END AS Site,
'-' AS Market_origin,'-' AS Types_origin,
Market,Types,CASE WHEN AllocationGroup!=Types THEN AllocationGroup ELSE '-' END AS Banner,
SUM(Actual)OVER(PARTITION BY FiscalYear,FiscalMonth,Site,Market,Types,AllocationGroup) AS Sales,
SUM(Actual)OVER(PARTITION BY FiscalYear,FiscalMonth) AS TotalSales,
iif (SUM(Actual)OVER(PARTITION BY FiscalYear,FiscalMonth) <> 0, 
    SUM(Actual)OVER(PARTITION BY FiscalYear,FiscalMonth,Site,Market,Types,AllocationGroup)/SUM(Actual)OVER(PARTITION BY FiscalYear,FiscalMonth), 
    0) AS AllocationRate
FROM Reporting.master.KPIReport
WHERE [Section]='Sales' AND Actual is not null  AND Region='01 - National'
AND Version = 'Adjustment'
AND FiscalOrder>=202507
AND FiscalOrder<=@CurrentFiscalOrder
AND WeekP13='5 Weeks'



) AS Temp
ORDER BY Site,Market


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DECLARE @CurrentFiscalYear INT;

SET @CurrentFiscalYear = (
    SELECT fc.fiscalyear
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -7, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

DECLARE @CurrentFiscalMonth INT;

SET @CurrentFiscalMonth = (
    SELECT fc.fiscalmonth
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -7, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

DECLARE @CurrentFiscalOrder INT;

SET @CurrentFiscalOrder = (
    SELECT fc.fiscalyear*100+fc.fiscalmonth
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -7, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

DROP TABLE IF EXISTS Reporting.master.KPIReportTmp;

SELECT * 
INTO Reporting.master.KPIReportTmp
FROM Reporting.master.KPIReport
WHERE Version='Adjustment'
AND Actual is not null
AND Type like 'Others%'
AND [Section]='CoGS'
AND FiscalOrder>=202507
AND WeekP13='5 Weeks';

DELETE FROM Reporting.master.KPIReport
WHERE Version='Adjustment'
AND Actual is not null
AND Type like 'Others%'
AND [Section]='CoGS'
AND FiscalOrder>=202507
AND WeekP13='5 Weeks';


INSERT INTO Reporting.master.KPIReport (
    WeekP13,Version,FiscalPeriod,FiscalPeriod2,FiscalYear,FiscalMonth,FiscalOrder,FiscalOrder2,
    [Section],SectionOrder,Site,Region,Type,TypeOrder,
    Dimension,DimensionValue,MainAccount,BusinessUnit,
    Department,Market,Industry,Types,Banner,ItemGroup,
    Budget,Actual,TransDate,Customer,CustomerName,
    Voucher,Description,AllocationGroup
)

SELECT '5 Weeks' AS WeekP13,
'Adjustment' AS Version,
FiscalPeriod,FiscalPeriod2,r.FiscalYear,r.FiscalMonth,FiscalOrder,FiscalOrder2,
[Section],SectionOrder,
CASE WHEN a.Site like 'National -%' THEN RIGHT(a.Site,LEN(a.Site)-11)
    ELSE r.Site END AS Site,
CASE WHEN a.Banner!='-' THEN '01 - National' ELSE r.Region END AS Region,
CASE WHEN a.Banner!='-' AND r.Site!='National' THEN CONCAT('National - ',r.Site)
    WHEN a.Banner!='-' AND r.Site='National' AND a.Site = 'National - National' THEN RIGHT(a.Site,LEN(a.Site)-11)
    WHEN a.Banner!='-' AND r.Site='National' THEN a.Site
    WHEN a.Types='300-Seafood' THEN 'Seafood Service' 
    WHEN a.Types='200-Food Service' THEN 'Food Service' 
    WHEN a.Market='100-Mainstream' THEN 'Mainstream'
    WHEN a.Market='200-Asian' THEN 'Asian Market - Others' END AS Type,
CASE WHEN a.Banner!='-' AND (r.Site like '%BC' OR a.Site like '%BC') THEN 1
    WHEN a.Banner!='-' AND (r.Site like '%ON' OR a.Site like '%ON') THEN 2
    WHEN a.Banner!='-' AND (r.Site like '%AB' OR a.Site like '%AB') THEN 3
    WHEN a.Banner!='-' AND (r.Site like '%National' OR a.Site like '%National') THEN 4
    WHEN a.Types='300-Seafood' THEN 9 
    WHEN a.Types='200-Food Service' THEN 8
    WHEN a.Market='100-Mainstream' THEN 5
    WHEN a.Market='200-Asian' THEN 7 END AS TypeOrder,
Dimension,DimensionValue,
MainAccount,
BusinessUnit,
Department,
a.Market,
Industry,
a.Types,
a.Banner,
ItemGroup,
Budget,
r.Actual*a.AllocationRate AS Actual,
TransDate,
Customer,CustomerName,
Voucher,Description,AllocationGroup
FROM Reporting.master.KPIReportTmp r
LEFT JOIN Reporting.master.KPIReportAllocationRate a 
    ON a.FiscalYear=r.FiscalYear AND a.FiscalMonth=r.FiscalMonth
    AND a.Market_origin=r.Market AND a.Types_origin=r.Types
    AND ((a.Site not like 'National -%' AND a.Site=r.Site AND Type!='Others - National') OR (a.Site like 'National -%' AND r.Site='National' AND Type='Others - National'))
WHERE r.Version='Adjustment'
AND r.Actual is not null
AND Type like 'Others%'
AND r.[Section]='CoGS'
AND r.FiscalOrder>=202507
AND r.FiscalOrder<=@CurrentFiscalOrder
DROP TABLE IF EXISTS Reporting.master.KPIReportTmp;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DELETE FROM Reporting.master.KPIReport 
WHERE [Section] IN ('Gross Profit')
AND Version='Adjustment'
AND Actual is not null
AND WeekP13='5 Weeks';

INSERT INTO Reporting.master.KPIReport (
    WeekP13,Version,FiscalPeriod,FiscalPeriod2,FiscalYear,FiscalMonth,FiscalOrder,FiscalOrder2,
    [Section],SectionOrder,Site,Region,Type,TypeOrder,
    Dimension,DimensionValue,MainAccount,BusinessUnit,
    Department,Market,Industry,Types,Banner,ItemGroup,
    Budget,Actual,TransDate,Customer,CustomerName,
    Voucher,Description,AllocationGroup
)
SELECT '5 Weeks' AS WeekP13,
'Adjustment' AS Version,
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
WHERE Version='Adjustment'
AND WeekP13='5 Weeks'
AND Actual is not null

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DELETE FROM Reporting.master.KPIReport 
WHERE WeekP13='4 Weeks'
AND Actual is not null;

INSERT INTO Reporting.master.KPIReport (
    WeekP13,Version,FiscalPeriod,FiscalPeriod2,FiscalYear,FiscalMonth,FiscalOrder,FiscalOrder2,
    [Section],SectionOrder,Site,Region,Type,TypeOrder,
    Dimension,DimensionValue,MainAccount,BusinessUnit,
    Department,Market,Industry,Types,Banner,ItemGroup,
    Budget,Actual,TransDate,Customer,CustomerName,
    Voucher,Description,AllocationGroup
)
SELECT '4 Weeks' AS WeekP13,Version,FiscalPeriod,FiscalPeriod2,FiscalYear,FiscalMonth,FiscalOrder,FiscalOrder2,
    [Section],SectionOrder,Site,Region,Type,TypeOrder,
    Dimension,DimensionValue,MainAccount,BusinessUnit,
    Department,Market,Industry,Types,Banner,ItemGroup,
    Budget,Actual,TransDate,Customer,CustomerName,
    Voucher,Description,AllocationGroup
FROM Reporting.master.KPIReport
WHERE FiscalPeriod2!='2025-14'
AND Actual is not null

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DELETE FROM Reporting.master.KPIReport 
WHERE Actual is null AND Budget is null
AND WeekP13='5 Weeks';

INSERT INTO Reporting.master.KPIReport (
    WeekP13,Version,FiscalPeriod,FiscalPeriod2,FiscalYear,FiscalMonth,FiscalOrder,FiscalOrder2,
    [Section],SectionOrder,Site,Region,Type,TypeOrder,
    Dimension,DimensionValue,MainAccount,BusinessUnit,
    Department,Market,Industry,Types,Banner,ItemGroup,
    Budget,Actual,TransDate,Customer,CustomerName,
    Voucher,Description,AllocationGroup
)
SELECT DISTINCT '5 Weeks' AS WeekP13,b.Version,a.FiscalPeriod,a.FiscalPeriod2,
    a.FiscalYear,a.FiscalMonth,a.FiscalOrder,a.FiscalOrder2,
    b.[Section],b.SectionOrder,a.Site,b.Region,b.Type,b.TypeOrder,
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
    NULL AS Budget,
    NULL AS Actual,
    NULL AS TransDate,
    NULL AS Customer,
    NULL AS CustomerName,
    NULL AS Voucher,
    NULL AS Description,
    NULL AS AllocationGroup
FROM (
    SELECT distinct FiscalPeriod,FiscalPeriod2,FiscalYear,FiscalMonth,FiscalOrder,FiscalOrder2,Site 
    FROM Reporting.master.KPIReport
) a
CROSS JOIN (
    SELECT distinct Version,[Section],SectionOrder,Region,Type,TypeOrder
    FROM Reporting.master.KPIReport
) b


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DELETE FROM Reporting.master.KPIReport 
WHERE Actual is null AND Budget is null
AND WeekP13='4 Weeks';

INSERT INTO Reporting.master.KPIReport (
    WeekP13,Version,FiscalPeriod,FiscalPeriod2,FiscalYear,FiscalMonth,FiscalOrder,FiscalOrder2,
    [Section],SectionOrder,Site,Region,Type,TypeOrder,
    Dimension,DimensionValue,MainAccount,BusinessUnit,
    Department,Market,Industry,Types,Banner,ItemGroup,
    Budget,Actual,TransDate,Customer,CustomerName,
    Voucher,Description,AllocationGroup
)
SELECT DISTINCT '4 Weeks' AS WeekP13,b.Version,a.FiscalPeriod,a.FiscalPeriod2,
    a.FiscalYear,a.FiscalMonth,a.FiscalOrder,a.FiscalOrder2,
    b.[Section],b.SectionOrder,a.Site,b.Region,b.Type,b.TypeOrder,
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
    NULL AS Budget,
    NULL AS Actual,
    NULL AS TransDate,
    NULL AS Customer,
    NULL AS CustomerName,
    NULL AS Voucher,
    NULL AS Description,
    NULL AS AllocationGroup
FROM (
    SELECT distinct FiscalPeriod,FiscalPeriod2,FiscalYear,FiscalMonth,FiscalOrder,FiscalOrder2,Site 
    FROM Reporting.master.KPIReport
) a
CROSS JOIN (
    SELECT distinct Version,[Section],SectionOrder,Region,Type,TypeOrder
    FROM Reporting.master.KPIReport
) b


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
