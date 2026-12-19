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


--DROP TABLE IF EXISTS Reporting.datamart.ItemShippedLot;

TRUNCATE TABLE Reporting.datamart.ItemShippedLot;

WITH 

InventTrans AS (
SELECT
	Trans.[itemid], Items.[name] AS [itemname], [lotid], 
	[batchid], [referenceid], [invoiceid], Trans.[packingslipid], 
	[accountnum], Trans.[searchname], Trans.[name] AS [custname], [type], 
	(CASE
		WHEN [iscwproduct] = 1
			THEN -1 * [cwqty] 
		ELSE -1 * [qty]
	END) AS [qty], Trans.[unit], salesresponsible,
	CAST([datestatus] AS DATE) AS [datestatus], [inventsiteid], 
	Trans.[inventlocationid], [wmslocationid], [wmspalletid], 
	CAST([expdate] AS DATE) AS [expdate], 
	CAST([bestbeforedate] AS DATE) AS [bestbeforedate],
	CAST(datephysical AS DATE) AS [datephysical], [deliverylocationid]
	, UOM = Trans.unit	-- added on June 10, 2026
	
FROM [LH_CSF_D365_Insights].[master].[inventory_transactions] Trans
LEFT JOIN (
		SELECT DISTINCT ordernumber, salesresponsible 
		FROM [LH_CSF_D365_Insights].[master].customer_invoice_header
	) Inv ON Inv.ordernumber = Trans.referenceid
LEFT JOIN [LH_CSF_D365_Insights].[master].packing_slip_header Pack
	ON Pack.[packingslipid] = Trans.[packingslipid]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] Items
    ON Trans.[itemid] = Items.[itemnumber]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] ItemsUOM
    ON Trans.[itemid] = ItemsUOM.[itemid]
	AND Trans.[unit] = ItemsUOM.[tounit]
    AND ItemsUOM.[fromunit] = RIGHT(Items.[uomseqgroupid],2) 
WHERE 
	[type] = 'Sales order'
	AND ([issue]  = 'Sold' OR [receipt] = 'Purchased')
	AND datephysical <> '1900-01-01' 
),


CustsAddress AS (
SELECT 
	[locationid], CAST([validfrom] AS DATE) AS [validfrom], 
	CAST([validto] AS DATE) AS [validto], [street], [city], 
	[state], [zipcode], [chargecodeprovince], [salestax], 
    [countryregionid], [walmarttype], [walmartdepartment], [walmartstorenumber]
FROM [LH_CSF_D365_Insights].[master].[customers_address]
),

Contact AS (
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

INSERT INTO Reporting.datamart.ItemShippedLot
SELECT
	[itemid] AS [Item], [itemname] AS [Item Desc], [datephysical] AS [Physical Date], 
	[datestatus] AS [Invoice Date], [invoiceid] AS [Invoice Number], [referenceid] AS [Order Number], 
	[packingslipid] AS [Packing Slip], [batchid] AS [Batch], [salesresponsible] AS [Salesperson], 
	[qty] AS [Qty], [inventsiteid] AS [Site], [inventlocationid] AS [Location], [wmslocationid] AS [WMS Location],
	[expdate] AS [Expired Date], [bestbeforedate] AS [Best Before Date], InventTrans.[accountnum] AS [Customer Account], 
	[custname] AS [Customer Name], [Phone], [street] AS [Street], [city] AS [City], [state] AS [State], 
	[zipcode] AS [Zip Code], [countryregionid] AS [Country], [Email], UOM
--INTO Reporting.datamart.ItemShippedLot
FROM InventTrans
LEFT JOIN CustsAddress
	ON InventTrans.[deliverylocationid] = CustsAddress.[locationid]
	AND [validfrom] <= [datestatus] AND [datestatus] <= [validto]
LEFT JOIN Contact
	ON Contact.[accountnum] = InventTrans.[accountnum]
WHERE 
	[batchid] IS NOT NULL
	AND [invoiceid] IS NOT NULL 
	AND [packingslipid] IS NOT NULL



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
