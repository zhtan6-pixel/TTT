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

TRUNCATE TABLE Reporting.datamart.Customers;


WITH

SalesDistrict ([district], [region]) AS (
SELECT * FROM 
    (VALUES ('SK', 'AB'), ('MB', 'AB'), ('AB', 'AB'),
            ('BC', 'BC'), ('YT', 'BC'), 
            ('NB', 'ON'), ('PE', 'ON'), ('NF', 'ON'), ('QC', 'ON'), ('ON', 'ON'), ('NS', 'ON')
    ) AS t([salesdstrct], [region])
),

SageRegion AS (
SELECT
	RTRIM(op.[VALUE]) AS [sagesite],
	RTRIM(c.[IDCUST]) AS [searchcustomer]
FROM [LH_CSF_D365_Insights].cannew.ARCUS c
LEFT JOIN [LH_CSF_D365_Insights].cannew.ARCUSO op
	ON c.[IDCUST] = op.[IDCUST]
	AND op.OPTFIELD = 'CLIENT'
WHERE SWACTV = 1 

),


CustBase AS (
SELECT	
	[sagesite], [region], [searchcustomer],
	[accountnum], [searchname], [custname],
	[segmentid], [lineofbusinessid], [credaccountstatus], 
	[invoiceaccount], [pricegroup], [partynumber], [inventsiteid],
	[subsegmentid], [subsegment], [employeeresponsible],
	[salesdistrictid], [salesdistrict], [lineofbusiness],
	[businessunit], [department], [industry], [types], [market], 
	[banner], [onhold], CAST([customersince] AS DATE) AS [customersince]
FROM [LH_CSF_D365_Insights].[master].[customers]
LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension
	ON [defaultdimension] = [dimensionid]
LEFT JOIN SageRegion r
	ON [inventsiteid] <> 'ON'
	AND [searchname] = [searchcustomer]
LEFT JOIN SalesDistrict d
	ON LEFT([salesdistrict], 2) = [district]
WHERE [businessunit] IS NOT NULL
)

INSERT INTO Reporting.datamart.Customers
SELECT 
	(CASE
		WHEN [inventsiteid] = 'ON' THEN 'ON' WHEN [sagesite] IS NOT NULL THEN [sagesite]
		WHEN [employeeresponsible] LIKE 'staffsales.%' OR [employeeresponsible] LIKE 'Admin%' THEN [inventsiteid]
		ELSE [region]
	END) AS	[Region],
	[inventsiteid] AS [Site],
	[accountnum] AS [Customer Account],
	[searchname] AS [Sage Customer],
	[custname] AS [Customer Name],
	[invoiceaccount] AS [Invoice Account],
	[credaccountstatus] AS [Credit Account Status],
	[onhold] AS [OnHold Status],
	[salesdistrictid] AS [Sales District ID],
	[salesdistrict] AS [Sales District],
	/*(CASE
		WHEN [searchname] = 'J370' THEN 'National'
		ELSE [businessunit]
	END)*/
	[businessunit] AS [Business Unit],
	[department] AS [Department],
	[industry] AS [Industry],
	[types] AS [Type],
	[market] AS [Market],
	[segmentid] AS [Segment], 
	[subsegment] AS [Sub-Segment],
	[banner] AS [Banner],
	[lineofbusinessid] AS [Line Of Business ID],
	[lineofbusiness] AS [Line Of Business],
	(CASE	
		--WHEN [employeeresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco'
		WHEN [employeeresponsible] LIKE 'Natalie%' THEN 'Natalie Choi'
		ELSE [employeeresponsible]
	END) AS [Salesperson],
	(CASE 
		WHEN [searchname] LIKE '%[0-9]%' 
			THEN [accountnum] + ' / ' + [searchname] + ' - ' + [custname]
		ELSE [accountnum] + ' - ' + [custname] 
	END) AS [CustInfo],
	[customersince] AS [Customer Since]
FROM CustBase


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.CustManagers;

TRUNCATE TABLE Reporting.datamart.CustManagers;

WITH

CustManagers AS (
SELECT * FROM (
	SELECT 
		[accountnum],
		(CASE
			WHEN CHARINDEX('.', [locator]) > 0 AND CHARINDEX('@', [locator]) > 0
				THEN UPPER(LEFT([locator], 1)) + 
					 LOWER(SUBSTRING([locator], 2, CHARINDEX('.', [locator]) - 2))
		END) + ' ' +
		(CASE
			WHEN CHARINDEX('.', [locator]) > 0 AND CHARINDEX('@', [locator]) > 0
				THEN UPPER(LEFT(
					SUBSTRING([locator], CHARINDEX('.', [locator]) + 1, 
					CHARINDEX('@', [locator]) - CHARINDEX('.', [locator]) - 1), 1)) +
					 LOWER(SUBSTRING(
						SUBSTRING([locator], CHARINDEX('.', [locator]) + 1, 
						CHARINDEX('@', [locator]) - CHARINDEX('.', [locator]) - 1), 2, 100))
		END) AS [manager]
	FROM [LH_CSF_D365_Insights].[master].customers_contact_info
	WHERE purpose = 'Sales Manager' --Cindy's original
	--WHERE purpose LIKE '%Sales Manager%'  --2026.07.16  edit for customer mapping because purpose column not only has sales manager
	--WHERE description like'%Sales Manager%' ---2026.07.16  edit for customer mapping because purpose column not only has sales manager
	) base
--WHERE [manager] IN ('Eric Yuen', 'Hanieh Haghi')
)

INSERT INTO Reporting.datamart.CustManagers
SELECT		
	[accountnum] AS [Customer Account],
	[manager] AS [Manager]
--INTO Reporting.datamart.CustManagers
FROM CustManagers

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.CustomersAddress;

TRUNCATE TABLE Reporting.datamart.CustomersAddress;

WITH
CustsAddress AS (
SELECT 
	[locationid], [accountnum], 
	[isprimary], [roles],
	[description], [countryregionid],
	[street], [city], [state], [zipcode],
	[chargecodeprovince], [salestax], 
	[walmarttype], [walmartdepartment], 
	[walmartstorenumber], [dayofweek], 
	[deliveryinstruction1], [deliveryinstruction2], [routeid], [route]
FROM [LH_CSF_D365_Insights].[master].[customers_address]
)

INSERT INTO Reporting.datamart.CustomersAddress
SELECT  
	[locationid] AS [Cust Location], 
	[accountnum] AS [Customer Account], 
	[isprimary] AS [Is Primary], 
	[roles] AS [Role],
	[description] AS [Description], 
	[countryregionid] AS [Country Region],
	[street] AS [Street], 
	[city] AS [City], 
	[state] AS [State], 
	[zipcode] AS [Zipcode],
	[chargecodeprovince] AS [Charge Code Prov], 
	[salestax] AS [Sales Tax], 
	[walmarttype] AS [Walmart Type], 
	[walmartdepartment] AS [Walmart Department], 
	[walmartstorenumber] AS [Walmart Store], 
	[dayofweek] AS [Day Of Week], 
	[deliveryinstruction1] AS [Del Instruction 1], 
	[deliveryinstruction2] AS [Del Instruction 2], 
	[routeid] AS [Route], 
	[route] AS [Route Desc]
--INTO Reporting.datamart.CustomersAddress
FROM CustsAddress

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.CustomersPriContact;

TRUNCATE TABLE Reporting.datamart.CustomersPriContact; 

WITH
CustContact AS (
SELECT
    [accountnum], [Phone], [Email]
FROM (
    SELECT 
        [accountnum], [type], [locator]
    FROM [LH_CSF_D365_Insights].[master].[customers_contact_info]
    WHERE [isprimary] = 1 AND [type] IN ('Phone', 'Email')
) AS SourceTable
PIVOT ( MAX([locator]) FOR [type] IN ([Phone], [Email]) ) AS PivotTable
)

INSERT INTO Reporting.datamart.CustomersPriContact
SELECT
    [accountnum] AS [Customer Accout], 
    [Phone], [Email]
--INTO Reporting.datamart.CustomersPriContact
FROM CustContact


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.CustomersAddrContact;

TRUNCATE TABLE Reporting.datamart.CustomersAddrContact;

WITH 
CustsContact AS (
SELECT		
	[locationid], [accountnum],
	[isprimary], [roles],
	[type], [description], [number]
FROM [LH_CSF_D365_Insights].[master].[customers_address_contact]
)

INSERT INTO Reporting.datamart.CustomersAddrContact
SELECT
    [locationid] AS [Cust Location], 
	[accountnum] AS [Customer Account],
	[isprimary] AS [Is Primary], 
	[roles] AS [Roles],
	[type] AS [Type], 
	[description] AS [Description], 
	[number] AS [Number]
--INTO Reporting.datamart.CustomersAddrContact
FROM CustsContact

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }
