-- Fabric notebook source

-- METADATA ********************

-- META {
-- META   "kernel_info": {
-- META     "name": "sqldatawarehouse"
-- META   },
-- META   "dependencies": {
-- META     "lakehouse": {
-- META       "default_lakehouse_name": "",
-- META       "default_lakehouse_workspace_id": "",
-- META       "known_lakehouses": []
-- META     },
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

-- MARKDOWN ********************

-- # datadraftpaper

-- CELL ********************


DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @FiscalYear SMALLINT,
    @FiscalPeriod SMALLINT;

SELECT TOP 1
      @FiscalYear = FYEAR
    , @FiscalPeriod = FPERIOD
FROM Reporting.snapshots.fiscalweek
WHERE @asofdate BETWEEN WEEKSTART AND WEEKEND;



-----------sales-salesperson--------------
WITH Sales AS(
    SELECT
          soh.custaccount
        , soh.salesname
        , soh.salesresponsible AS salesperson
        , soh.salestype

        , sil.invoicenumber
        , sil.invoicedate
        , sil.salesorder
        , sil.itemid
        , sil.qty AS salesqty
        , sil.salesunit
        , sil.unitprice
        , sil.lineamount AS salesamount
        , sil.inventtransid

    FROM LH_CSF_D365_Insights.master.customer_invoice_line sil

    LEFT JOIN LH_CSF_D365_Insights.master.sales_orders_header soh
        ON sil.salesorder = soh.ordernumber
),
----------Lot-Batch-----------------
InventoryBridge AS (
    SELECT
    it.itemid,
    it.lotid,
    it.batchid
    FROM LH_CSF_D365_Insights.master.inventory_transactions it
   
),

----------Batch-PO--------------
POBridge AS(
    SELECT
          pol.ordernumber AS ponumber
        , pol.itemid
        , pol.inventbatchid
        , pol.purchqty
        , pol.purchunit
        , pol.purchprice
        , pol.lineamount         AS poamount

        , poh.purchtype
        , poh.itembuyergroupid
        , poh.requester
        , poh.orderer
        , poh.createddatetime
        , poh.requestedreceiptdate

    FROM LH_CSF_D365_Insights.master.purchase_orders_line pol

    INNER JOIN LH_CSF_D365_Insights.master.purchase_orders_header poh
        ON pol.ordernumber = poh.ordernumber
    
),
---------Vendor Invoice (FOB)----------------

FOBCost AS
(
    SELECT
          vih.purchid AS ponumber
        , vil.itemid

        , MAX(vil.invoicedate) AS LastInvoiceDate
        , SUM(vil.lineamount) AS FOBAmount
        , SUM(vil.qty) AS FOBQty

    FROM LH_CSF_D365_Insights.master.vendor_invoice_header vih

    INNER JOIN LH_CSF_D365_Insights.master.vendor_invoice_line vil
        ON vih.internalinvoiceid = vil.internalinvoiceid

    GROUP BY
          vih.purchid
        , vil.itemid
),
---------Voyage Cost------------------

--how about transfer order? should be included?



VoyageCostBase AS
(
    SELECT
          c.ordernumber
        , c.itemid
        , c.inventtransid
        , c.inventbatchid
        , c.inventsiteid
        , c.shipcosttypeid
        , CAST(c.allocateddate AS DATE) AS allocateddate

        /* Amount to use */
        , CASE
            WHEN c.costtype = 'Actual'
             AND ISNULL(c.allocatedamount,0) <> 0
            THEN c.allocatedamount

            WHEN c.costtype = 'Estimate'
            THEN c.allocatedamount
        END AS AllocatedAmount

        /* Currency to use */
        , CASE
            WHEN c.costtype = 'Actual'
             AND ISNULL(c.allocatedamount,0) <> 0
            THEN c.currencycode

            WHEN c.costtype = 'Estimate'
            THEN c.currencycode
        END AS CurrencyCode

        , c.costtype

    FROM LH_CSF_D365_Insights.master.purchase_orders_additional_cost_allocation c

    WHERE c.ordertype = 'Purchase order'

      AND c.shipcosttypeid IN
      (
          'OCEAN FRT',
          'INLAND FRT',
          'INS MARINE',
          'INS Inland',
          'DUTY',
          'MMBC'
      )

      AND
      (
            (c.costtype = 'Actual'
             AND ISNULL(c.allocatedamount,0) <> 0)

         OR (c.costtype = 'Estimate')
      )
),

ExchangeRate AS     --- Which date should drive the currency rate? allocateddate?invoicedate?
(
    SELECT
          fromcurrencycode
        , tocurrencycode
        , exchangerate
        , validfrom
        , validto

    FROM LH_CSF_D365_Insights.master.exchange_rate

    WHERE exchangeratetype = 'Default'
      AND tocurrencycode = 'CAD'
),

VoyageCostCAD AS
(
    SELECT
          v.*

        , CASE
            WHEN v.CurrencyCode = 'CAD'
            THEN v.AllocatedAmount

            ELSE
                v.AllocatedAmount
                * ISNULL(er.exchangerate,100)
                / 100.0
          END AS AllocatedAmountCAD

    FROM VoyageCostBase v

    LEFT JOIN ExchangeRate er
        ON er.fromcurrencycode = v.CurrencyCode
       AND v.allocateddate >= er.validfrom
       AND v.allocateddate <= er.validto
),

MMBC AS(
    SELECT 
    itemid,
    mmbcmaterial,
    mmbcweight
    FROM Reporting.snapshots.[2026_mmbc_audit]       ---------------where is mmbc      only MMBC for now
),
*
BottomPrice AS(
   SELECT
   yearperiod
   ,itemnumber
   ,site     
   ,bottomprice
    FROM Reporting.snapshots.products_order_setting_hist
),

Calendar AS (
       SELECT DISTINCT
          FYEAR
        , FPERIOD
        , WEEKSTART
        , WEEKEND

    FROM Reporting.snapshots.fiscalweek
),


-----------------Final Fact-----------------

FinalFact AS(

    SELECT

          fw.FYEAR
        , fw.FPERIOD

        /* Sales */
        , s.invoicenumber
        , s.invoicedate
        , s.salesorder
        , s.salestype

        , s.custaccount
        , s.salesname
        , s.salesperson

        , s.itemid
        , s.salesqty
        , s.salesunit
        , s.unitprice
        , s.salesamount

        /* Inventory */
        , s.inventtransid      AS LotID
        , ib.batchid           AS BatchID

        /* Purchasing */
        , po.ponumber
        , po.purchtype
        , po.itembuyergroupid
        , po.requester
        , po.orderer
        , po.createddatetime
        , po.requestedreceiptdate

        /* FOB */
        , f.LastInvoiceDate
        , f.FOBAmount
        , f.FOBQty

        , CASE
            WHEN f.FOBQty <> 0
            THEN f.FOBAmount / f.FOBQty
          END AS FOBUnitCost

        /* Voyage Cost */
        , vc.shipcosttypeid
        , vc.CurrencyCode
        , vc.AllocatedAmount
        , vc.AllocatedAmountCAD

        /* Bottom Price */
        , bp.bottomprice

        /* MMBC */
        , m.mmbcmaterial
        , m.mmbcweight

    FROM Sales s

    LEFT JOIN InventoryBridge ib
        ON s.inventtransid = ib.lotid
       AND s.itemid = ib.itemid

    LEFT JOIN POBridge po
        ON ib.batchid = po.inventbatchid
       AND s.itemid = po.itemid

    LEFT JOIN FOBCost f
        ON po.ponumber = f.ponumber
       AND po.itemid = f.itemid

    LEFT JOIN VoyageCostCAD vc
        ON po.ponumber = vc.ordernumber
       AND po.itemid = vc.itemid
       AND ib.batchid = vc.inventbatchid

    LEFT JOIN Reporting.snapshots.fiscalweek fw
        ON s.invoicedate
           BETWEEN fw.WEEKSTART
               AND fw.WEEKEND

    LEFT JOIN BottomPrice bp
        ON bp.itemnumber = s.itemid
       AND bp.yearperiod =
           CAST(fw.FYEAR AS VARCHAR(4))
           + RIGHT('00' + CAST(fw.FPERIOD AS VARCHAR(2)),2)

    LEFT JOIN MMBC m
        ON s.itemid = m.itemid

    WHERE fw.FYEAR = @FiscalYear
      AND fw.FPERIOD = @FiscalPeriod
)

SELECT *
FROM FinalFact;

---------include transfer order for voyage cost
---------mmbc use estimate (only have estimate now)


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- # Dim Tables

-- MARKDOWN ********************

-- ## DimFiscalPeriod

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.DimFiscalPeriod;
SELECT *,
f.fiscalyear * 100 + f.fiscalmonth AS FiscalPeriodKey
INTO Reporting.datamart.DimFiscalPeriod
FROM
LH_CSF_D365_Insights.master.fiscal_period f
/*
SELECT fiscalyear,fiscalmonth,quarter,startdate,enddate
FROM LH_CSF_D365_Insights.master.fiscal_period
*/

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## DimSalesperson

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpidimsalesperson;
SELECT *
INTO Reporting.datamart.kpidimsalesperson
FROM LH_CSF_D365_Insights.master.workers
WHERE title IN ('Sales Representative', 'Sales Manager')
AND NOT (
   [name] = 'Wilson Lui'
   AND personnelnumber = '000234'
   AND [status] = 'Inactive'
)


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## DimSite

-- CELL ********************

/*
Reporting.datamart.Sites   --use this table

SELECT * 
INTO kpidimsite
FROM Reporting.datamart.Sites*/
-----------------------------------------------
DROP TABLE IF EXISTS Reporting.datamart.[Sites];

--TRUNCATE TABLE Reporting.datamart.[Sites];

WITH
[Sites] AS (
SELECT 
	inventlocationid,
	inventsiteid, [name]
FROM LH_CSF_D365_Insights.[master].warehouses
WHERE 
	inventsiteid IS NOT NULL 
	AND inventlocationid IS NOT NULL
)

--INTO Reporting.datamart.[Sites]
SELECT DISTINCT
	inventsiteid AS [Site]
INTO Reporting.datamart.[Sites]
FROM [Sites]---------------------

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## DimDate

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiDimDate;
WITH FiscalWeeks AS (
   SELECT DISTINCT
       CAST(WEEKSTART AS DATE) AS WeekStart,
       CAST(WEEKEND AS DATE) AS WeekEnd,
       FYEAR,
       FPERIOD
   FROM Reporting.snapshots.fiscalweek
   WHERE WEEKSTART IS NOT NULL
     AND WEEKEND IS NOT NULL
),
DateBounds AS (
   SELECT
       MIN(WeekStart) AS MinDate,
       MAX(WeekEnd) AS MaxDate
   FROM FiscalWeeks
),
Calendar AS (
   SELECT
       DATEADD(
           DAY, n.value, b.MinDate
       ) AS CalendarDate
   FROM DateBounds b
   CROSS APPLY GENERATE_SERIES(
       0,
       DATEDIFF(DAY, b.MinDate, b.MaxDate),
       1
   ) n
)
SELECT
   CAST(
       CONVERT(CHAR(8), c.CalendarDate, 112)
       AS INT
   ) AS DateKey,
   c.CalendarDate,
   YEAR(c.CalendarDate) AS CalendarYear,
   MONTH(c.CalendarDate) AS CalendarMonth,
   CAST(DATENAME(MONTH, c.CalendarDate) AS VARCHAR(20)) AS MonthName,
   DATEPART(QUARTER, c.CalendarDate) AS CalendarQuarter,
   YEAR(c.CalendarDate) * 100
       + MONTH(c.CalendarDate) AS YearMonthKey,
   CAST(DATENAME(WEEKDAY, c.CalendarDate) AS VARCHAR(20)) AS DayName,
   f.FYEAR AS FiscalYear,
   f.FPERIOD AS FiscalPeriod,
   f.FYEAR * 100
       + f.FPERIOD AS FiscalPeriodKey,
   CONCAT(
       'FY', f.FYEAR,
       '-P', RIGHT('00' + CAST(f.FPERIOD AS VARCHAR(2)), 2)
   ) AS FiscalPeriodLabel,
   f.WeekStart AS FiscalWeekStart,
   f.WeekEnd AS FiscalWeekEnd
INTO Reporting.datamart.kpiDimDate
FROM Calendar c
LEFT JOIN FiscalWeeks f
   ON c.CalendarDate
      BETWEEN f.WeekStart AND f.WeekEnd;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## DimItem

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpidimitems;

--TRUNCATE TABLE Reporting.datamart.kpidimitem;

WITH 

Items AS (
SELECT 
	[itemnumber], [searchname], [name],
	[productlifecyclestateid], [iscwproduct], 
	[subcategory], [category], [itemgroupname], 
	[brand], [storagecondcode], [storagecondition], 
	[origcountryid], [ior], [buyer],
	CAST([palletti] AS SMALLINT) AS [palletti],
	CAST([pallethi] AS SMALLINT) AS [pallethi]
FROM [LH_CSF_D365_Insights].[master].products Info
),

Dataset AS (

SELECT 
	[itemnumber] AS [Item], 
	[searchname] AS [Sage Item],
	[name] AS [Item Name],
	[productlifecyclestateid] AS [Status],
	[iscwproduct] AS [CW Item],
	LEFT( [subcategory], CHARINDEX(' ', [subcategory]) - 1) AS [Sub-Category Code],
	SUBSTRING( [subcategory], CHARINDEX(' ', [subcategory]) + 1, LEN([subcategory]) ) AS [Sub-Category],
	LEFT( [category], CHARINDEX(' ', [category]) - 1) AS [Category Code],
	SUBSTRING( [category], CHARINDEX(' ', [category]) + 1, LEN([category]) ) AS [Category],
	[itemgroupname] AS [Item Group], 
	[brand] AS [Brand], 
	[storagecondition] AS [Storage Cond], 
	[origcountryid] AS [Orig Country], 
	[ior] AS [IOR],
	[palletti] AS [Ti],
	[pallethi] AS [Hi],
	[buyer] AS [Inventory Planner]
FROM Items
)


--INSERT INTO Reporting.datamart.kpidimitems
SELECT 
	[Item],	[Sage Item], [Item Name],
	[Status], [CW Item], [Sub-Category Code],
	[Sub-Category], [Category Code], 
	(CASE
		WHEN [Category] = 'Cindiments' THEN 'Condiments'
		ELSE [Category]
	END) AS [Category],
	[Item Group], [Brand], [Storage Cond], [Ti], [Hi],
	[Orig Country], [IOR], [Inventory Planner],
	(CASE 
		WHEN [Sage Item] LIKE '[0-9]%' 
			THEN [Item] + ' / ' + [Sage Item] + ' - ' + [Item Name]
		ELSE [Item] + ' - ' + [Item Name]
	END) AS [ItemInfo]
INTO Reporting.datamart.kpidimitems
FROM Dataset

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

WITH ItemSource AS (
   SELECT
         p.itemnumber AS ItemID
       , MAX(p.[name]) AS ItemName
       , MAX(p.inventoryunit) AS InventoryUnit
       , MAX(p.purchaseunit) AS PurchaseUnit
       , COUNT_BIG(*) AS SourceRowCount
       , COUNT(DISTINCT p.[name])
           AS NameCount
       , COUNT(DISTINCT p.inventoryunit)
           AS InventoryUnitCount
       , COUNT(DISTINCT p.purchaseunit)
           AS PurchaseUnitCount
   FROM LH_CSF_D365_Insights.master.products p
   WHERE p.itemnumber IS NOT NULL
   GROUP BY p.itemnumber
)
SELECT
     ItemID
   , CASE
       WHEN NameCount = 1 THEN ItemName
     END AS ItemName
   , CASE
       WHEN InventoryUnitCount = 1 THEN InventoryUnit
     END AS InventoryUnit
   , CASE
       WHEN PurchaseUnitCount = 1 THEN PurchaseUnit
     END AS PurchaseUnit
   , CASE
       WHEN NameCount > 1
         OR InventoryUnitCount > 1
         OR PurchaseUnitCount > 1
       THEN 'ReviewDuplicateAttributes'
       WHEN NameCount = 0
         OR InventoryUnitCount = 0
         OR PurchaseUnitCount = 0
       THEN 'MissingAttributes'
       ELSE 'Valid'
     END AS DataQualityStatus
   , SourceRowCount
INTO datamart.kpiDimItem
FROM ItemSource;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- ## DimCustomer

-- CELL ********************

Reporting.datamart.Customers
/*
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
		WHEN [inventsiteid] = 'ON' THEN 'ON'
        WHEN [sagesite] IS NOT NULL THEN [sagesite]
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
	END)*/ /*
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
*/

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## DimSalesOrder

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiDimSalesOrder;
WITH SalesOrderSource AS (
   SELECT
       NULLIF(
           LTRIM(RTRIM(SalesOrder)), ''
       ) AS SalesOrder
   FROM Reporting.datamart.kpiFactSalesBatchAllocation
   UNION
   SELECT
       NULLIF(
           LTRIM(RTRIM(SalesOrder)), ''
       ) AS SalesOrder
   FROM Reporting.datamart.kpiFactSalesCostAttribution
)
SELECT
   SalesOrder
INTO Reporting.datamart.kpiDimSalesOrder
FROM SalesOrderSource
WHERE SalesOrder IS NOT NULL;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## DimPO

-- MARKDOWN ********************

-- ### no vendor

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiDimPO;
WITH POSource AS (
   SELECT
         ordernumber AS PONumber
       , purchtype AS POType
       , NULLIF(LTRIM(RTRIM(orderer)), '')
           AS Orderer
       , NULLIF(LTRIM(RTRIM(requester)), '')
           AS Requester
       , NULLIF(LTRIM(RTRIM(itembuyergroupid)), '')
           AS ItemBuyerGroupID
       , createddatetime AS CreatedDateTime
   FROM LH_CSF_D365_Insights.master.purchase_orders_header
   WHERE ordernumber IS NOT NULL
),
POGrouped AS (
   SELECT
         PONumber
       , COUNT(DISTINCT POType) AS POTypeCount
       , COUNT(DISTINCT Orderer) AS OrdererCount
       , COUNT(DISTINCT Requester) AS RequesterCount
       , COUNT(DISTINCT ItemBuyerGroupID)
           AS BuyerGroupCount
       , COUNT(DISTINCT CreatedDateTime) AS CreatedDateTimeCount
       , MAX(POType) AS POType
       , MAX(Orderer) AS Orderer
       , MAX(Requester) AS Requester
       , MAX(ItemBuyerGroupID) AS ItemBuyerGroupID
       , MAX(CreatedDateTime) AS CreatedDateTime
       , COUNT_BIG(*) AS SourceRowCount
   FROM POSource
   GROUP BY PONumber
)
SELECT
     PONumber
   , CASE WHEN POTypeCount <= 1
          THEN POType END AS POType
   , CASE WHEN OrdererCount <= 1
          THEN Orderer END AS Orderer
   , CASE WHEN RequesterCount <= 1
          THEN Requester END AS Requester
   , CASE WHEN BuyerGroupCount <= 1
          THEN ItemBuyerGroupID
     END AS ItemBuyerGroupID
   , CASE WHEN CreatedDateTimeCount <=1
          THEN CreatedDateTime END AS CreatedDateTime
   , SourceRowCount
   , CASE
       WHEN POTypeCount > 1
         OR OrdererCount > 1
         OR RequesterCount > 1
         OR BuyerGroupCount > 1
         OR CreatedDateTimeCount >1
       THEN 'Review'
       ELSE 'Valid'
     END AS DataQualityStatus
INTO Reporting.datamart.kpiDimPO
FROM POGrouped;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- ### Add Vendor: (purchname)

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiDimPO;

WITH POSource AS (
   SELECT
         ordernumber AS PONumber
       , purchtype AS POType
       , NULLIF(LTRIM(RTRIM(purchname)), '')
           AS PurchName
       , NULLIF(LTRIM(RTRIM(orderer)), '')
           AS Orderer
       , NULLIF(LTRIM(RTRIM(requester)), '')
           AS Requester
       , NULLIF(LTRIM(RTRIM(itembuyergroupid)), '')
           AS ItemBuyerGroupID
       , createddatetime AS CreatedDateTime
   FROM LH_CSF_D365_Insights.master.purchase_orders_header
   WHERE ordernumber IS NOT NULL
),

POGrouped AS (
   SELECT
         PONumber
       , COUNT(DISTINCT POType) AS POTypeCount
       , COUNT(DISTINCT PurchName) AS PurchNameCount
       , COUNT(DISTINCT Orderer) AS OrdererCount
       , COUNT(DISTINCT Requester) AS RequesterCount
       , COUNT(DISTINCT ItemBuyerGroupID) AS BuyerGroupCount
       , COUNT(DISTINCT CreatedDateTime) AS CreatedDateTimeCount

       , MAX(POType) AS POType
       , MAX(PurchName) AS PurchName
       , MAX(Orderer) AS Orderer
       , MAX(Requester) AS Requester
       , MAX(ItemBuyerGroupID) AS ItemBuyerGroupID
       , MAX(CreatedDateTime) AS CreatedDateTime

       , COUNT_BIG(*) AS SourceRowCount

   FROM POSource
   GROUP BY PONumber
)

SELECT
     PONumber

   , CASE WHEN POTypeCount <= 1
          THEN POType END AS POType

   , CASE WHEN PurchNameCount <= 1
          THEN PurchName END AS PurchName

   , CASE WHEN OrdererCount <= 1
          THEN Orderer END AS Orderer

   , CASE WHEN RequesterCount <= 1
          THEN Requester END AS Requester

   , CASE WHEN BuyerGroupCount <= 1
          THEN ItemBuyerGroupID
     END AS ItemBuyerGroupID

   , CASE WHEN CreatedDateTimeCount <= 1
          THEN CreatedDateTime END AS CreatedDateTime

   , SourceRowCount

   , CASE
       WHEN POTypeCount > 1
         OR PurchNameCount > 1
         OR OrdererCount > 1
         OR RequesterCount > 1
         OR BuyerGroupCount > 1
         OR CreatedDateTimeCount > 1
       THEN 'Review'
       ELSE 'Valid'
     END AS DataQualityStatus

INTO Reporting.datamart.kpiDimPO
FROM POGrouped;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## DimVendor

-- CELL ********************

Reporting.datamart.Vendors

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## DimBatch

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiDimBatch
SELECT
   CONCAT(
       CAST(itemid AS VARCHAR(100)),
       '/',
       CAST(batchid AS VARCHAR(100))
   ) AS BatchKey,
   itemid AS ItemID,
   batchid AS BatchID,
   dispositioncode,
   bestbeforedate,
   manufacturingdate,
   shelfadvicedate
INTO Reporting.datamart.kpiDimBatch
FROM LH_CSF_D365_Insights.master.inventory_batches
WHERE itemid IS NOT NULL
 AND batchid IS NOT NULL;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## DimBuyer

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpidimbuyer;
SELECT DISTINCT requester AS buyer
INTO Reporting.datamart.kpidimbuyer
FROM LH_CSF_D365_Insights.master.purchase_orders_header



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- # Fact Tables

-- MARKDOWN ********************

-- ## SalesBudget

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiFactSalesBudget;

--TRUNCATE TABLE Reporting.datamart.kpiFactSalesBudget

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 28, WEEKEND);


WITH

FISCALWEEK AS (
SELECT DISTINCT
	[FYEAR] * 100 + [FPERIOD] AS [yearperiod],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FPERIOD] BETWEEN 07 AND 11
), 

Cust AS (
SELECT 
	[Business Unit], [Customer Account],[Type], [Banner]
FROM [Reporting].[datamart].[Customers]
),

Manager AS (                                  
SELECT  
	[Customer Account], [Manager]
FROM Reporting.datamart.CustManagers
WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')                        ---for Eunice Tsange's 

),         


Bud AS (
	SELECT 
		CAST([period] AS SMALLINT) AS [Period], [Site], 
		[Customer Account], [Salesperson],
		ISNULL([Net Sales], 0) AS [Budget Sales],
		ISNULL([Net Profit], 0) AS [Budget Profit]
	FROM (
		SELECT
			[year] * 100 + [period] AS [YearPeriod], 
			[site] AS [Site],
			[searchname] AS [Customer Account],
			[salesperson] AS [Salesperson], 
			[type] AS [Type],
			[attribute] AS [Attribute],
			[amount] AS [Amount]
		FROM [Reporting].snapshots.[budgetori]
		CROSS APPLY (
			VALUES
				('01', owner01name, netperd01),
				('02', owner02name, netperd02),
				('03', owner03name, netperd03),
				('04', owner04name, netperd04),
				('05', owner05name, netperd05),
				('06', owner06name, netperd06),
				('07', owner07name, netperd07),
				('08', owner08name, netperd08),
				('09', owner09name, netperd09),
				('10', owner10name, netperd10),
				('11', owner11name, netperd11),
				('12', owner12name, netperd12),
				('13', owner13name, netperd13)
		) AS T0 ([period], [salesperson], [amount])
		WHERE 
			[type] = 'S' AND [code] = 'BUD' AND [year] = @year 
			AND CAST([period] AS SMALLINT) BETWEEN 07 AND 11
	) AS B4BUDGET 
	PIVOT ( SUM([Amount]) FOR [Attribute] IN ([Net Sales], [Net Profit]) ) AS PIVBUDGET
	INNER JOIN FISCALWEEK ON [YearPeriod] = [yearperiod]
),

Enriched AS (      
SELECT  
	[Period], b.[Customer Account], 
	(CASE WHEN b.[Salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE b.[Salesperson] END) AS [Salesperson], 
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'ON'        --Is this logic still work?6.11
		ELSE [Business Unit]		
	END) AS [Business Unit],
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'Food Service'
		ELSE [Type]		
	END) AS [Type],
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'OTHER'
		ELSE [Banner]
	END) AS [Banner],
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'Kenneth Look'  
		WHEN b.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager], 
	SUM([Budget Sales]) AS [Budget Sales],
    SUM([Budget Profit]) AS [Budget Profit]
FROM Bud b
LEFT JOIN Cust c
	ON b.[Customer Account] = c.[Customer Account]
LEFT JOIN Manager m
	ON b.[Customer Account] = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = (CASE WHEN b.[Salesperson] = 'Cco' THEN 'Calvin Liu' ELSE b.[Salesperson] END)
--WHERE b.[Customer Account] 
--	NOT IN (SELECT DISTINCT
--				b.searchname
--			FROM Reporting.snapshots.customershist c
--			LEFT JOIN [Reporting].snapshots.[budgetori] b
--				ON b.searchname = c.accountnum
--				AND yearperiod = '202603'
--			WHERE [year] = '2026' AND employeeresponsible LIKE 'Admin%')

GROUP BY 
	[Period], [Business Unit], b.[Customer Account], b.[Salesperson], 
	[Manager], [Type], [Banner], [Sales Manager]
)



--INSERT INTO Reporting.datamart.kpiFactSalesBudget

SELECT 
    [Business Unit], 
    [Banner], 
    [Type],
    [Salesperson], 
    [Sales Manager], 
    [Period],
    SUM([Budget Sales]) AS [Budget Sales],
    SUM([Budget Profit]) AS [Budget Profit]
INTO Reporting.datamart.kpiFactSalesBudget
FROM Enriched
GROUP BY 
	[Business Unit], [Banner], [Type],
	[Salesperson], [Sales Manager], [Period]



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- Add Budget FiscalPeriodKey

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiFactSalesBudget;
DECLARE
   @asofdate DATE = CAST(GETDATE() AS DATE),
   @year SMALLINT,
   @quarter SMALLINT;
SELECT TOP 1
   @year = FYEAR,
   @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1
 AND @asofdate <= DATEADD(DAY, 28, WEEKEND)
ORDER BY WEEKEND ASC;
;WITH
FISCALWEEK AS (
   SELECT DISTINCT
       [FYEAR] * 100 + [FPERIOD] AS [yearperiod]
   FROM Reporting.snapshots.fiscalweek
   WHERE [FYEAR] = @year
     AND [FPERIOD] BETWEEN 07 AND 11
),
Cust AS (
   SELECT
       [Business Unit],
       [Customer Account],
       [Type],
       [Banner]
   FROM Reporting.datamart.Customers
),
Manager AS (
   SELECT
       [Customer Account],
       [Manager]
   FROM Reporting.datamart.CustManagers
   WHERE [Manager] IN (
       'Eric Yuen',
       'Hanieh Haghi'
   )
),
Bud AS (
   SELECT
       -- NEW: Preserve Year + Period
       p.[YearPeriod] AS FiscalPeriodKey,
       CAST(p.[YearPeriod] % 100 AS SMALLINT)
           AS [Period],
       p.[Site],
       p.[Customer Account],
       p.[Salesperson],
       ISNULL(p.[Net Sales], 0) AS [Budget Sales],
       ISNULL(p.[Net Profit], 0) AS [Budget Profit]
   FROM (
       SELECT
           CAST(b.[year] AS INT) * 100
               + CAST(T0.[period] AS INT)
               AS [YearPeriod],
           b.[site] AS [Site],
           b.[searchname] AS [Customer Account],
           T0.[salesperson] AS [Salesperson],
           b.[type] AS [Type],
           b.[attribute] AS [Attribute],
           T0.[amount] AS [Amount]
       FROM Reporting.snapshots.budgetori b
       CROSS APPLY (
           VALUES
               ('01', owner01name, netperd01),
               ('02', owner02name, netperd02),
               ('03', owner03name, netperd03),
               ('04', owner04name, netperd04),
               ('05', owner05name, netperd05),
               ('06', owner06name, netperd06),
               ('07', owner07name, netperd07),
               ('08', owner08name, netperd08),
               ('09', owner09name, netperd09),
               ('10', owner10name, netperd10),
               ('11', owner11name, netperd11),
               ('12', owner12name, netperd12),
               ('13', owner13name, netperd13)
       ) AS T0 ([period], [salesperson], [amount])
       WHERE b.[type] = 'S'
         AND b.[code] = 'BUD'
         AND b.[year] = @year
         AND CAST(T0.[period] AS SMALLINT)
             BETWEEN 07 AND 11
   ) AS B4BUDGET
   PIVOT (
       SUM([Amount])
       FOR [Attribute] IN (
           [Net Sales],
           [Net Profit]
       )
   ) AS p
   INNER JOIN FISCALWEEK fw
       ON p.[YearPeriod] = fw.[yearperiod]
),
Enriched AS (
   SELECT
       -- NEW: Carry FiscalPeriodKey through
       b.FiscalPeriodKey,
       b.[Period],
       b.[Customer Account],
       CASE
           WHEN b.[Salesperson] = 'Cco'
               THEN 'CalvinLiu - Cco'
           ELSE b.[Salesperson]
       END AS [Salesperson],
       CASE
           WHEN b.[Customer Account] LIKE 'NEW.%'
               THEN 'ON'
           ELSE c.[Business Unit]
       END AS [Business Unit],
       CASE
           WHEN b.[Customer Account] LIKE 'NEW.%'
               THEN 'Food Service'
           ELSE c.[Type]
       END AS [Type],
       CASE
           WHEN b.[Customer Account] LIKE 'NEW.%'
               THEN 'OTHER'
           ELSE c.[Banner]
       END AS [Banner],
       CASE
           WHEN b.[Customer Account] LIKE 'NEW.%'
               THEN 'Kenneth Look'
           WHEN b.[Salesperson] = 'Admin Thl'
             OR (
                 m.[Manager] IS NULL
                 AND t.[Sales Manager] IS NULL
             )
               THEN 'Calvin Liu'
           WHEN t.[Sales Manager] IS NULL
               THEN m.[Manager]
           ELSE t.[Sales Manager]
       END AS [Sales Manager],
       SUM(b.[Budget Sales]) AS [Budget Sales],
       SUM(b.[Budget Profit]) AS [Budget Profit]
   FROM Bud b
   LEFT JOIN Cust c
       ON b.[Customer Account] = c.[Customer Account]
   LEFT JOIN Manager m
       ON b.[Customer Account] = m.[Customer Account]
   LEFT JOIN Reporting.datamart.SalesTeams t
       ON t.[Salesperson] <> 'Eunice Tsang'
      AND t.[Salesperson] =
          CASE
              WHEN b.[Salesperson] = 'Cco'
                  THEN 'Calvin Liu'
              ELSE b.[Salesperson]
          END
   GROUP BY
       b.FiscalPeriodKey,
       b.[Period],
       c.[Business Unit],
       b.[Customer Account],
       b.[Salesperson],
       m.[Manager],
       c.[Type],
       c.[Banner],
       t.[Sales Manager]
)
SELECT
   -- NEW: FiscalPeriodKey
   FiscalPeriodKey,
   [Customer Account],
   [Business Unit],
   [Banner],
   [Type],
   [Salesperson],
   -- NEW: Normalized salesperson lookup key
   UPPER(LTRIM(RTRIM([Salesperson])))
       AS SalespersonKey,
   [Sales Manager],
   [Period],
   SUM([Budget Sales]) AS [Budget Sales],
   SUM([Budget Profit]) AS [Budget Profit]
INTO Reporting.datamart.kpiFactSalesBudget
FROM Enriched
GROUP BY
   FiscalPeriodKey,
   [Customer Account],
   [Business Unit],
   [Banner],
   [Type],
   [Salesperson],
   [Sales Manager],
   [Period];

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## FactSalesInvoiceLine

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.kpifactsalesline
/*
DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @FiscalYear SMALLINT,
    @FiscalPeriod SMALLINT;

SELECT TOP 1
      @FiscalYear = FYEAR
    , @FiscalPeriod = FPERIOD
FROM Reporting.snapshots.fiscalweek
WHERE @asofdate BETWEEN WEEKSTART AND WEEKEND;
*/


-----------sales-salesperson--------------

DROP TABLE IF EXISTS Reporting.datamart.kpifactSalesInvoice

WITH SalesInvoice AS (
    SELECT
        cih.custaccount,
        cih.salesresponsible AS salesperson,
        cih.salestype,
        cih.invoicenumber,
        cih.invoicedate,
        cih.printmgmtsiteid AS site,
        cih.ordernumber,
        cil.itemid,
        cil.description,
        cil.qty,
        cil.salesunit,
        cil.unitprice,
        cil.lineamount AS salesamount,
        cil.inventtransid
    FROM LH_CSF_D365_Insights.master.customer_invoice_header cih
    INNER JOIN LH_CSF_D365_Insights.master.customer_invoice_line cil
    ON cih.invoicenumber=cil.invoicenumber
)

SELECT
custaccount,
salesperson,
salestype,
invoicenumber,
invoicedate,
YEAR(invoicedate) * 100 + MONTH(invoicedate) AS FiscalYearPeriodKey,
site,
ordernumber,
itemid,
description,
qty,
salesunit,
unitprice,
salesamount,
inventtransid
INTO Reporting.datamart.kpifactSalesInvoice

FROM SalesInvoice




-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiFactSalesInvoiceLine;

WITH ProductUnit AS (

    SELECT

          itemnumber AS ItemID

        , CASE

            WHEN COUNT(DISTINCT inventoryunit) = 1

            THEN MAX(inventoryunit)

          END AS InventoryUnit

    FROM LH_CSF_D365_Insights.master.products

    GROUP BY itemnumber

),

-- Sales Unit -> Inventory Unit

UnitConversion AS (

    SELECT

          itemid AS ItemID

        , fromunit AS FromUnit

        , tounit AS ToUnit

        , CASE

            WHEN COUNT_BIG(*) =

                 COUNT(TRY_CONVERT(DECIMAL(28,10), factor))

             AND MIN(TRY_CONVERT(DECIMAL(28,10), factor))

                 = MAX(TRY_CONVERT(DECIMAL(28,10), factor))

             AND MIN(TRY_CONVERT(DECIMAL(28,10), factor)) > 0

            THEN MIN(TRY_CONVERT(DECIMAL(28,10), factor))

          END AS ConversionFactor

    FROM LH_CSF_D365_Insights.master.products_unit_conversion

    GROUP BY

          itemid

        , fromunit

        , tounit

),

-- Aggregate header to avoid multiplying invoice lines

InvoiceHeader AS (

    SELECT

          invoicenumber AS InvoiceNumber

        , COUNT_BIG(*) AS HeaderRowCount

        , MAX(custaccount) AS CustomerAccount
        , MAX(invoicingname) AS CustomerName

        , MAX(salesresponsible) AS Salesperson

        , MAX(salestype) AS SalesType

        , MAX(printmgmtsiteid) AS ReportingSiteID

    FROM LH_CSF_D365_Insights.master.customer_invoice_header

    GROUP BY invoicenumber

),

SalesBase AS (

    SELECT

          sil.invoicenumber AS InvoiceNumber

        , CAST(sil.invoicedate AS DATE) AS InvoiceDate

        , sil.salesorder AS SalesOrder

        , sil.itemid AS ItemID

        , sil.inventtransid AS LotID

        , h.CustomerAccount
        , h.CustomerName

        , h.Salesperson

        , h.SalesType

        , h.ReportingSiteID

        , sil.salesunit AS SalesUnit

        , p.InventoryUnit

        , CAST(sil.qty AS DECIMAL(28,6))

            AS SalesQty

        , CAST(sil.unitprice AS DECIMAL(28,6))

            AS UnitPrice

        , CAST(sil.lineamount AS DECIMAL(28,4))

            AS SalesAmount

        , CASE

            WHEN sil.salesunit = p.InventoryUnit

                THEN CAST(sil.qty AS DECIMAL(28,6))

            WHEN u.ConversionFactor IS NOT NULL

                THEN CAST(sil.qty AS DECIMAL(28,6))

                     * u.ConversionFactor

            ELSE NULL

          END AS SalesQtyInv

        , CASE

            WHEN sil.salesunit = p.InventoryUnit

                THEN CAST(1 AS DECIMAL(28,10))

            ELSE u.ConversionFactor

          END AS ConversionFactor

        , h.HeaderRowCount

        , COUNT_BIG(*) OVER (

            PARTITION BY

                  sil.invoicenumber

                , sil.salesorder

                , sil.itemid

                , sil.inventtransid

          ) AS SalesLineMatchCount

    FROM LH_CSF_D365_Insights.master.customer_invoice_line sil

    LEFT JOIN InvoiceHeader h

        ON sil.invoicenumber = h.InvoiceNumber

    LEFT JOIN ProductUnit p

        ON sil.itemid = p.ItemID

    LEFT JOIN UnitConversion u

        ON u.ItemID = sil.itemid

       AND u.FromUnit = sil.salesunit

       AND u.ToUnit = p.InventoryUnit

)

SELECT

      InvoiceNumber

    , InvoiceDate

    , SalesOrder

    , ItemID

    , LotID

    , CustomerAccount
    , CustomerName

    , Salesperson

    , SalesType

    , ReportingSiteID

    , SalesUnit

    , InventoryUnit

    , ConversionFactor

    , SalesQty

    , SalesQtyInv

    , UnitPrice

    , CASE

        WHEN SalesQtyInv <> 0

        THEN CAST(

            SalesAmount / SalesQtyInv

            AS DECIMAL(28,6)

        )

      END AS UnitPriceInv

    , SalesAmount

    , SalesLineMatchCount

    , CASE

        WHEN HeaderRowCount IS NULL

            THEN 'MissingInvoiceHeader'

        WHEN HeaderRowCount <> 1

            THEN 'MultipleInvoiceHeaders'

        WHEN InventoryUnit IS NULL

            THEN 'MissingInventoryUnit'

        WHEN SalesQtyInv IS NULL

            THEN 'MissingUnitConversion'

        WHEN SalesLineMatchCount > 1

            THEN 'ReviewSalesLineKey'

        ELSE 'Valid'

      END AS DataQualityStatus
INTO Reporting.datamart.kpiFactSalesInvoiceLine
FROM SalesBase;
 

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## FactBottomPrice

-- CELL ********************

SELECT 
yearperiod,
itemnumber,
site,
bottomprie,
recid
 FROM Reporting.snapshots.products_order_setting_hist

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## FactFOB

-- MARKDOWN ********************

-- factVendorInvoiceLine

-- CELL ********************


  WITH ABC AS( SELECT
          vih.purchid AS ponumber
        , vil.itemid


        , MAX(vil.invoicedate) AS lastinvoicedate
        , SUM(vil.lineamount) AS fObamount
        , SUM(vil.qty) AS fobqty

    FROM LH_CSF_D365_Insights.master.vendor_invoice_header vih

    INNER JOIN LH_CSF_D365_Insights.master.vendor_invoice_line vil
        ON vih.internalinvoiceid = vil.internalinvoiceid

    GROUP BY
          vih.purchid
        , vil.itemid
        
  )
  

  SELECT * FROM ABC
  WHERE ponumber = 'PO1004092'

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************

SELECT
          poh.ordernumber AS ponumber
        , poh.purchtype
        , poh.purchstatus             ---how to deal with open order or canceled?
        , pol.itemid
        , pol.currencycode
        , pol.purchunit
        , pol.purchprice AS unitprice
        , SUM(pol.lineamount) AS fobamount
        , SUM(pol.purchqty) AS fobqty        ----need unit conversion  here and salesinvoice table

    FROM LH_CSF_D365_Insights.master.purchase_orders_header poh
    INNER JOIN LH_CSF_D365_Insights.master.purchase_orders_line pol
        ON poh.ordernumber = pol.ordernumber
    GROUP BY
          poh.ordernumber
        , pol.itemid
        , poh.purchtype
        , poh.purchstatus 
        , pol.currencycode
        , pol.purchunit
        , pol.purchprice

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## Fact Sales-Batch-allocation

-- CELL ********************


SELECT 
     sil.salesorder
   , sil.invoicenumber
   , sil.itemid
   , sil.inventtransid
   , sil.salesunit
   , sil.qty AS SalesQty
   -- Inventory
   , it.lotid
   , it.batchid AS BatchID
   , it.inventsiteid AS SiteID
   , it.qty AS InventoryQty
   , it.unit AS InventoryUnit
   , it.referenceid AS InventorySalesOrder
   , it.invoiceid AS InventoryInvoice
   , it.[type] AS TransactionType
   , it.[issue] AS IssueStatus
FROM LH_CSF_D365_Insights.master.customer_invoice_line sil
LEFT JOIN LH_CSF_D365_Insights.master.inventory_transactions it
   ON sil.inventtransid = it.lotid
  AND sil.itemid = it.itemid
WHERE sil.salesorder = 'SO00065927'
 AND sil.itemid = '100465';

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- matching logic:

-- CELL ********************

SELECT
     sil.salesorder
   , sil.invoicenumber
   , sil.salesunit
   , sil.qty AS SalesQty
   , it.batchid
   , it.inventsiteid
   , it.referenceid
   , it.invoiceid
   , it.unit AS InventoryUnit
   , it.qty AS InventoryQty
   , it.[type]
   , it.[issue]
   , CASE WHEN sil.salesorder = it.referenceid
          THEN 'Match' ELSE 'Mismatch'
     END AS SalesOrderCheck
   , CASE WHEN sil.invoicenumber = it.invoiceid
          THEN 'Match' ELSE 'Mismatch'
     END AS InvoiceCheck
   , CASE WHEN sil.salesunit = it.unit
          THEN 'Match' ELSE 'Mismatch'
     END AS UnitCheck
FROM LH_CSF_D365_Insights.master.customer_invoice_line sil
INNER JOIN LH_CSF_D365_Insights.master.inventory_transactions it
   ON sil.inventtransid = it.lotid
  AND sil.itemid = it.itemid
WHERE sil.salesorder = 'SO00065927'
 AND sil.itemid = '100465';

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************

WITH Sales AS (
   SELECT
         invoicenumber AS InvoiceNumber
       , salesorder AS SalesOrder
       , itemid AS ItemID
       , inventtransid AS LotID
       , salesunit AS SalesUnit
       , MIN(CAST(invoicedate AS DATE)) AS InvoiceDate
       , COUNT_BIG(*) AS SalesLineCount
       , SUM(CAST(qty AS DECIMAL(28,6))) AS SalesQty
       , SUM(CAST(lineamount AS DECIMAL(28,6))) AS SalesAmount
   FROM LH_CSF_D365_Insights.master.customer_invoice_line
   GROUP BY
         invoicenumber
       , salesorder
       , itemid
       , inventtransid
       , salesunit
),
-- Check whether a lot is shared by multiple sales lines
SalesLotCheck AS (
   SELECT
         ItemID
       , LotID
       , SUM(SalesLineCount) AS LinesPerLot
   FROM Sales
   GROUP BY ItemID, LotID
),
-- Valid sales inventory issues
IssueBase AS (
   SELECT
         itemid AS ItemID
       , lotid AS LotID
       , batchid AS BatchID
       , inventsiteid AS SiteID
       , unit AS InventoryUnit
       , referenceid AS InventorySalesOrder
       , invoiceid AS InventoryInvoice
       , CAST(-qty AS DECIMAL(28,6)) AS IssueQty
   FROM LH_CSF_D365_Insights.master.inventory_transactions
   WHERE [type] = 'Sales order'
     AND [issue] = 'Sold'
     AND qty < 0
),
IssueByBatchSite AS (
   SELECT
         ItemID
       , LotID
       , BatchID
       , SiteID
       , SUM(IssueQty) AS IssueQty
   FROM IssueBase
   GROUP BY ItemID, LotID, BatchID, SiteID
),
IssueTotals AS (
   SELECT
         ItemID
       , LotID
       , SUM(IssueQty) AS TotalIssueQty
       , COUNT(DISTINCT InventoryUnit) AS UnitCount
       , MIN(InventoryUnit) AS InventoryUnit
       , MIN(InventorySalesOrder) AS MinSalesOrder
       , MAX(InventorySalesOrder) AS MaxSalesOrder
       , MIN(InventoryInvoice) AS MinInvoice
       , MAX(InventoryInvoice) AS MaxInvoice
       , SUM(CASE
           WHEN InventoryUnit IS NULL
             OR InventorySalesOrder IS NULL
             OR InventoryInvoice IS NULL
           THEN 1 ELSE 0
         END) AS MissingReferenceRows
       , SUM(CASE
           WHEN BatchID IS NULL OR SiteID IS NULL
           THEN 1 ELSE 0
         END) AS MissingBatchSiteRows
   FROM IssueBase
   GROUP BY ItemID, LotID
),
Validated AS (
   SELECT
         s.*
       , t.TotalIssueQty
       , CASE
           WHEN lc.LinesPerLot <> 1
               THEN 'AmbiguousSalesLine'
           WHEN t.ItemID IS NULL
               THEN 'NoSoldIssue'
           WHEN s.SalesQty <= 0
               THEN 'NonPositiveSalesQty'
           WHEN t.MissingReferenceRows > 0
               THEN 'MissingReference'
           WHEN t.UnitCount <> 1
             OR t.InventoryUnit <> s.SalesUnit
               THEN 'UnitMismatch'
           WHEN t.MinSalesOrder <> s.SalesOrder
             OR t.MaxSalesOrder <> s.SalesOrder
               THEN 'SalesOrderMismatch'
           WHEN t.MinInvoice <> s.InvoiceNumber
             OR t.MaxInvoice <> s.InvoiceNumber
               THEN 'InvoiceMismatch'
           WHEN ABS(s.SalesQty - t.TotalIssueQty) > 0.001
               THEN 'QtyMismatch'
           WHEN t.MissingBatchSiteRows > 0
               THEN 'MissingBatchOrSite'
           ELSE 'Matched'
         END AS MatchStatus
   FROM Sales s
   LEFT JOIN SalesLotCheck lc
       ON s.ItemID = lc.ItemID
      AND s.LotID = lc.LotID
   LEFT JOIN IssueTotals t
       ON s.ItemID = t.ItemID
      AND s.LotID = t.LotID
)
SELECT
     v.InvoiceNumber
   , v.InvoiceDate
   , v.SalesOrder
   , v.ItemID
   , v.LotID
   , i.BatchID
   , i.SiteID
   , CONCAT(v.ItemID, '/', i.BatchID) AS BatchKey
   , v.MatchStatus
   , CASE WHEN v.MatchStatus = 'Matched'
       THEN i.IssueQty
     END AS AllocatedQty
   , CASE WHEN v.MatchStatus = 'Matched'
       THEN CAST(
           i.IssueQty / NULLIF(v.TotalIssueQty, 0)
           AS DECIMAL(18,10)
         )
     END AS AllocationPct
   , CASE WHEN v.MatchStatus = 'Matched'
       THEN CAST(
           v.SalesAmount * i.IssueQty
           / NULLIF(v.TotalIssueQty, 0)
           AS DECIMAL(19,4)
         )
     END AS AllocatedSalesAmount
FROM Validated v
LEFT JOIN IssueByBatchSite i
   ON v.ItemID = i.ItemID
  AND v.LotID = i.LotID;                     -----Need to add unit conversion logic here

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- After Unit Conversion

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiFactSalesBatchAllocation;
WITH ProductUnit AS (
   SELECT
       itemnumber AS ItemID,
       CASE
           WHEN COUNT(DISTINCT inventoryunit) = 1
           THEN MAX(inventoryunit)
       END AS InventoryUnit
   FROM LH_CSF_D365_Insights.master.products
   GROUP BY itemnumber
),
-- Use the conversion rules from InventoryTurnoverReportSales
RawConversion AS (
   SELECT
       itemid,
       fromunit,
       tounit,
       TRY_CONVERT(DECIMAL(28,10), factor) AS Factor
   FROM LH_CSF_D365_Insights.master.products_unit_conversion
),
UnitConversion AS (
   SELECT
       itemid,
       fromunit,
       tounit,
       CASE
           WHEN COUNT_BIG(*) = COUNT(Factor)
            AND MIN(Factor) = MAX(Factor)
            AND MIN(Factor) > 0
           THEN MIN(Factor)
       END AS Factor
   FROM RawConversion
   GROUP BY itemid, fromunit, tounit
),
-- Step 1: Convert sales quantity to inventory unit
SalesBase AS (
   SELECT
       s.invoicenumber AS InvoiceNumber,
       CAST(s.invoicedate AS DATE) AS InvoiceDate,
       s.salesorder AS SalesOrder,
       h.salesresponsible AS Salesperson,
       s.itemid AS ItemID,
       s.description AS ItemName,
       s.inventtransid AS LotID,
       s.salesunit AS SalesUnit,
       p.InventoryUnit,
       CAST(s.qty AS DECIMAL(28,6)) AS SalesQty,
       CAST(s.lineamount AS DECIMAL(28,4)) AS SalesAmount,
       CASE
           WHEN s.salesunit = p.InventoryUnit
               THEN CAST(s.qty AS DECIMAL(28,6))
           WHEN u.Factor IS NOT NULL
               THEN CAST(s.qty AS DECIMAL(28,6)) * u.Factor
           ELSE NULL
       END AS SalesQtyInv
   FROM LH_CSF_D365_Insights.master.customer_invoice_line s
   LEFT JOIN LH_CSF_D365_Insights.master.customer_invoice_header h
   ON s.invoicenumber = h.invoicenumber 
   LEFT JOIN ProductUnit p
       ON s.itemid = p.ItemID
   LEFT JOIN UnitConversion u
       ON u.itemid = s.itemid
      AND u.fromunit = s.salesunit
      AND u.tounit = p.InventoryUnit
),
-- Preserve sales groups, identify groups with multiple invoice lines
SalesGrouped AS (
   SELECT
       InvoiceNumber,
       SalesOrder,
       Salesperson,
       ItemID,
       ItemName,
       LotID,
       SalesUnit,
       MIN(InvoiceDate) AS InvoiceDate,
       MAX(InventoryUnit) AS InventoryUnit,
       COUNT_BIG(*) AS SalesLineCount,
       SUM(SalesQty) AS SalesQty,
       SUM(SalesAmount) AS SalesAmount,
       SUM(SalesQtyInv) AS SalesQtyInv
   FROM SalesBase
   GROUP BY
       InvoiceNumber,
       SalesOrder,
       Salesperson,
       ItemID,
       ItemName,
       LotID,
       SalesUnit
),
SalesLotCheck AS (
   SELECT
       ItemID,
       LotID,
       SUM(SalesLineCount) AS LinesPerLot
   FROM SalesGrouped
   GROUP BY ItemID, LotID
),
-- Step 2: Normalize inventory issues to inventory unit
IssueBase AS (
   SELECT
       it.itemid AS ItemID,
       it.lotid AS LotID,
       it.batchid AS BatchID,
       it.inventsiteid AS SiteID,
       it.referenceid AS InventorySalesOrder,
       it.invoiceid AS InventoryInvoice,
       it.unit AS IssueUnit,
       CASE
           WHEN it.unit = p.InventoryUnit
               THEN CAST(-it.qty AS DECIMAL(28,6))
           WHEN u.Factor IS NOT NULL
               THEN CAST(-it.qty AS DECIMAL(28,6)) * u.Factor
           ELSE NULL
       END AS IssueQtyInv
   FROM LH_CSF_D365_Insights.master.inventory_transactions it
   LEFT JOIN ProductUnit p
       ON it.itemid = p.ItemID
   LEFT JOIN UnitConversion u
       ON u.itemid = it.itemid
      AND u.fromunit = it.unit
      AND u.tounit = p.InventoryUnit
   WHERE it.[type] = 'Sales order'
     AND it.[issue] = 'Sold'
     AND it.qty < 0
),
-- Step 3: Aggregate by Item + Lot + Batch + Site
IssueByBatchSite AS (
   SELECT
       ItemID,
       LotID,
       BatchID,
       SiteID,
       SUM(IssueQtyInv) AS BatchIssueQtyInv
   FROM IssueBase
   GROUP BY
       ItemID, LotID, BatchID, SiteID
),
-- Step 4: Total inventory quantity per sales lot
IssueTotals AS (
   SELECT
       ItemID,
       LotID,
       SUM(IssueQtyInv) AS TotalIssueQtyInv,
       SUM(CASE WHEN IssueQtyInv IS NULL
           THEN 1 ELSE 0 END) AS InvalidUnitRows,
       SUM(CASE
           WHEN BatchID IS NULL OR SiteID IS NULL
           THEN 1 ELSE 0
       END) AS InvalidBatchSiteRows,
       MIN(InventorySalesOrder) AS MinSalesOrder,
       MAX(InventorySalesOrder) AS MaxSalesOrder,
       MIN(InventoryInvoice) AS MinInvoice,
       MAX(InventoryInvoice) AS MaxInvoice,
       SUM(CASE
           WHEN InventorySalesOrder IS NULL
             OR InventoryInvoice IS NULL
           THEN 1 ELSE 0
       END) AS MissingReferenceRows
   FROM IssueBase
   GROUP BY ItemID, LotID
),
-- Step 5: Reconcile quantities and references
Validated AS (
   SELECT
       s.*,
       t.TotalIssueQtyInv,
       CASE
           WHEN s.SalesLineCount <> 1
             OR lc.LinesPerLot <> 1
               THEN 'AmbiguousSalesLine'
           WHEN s.InventoryUnit IS NULL
               THEN 'MissingProductUnit'
           WHEN s.SalesQtyInv IS NULL
               THEN 'MissingSalesConversion'
           WHEN s.SalesQty <= 0
               THEN 'NonPositiveSalesQty'
           WHEN t.TotalIssueQtyInv IS NULL
               THEN 'NoInventoryIssue'
           WHEN t.InvalidUnitRows > 0
               THEN 'MissingIssueConversion'
           WHEN t.InvalidBatchSiteRows > 0
               THEN 'MissingBatchOrSite'
           WHEN t.MissingReferenceRows > 0
             OR t.MinSalesOrder <> s.SalesOrder
             OR t.MaxSalesOrder <> s.SalesOrder
             OR t.MinInvoice <> s.InvoiceNumber
             OR t.MaxInvoice <> s.InvoiceNumber
               THEN 'ReferenceMismatch'
           WHEN ABS(s.SalesQtyInv - t.TotalIssueQtyInv) > 0.001
               THEN 'QtyMismatch'
           ELSE 'Matched'
       END AS MatchStatus
   FROM SalesGrouped s
   LEFT JOIN SalesLotCheck lc
       ON s.ItemID = lc.ItemID
      AND s.LotID = lc.LotID
   LEFT JOIN IssueTotals t
       ON s.ItemID = t.ItemID
      AND s.LotID = t.LotID
)
-- Step 6: Allocate sales by batch and site
SELECT
   v.InvoiceNumber,
   v.InvoiceDate,
   v.SalesOrder,
   v.Salesperson,
   v.ItemID,
   v.ItemName,
   v.LotID,
   i.BatchID,
   i.SiteID,
   CASE WHEN i.BatchID IS NOT NULL
       THEN CONCAT(v.ItemID, '/', i.BatchID)
   END AS BatchKey,
   v.SalesUnit,
   v.InventoryUnit,
   v.SalesQty,
   v.SalesQtyInv,
   v.SalesAmount,
   i.BatchIssueQtyInv,
   v.TotalIssueQtyInv,
   CASE WHEN v.MatchStatus = 'Matched'
       THEN i.BatchIssueQtyInv
   END AS AllocatedQtyInv,
   CASE WHEN v.MatchStatus = 'Matched'
       THEN CAST(
           i.BatchIssueQtyInv
           / NULLIF(v.TotalIssueQtyInv, 0)
           AS DECIMAL(18,10)
       )
   END AS AllocationPct,
   CASE WHEN v.MatchStatus = 'Matched'
       THEN CAST(
           v.SalesAmount * i.BatchIssueQtyInv
           / NULLIF(v.TotalIssueQtyInv, 0)
           AS DECIMAL(19,4)
       )
   END AS AllocatedSalesAmount,
   v.MatchStatus
INTO Reporting.datamart.kpiFactSalesBatchAllocation
FROM Validated v
LEFT JOIN IssueByBatchSite i
   ON v.ItemID = i.ItemID
  AND v.LotID = i.LotID;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## FactInventory-Batch

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiFactInventoryBatchAllocation;
SELECT
     CAST(it.recid AS VARCHAR(30))
         AS recid
   , it.itemid 
   , it.lotid 
   , it.batchid 
   , CONCAT(
         it.itemid, '/', it.batchid
     ) AS BatchKey
   , it.referenceid AS salesorder
   , it.accountnum
   , it.name
   , it.invoiceid AS invoicenumber
   , it.inventsiteid AS siteid
   , it.qty AS issueqty
   , it.unit AS inventoryunit
   , it.cwqty
   , it.cwunit
   , it.costamountposted 
   , it.costamountadjustment 
INTO Reporting.datamart.kpiFactInventoryBatchAllocation
FROM LH_CSF_D365_Insights.master.inventory_transactions it
WHERE it.[type] = 'Sales order'
 AND it.[issue] = 'Sold'
 AND it.qty < 0;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## Fact PO Line

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiFactPOLine;
WITH ProductUnit AS (
   SELECT
       itemnumber AS ItemID,
       CASE
           WHEN COUNT(DISTINCT inventoryunit) = 1
           THEN MAX(inventoryunit)
       END AS InventoryUnit
   FROM LH_CSF_D365_Insights.master.products
   GROUP BY itemnumber
),
UnitConversion AS (
   SELECT
       itemid,
       fromunit,
       tounit,
       CASE
           WHEN COUNT_BIG(*) = COUNT(TRY_CONVERT(DECIMAL(28,10), factor))
            AND MIN(TRY_CONVERT(DECIMAL(28,10), factor))
              = MAX(TRY_CONVERT(DECIMAL(28,10), factor))
            AND MIN(TRY_CONVERT(DECIMAL(28,10), factor)) > 0
           THEN MIN(TRY_CONVERT(DECIMAL(28,10), factor))
       END AS Factor
   FROM LH_CSF_D365_Insights.master.products_unit_conversion
   GROUP BY itemid, fromunit, tounit
)
SELECT
     pol.ordernumber AS PONumber
   , pol.itemid AS ItemID
   , pol.inventbatchid AS BatchID
   , CASE
       WHEN pol.inventbatchid IS NOT NULL
       THEN CONCAT(pol.itemid, '/', pol.inventbatchid)
     END AS BatchKey
   , poh.purchtype AS POType
   , CASE
       WHEN poh.purchtype = 'Purchase order'
           THEN 'Regular'
       WHEN poh.purchtype = 'Returned order'
           THEN 'Return'
       ELSE 'Review'
     END AS POCategory
   , pol.qtyordered AS QtyOrdered
   , CAST(pol.purchqty AS DECIMAL(28,6))
       AS PurchQty
   , pol.purchunit AS PurchUnit
   , p.InventoryUnit
   , u.Factor AS PurchToInventoryFactor
   , CASE
       WHEN pol.purchunit = p.InventoryUnit
       THEN CAST(pol.purchqty AS DECIMAL(28,6))
       WHEN u.Factor IS NOT NULL
       THEN CAST(pol.purchqty AS DECIMAL(28,6))
            * u.Factor
       ELSE NULL
     END AS PurchQtyInv
   , pol.purchprice AS PurchPrice
   , poh.currencycode AS CurrencyCode
   , pol.lineamount AS POLineAmount
   , er.exchangerate AS ExchangeRate

, CASE
      WHEN poh.currencycode = 'CAD'
      THEN CAST(pol.lineamount AS DECIMAL(28,6))

      WHEN er.exchangerate IS NOT NULL
      THEN CAST(
            pol.lineamount
            * er.exchangerate / 100
            AS DECIMAL(28,6)
           )

      ELSE NULL
  END AS POLineAmountCAD
INTO Reporting.datamart.kpiFactPOLine
FROM LH_CSF_D365_Insights.master.purchase_orders_line pol
LEFT JOIN LH_CSF_D365_Insights.master.purchase_orders_header poh
   ON pol.ordernumber = poh.ordernumber
LEFT JOIN ProductUnit p
   ON pol.itemid = p.ItemID
LEFT JOIN UnitConversion u
   ON u.itemid = pol.itemid
  AND u.fromunit = pol.purchunit
  AND u.tounit = p.InventoryUnit
LEFT JOIN LH_CSF_D365_Insights.master.exchange_rate er
    ON er.exchangeratetype = 'Default'
   AND er.fromcurrencycode = poh.currencycode
   AND er.tocurrencycode = 'CAD'
   AND CAST(poh.createddatetime AS DATE) >= CAST(er.validfrom AS DATE)
   AND CAST(poh.createddatetime AS DATE) <= CAST(er.validto AS DATE)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## Fact Batch PO Mapping

-- MARKDOWN ********************

-- ## FactSalesBatchAllocation->MapBatchOriginalPO->Purchase Cost

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiFactBatchPOMapping;
WITH BatchPO AS (
   SELECT
         pol.itemid AS ItemID
       , pol.inventbatchid AS BatchID
       , pol.ordernumber AS PONumber
       , MAX(poh.purchtype) AS POType
       , SUM(
           CAST(pol.purchqty AS DECIMAL(28,6))
         ) AS NetPurchQty
   FROM LH_CSF_D365_Insights.master.purchase_orders_line pol
   LEFT JOIN LH_CSF_D365_Insights.master.purchase_orders_header poh
       ON pol.ordernumber = poh.ordernumber
   WHERE pol.inventbatchid IS NOT NULL
   GROUP BY
         pol.itemid
       , pol.inventbatchid
       , pol.ordernumber
),
BatchSummary AS (
   SELECT
         b.itemid AS ItemID
       , b.batchid AS BatchID
       , SUM(
           CASE
               WHEN p.POType = 'Purchase order'
                AND p.NetPurchQty > 0
               THEN 1 ELSE 0
           END
         ) AS RegularPOCount
       , SUM(
           CASE
               WHEN p.POType = 'Returned order'
               THEN 1 ELSE 0
           END
         ) AS ReturnPOCount
       , SUM(
           CASE
               WHEN p.PONumber IS NOT NULL
                AND (
                   p.POType IS NULL
                   OR p.POType NOT IN (
                       'Purchase order',
                       'Returned order'
                   )
                )
               THEN 1 ELSE 0
           END
         ) AS UnknownPOTypeCount
       , MAX(
           CASE
               WHEN p.POType = 'Purchase order'
                AND p.NetPurchQty > 0
               THEN p.PONumber
           END
         ) AS CandidatePO
   FROM LH_CSF_D365_Insights.master.inventory_batches b
   LEFT JOIN BatchPO p
       ON b.itemid = p.ItemID
      AND b.batchid = p.BatchID
   GROUP BY
         b.itemid
       , b.batchid
)
SELECT
     ItemID
   , BatchID
   , CONCAT(ItemID, '/', BatchID) AS BatchKey
   , CASE
       WHEN RegularPOCount = 1
        AND UnknownPOTypeCount = 0
       THEN CandidatePO
       ELSE NULL
     END AS OriginalPO
   , RegularPOCount
   , ReturnPOCount
   , UnknownPOTypeCount
   , CASE
       WHEN UnknownPOTypeCount > 0
           THEN 'ReviewPOType'
       WHEN RegularPOCount = 1
           THEN 'Matched'
       WHEN RegularPOCount > 1
           THEN 'MultipleRegularPO'
       ELSE 'NoRegularPO'
     END AS MappingStatus
INTO Reporting.datamart.kpiFactBatchPOMapping
FROM BatchSummary;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## FactLandedCost

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiFactLandedCost;
SELECT
     c.ordernumber AS PONumber
   , c.itemid AS ItemID
   , NULLIF(LTRIM(RTRIM(c.inventbatchid)), '')
       AS BatchID
   , CASE
       WHEN NULLIF(LTRIM(RTRIM(c.inventbatchid)), '') IS NOT NULL
       THEN CONCAT(c.itemid, '/', c.inventbatchid)
     END AS BatchKey
   , c.inventtransid AS InventTransID
   , c.inventsiteid AS SiteID
   , CAST(c.allocateddate AS DATE) AS AllocatedDate
   , c.shipcosttypeid AS ShipCostTypeID
   , CASE
       WHEN UPPER(LTRIM(RTRIM(c.shipcosttypeid)))
            IN ('OCEAN FRT', 'INLAND FRT')
           THEN 'Freight'
       WHEN UPPER(LTRIM(RTRIM(c.shipcosttypeid)))
            IN ('INS MARINE', 'INS INLAND')
           THEN 'Insurance'
       WHEN UPPER(LTRIM(RTRIM(c.shipcosttypeid))) = 'DUTY'
           THEN 'Tariff'
       WHEN UPPER(LTRIM(RTRIM(c.shipcosttypeid))) = 'MMBC'
           THEN 'MMBC'
       ELSE 'Other'
     END AS CostCategory
   , c.costtype AS CostType
   , c.reversed AS ReversedRaw
   , c.currencycode AS CurrencyCode
   , c.exchrate AS ExchangeRateRaw
   , CAST(c.exchrate AS DECIMAL(28,10)) AS ExchangeRate
   , CAST(c.allocatedamount AS DECIMAL(28,6))
       AS CostAmountSourceCurrency
   , CASE
       WHEN NULLIF(LTRIM(RTRIM(c.inventbatchid)), '') IS NOT NULL
       THEN 'PO_Item_Batch'
       ELSE 'PO_Item'
     END AS AllocationScope
INTO Reporting.datamart.kpiFactLandedCost
FROM LH_CSF_D365_Insights.master.purchase_orders_additional_cost_allocation c
WHERE c.ordertype = 'Purchase order';

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- check

-- CELL ********************

SELECT

      costtype

    , reversed

    , currencycode

    , shipcosttypeid

    , COUNT_BIG(*) AS RecordCount

    , SUM(CAST(allocatedamount AS DECIMAL(28,4)))

        AS SourceAmount

FROM LH_CSF_D365_Insights.master.purchase_orders_additional_cost_allocation

WHERE ordertype = 'Purchase order'

GROUP BY

      costtype

    , reversed

    , currencycode

    , shipcosttypeid

ORDER BY

      costtype

    , shipcosttypeid;
 

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- ## FactBuyerNewSKU

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiFactBuyerNewSKU;
WITH POItems AS (
   -- One row per Item + Regular PO
   SELECT DISTINCT
       ItemID,
       PONumber
   FROM Reporting.datamart.kpiFactPOLine
   WHERE POCategory = 'Regular'
     AND ItemID IS NOT NULL
     AND PONumber IS NOT NULL
    
POHeader AS (
   SELECT
       ordernumber AS PONumber,
       MIN(
           CAST(
               [createddatetime] AS DATETIME2(6)
           )
       ) AS POCreatedDateTime
   FROM LH_CSF_D365_Insights.master.purchase_orders_header
   GROUP BY ordernumber
),
PurchaseHistory AS (
   SELECT
       l.ItemID,
       l.PONumber,
       h.POCreatedDateTime,
       NULLIF(
           LTRIM(RTRIM(p.Requester)), ''
       ) AS Buyer
   FROM POItems l
   INNER JOIN POHeader h
       ON l.PONumber = h.PONumber
   INNER JOIN Reporting.datamart.kpiDimPO p
       ON l.PONumber = p.PONumber
   WHERE h.POCreatedDateTime IS NOT NULL
),
FirstPurchase AS (
   SELECT
       ItemID,
       MIN(POCreatedDateTime) AS FirstPODateTime
   FROM PurchaseHistory
   GROUP BY ItemID
),
FirstPurchaseBuyer AS (
   SELECT
       h.ItemID,
       MIN(h.PONumber) AS FirstPONumber,
       MAX(h.Buyer) AS Buyer,
       COUNT(DISTINCT h.Buyer) AS BuyerCount,
       SUM(
           CASE WHEN h.Buyer IS NULL
               THEN 1 ELSE 0 END
       ) AS MissingBuyerRows,
       COUNT(DISTINCT h.PONumber) AS FirstPOCount
   FROM PurchaseHistory h
   INNER JOIN FirstPurchase f
       ON h.ItemID = f.ItemID
      AND h.POCreatedDateTime = f.FirstPODateTime
   GROUP BY h.ItemID
)
SELECT
   f.ItemID,
   b.FirstPONumber,
   CAST(f.FirstPODateTime AS DATE)
       AS FirstPurchaseDate,
   CASE
       WHEN b.BuyerCount = 1
        AND b.MissingBuyerRows = 0
       THEN b.Buyer
   END AS Buyer,
   d.FiscalPeriodKey,
   CASE
       WHEN b.BuyerCount > 1
           THEN 'MultipleFirstPOBuyers'
       WHEN b.MissingBuyerRows > 0
           THEN 'MissingFirstPOBuyer'
       WHEN b.BuyerCount = 1
           THEN 'Assigned'
       ELSE 'Review'
   END AS AttributionStatus,
   b.FirstPOCount
INTO Reporting.datamart.kpiFactBuyerNewSKU
FROM FirstPurchase f
INNER JOIN FirstPurchaseBuyer b
   ON f.ItemID = b.ItemID
LEFT JOIN Reporting.datamart.kpiDimDate d
   ON d.CalendarDate =
       CAST(f.FirstPODateTime AS DATE);

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiFactNewSKU;
WITH POItem AS (
   SELECT DISTINCT
       PONumber,
       ItemID
   FROM Reporting.datamart.kpiFactPOLine
   WHERE PONumber IS NOT NULL
     AND ItemID IS NOT NULL
),
POHeader AS (
   SELECT
       ordernumber AS PONumber,
       MAX(purchtype) AS POType,
       MAX(workflowtype) AS WorkflowType,
       MAX(purchstatus) AS PurchStatus,
       MIN(createddatetime) AS POCreatedDateTime,
       CASE
           WHEN COUNT(DISTINCT requester) <= 1
           THEN MAX(requester)
       END AS Buyer,
       CASE
           WHEN COUNT(DISTINCT orderaccount) <= 1
           THEN MAX(orderaccount)
       END AS Vendor,
       CASE
           WHEN COUNT(DISTINCT purchname) <= 1
           THEN MAX(purchname)
       END AS VendorName,
       CASE
           WHEN COUNT(DISTINCT purchtype) > 1
             OR COUNT(DISTINCT workflowtype) > 1
             OR COUNT(DISTINCT purchstatus) > 1
             OR COUNT(DISTINCT createddatetime) > 1
             OR COUNT(DISTINCT requester) > 1
             OR COUNT(DISTINCT orderaccount) > 1
           THEN 1 ELSE 0
       END AS HeaderConflict
   FROM LH_CSF_D365_Insights.master.purchase_orders_header
   WHERE ordernumber IS NOT NULL
   GROUP BY ordernumber
),
-- GIT at PO + Item level
GITByItem AS (
   SELECT
       transrefid AS PONumber,
       itemid AS ItemID,
       COUNT_BIG(*) AS GITRowCount,
       SUM(
           CASE WHEN [status] = 'Received'
           THEN 1 ELSE 0 END
       ) AS GITReceivedRows,
       SUM(
           CASE WHEN [status] = 'In transit'
           THEN 1 ELSE 0 END
       ) AS GITInTransitRows
   FROM LH_CSF_D365_Insights.master.goods_in_transit_orders
   WHERE transrefid IS NOT NULL
     AND itemid IS NOT NULL
   GROUP BY
       transrefid,
       itemid
),
POItemStatus AS (
   SELECT
       l.ItemID,
       l.PONumber,
       h.POCreatedDateTime,
       h.Buyer,
       h.Vendor,
       h.VendorName,
       h.WorkflowType,
       h.PurchStatus,
       h.HeaderConflict,
       g.GITRowCount,
       g.GITReceivedRows,
       g.GITInTransitRows,
       CASE
           WHEN h.HeaderConflict = 1
               THEN 'ReviewHeader'
           WHEN h.POCreatedDateTime IS NULL
               THEN 'ReviewPODate'
           WHEN UPPER(LTRIM(RTRIM(h.WorkflowType)))
                = 'LOCAL'
            AND h.PurchStatus = 'Received'
               THEN 'Received'
           WHEN UPPER(LTRIM(RTRIM(h.WorkflowType)))
                = 'LOCAL'
               THEN 'NotReceived'
           WHEN h.WorkflowType IS NULL
               THEN 'ReviewWorkflow'
           WHEN g.GITRowCount IS NULL
               THEN 'NoGITItemRecord'
           WHEN g.GITReceivedRows > 0
               THEN 'Received'
           WHEN g.GITInTransitRows > 0
               THEN 'InTransit'
           ELSE 'ReviewGITStatus'
       END AS ReceivedStatus
   FROM POItem l
   INNER JOIN POHeader h
       ON l.PONumber = h.PONumber
   LEFT JOIN GITByItem g
       ON l.PONumber = g.PONumber
      AND l.ItemID = g.ItemID
   WHERE h.POType = 'Purchase order'
),
RankedPO AS (
   SELECT
       *,
       ROW_NUMBER() OVER (
           PARTITION BY ItemID
           ORDER BY
               CASE
                   WHEN POCreatedDateTime IS NULL
                   THEN 0 ELSE 1
               END,
               POCreatedDateTime,
               PONumber
       ) AS PORank
   FROM POItemStatus
)
SELECT
   ItemID,
   PONumber AS FirstPONumber,
   POCreatedDateTime AS FirstPOCreatedDateTime,
   CAST(POCreatedDateTime AS DATE)
       AS FirstPOCreatedDate,
   Buyer,
   Vendor,
   VendorName,
   WorkflowType,
   PurchStatus,
   GITRowCount,
   GITReceivedRows,
   GITInTransitRows,
   ReceivedStatus,
   CASE
       WHEN ReceivedStatus = 'Received'
       THEN 1 ELSE 0
   END AS NewSKUCountMVP,
   CAST('Preliminary' AS VARCHAR(30))
       AS KPIStatus
INTO Reporting.datamart.kpiFactNewSKU
FROM RankedPO
WHERE PORank = 1;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## FactSalesCostAttribution

-- CELL ********************



DROP TABLE IF EXISTS Reporting.datamart.kpiFactSalesCostAttribution;

WITH SalesAllocation AS (

    SELECT

          InvoiceNumber

        , InvoiceDate

        , SalesOrder
        , Salesperson

        , ItemID

        , LotID

        , BatchID

        , SiteID

        , InventoryUnit

        , AllocatedQtyInv

        , AllocatedSalesAmount

    FROM Reporting.datamart.kpiFactSalesBatchAllocation

    WHERE MatchStatus = 'Matched'

),

-- 1. Batch -> Original PO

BatchPO AS (

    SELECT

          ItemID

        , BatchID

        , COUNT_BIG(*) AS MappingRows

        , MAX(

            CASE

                WHEN MappingStatus = 'Matched'

                THEN OriginalPO

            END

          ) AS OriginalPO

        , MIN(MappingStatus) AS MappingStatus

    FROM Reporting.datamart.kpiFactBatchPOMapping

    GROUP BY ItemID, BatchID

),

-- 2. PO FOB by PO + Item + Batch

POBatch AS (

    SELECT

          PONumber

        , ItemID

        , BatchID

        , MAX(InventoryUnit) AS InventoryUnit

        , COUNT(DISTINCT InventoryUnit) AS UnitCount

        , SUM(

            CAST(PurchQtyInv AS DECIMAL(28,6))

          ) AS POQtyInv

        , SUM(

            CAST(POLineAmount AS DECIMAL(28,6))

          ) AS FOBAmountPOCurrency
        
        , SUM(
            CAST(POLineAmountCAD AS DECIMAL(28,6))
          ) AS FOBAmountCAD
        , SUM(

            CASE

                WHEN PurchQtyInv IS NULL

                  OR POLineAmount IS NULL

                THEN 1 ELSE 0

            END

          ) AS InvalidQtyRows

    FROM Reporting.datamart.kpiFactPOLine

    WHERE POCategory = 'Regular'

    GROUP BY

          PONumber

        , ItemID

        , BatchID

),

-- 3. PO Item Quantity

POItem AS (

    SELECT

          PONumber

        , ItemID

        , SUM(POQtyInv) AS TotalPOItemQtyInv

        , SUM(InvalidQtyRows) AS InvalidQtyRows

    FROM POBatch

    GROUP BY PONumber, ItemID

),

-- 4. Normalize Landed Cost attributes

CostBase AS (

    SELECT

          c.PONumber

        , c.ItemID

        , NULLIF(

            LTRIM(RTRIM(c.BatchID)), ''

          ) AS BatchID

        , UPPER(LTRIM(RTRIM(

            c.ShipCostTypeID

          ))) AS ShipCostTypeKey

        , c.CostCategory

        , UPPER(LTRIM(RTRIM(

            CAST(c.CostType AS VARCHAR(40))

          ))) AS CostTypeNorm

        , UPPER(LTRIM(RTRIM(

            CAST(c.ReversedRaw AS VARCHAR(20))

          ))) AS ReversedNorm

        , UPPER(LTRIM(RTRIM(

            c.CurrencyCode

          ))) AS CurrencyNorm

       /* , CAST(

            c.CostAmountSourceCurrency

            AS DECIMAL(28,6)

          ) AS CostAmount
        */
      , CAST(
    c.CostAmountSourceCurrency
    AS DECIMAL(28,6)
  ) AS CostAmountSourceCurrency

, CAST(
    CASE
        WHEN UPPER(LTRIM(RTRIM(c.CurrencyCode))) = 'CAD'
            THEN c.CostAmountSourceCurrency

        WHEN c.ExchangeRate IS NOT NULL
            THEN c.CostAmountSourceCurrency
                 * c.ExchangeRate / 100

        ELSE NULL
    END
    AS DECIMAL(28,6)
  ) AS CostAmountCAD

    FROM Reporting.datamart.kpiFactLandedCost c

    WHERE c.CostCategory IN (

        'Freight',

        'Insurance',

        'Tariff',

        'MMBC'

    )

),

-- 5. Determine whether an active Actual exists

-- within each PO + Item + Batch + Cost Type

CostPriority AS (

    SELECT

          c.*

        , MAX(

            CASE

                WHEN c.CostTypeNorm = 'ACTUAL'

                 AND c.ReversedNorm IN (

                     '0', 'FALSE', 'NO', 'N'

                 )

                THEN 1

                ELSE 0

            END

          ) OVER (

            PARTITION BY

                  c.PONumber

                , c.ItemID

                , c.BatchID

                , c.ShipCostTypeKey

          ) AS HasActual

    FROM CostBase c

),

-- 6. Actual first; Estimated only without Actual

CostSelected AS (

    SELECT

          c.*

        , CASE

            WHEN c.ReversedNorm IN (

                '1', 'TRUE', 'YES', 'Y'

            )

                THEN 'ReversedExcluded'

            WHEN c.ReversedNorm NOT IN (

                '0', 'FALSE', 'NO', 'N'

            )

              OR c.ReversedNorm IS NULL

                THEN 'ReviewReversal'

            WHEN c.CostTypeNorm = 'ACTUAL'

                THEN 'Actual'

            WHEN c.CostTypeNorm IN (

                'ESTIMATE', 'ESTIMATED'

            )

             AND c.HasActual = 0

                THEN 'Estimated'

            WHEN c.CostTypeNorm IN (

                'ESTIMATE', 'ESTIMATED'

            )

             AND c.HasActual = 1

                THEN 'EstimatedSkipped'

            ELSE 'ReviewCostType'

          END AS SelectedCostType

    FROM CostPriority c

),

-- 7. Validate selected cost    ---2026.11.30 need review this logic

CostEvaluated AS (

    SELECT

          c.*

        , CASE

            WHEN c.SelectedCostType IN (

                'Actual', 'Estimated'

            )

             AND c.CostAmountCAD IS NOT NULL

             AND c.ShipCostTypeKey IS NOT NULL

            THEN 1 ELSE 0

          END AS IsEligibleCost

        , CASE

            WHEN c.SelectedCostType IN (

                'ReviewReversal',

                'ReviewCostType'

            )

                THEN 1

            WHEN c.SelectedCostType IN (

                'Actual', 'Estimated'

            )

             AND (

                  c.CurrencyNorm IS NULL
              OR c.CostAmountCAD IS NULL

               OR c.ShipCostTypeKey IS NULL

             )

                THEN 1

            ELSE 0

          END AS IsReviewCost

    FROM CostSelected c

),

-- 8. Audit selected costs by PO + Item

CostReview AS (

    SELECT

          PONumber

        , ItemID

        , COUNT_BIG(*) AS CostRowCount

        , SUM(IsEligibleCost) AS SelectedCostRows

        , SUM(IsReviewCost) AS ReviewCostRows

        , SUM(

            CASE

                WHEN IsEligibleCost = 1

                 AND SelectedCostType = 'Actual'

                THEN 1 ELSE 0

            END

          ) AS ActualSelectedRows

        , SUM(

            CASE

                WHEN IsEligibleCost = 1

                 AND SelectedCostType = 'Estimated'

                THEN 1 ELSE 0

            END

          ) AS EstimatedSelectedRows

    FROM CostEvaluated

    GROUP BY PONumber, ItemID

),

-- 9. Use selected Actual or Estimated costs

EligibleCost AS (

    SELECT *

    FROM CostEvaluated

    WHERE IsEligibleCost = 1

),

-- 10. Costs allocated at PO + Item + Batch

CostByBatch AS (

    SELECT

          PONumber

        , ItemID

        , BatchID

        , SUM(

            CASE WHEN CostCategory = 'Freight'

                THEN CostAmountCAD ELSE 0 END

          ) AS FreightCAD

        , SUM(

            CASE WHEN CostCategory = 'Insurance'

                THEN CostAmountCAD ELSE 0 END

          ) AS InsuranceCAD

        , SUM(

            CASE WHEN CostCategory = 'Tariff'

                THEN CostAmountCAD ELSE 0 END

          ) AS TariffCAD

        , SUM(

            CASE WHEN CostCategory = 'MMBC'

                THEN CostAmountCAD ELSE 0 END

          ) AS MMBCCAD

    FROM EligibleCost

    WHERE BatchID IS NOT NULL

    GROUP BY

          PONumber

        , ItemID

        , BatchID

),

-- 11. Costs allocated at PO + Item

CostByPOItem AS (

    SELECT

          PONumber

        , ItemID

        , SUM(

            CASE WHEN CostCategory = 'Freight'

                THEN CostAmountCAD ELSE 0 END

          ) AS FreightCAD

        , SUM(

            CASE WHEN CostCategory = 'Insurance'

                THEN CostAmountCAD ELSE 0 END

          ) AS InsuranceCAD

        , SUM(

            CASE WHEN CostCategory = 'Tariff'

                THEN CostAmountCAD ELSE 0 END

          ) AS TariffCAD

        , SUM(

            CASE WHEN CostCategory = 'MMBC'

                THEN CostAmountCAD ELSE 0 END

          ) AS MMBCCAD

    FROM EligibleCost

    WHERE BatchID IS NULL

    GROUP BY PONumber, ItemID

),

-- 12. Join Sales, Batch PO, FOB and Landed Cost

Joined AS (

    SELECT

          a.*

        , m.OriginalPO

        , m.MappingStatus

        , m.MappingRows

        , pb.POQtyInv

        , pb.FOBAmountPOCurrency
        , pb.FOBAmountCAD

        , pb.InventoryUnit AS POInventoryUnit

        , pb.UnitCount

        , pb.InvalidQtyRows AS BatchInvalidQtyRows

        , pi.TotalPOItemQtyInv

        , pi.InvalidQtyRows AS ItemInvalidQtyRows

        , cb.FreightCAD AS BatchFreightCAD

        , cb.InsuranceCAD AS BatchInsuranceCAD

        , cb.TariffCAD AS BatchTariffCAD

        , cb.MMBCCAD AS BatchMMBCCAD

        , cp.FreightCAD AS ItemFreightCAD

        , cp.InsuranceCAD AS ItemInsuranceCAD

        , cp.TariffCAD AS ItemTariffCAD

        , cp.MMBCCAD AS ItemMMBCCAD

        , cr.CostRowCount

        , cr.SelectedCostRows

        , cr.ReviewCostRows

        , cr.ActualSelectedRows

        , cr.EstimatedSelectedRows

    FROM SalesAllocation a

    LEFT JOIN BatchPO m

        ON a.ItemID = m.ItemID

       AND a.BatchID = m.BatchID

    LEFT JOIN POBatch pb

        ON m.OriginalPO = pb.PONumber

       AND a.ItemID = pb.ItemID

       AND a.BatchID = pb.BatchID

    LEFT JOIN POItem pi

        ON m.OriginalPO = pi.PONumber

       AND a.ItemID = pi.ItemID

    LEFT JOIN CostByBatch cb

        ON m.OriginalPO = cb.PONumber

       AND a.ItemID = cb.ItemID

       AND a.BatchID = cb.BatchID

    LEFT JOIN CostByPOItem cp

        ON m.OriginalPO = cp.PONumber

       AND a.ItemID = cp.ItemID

    LEFT JOIN CostReview cr

        ON m.OriginalPO = cr.PONumber

       AND a.ItemID = cr.ItemID

),

-- 13. Validate FOB and Landed Cost

Validated AS (

    SELECT

          *

        , CASE

            WHEN MappingRows IS NULL

              OR MappingRows <> 1

              OR MappingStatus <> 'Matched'

              OR OriginalPO IS NULL

                THEN 'InvalidPOMapping'

            WHEN POQtyInv IS NULL

              OR POQtyInv <= 0

              OR TotalPOItemQtyInv IS NULL

              OR TotalPOItemQtyInv <= 0

                THEN 'InvalidPOQty'

            WHEN BatchInvalidQtyRows > 0

              OR ItemInvalidQtyRows > 0

                THEN 'MissingPurchaseConversion'

            WHEN UnitCount <> 1

              OR POInventoryUnit <> InventoryUnit

                THEN 'UnitMismatch'

            ELSE 'Matched'

          END AS FOBStatus

        , CASE

            WHEN CostRowCount IS NULL

                THEN 'NoLandedCostRecords'

            WHEN ReviewCostRows > 0

                THEN 'ReviewCostPolicyOrCurrency'

            WHEN SelectedCostRows = 0

                THEN 'NoUsableLandedCost'

            WHEN EstimatedSelectedRows > 0

                THEN 'CandidateCADEstimateFallback'

            ELSE 'CandidateCADActual'

          END AS LandedCostStatus

    FROM Joined

)

-- 14. Final Sales Cost Attribution Fact

SELECT

      InvoiceNumber

    , InvoiceDate

    , SalesOrder
    , Salesperson

    , ItemID

    , LotID

    , BatchID

    , SiteID

    , CONCAT(ItemID, '_', BatchID) AS BatchKey

    , OriginalPO

    , InventoryUnit

    , AllocatedQtyInv

    , AllocatedSalesAmount

    , POQtyInv

    , FOBAmountPOCurrency
    , FOBAmountCAD

    , CASE

        WHEN FOBStatus = 'Matched'

        THEN CAST(

            FOBAmountPOCurrency

            / NULLIF(POQtyInv, 0)

            AS DECIMAL(28,8)

        )

      END AS FOBUnitCostPOCurrency
    , CASE
        WHEN FOBStatus = 'Matched'
        THEN CAST(
          FOBAmountCAD
          / NULLIF(POQtyInv,0)
        AS DECIMAL(28,8)
    )
      END AS FOBUnitCostCAD

    , CASE

        WHEN FOBStatus = 'Matched'

        THEN CAST(

            AllocatedQtyInv

            * FOBAmountPOCurrency

            / NULLIF(POQtyInv, 0)

            AS DECIMAL(28,4)

        )

      END AS AllocatedFOBPOCurrency

    , CASE
        WHEN FOBStatus = 'Matched'
        THEN CAST(
          AllocatedQtyInv
          * FOBAmountCAD
          / NULLIF(POQtyInv,0)
          AS DECIMAL(28,4)
        )
    END AS AllocatedFOBCAD

    , CASE

        WHEN FOBStatus = 'Matched'

         AND LandedCostStatus IN (

             'CandidateCADActual',

             'CandidateCADEstimateFallback'

         )

        THEN CAST(

            AllocatedQtyInv * (

                COALESCE(BatchFreightCAD, 0)

                    / NULLIF(POQtyInv, 0)

              + COALESCE(ItemFreightCAD, 0)

                    / NULLIF(TotalPOItemQtyInv, 0)

            ) AS DECIMAL(28,4)

        )

      END AS AllocatedFreightCAD

    , CASE

        WHEN FOBStatus = 'Matched'

         AND LandedCostStatus IN (

             'CandidateCADActual',

             'CandidateCADEstimateFallback'

         )

        THEN CAST(

            AllocatedQtyInv * (

                COALESCE(BatchInsuranceCAD, 0)

                    / NULLIF(POQtyInv, 0)

              + COALESCE(ItemInsuranceCAD, 0)

                    / NULLIF(TotalPOItemQtyInv, 0)

            ) AS DECIMAL(28,4)

        )

      END AS AllocatedInsuranceCAD

    , CASE

        WHEN FOBStatus = 'Matched'

         AND LandedCostStatus IN (

             'CandidateCADActual',

             'CandidateCADEstimateFallback'

         )

        THEN CAST(

            AllocatedQtyInv * (

                COALESCE(BatchTariffCAD, 0)

                    / NULLIF(POQtyInv, 0)

              + COALESCE(ItemTariffCAD, 0)

                    / NULLIF(TotalPOItemQtyInv, 0)

            ) AS DECIMAL(28,4)

        )

      END AS AllocatedTariffCAD

    , CASE

        WHEN FOBStatus = 'Matched'

         AND LandedCostStatus IN (

             'CandidateCADActual',

             'CandidateCADEstimateFallback'

         )

        THEN CAST(

            AllocatedQtyInv * (

                COALESCE(BatchMMBCCAD, 0)

                    / NULLIF(POQtyInv, 0)

              + COALESCE(ItemMMBCCAD, 0)

                    / NULLIF(TotalPOItemQtyInv, 0)

            ) AS DECIMAL(28,4)

        )

      END AS AllocatedMMBCCAD
    , CASE
    WHEN FOBStatus = 'Matched'
     AND LandedCostStatus IN (
            'CandidateCADActual',
            'CandidateCADEstimateFallback'
        )
    THEN
        COALESCE(
            CAST(
                AllocatedQtyInv * (
                    COALESCE(BatchFreightCAD,0) / NULLIF(POQtyInv,0)
                  + COALESCE(ItemFreightCAD,0) / NULLIF(TotalPOItemQtyInv,0)
                )
                AS DECIMAL(28,4)
            ),0
        )
      + COALESCE(
            CAST(
                AllocatedQtyInv * (
                    COALESCE(BatchInsuranceCAD,0) / NULLIF(POQtyInv,0)
                  + COALESCE(ItemInsuranceCAD,0) / NULLIF(TotalPOItemQtyInv,0)
                )
                AS DECIMAL(28,4)
            ),0
        )
      + COALESCE(
            CAST(
                AllocatedQtyInv * (
                    COALESCE(BatchTariffCAD,0) / NULLIF(POQtyInv,0)
                  + COALESCE(ItemTariffCAD,0) / NULLIF(TotalPOItemQtyInv,0)
                )
                AS DECIMAL(28,4)
            ),0
        )
      + COALESCE(
            CAST(
                AllocatedQtyInv * (
                    COALESCE(BatchMMBCCAD,0) / NULLIF(POQtyInv,0)
                  + COALESCE(ItemMMBCCAD,0) / NULLIF(TotalPOItemQtyInv,0)
                )
                AS DECIMAL(28,4)
            ),0
        )
  END AS AllocatedLandedCostCAD

    , ActualSelectedRows

    , EstimatedSelectedRows

    , ReviewCostRows

    , FOBStatus

    , LandedCostStatus

INTO Reporting.datamart.kpiFactSalesCostAttribution

FROM Validated;
 

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- # 

-- CELL ********************


WITH PriceCheck AS (
   SELECT
         itemnumber
       , site
       , yearperiod
       , COUNT_BIG(*) AS PriceRowCount
       , MAX(
           TRY_CONVERT(
               DECIMAL(19,6), bottomprice
           )
         ) AS BottomPrice
   FROM Reporting.snapshots.products_order_setting_hist
   GROUP BY
         itemnumber
       , site
       , yearperiod
),
SalesWithPeriod AS (
   SELECT
         a.*
       , d.FiscalPeriodKey
   FROM datamart.kpiFactSalesBatchAllocation a
   LEFT JOIN datamart.kpiDimDate d
       ON a.InvoiceDate = d.[CalendarDate]
),
SalesWithPrice AS (
   SELECT
         a.InvoiceNumber
       , a.InvoiceDate
       , a.FiscalPeriodKey
       , a.SalesOrder
       , a.ItemID
       , a.BatchID
       , a.SiteID
       , a.AllocatedQtyInv
       , a.AllocatedSalesAmount
       , a.MatchStatus
       , p.BottomPrice
       , p.PriceRowCount
       , CASE
           WHEN a.MatchStatus <> 'Matched'
               THEN 'InvalidSalesAllocation'
           WHEN a.FiscalPeriodKey IS NULL
               THEN 'MissingFiscalPeriod'
           WHEN p.PriceRowCount IS NULL
               THEN 'MissingBottomPrice'
           WHEN p.PriceRowCount <> 1
               THEN 'DuplicateBottomPrice'
           WHEN p.BottomPrice IS NULL
               THEN 'InvalidBottomPrice'
           WHEN a.AllocatedQtyInv IS NULL
             OR a.AllocatedSalesAmount IS NULL
               THEN 'MissingAllocatedValues'
           ELSE 'Valid'
         END AS ProfitDataStatus
   FROM SalesWithPeriod a
   LEFT JOIN PriceCheck p
       ON a.ItemID = p.itemnumber
      AND a.SiteID = p.site
      AND a.FiscalPeriodKey = p.yearperiod
)
SELECT
     *
   , CASE
       WHEN ProfitDataStatus = 'Valid'
       THEN CAST(
           AllocatedQtyInv * BottomPrice
           AS DECIMAL(19,4)
       )
     END AS BottomPriceCost
INTO Reporting.datamart.kpiSalesIncentive
FROM SalesWithPrice;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiSalesIncentive1;
WITH ProductUnit AS (
   SELECT
         itemnumber AS ItemID
       , CASE
           WHEN COUNT(DISTINCT inventoryunit) = 1
           THEN MAX(inventoryunit)
         END AS InventoryUnit
       , CASE
           WHEN COUNT(DISTINCT purchaseunit) = 1
           THEN MAX(purchaseunit)
         END AS PurchaseUnit
   FROM LH_CSF_D365_Insights.master.products
   GROUP BY itemnumber
),
-- Purchase Unit -> Inventory Unit
UnitConversion AS (
   SELECT
         itemid
       , fromunit
       , tounit
       , CASE
           WHEN COUNT_BIG(*) =
                COUNT(TRY_CONVERT(DECIMAL(28,10), factor))
            AND MIN(TRY_CONVERT(DECIMAL(28,10), factor)) =
                MAX(TRY_CONVERT(DECIMAL(28,10), factor))
            AND MIN(TRY_CONVERT(DECIMAL(28,10), factor)) > 0
           THEN MIN(TRY_CONVERT(DECIMAL(28,10), factor))
         END AS Factor
   FROM LH_CSF_D365_Insights.master.products_unit_conversion
   GROUP BY itemid, fromunit, tounit
),
-- Check Bottom Price uniqueness
BottomPrice AS (
   SELECT
         itemnumber
       , site
       , yearperiod
       , COUNT_BIG(*) AS PriceRowCount
       , MAX(TRY_CONVERT(DECIMAL(19,6), bottomprice))
           AS BottomPrice
   FROM snapshots.products_order_setting_hist
   GROUP BY itemnumber, site, yearperiod
),
SalesBase AS (
   SELECT
         a.InvoiceNumber
       , a.InvoiceDate
       , a.SalesOrder
       , a.ItemID
       , a.ItemName
       , a.LotID
       , a.BatchID
       , a.SiteID
       , d.FiscalPeriodKey
       , a.AllocatedQtyInv
       , a.AllocatedSalesAmount
       , a.MatchStatus
       , p.InventoryUnit
       , p.PurchaseUnit
       , CASE
           WHEN p.PurchaseUnit = p.InventoryUnit
               THEN CAST(1 AS DECIMAL(28,10))
           ELSE u.Factor
         END AS PurchToInvFactor
       , bp.BottomPrice
       , bp.PriceRowCount
   FROM datamart.kpiFactSalesBatchAllocation a
   LEFT JOIN datamart.kpiDimDate d
       ON a.InvoiceDate = d.[CalendarDate]
   LEFT JOIN ProductUnit p
       ON a.ItemID = p.ItemID
   LEFT JOIN UnitConversion u
       ON u.itemid = a.ItemID
      AND u.fromunit = p.PurchaseUnit
      AND u.tounit = p.InventoryUnit
   LEFT JOIN BottomPrice bp
       ON bp.itemnumber = a.ItemID
      AND bp.site = a.SiteID
      AND bp.yearperiod = d.FiscalPeriodKey
),
Converted AS (
   SELECT
         *
       , CASE
           WHEN PurchToInvFactor > 0
           THEN CAST(
               AllocatedQtyInv / PurchToInvFactor
               AS DECIMAL(28,6)
           )
         END AS AllocatedQtyPur
   FROM SalesBase
),
Validated AS (
   SELECT
         *
       , CASE
           WHEN MatchStatus IS NULL
             OR MatchStatus <> 'Matched'
               THEN 'InvalidSalesAllocation'
           WHEN FiscalPeriodKey IS NULL
               THEN 'MissingFiscalPeriod'
           WHEN PurchaseUnit IS NULL
             OR InventoryUnit IS NULL
               THEN 'MissingProductUnit'
           WHEN PurchToInvFactor IS NULL
               THEN 'MissingUnitConversion'
           WHEN PriceRowCount IS NULL
               THEN 'MissingBottomPrice'
           WHEN PriceRowCount <> 1
               THEN 'DuplicateBottomPrice'
           WHEN BottomPrice IS NULL
               THEN 'InvalidBottomPrice'
           WHEN AllocatedQtyPur IS NULL
             OR AllocatedSalesAmount IS NULL
               THEN 'MissingAllocation'
           ELSE 'Valid'
         END AS ProfitDataStatus
   FROM Converted
)
SELECT
     InvoiceNumber
   , InvoiceDate
   , FiscalPeriodKey
   , SalesOrder
   , ItemID
   , ItemName
   , BatchID
   , SiteID
   , InventoryUnit
   , PurchaseUnit
   , PurchToInvFactor
   , AllocatedQtyInv
   , AllocatedQtyPur
   , AllocatedSalesAmount
   , BottomPrice
   , CASE
       WHEN ProfitDataStatus = 'Valid'
       THEN CAST(
           AllocatedQtyInv / NULLIF(PurchToInvFactor, 0)
           * BottomPrice
           AS DECIMAL(28,4)
       )
     END AS BottomPriceCost
   , CASE
       WHEN ProfitDataStatus = 'Valid'
       THEN CAST(
           AllocatedSalesAmount
           - AllocatedQtyInv / NULLIF(PurchToInvFactor, 0)
             * BottomPrice
           AS DECIMAL(28,4)
       )
     END AS SalesProfitBeforeMMBC
   , ProfitDataStatus
INTO Reporting.datamart.kpiSalesIncentive1
FROM Validated;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## kpiSalesIncentiveBySalesRep

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.kpiSalesIncentiveBySalesRep;            12.14 ADD CUSTOMER ACCOUNT/NAME

WITH InvoiceSalesperson AS (
   SELECT
         h.invoicenumber AS InvoiceNumber
       , h.custaccount AS CustomerAccount
       , h.invoicename AS InvoiceCustomerName
       , MAX(
           NULLIF(
               LTRIM(RTRIM(h.salesresponsible)),
               ''
           )
         ) AS SalespersonID
       , COUNT(
           DISTINCT NULLIF(
               LTRIM(RTRIM(h.salesresponsible)),
               ''
           )
         ) AS SalespersonCount
       , SUM(
           CASE
               WHEN NULLIF(
                   LTRIM(RTRIM(h.salesresponsible)),
                   ''
               ) IS NULL
               THEN 1 ELSE 0
           END
         ) AS MissingSalespersonRows
   FROM LH_CSF_D365_Insights.master.customer_invoice_header h
   GROUP BY h.invoicenumber,
       h.custaccount,
    h.invoicename
)
SELECT
     k.*
   , h.CustomerAccount
   , h.InvoiceCustomerName
   , CASE
       WHEN h.SalespersonCount = 1
        AND h.MissingSalespersonRows = 0
       THEN h.SalespersonID
     END AS SalespersonID
   , CASE
       WHEN h.InvoiceNumber IS NULL
           THEN 'MissingInvoiceHeader'
       WHEN h.SalespersonCount <> 1
         OR h.MissingSalespersonRows > 0
           THEN 'ReviewSalesperson'
       ELSE 'Matched'
     END AS SalespersonMatchStatus
INTO Reporting.datamart.kpiSalesIncentiveBySalesRep
FROM datamart.kpiSalesIncentive1 k
LEFT JOIN InvoiceSalesperson h
   ON k.InvoiceNumber = h.InvoiceNumber;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************

DROP TABLE IF EXISTS Reporting.datamart.kpiSalesIncentiveBySalesRep;   --12.14 update

WITH InvoiceSalesperson AS (
    SELECT
          h.invoicenumber AS InvoiceNumber

        , MAX(h.custaccount) AS CustomerAccount

        , MAX(h.invoicingname) AS InvoiceCustomerName

        , MAX(
            NULLIF(
                LTRIM(RTRIM(h.salesresponsible)),
                ''
            )
          ) AS SalespersonID

        , COUNT(
            DISTINCT NULLIF(
                LTRIM(RTRIM(h.salesresponsible)),
                ''
            )
          ) AS SalespersonCount

        , SUM(
            CASE
                WHEN NULLIF(
                    LTRIM(RTRIM(h.salesresponsible)),
                    ''
                ) IS NULL
                THEN 1
                ELSE 0
            END
          ) AS MissingSalespersonRows

        , COUNT(DISTINCT h.custaccount) AS CustomerAccountCount

        , COUNT(DISTINCT h.invoicingname) AS CustomerNameCount

    FROM LH_CSF_D365_Insights.master.customer_invoice_header h

    GROUP BY
        h.invoicenumber
)

SELECT
      k.*

    , h.CustomerAccount

    , h.InvoiceCustomerName

    , CASE
        WHEN h.SalespersonCount = 1
         AND h.MissingSalespersonRows = 0
        THEN h.SalespersonID
      END AS SalespersonID

    , CASE
        WHEN h.InvoiceNumber IS NULL
            THEN 'MissingInvoiceHeader'

        WHEN h.SalespersonCount <> 1
          OR h.MissingSalespersonRows > 0
            THEN 'ReviewSalesperson'

        ELSE 'Matched'
      END AS SalespersonMatchStatus

    , CASE
        WHEN h.InvoiceNumber IS NULL
            THEN 'MissingInvoiceHeader'

        WHEN h.CustomerAccountCount > 1
          OR h.CustomerNameCount > 1
            THEN 'ReviewCustomer'

        ELSE 'Matched'
      END AS CustomerMatchStatus

INTO Reporting.datamart.kpiSalesIncentiveBySalesRep

FROM datamart.kpiSalesIncentive1 k

LEFT JOIN InvoiceSalesperson h
    ON k.InvoiceNumber = h.InvoiceNumber;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- BOTTOM price analysis

-- CELL ********************


DROP TABLE IF EXISTS Reporting.datamart.kpiSalesPriceDetail;
WITH CustomerInvoice AS (
   SELECT
         invoicenumber AS InvoiceNumber
       , MAX(custaccount) AS CustomerAccount
       , MAX(invoicingname) AS CustomerName
       , COUNT(DISTINCT custaccount) AS CustomerCount
   FROM LH_CSF_D365_Insights.master.customer_invoice_header
   GROUP BY invoicenumber
),
CustomerAttributes AS (
   SELECT
         c.accountnum AS CustomerAccount
       , CASE
           WHEN COUNT(DISTINCT f.market) <= 1
           THEN MAX(f.market)
         END AS Market
       , CASE
           WHEN COUNT(DISTINCT f.types) <= 1
           THEN MAX(f.types)
         END AS Types
   FROM LH_CSF_D365_Insights.master.customers c
   LEFT JOIN LH_CSF_D365_Insights.master.financial_dimension f
       ON c.defaultdimension = f.dimensionid
   GROUP BY c.accountnum
),
SalesPrice AS (
   SELECT
         k.InvoiceNumber
       , k.InvoiceDate
       , k.FiscalPeriodKey
       , k.SalesOrder
       , ci.CustomerAccount
       , ci.CustomerName
       , ca.Market
       , ca.Types
       , k.ItemID
       , k.ItemName
       , k.BatchID
       , k.SiteID
       , k.InventoryUnit
       , k.PurchaseUnit
       , CAST(k.AllocatedQtyPur AS DECIMAL(28,6))
           AS QtyPurchaseUnit
       , CAST(k.AllocatedSalesAmount AS DECIMAL(28,6))
           AS SalesAmount
       , CAST(k.BottomPrice AS DECIMAL(28,6))
           AS BottomPrice
       , CAST(
           k.AllocatedSalesAmount
           / NULLIF(k.AllocatedQtyPur, 0)
           AS DECIMAL(28,6)
         ) AS SellingPrice
   FROM Reporting.datamart.kpiSalesIncentive1 k
   INNER JOIN CustomerInvoice ci
       ON k.InvoiceNumber = ci.InvoiceNumber
      AND ci.CustomerCount = 1
   LEFT JOIN CustomerAttributes ca
       ON ci.CustomerAccount = ca.CustomerAccount
   WHERE k.FiscalPeriodKey IN (202610, 202611, 202612)
     AND k.ProfitDataStatus = 'Valid'
     AND k.AllocatedQtyPur > 0
     AND k.AllocatedSalesAmount IS NOT NULL
     AND k.BottomPrice > 0
),
dataset AS (
   SELECT
         *
       , CAST(
           SellingPrice - BottomPrice
           AS DECIMAL(19,4)
         ) AS PriceDifference
       , CAST(
           (SellingPrice - BottomPrice) * 100.0
           / NULLIF(BottomPrice, 0)
           AS DECIMAL(19,4)
         ) AS PriceDifferencePct
       , CAST(
           (BottomPrice - SellingPrice) * 100.0
           / NULLIF(BottomPrice, 0)
           AS DECIMAL(19,8)
         ) AS BelowBottomPricePct
       , CASE
           WHEN SellingPrice < BottomPrice
           THEN CAST(
               (BottomPrice - SellingPrice)
               * QtyPurchaseUnit
               AS DECIMAL(19,4)
           )
           ELSE CAST(0 AS DECIMAL(19,4))
         END AS BelowBottomPriceAmount
       , CASE
           WHEN SellingPrice < BottomPrice
           THEN 1 ELSE 0
         END AS IsBelowBottomPrice
   FROM SalesPrice
),
Bucketed AS (
   SELECT
         *
       , CASE
           WHEN BelowBottomPricePct < 0
               THEN '<0%'
           WHEN BelowBottomPricePct <= 10
               THEN '0-10%'
           WHEN BelowBottomPricePct <= 15
               THEN '10-15%'
           WHEN BelowBottomPricePct <= 20
               THEN '15-20%'
           WHEN BelowBottomPricePct <= 25
               THEN '20-25%'
           ELSE '>25%'
         END AS PriceBucket
       , CASE
           WHEN BelowBottomPricePct < 0 THEN 1
           WHEN BelowBottomPricePct <= 10 THEN 2
           WHEN BelowBottomPricePct <= 15 THEN 3
           WHEN BelowBottomPricePct <= 20 THEN 4
           WHEN BelowBottomPricePct <= 25 THEN 5
           ELSE 6
         END AS BucketSort
   FROM dataset
)
SELECT
     b.*
   -- Number of rows in this price bucket
   , COUNT_BIG(*) OVER (
       PARTITION BY PriceBucket
     ) AS BucketRowCount
   -- Total number of rows in the entire dataset
   , COUNT_BIG(*) OVER ()
       AS TotalRowCount
   -- This bucket's share of all rows
   , CAST(
       100.0 * COUNT_BIG(*) OVER (
           PARTITION BY PriceBucket
       )
       / NULLIF(COUNT_BIG(*) OVER (), 0)
       AS DECIMAL(9,2)
     ) AS BucketRowSharePct
   -- This bucket's share of total sales revenue
   , CAST(
       100.0 * SUM(SalesAmount) OVER (
           PARTITION BY PriceBucket
       )
       / NULLIF(SUM(SalesAmount) OVER (), 0)
       AS DECIMAL(9,2)
     ) AS BucketRevenueSharePct
   -- Overall percentage of rows strictly below bottom price
   , CAST(
       100.0 * SUM(IsBelowBottomPrice) OVER ()
       / NULLIF(COUNT_BIG(*) OVER (), 0)
       AS DECIMAL(9,2)
     ) AS TotalBelowBottomPricePct
INTO Reporting.datamart.kpiSalesPriceDetail
FROM Bucketed b
ORDER BY
     b.FiscalPeriodKey DESC
   , b.CustomerName
   , b.ItemID
   , b.ItemName
   , b.SiteID
   , b.InvoiceDate;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- # 
