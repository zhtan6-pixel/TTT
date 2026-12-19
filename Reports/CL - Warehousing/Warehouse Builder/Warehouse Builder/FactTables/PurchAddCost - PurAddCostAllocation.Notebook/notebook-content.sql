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

--DROP TABLE IF EXISTS Reporting.datamart.PurchAddCost;

TRUNCATE TABLE Reporting.datamart.PurchAddCost;

WITH 

Vendors AS (
SELECT 
	[vendnumber], [vendname], [inventsiteid],
	[inventlocation], [paymmode], [taxgroup],
	[itmcosttypegroupid], [currency], [searchname],
	[vendgroupid], [vendgroup], [dlvtermid], [dlvterm], 
	[paymtermid], [paymterm], [defaultdimension]
FROM [LH_CSF_D365_Insights].[master].[vendors]
),

Purch AS (
SELECT
	Line.[ordernumber], Line.[purchtype],
	Line.[purchstatus], [orderaccount], [dlvterm],
	SUM([qtyordered]) AS [totalqtyordered], 
	SUM([lineamount]) AS [totalamount],
	Line.[currencycode], Line.[defaultdimension]	
FROM [LH_CSF_D365_Insights].[master].purchase_orders_line Line
INNER JOIN [LH_CSF_D365_Insights].[master].purchase_orders_header Header
ON Line.ordernumber = Header.ordernumber
AND Line.purchtype = Header.purchtype
GROUP BY 
	Line.[ordernumber], Line.[purchtype], 
	Line.[currencycode], Line.[purchstatus], 
	[orderaccount], Line.[defaultdimension], [dlvterm]	
),

PurchAddCost AS (
SELECT 
	[costarea], [ordernumber],
	[apportionmentmethod], [category],
	[costtypecode], [costvalue],
	[estimatedcurrency], [currency],
	[estimatedcost], [actualcost], [mincostamount]
FROM [LH_CSF_D365_Insights].[master].[purchase_orders_additional_cost]
WHERE [costarea] = 'Purchase order'
)


INSERT INTO Reporting.datamart.PurchAddCost
SELECT 
	[costarea] AS [Cost Area],
	a.[ordernumber] AS [PO Number], 
	[orderaccount] AS [Vendor],
	[vendname] AS [Vendname],
	[apportionmentmethod] AS [Method], 
	[category] AS [Catergory], 
	[costtypecode] AS [Cost Type], 
	[costvalue] AS [Cost Value], 
	[estimatedcurrency] AS [Est Currency], 
	[estimatedcost] AS [Est Cost Value], 
	a.[currency] AS [Act Currency], 
	[actualcost] AS [Act Cost Value], 
	[mincostamount] AS [Min Cost Value], 
	[purchtype] AS [PO Type], 
	[purchstatus] AS [PO Status], 
	p.[dlvterm] AS [Delivery Term], 
	[totalqtyordered] AS [Qty], 
	[totalamount] AS [PO Amount], 
	[currencycode] AS [Currency] 
--INTO Reporting.datamart.PurchAddCost
FROM PurchAddCost a
INNER JOIN Purch p
	ON a.[ordernumber] = p.ordernumber
LEFT JOIN Vendors v
	ON [orderaccount] = v.[vendnumber]

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.PurchAddCostAllocation;

TRUNCATE TABLE  Reporting.datamart.PurchAddCostAllocation;

WITH 

Base AS (
SELECT 
	al.[inventsiteid], al.[inventlocationid], al.[costtype], al.[reversed],
	CAST(al.[allocateddate] AS DATE) AS [allocateddate], al.[ordertype], 
	al.[ordernumber], al.[itemid], [name], al.[shipcosttypeid], al.[allocatedamount], 
	al.[currencycode], al.[exchrate]/100 AS [exchrate], vl.purchprice, 
	vl.netamount, vl.netamountcad, vl.qty, vl.unitid, COALESCE(factor, 1) AS factor, 
	grosswidth, grossdepth, grossheight, vl.volume, vl.[weight], al.[invoice], 
	CAST(al.[invoicedate] AS DATE) AS [invoicedate], al.[voucher], al.[inventbatchid],
	CONCAT(grosswidth, ' x ', grossdepth, ' x ', grossheight) AS [itemdimension],
	al.[inventtransid], vl.voyageid, vl.shipcontainerid, vl.folioid, vl.transtype, vl.shipvesselid
FROM [LH_CSF_D365_Insights].[master].purchase_orders_additional_cost_allocation al
LEFT JOIN [LH_CSF_D365_Insights].[master].voyages_line vl
	ON vl.transrefid =  al.ordernumber       
	AND vl.itemid = al.itemid
	AND vl.inventtransid = al.inventtransid   
LEFT JOIN [LH_CSF_D365_Insights].[master].products p
	ON p.itemnumber = al.itemid
LEFT JOIN [LH_CSF_D365_Insights].[master].products_unit_conversion uom
	ON p.itemnumber = uom.itemid
	AND uom.tounit = 'EA'
	AND uom.[fromunit] = vl.unitid

)

INSERT INTO Reporting.datamart.PurchAddCostAllocation
SELECT 
	[costtype] AS [Cost Type], [reversed] AS [Reversed], [allocateddate] AS [Allocated Date], 
	[ordertype] AS [Order Type],  [inventsiteid] AS [Site], [inventlocationid] AS [Location], 
	[ordernumber] AS [Doc Num], [inventbatchid] AS [Batch], [shipcosttypeid] AS [Ship Cost Type], 
	[itemid] AS [Item], [name] AS [Item Name], [currencycode] AS [Currency], [allocatedamount] AS [Allocated Amount], 
	[allocatedamount] * [exchrate] AS [Allocated Amount CAD], qty AS [Quantity], [purchprice] AS [Purch Price], 
	[netamount] AS [Purch Amount], netamountcad AS [Purch Amount CAD], [grosswidth] AS [Gross Width], 
	grossdepth AS [Gross Depth], grossheight AS [Gross Height], [volume] AS [Volumn], [invoice] AS [Invoice], 
	[invoicedate] AS [Invoice Date], [voucher] AS [Voucher], [voyageid] AS [Voyage], [inventtransid] AS [Lot]
--INTO Reporting.datamart.PurchAddCostAllocation
FROM Base


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
