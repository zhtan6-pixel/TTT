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
-- META         },
-- META         {
-- META           "id": "bab79c5a-9e28-4d56-9143-a3a8d74d6c49",
-- META           "type": "Lakewarehouse"
-- META         }
-- META       ]
-- META     }
-- META   }
-- META }

-- CELL ********************

--BC/AB

TRUNCATE TABLE [Reporting].[snapshots].[sagesalesinvoices];

WITH 
CALENDAR AS (
SELECT
    [FYEAR] AS [year],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
	CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
    [WEEKSTART] AS [weekstart],
    [WEEKEND] AS [weekend]
FROM Reporting.snapshots.fiscalweek
),


Customer AS (
SELECT
	RTRIM(CLI.[VALUE]) AS [site],
	RTRIM([CustomerId]) AS [searchcustomer],
	RTRIM(UNIQ.[VALUE]) AS [customeraccount],
	RTRIM([Department]) AS [sagedepartment],
	RTRIM([DepartmentBreakdown]) AS [sagedepartmentbreakdown]
FROM [LH_CSF_D365_Insights].candasnapshots.[DEPARTMENT]
LEFT JOIN [LH_CSF_D365_Insights].cannew.ARCUSO CLI
	ON [CustomerId] = CLI.IDCUST
	AND CLI.OPTFIELD = 'CLIENT'
LEFT JOIN [LH_CSF_D365_Insights].cannew.ARCUSO UNIQ 
	ON [CustomerId] = UNIQ.IDCUST
	AND UNIQ.OPTFIELD = 'UNIQUECUST'
WHERE
	[Department] <> 'OTHERS' 
),

DBInvoice AS (
SELECT
	[year] + [period] + '0' + [periodweek] AS [key],
	RTRIM(CUSTOMER) AS [searchcustomer],
	RTRIM(ITEM) AS [searchitem],
	RTRIM(SALESPER1) AS [salespersoncode],
	RTRIM(D.[LOCATION]) AS [location],
	SUM(EXTINVMISC - HDRDISC) AS [sales],
	SUM( (EXTINVMISC - HDRDISC) * CAST( ISNULL(PCTSASPLT2/100,0) AS DECIMAL(19,3)) ) AS [rebateamount],
	SUM(EXTICOST) AS [cost],
	SUM( (QTYSHIPPED * UNITCONV) / COSTCONV) AS [qty]

FROM [LH_CSF_D365_Insights].cannew.OEINVH H 
INNER JOIN [LH_CSF_D365_Insights].cannew.OEINVD D
	ON H.INVUNIQ = D.INVUNIQ
	AND D.LINETYPE = 1 
	AND D.CATEGORY <> 'DP' 
LEFT JOIN [LH_CSF_D365_Insights].cannew.ICILOC
	ON ITEMNO = D.ITEM
	AND ICILOC.[LOCATION] = '1'
LEFT JOIN [LH_CSF_D365_Insights].cannew.ARCUS
	ON IDCUST = CUSTOMER
LEFT JOIN CALENDAR
	ON CONVERT(DATE, CAST(CAST(INVDATE AS BIGINT) AS CHAR(8)), 112) BETWEEN weekstart AND weekend
WHERE
	INVFISCYR IN ('2024', '2025') 
	AND SALESPER1 NOT IN ('ZBC','SF','ZAB','OMOO','ZON','CSF')
GROUP BY
	CUSTOMER, ITEM, SALESPER1, D.[LOCATION], [year], [period], [periodweek]
),

CRDInvoice AS (
SELECT

	[year] + [period] + '0' + [periodweek] AS [key],
	RTRIM(CUSTOMER) AS [searchcustomer],
	RTRIM(ITEM) AS [searchitem],
	RTRIM(SALESPER1) AS [salespersoncode],
	RTRIM(D.[LOCATION]) AS [location],
	-1 * SUM(EXTCRDMISC - HDRDISC) AS [sales],
	-1 * SUM( (EXTCRDMISC - HDRDISC) * CAST( ISNULL(PCTSASPLT2/100,0) AS DECIMAL(19,3)) ) AS [rebateamount],
	-1 * SUM(UNITCOST * ((QTYRETURN * UNITCONV) / COSTCONV)) AS [cost], 
	-1 * SUM((QTYRETURN * UNITCONV) / COSTCONV) AS [qty]

FROM [LH_CSF_D365_Insights].cannew.OECRDH H 
INNER JOIN [LH_CSF_D365_Insights].cannew.OECRDD D 
	ON D.CRDUNIQ = H.CRDUNIQ 
	AND D.LINETYPE = 1  -- miscellaneous lines only
LEFT JOIN [LH_CSF_D365_Insights].cannew.ICILOC
	ON ITEMNO = D.ITEM
	AND ICILOC.[LOCATION] = '1'
LEFT JOIN [LH_CSF_D365_Insights].cannew.ARCUS
	ON IDCUST = CUSTOMER
LEFT JOIN CALENDAR
	ON CONVERT(DATE, CAST(CAST(CRDDATE AS BIGINT) AS CHAR(8)), 112) BETWEEN weekstart AND weekend
WHERE
	CRDFISCYR IN ('2024', '2025')
	AND SALESPER1 NOT IN ('ZBC','SF','ZAB','OMOO','ZON','CSF')
GROUP BY
	CUSTOMER, ITEM, SALESPER1, D.[LOCATION], [year], [period], [periodweek]
),

Invoice AS (
SELECT 
	* 
FROM DBInvoice
UNION ALL

SELECT 
	* 
FROM CRDInvoice
),

Items AS (
SELECT
	RTRIM(ICITEM.ITEMNO) AS [searchitem],
	RTRIM([VALUE]) AS [item]
FROM [LH_CSF_D365_Insights].cannew.ICITEM
LEFT JOIN [LH_CSF_D365_Insights].cannew.ICCATG
	ON ICITEM.CATEGORY = ICCATG.CATEGORY
LEFT JOIN [LH_CSF_D365_Insights].cannew.ICITEMO
	ON ICITEMO.ITEMNO = ICITEM.ITEMNO
	AND OPTFIELD = 'UNIQUECODE'
WHERE
	ICITEM.CATEGORY <> 'DP' 
)

INSERT INTO [Reporting].[snapshots].[sagesalesinvoices]
SELECT 
	[key], Customer.[site], [location],
	Customer.[customeraccount], Customer.[searchcustomer],
	Invoice.[salespersoncode], Invoice.[searchitem], Items.[item], 
	Customer.[sagedepartment], Customer.[sagedepartmentbreakdown], 
	SUM( ISNULL([sales], 0) ) AS [sales],
	SUM( ISNULL([rebateamount], 0) ) AS [rebateamount],
	SUM( ISNULL([cost], 0) ) AS [cost],
	SUM( ISNULL([qty], 0) ) AS [qty]
FROM Invoice
INNER JOIN Customer
	ON Customer.[searchcustomer] = Invoice.[searchcustomer]
LEFT JOIN Items
	ON Invoice.[searchitem] = Items.[searchitem]
GROUP BY 
	[key], Customer.[site], [location],
	Customer.[customeraccount], Customer.[searchcustomer],
	Invoice.[salespersoncode], Invoice.[searchitem], Items.[item], 
	Customer.[sagedepartment], Customer.[sagedepartmentbreakdown]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- CELL ********************

--ON

WITH 
CALENDAR AS (
SELECT
    [FYEAR] AS [year],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
	CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
    [WEEKSTART] AS [weekstart],
    [WEEKEND] AS [weekend]
FROM Reporting.snapshots.fiscalweek
),


Customer AS (
SELECT
	'ON' AS [site],
	RTRIM([CustomerId]) AS [searchcustomer],
	RTRIM(UNIQ.[VALUE]) AS [customeraccount],
	RTRIM([Department]) AS [sagedepartment],
	RTRIM([DepartmentBreakdown]) AS [sagedepartmentbreakdown]
FROM [LH_CSF_D365_Insights].sixsnapshots.[DEPARTMENT]
LEFT JOIN [LH_CSF_D365_Insights].sixnew.ARCUSO CLI
	ON [CustomerId] = CLI.IDCUST
	AND CLI.OPTFIELD = 'CLIENT'
LEFT JOIN [LH_CSF_D365_Insights].sixnew.ARCUSO UNIQ
	ON [CustomerId] = UNIQ.IDCUST
	AND UNIQ.OPTFIELD = 'UNIQUECUST'
WHERE
	[Department] <> 'OTHERS' 
),

DBInvoice AS (
SELECT
	[year] + [period] + '0' + [periodweek] AS [key],
	RTRIM(CUSTOMER) AS [searchcustomer],
	RTRIM(ITEM) AS [searchitem],
	RTRIM(SALESPER1) AS [salespersoncode],
	RTRIM(D.[LOCATION]) AS [location],
	SUM(EXTINVMISC - HDRDISC) AS [sales],
	SUM( (EXTINVMISC - HDRDISC) * CAST( ISNULL(PCTSASPLT2/100,0) AS DECIMAL(19,3)) ) AS [rebateamount],
	SUM(EXTICOST) AS [cost],
	SUM( (QTYSHIPPED * UNITCONV) / COSTCONV) AS [qty]

FROM [LH_CSF_D365_Insights].sixnew.OEINVH H 
INNER JOIN [LH_CSF_D365_Insights].sixnew.OEINVD D
	ON H.INVUNIQ = D.INVUNIQ
	AND D.LINETYPE = 1 
	AND D.CATEGORY <> 'DP' 
LEFT JOIN [LH_CSF_D365_Insights].sixnew.ICILOC
	ON ITEMNO = D.ITEM
	AND ICILOC.[LOCATION] = '1'
LEFT JOIN [LH_CSF_D365_Insights].sixnew.ARCUS
	ON IDCUST = CUSTOMER
LEFT JOIN CALENDAR
	ON CONVERT(DATE, CAST(CAST(INVDATE AS BIGINT) AS CHAR(8)), 112) BETWEEN weekstart AND weekend
WHERE
	INVFISCYR IN ('2024', '2025') 
	AND SALESPER1 NOT IN ('ZBC','SF','ZAB','OMOO','ZON','CSF')
GROUP BY
	CUSTOMER, ITEM, SALESPER1, D.[LOCATION], [year], [period], [periodweek]
),

CRDInvoice AS (
SELECT

	[year] + [period] + '0' + [periodweek] AS [key],
	RTRIM(CUSTOMER) AS [searchcustomer],
	RTRIM(ITEM) AS [searchitem],
	RTRIM(SALESPER1) AS [salespersoncode],
	RTRIM(D.[LOCATION]) AS [location],
	-1 * SUM(EXTCRDMISC - HDRDISC) AS [sales],
	-1 * SUM( (EXTCRDMISC - HDRDISC) * CAST( ISNULL(PCTSASPLT2/100,0) AS DECIMAL(19,3)) ) AS [rebateamount],
	-1 * SUM(UNITCOST * ((QTYRETURN * UNITCONV) / COSTCONV)) AS [cost], 
	-1 * SUM((QTYRETURN * UNITCONV) / COSTCONV) AS [qty]

FROM [LH_CSF_D365_Insights].sixnew.OECRDH H 
INNER JOIN [LH_CSF_D365_Insights].sixnew.OECRDD D 
	ON D.CRDUNIQ = H.CRDUNIQ 
	AND D.LINETYPE = 1  -- miscellaneous lines only
LEFT JOIN [LH_CSF_D365_Insights].sixnew.ICILOC
	ON ITEMNO = D.ITEM
	AND ICILOC.[LOCATION] = '1'
LEFT JOIN [LH_CSF_D365_Insights].sixnew.ARCUS
	ON IDCUST = CUSTOMER
LEFT JOIN CALENDAR
	ON CONVERT(DATE, CAST(CAST(CRDDATE AS BIGINT) AS CHAR(8)), 112) BETWEEN weekstart AND weekend
WHERE
	CRDFISCYR IN ('2024', '2025')
	AND SALESPER1 NOT IN ('ZBC','SF','ZAB','OMOO','ZON','CSF')
GROUP BY
	CUSTOMER, ITEM, SALESPER1, D.[LOCATION], [year], [period], [periodweek]
),

Invoice AS (
SELECT 
	* 
FROM DBInvoice
UNION ALL

SELECT 
	* 
FROM CRDInvoice
),

Items AS (
SELECT
	RTRIM(ICITEM.ITEMNO) AS [searchitem],
	RTRIM([VALUE]) AS [item]
FROM [LH_CSF_D365_Insights].sixnew.ICITEM
LEFT JOIN [LH_CSF_D365_Insights].sixnew.ICCATG
	ON ICITEM.CATEGORY = ICCATG.CATEGORY
LEFT JOIN [LH_CSF_D365_Insights].sixnew.ICITEMO
	ON ICITEMO.ITEMNO = ICITEM.ITEMNO
	AND OPTFIELD = 'UNIQUECODE'
WHERE
	ICITEM.CATEGORY <> 'DP' 
)

INSERT INTO [Reporting].[snapshots].[sagesalesinvoices]
SELECT 
	[key], Customer.[site], [location],
	Customer.[customeraccount], Customer.[searchcustomer],
	Invoice.[salespersoncode], Invoice.[searchitem], Items.[item], 
	Customer.[sagedepartment], Customer.[sagedepartmentbreakdown], 
	SUM( ISNULL([sales], 0) ) AS [sales],
	SUM( ISNULL([rebateamount], 0) ) AS [rebateamount],
	SUM( ISNULL([cost], 0) ) AS [cost],
	SUM( ISNULL([qty], 0) ) AS [qty]
FROM Invoice
INNER JOIN Customer
	ON Customer.[searchcustomer] = Invoice.[searchcustomer]
LEFT JOIN Items
	ON Invoice.[searchitem] = Items.[searchitem]
GROUP BY 
	[key], Customer.[site], [location],
	Customer.[customeraccount], Customer.[searchcustomer],
	Invoice.[salespersoncode], Invoice.[searchitem], Items.[item], 
	Customer.[sagedepartment], Customer.[sagedepartmentbreakdown]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
