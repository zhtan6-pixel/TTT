-- Fabric notebook source

-- METADATA ********************

-- META {
-- META   "kernel_info": {
-- META     "name": "sqldatawarehouse"
-- META   },
-- META   "dependencies": {
-- META     "lakehouse": {
-- META       "default_lakehouse": "cd318b2f-d877-4348-b0de-f3cda309d077",
-- META       "default_lakehouse_name": "LH_CSF_D365_Insights",
-- META       "default_lakehouse_workspace_id": "d73eb3f3-afa9-4ba8-82ff-a5e57c213928",
-- META       "known_lakehouses": [
-- META         {
-- META           "id": "cd318b2f-d877-4348-b0de-f3cda309d077"
-- META         }
-- META       ]
-- META     },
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

--DROP TABLE IF EXISTS Reporting.datamart.PurchAutoCostAudit;

TRUNCATE TABLE Reporting.datamart.PurchAutoCostAudit;

WITH

Base AS (
SELECT 
	[orderer], h.[ordernumber], CAST([createddatetime] AS DATE) AS [createddatetime],
	CAST([onboarddate] AS DATE) AS [onboarddate], h.[purchtype], h.[purchstatus], 
	h.[approvalstatus], h.[documentstatus], [orderaccount], [purchname], [dlvterm], 
	h.[inventsiteid], h.[inventlocationid], [costarea], [voyagenumber], [apportionmentmethod], 
	[category], [costtypecode], [estimatedcost], [estimatedcurrency], [costvalue], [currency], [actualcost],
	(CASE
		WHEN [estimatedcost] > 20000 AND [category] <> 'Fixed' THEN 'Validate Amount & Category'
		WHEN [estimatedcost] > 20000 AND [category] = 'Fixed' THEN 'Validate Amount'
		WHEN [category] <> 'Fixed' THEN 'Change Category to Fixed'
		WHEN ([costvalue] = 0 OR [costvalue] IS NULL) AND ([estimatedcost] = 0 OR [estimatedcost] IS NULL) THEN 'Missing Voyage Entry & Incorrect Auto Cost Template' 
		WHEN (([costvalue] <> 0 OR [costvalue] IS NOT NULL) AND ([estimatedcost] = 0 OR [estimatedcost] IS NULL)) OR ([estimatedcost] = 0 OR [estimatedcost] IS NULL) THEN 'Missing Voyage Entry'
	END) AS [flag]
FROM [LH_CSF_D365_Insights].[master].[purchase_orders_header] h
LEFT JOIN [LH_CSF_D365_Insights].[master].[purchase_orders_additional_cost] a
	ON a.[ordernumber] = h.[ordernumber]
WHERE 
	h.approvalstatus IN ('Confirmed', 'Approved') 
	--AND h.[purchstatus] = 'Open order'
	AND [purchtype] = 'Purchase order' AND dlvterm <> 'Local'
)


INSERT INTO Reporting.datamart.PurchAutoCostAudit
SELECT
	[orderer] AS [Orderer], [inventsiteid] AS [Site], [inventlocationid] AS [Location], 
	[ordernumber] AS [Purch Num], [createddatetime] AS [Created Date], [onboarddate] AS [On Board Date], 
	[purchtype] AS [Purch Type], [purchstatus] AS [Purch Status], [approvalstatus] AS [Approval Status], 
	[documentstatus] AS [Document Status], [orderaccount] AS [Vendor], [purchname] AS [Vendor Name], 
	[dlvterm] AS [Delv Term], [costarea] AS [Voyage Cost Area], [voyagenumber] AS [Voyage], 
	[apportionmentmethod] AS [Voyage Apportionment Method], [category] AS [Voyage Category], 
	[costtypecode] AS [Cost Type], [estimatedcost] AS [Est Cost], [estimatedcurrency] AS [EstCost Currency], 
	[costvalue] AS [Cost Value], [actualcost] AS [Actual Cost], [currency] AS [Currency], [flag] AS [Flag]
--INTO Reporting.datamart.PurchAutoCostAudit
FROM Base

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
