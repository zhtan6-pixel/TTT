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

-- Sales Managers:

-- CELL ********************

WITH

FISCALWEEK AS (
SELECT
    [FYEAR] AS [year],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
	CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
    [WEEKSTART] AS [weekstart],
    [WEEKEND] AS [weekend]
FROM Reporting.snapshots.fiscalweek
),

SalesHist AS (
/*SELECT 
	[key] AS [YearPeriodWeek], s.[site] AS [Division], 
	(CASE WHEN [customeraccount] IS NULL THEN 'N/A' ELSE [customeraccount] END) AS [Customer Account],
	(CASE WHEN [salesperson] = 'Office' THEN 'Calvin Liu' ELSE t.[Sales Manager] END) AS [Sales Manager], 
	[salesperson] AS [Salesperson], [item] AS [Item],
	(CASE WHEN [location] IN ('B01C', 'T01C', 'C01C') THEN 1 ELSE 0 END) AS [Clearance Loc],
	SUM([sales]) AS [Gross Sales],
	SUM([rebateamount]) AS [Rebates],
	SUM([qty]) AS [Qty Sold],
	SUM([cost]) AS [Cost]
FROM Reporting.snapshots.sagesalesinvoices s
LEFT JOIN Reporting.snapshots.salespersonmapping pm
	ON pm.[site] = s.[site]
	AND pm.[salespersoncode] = s.[salespersoncode]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] != 'Eunice Tsang'
	AND t.[Salesperson] = [salesperson]
GROUP BY	
	[key], s.[site], [item], [salesperson], t.[Sales Manager], [customeraccount],
	(CASE WHEN [location] IN ('B01C', 'T01C', 'C01C') THEN 1 ELSE 0 END)


UNION ALL
*/
SELECT
	[Key] AS [YearPeriodWeek],
	[Region] AS [Division], 
	s.[Customer Account], 
	c.[Banner] AS Banner,
	(CASE
		WHEN s.[Salesperson] = 'Admin Thl' /*OR ([Manager] IS NULL AND [Sales Manager] IS NULL)*/ THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager], 
	(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END) AS [Salesperson], 
	[Item],
	(CASE WHEN [Location] IN ('B01C', 'T01C', 'C01C') THEN 1 ELSE 0 END) AS [Clearance Loc],
    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Qty Sold]) AS [Qty Sold],
	SUM([Cost]) AS [Cost]
FROM [Reporting].[datamart].[SalesInvoices-StatCost] s
LEFT JOIN [LH_CSF_D365_Insights].[master].products i 
	ON [Item] = [itemnumber]
LEFT JOIN [Reporting].[snapshots].customershist ch
	ON s.[Customer Account] = ch.accountnum
	AND s.[Key] LIKE [yearperiod] + '%'
LEFT JOIN Reporting.datamart.Customers c
	ON c.[Customer Account] = s.[Customer Account]
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON s.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = (CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END)
WHERE [Location] NOT IN ('B01C', 'T01C', 'C01C')
GROUP BY 
	[Key], [Region], [Item], s.[Customer Account],c.Banner,
	(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END),
	(CASE WHEN [Location] IN ('B01C', 'T01C', 'C01C') THEN 1 ELSE 0 END),
	(CASE
		WHEN s.[Salesperson] = 'Admin Thl' /*OR ([Manager] IS NULL AND [Sales Manager] IS NULL)*/ THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) 
),



--INSERT INTO Reporting.datamart.SalesHistory
Base AS (
	SELECT
	[YearPeriodWeek], [Customer Account], 
	s.Banner,
	s.[Division],
	(CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END) AS Team,
	s.[Sales Manager],
   -- [Salesperson], 
    [Item], 
    [Clearance Loc], 
    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Qty Sold]) AS [Qty Sold],
    SUM([Cost]) AS [Cost]
--INTO Reporting.datamart.SalesHistory
FROM SalesHist s
LEFT JOIN Reporting.datamart.SalesManagers sm
	ON sm.[Sales Manager] = s.[Sales Manager]
WHERE YearPeriodWeek BETWEEN 20260101 AND 20260304
GROUP BY 
	[YearPeriodWeek], 
	[Customer Account],
	Banner, 
	s.[Division],
	s.[Sales Manager], 
	/*[Salesperson],*/
	[Item], 
	[Clearance Loc], 
	CASE WHEN Team = 'NA' THEN 'NA' 
		ELSE CONCAT(sm.Division, '-', Team) END
--ORDER BY [YearPeriodWeek]DESC, [Sales Manager], [Salesperson], [Item]
),

abc AS (SELECT 
b.YearPeriodWeek,
b.Division,
b.[Sales Manager],
--b.Salesperson,
b.Banner,
b.Item,
i.[Item Name] AS ItemInfo,
b.[Qty Sold]
FROM Base b
LEFT JOIN Reporting.datamart.Items i
ON b.Item=i.Item
--ORDER BY [YearPeriodWeek]DESC, [Sales Manager], [Salesperson], [Item]
)

SELECT
    Division, [Sales Manager], /*Salesperson,*/ Banner, Item, ItemInfo,
    [20260101], [20260102], [20260103], [20260104], 
    [20260201], [20260202], [20260203], [20260204],
    [20260301], [20260302], [20260303], [20260304]
FROM abc
PIVOT (
    SUM([Qty Sold])
    FOR YearPeriodWeek IN (
        [20260101], [20260102], [20260103], [20260104], 
        [20260201], [20260202], [20260203], [20260204],
        [20260301], [20260302], [20260303], [20260304]
    )
) AS pvt

ORDER BY Division, [Sales Manager],Banner, /*Salesperson,*/ Item

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- NA Manager:

-- CELL ********************

WITH

FISCALWEEK AS (
SELECT
    [FYEAR] AS [year],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
	CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
    [WEEKSTART] AS [weekstart],
    [WEEKEND] AS [weekend]
FROM Reporting.snapshots.fiscalweek
),

SalesHist AS (
/*SELECT 
	[key] AS [YearPeriodWeek], s.[site] AS [Division], 
	(CASE WHEN [customeraccount] IS NULL THEN 'N/A' ELSE [customeraccount] END) AS [Customer Account],
	(CASE WHEN [salesperson] = 'Office' THEN 'Calvin Liu' ELSE t.[Sales Manager] END) AS [Sales Manager], 
	[salesperson] AS [Salesperson], [item] AS [Item],
	(CASE WHEN [location] IN ('B01C', 'T01C', 'C01C') THEN 1 ELSE 0 END) AS [Clearance Loc],
	SUM([sales]) AS [Gross Sales],
	SUM([rebateamount]) AS [Rebates],
	SUM([qty]) AS [Qty Sold],
	SUM([cost]) AS [Cost]
FROM Reporting.snapshots.sagesalesinvoices s
LEFT JOIN Reporting.snapshots.salespersonmapping pm
	ON pm.[site] = s.[site]
	AND pm.[salespersoncode] = s.[salespersoncode]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] != 'Eunice Tsang'
	AND t.[Salesperson] = [salesperson]
GROUP BY	
	[key], s.[site], [item], [salesperson], t.[Sales Manager], [customeraccount],
	(CASE WHEN [location] IN ('B01C', 'T01C', 'C01C') THEN 1 ELSE 0 END)


UNION ALL
*/
SELECT
	[Key] AS [YearPeriodWeek],
	[Region] AS [Division], 
	s.[Customer Account], 
	c.[Banner] AS Banner,
	(CASE
	--	WHEN s.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager], 
	(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END) AS [Salesperson], 
	[Item],
	(CASE WHEN [Location] IN ('B01C', 'T01C', 'C01C') THEN 1 ELSE 0 END) AS [Clearance Loc],
    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Qty Sold]) AS [Qty Sold],
	SUM([Cost]) AS [Cost]
FROM [Reporting].[datamart].[SalesInvoices-StatCost] s
LEFT JOIN [LH_CSF_D365_Insights].[master].products i 
	ON [Item] = [itemnumber]
LEFT JOIN [Reporting].[snapshots].customershist ch
	ON s.[Customer Account] = ch.accountnum
	AND s.[Key] LIKE [yearperiod] + '%'
LEFT JOIN Reporting.datamart.Customers c
	ON c.[Customer Account] = s.[Customer Account]
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON s.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = (CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END)
WHERE [Location] NOT IN ('B01C','T01C','C01C')
GROUP BY 
	[Key], [Region], [Item], s.[Customer Account],c.Banner,
	(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END),
	(CASE WHEN [Location] IN ('B01C', 'T01C', 'C01C') THEN 1 ELSE 0 END),
	(CASE
		--WHEN s.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) 
),



--INSERT INTO Reporting.datamart.SalesHistory
Base AS (
	SELECT
	[YearPeriodWeek], [Customer Account], 
	s.Banner,
	s.[Division],
	(CASE WHEN Team = 'NA' THEN 'NA' ELSE CONCAT(sm.Division, '-', Team) END) AS Team,
	--s.[Sales Manager],
	[Salesperson], 
	[Item], 
	[Clearance Loc], 
    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
	SUM([Qty Sold]) AS [Qty Sold],
    SUM([Cost]) AS [Cost]
--INTO Reporting.datamart.SalesHistory
FROM SalesHist s
LEFT JOIN Reporting.datamart.SalesManagers sm
	ON sm.[Sales Manager] = s.[Sales Manager]
WHERE YearPeriodWeek BETWEEN 20260101 AND 20260304
GROUP BY 
	[YearPeriodWeek], 
	[Customer Account],
	Banner, 
	s.[Division],
	--s.[Sales Manager], 
	[Salesperson], 
	[Item], 
	[Clearance Loc],
	CASE WHEN Team = 'NA' THEN 'NA' 
		ELSE CONCAT(sm.Division, '-', Team) END
--ORDER BY [YearPeriodWeek]DESC, [Sales Manager], [Salesperson], [Item]
),

abc AS (SELECT 
b.YearPeriodWeek,
b.Division,
--b.[Sales Manager],
b.Salesperson,
b.Banner,
b.Item,
i.[Item Name] AS ItemInfo,
b.[Qty Sold]
FROM Base b
LEFT JOIN Reporting.datamart.Items i
ON b.Item=i.Item
--ORDER BY [YearPeriodWeek]DESC, [Sales Manager], [Salesperson], [Item]
)

SELECT
    Division, 
	--[Sales Manager], 
	Salesperson, Banner, Item, ItemInfo,
    [20260101], [20260102], [20260103], [20260104], 
    [20260201], [20260202], [20260203], [20260204],
    [20260301], [20260302], [20260303], [20260304]
FROM abc
PIVOT (
    SUM([Qty Sold])
    FOR YearPeriodWeek IN (
        [20260101], [20260102], [20260103], [20260104], 
        [20260201], [20260202], [20260203], [20260204],
        [20260301], [20260302], [20260303], [20260304]
    )
) AS pvt

ORDER BY Division, Banner, Salesperson, Item

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- # New Sales Manager

-- CELL ********************

WITH FiscalWeek AS (
    SELECT
        CAST(FYEAR AS varchar(4))
        + RIGHT('0' + CAST(FPERIOD AS varchar(2)), 2)
        + RIGHT('0' + CAST(PERIODWEEK AS varchar(2)), 2)
            AS YearPeriodWeek,
        WEEKSTART,
        WEEKEND
    FROM Reporting.snapshots.fiscalweek
),

InventTrans AS (
    SELECT
        lotid,

        MAX(
            CASE
                WHEN inventlocationid IN ('B01C', 'T01C', 'C01C')
                THEN 1
                ELSE 0
            END
        ) AS IsClearance

    FROM LH_CSF_D365_Insights.master.inventory_transactions

    WHERE [type] = 'Sales order'

    GROUP BY lotid
),


/* 1. Invoiced sales from Inventory Turnover source */
InvoiceSales AS (
    SELECT
        fw.YearPeriodWeek,
        --h.printmgmtsiteid AS Division,
        COALESCE(
            NULLIF(TRIM(h.printmgmtsiteid), ''),
            NULLIF(TRIM(c.Region), ''),
            NULLIF(TRIM(c.Site), ''),
            'UNMAPPED'
        ) AS Division,
        h.custaccount AS [Customer Account],
        h.salesresponsible AS Salesperson,
        l.itemid AS Item,
        p.inventoryunit AS InventoryUnit,
        SUM(
            CASE
                WHEN p.inventoryunit = l.salesunit
                    THEN l.qty
                ELSE l.qty * u1.factor
            END
        ) AS InvoiceQty

    FROM LH_CSF_D365_Insights.master.customer_invoice_line l
    INNER JOIN LH_CSF_D365_Insights.master.customer_invoice_header h
        ON h.invoicenumber = l.invoicenumber
    LEFT JOIN Reporting.datamart.Customers c
    ON c.[Customer Account] = h.custaccount

    LEFT JOIN LH_CSF_D365_Insights.master.products p
        ON p.itemnumber = l.itemid

    LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion u1
        ON u1.itemid = l.itemid
        AND u1.fromunit = l.salesunit
        AND u1.tounit = p.inventoryunit

    LEFT JOIN InventTrans it ON it.[lotid] = l.[inventtransid]


    INNER JOIN FiscalWeek fw
        ON CAST(h.invoicedate AS date)
           BETWEEN fw.WEEKSTART AND fw.WEEKEND

    WHERE h.salestype IN ('Sales order', 'Returned order')
    AND ISNULL(it.IsClearance, 0) = 0

    GROUP BY
        fw.YearPeriodWeek,
        COALESCE(
            NULLIF(TRIM(h.printmgmtsiteid), ''),
            NULLIF(TRIM(c.Region), ''),
            NULLIF(TRIM(c.Site), ''),
            'UNMAPPED'
        ),
        h.custaccount,
        h.salesresponsible,
        l.itemid,
        p.inventoryunit
     

),

/* 2. Aggregate invoiced quantities per order line */
InvoicedByOrderLine AS (
    SELECT
        i.salesorder,
        i.itemid,
        i.inventtransid,

        SUM(
            CASE
                WHEN p.inventoryunit = i.salesunit
                    THEN i.qty
                ELSE i.qty * u1.factor
            END
        ) AS TotalInvoicedQty_inv

    FROM LH_CSF_D365_Insights.master.customer_invoice_line i

    LEFT JOIN LH_CSF_D365_Insights.master.products p
        ON p.itemnumber = i.itemid

    LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion u1
        ON u1.itemid = i.itemid
        AND u1.fromunit = i.salesunit
        AND u1.tounit = p.inventoryunit
 

    GROUP BY
        i.salesorder,
        i.itemid,
        i.inventtransid
),

/* 3. Backorders from Inventory Turnover source */
BackorderSales AS (
    SELECT
        fw.YearPeriodWeek,
        --ih.printmgmtsiteid AS Division,
        COALESCE(
            ih.printmgmtsiteid,
            NULLIF(TRIM(c.Region), ''),
            NULLIF(TRIM(c.Site), ''),
            'UNMAPPED'
        ) AS Division,
        h.custaccount AS [Customer Account],
        h.salesresponsible AS Salesperson,
        l.itemid AS Item,
        p.inventoryunit AS InventoryUnit,

        SUM(
            CASE
                WHEN
                    (
                        CASE
                            WHEN p.inventoryunit = l.salesunit
                                THEN l.salesqty
                            ELSE l.salesqty * u1.factor
                        END
                    ) - ISNULL(i.TotalInvoicedQty_inv, 0) > 0

                THEN
                    (
                        CASE
                            WHEN p.inventoryunit = l.salesunit
                                THEN l.salesqty
                            ELSE l.salesqty * u1.factor
                        END
                    ) - ISNULL(i.TotalInvoicedQty_inv, 0)

                ELSE 0
            END
        ) AS BackorderQty

    FROM LH_CSF_D365_Insights.master.sales_orders_line l

    INNER JOIN LH_CSF_D365_Insights.master.sales_orders_header h
        ON h.ordernumber = l.ordernumber
    LEFT JOIN LH_CSF_D365_Insights.master.customer_invoice_header ih
    ON ih.ordernumber=h.ordernumber
    
    LEFT JOIN Reporting.datamart.Customers c
        ON c.[Customer Account] = h.custaccount


    LEFT JOIN LH_CSF_D365_Insights.master.products p
        ON p.itemnumber = l.itemid

    LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion u1
        ON u1.itemid = l.itemid
        AND u1.fromunit = l.salesunit
        AND u1.tounit = p.inventoryunit

    LEFT JOIN InvoicedByOrderLine i
        ON i.salesorder = l.ordernumber
        AND i.itemid = l.itemid
        AND i.inventtransid = l.inventtransid

    LEFT JOIN InventTrans it ON it.[lotid] = l.[inventtransid]

    INNER JOIN FiscalWeek fw
        ON CAST(h.createddatetime AS date)
           BETWEEN fw.WEEKSTART AND fw.WEEKEND

    WHERE h.salestype = 'Sales order'
    AND ISNULL(it.IsClearance, 0)=0

    GROUP BY
        fw.YearPeriodWeek,
        COALESCE(
            ih.printmgmtsiteid,
            NULLIF(TRIM(c.Region), ''),
            NULLIF(TRIM(c.Site), ''),
            'UNMAPPED'
        ),
        h.custaccount,
        h.salesresponsible,
        l.itemid,
        p.inventoryunit
),

/* 4. Combine invoiced sales and backorders */
CombinedSales AS (
    SELECT
        YearPeriodWeek,
        Division,
        [Customer Account],
        Salesperson,
        Item,
        InventoryUnit,
        InvoiceQty,
        CAST(0 AS decimal(18,4)) AS BackorderQty
    FROM InvoiceSales

    UNION ALL

    SELECT
        YearPeriodWeek,
        Division,
        [Customer Account],
        Salesperson,
        Item,
        InventoryUnit,
        CAST(0 AS decimal(18,4)) AS InvoiceQty,
        BackorderQty
    FROM BackorderSales
),
/* 5. Keep original Sales History manager logic */
SalesHist AS (
    SELECT
        s.YearPeriodWeek,
        s.Division,
        s.[Customer Account],
        c.Banner,

        CASE
            WHEN s.Salesperson = 'Admin Thl'
                THEN 'Calvin Liu'
            WHEN t.[Sales Manager] IS NULL
                THEN mgr.Manager
            ELSE t.[Sales Manager]
        END AS [Sales Manager],

        s.Salesperson,
        s.Item,

        SUM(s.InvoiceQty) AS InvoiceQty,
        SUM(s.BackorderQty) AS BackorderQty,
        SUM(s.InvoiceQty + s.BackorderQty) AS [Qty Sold]

    FROM CombinedSales s

    LEFT JOIN Reporting.datamart.Customers c
        ON c.[Customer Account] = s.[Customer Account]

    LEFT JOIN (
        SELECT
            [Customer Account],
            Manager
        FROM Reporting.datamart.CustManagers
        WHERE Manager IN ('Eric Yuen', 'Hanieh Haghi')
    ) mgr
        ON mgr.[Customer Account] = s.[Customer Account]

    LEFT JOIN Reporting.datamart.SalesTeams t
        ON t.Salesperson <> 'Eunice Tsang'
        AND t.Salesperson = s.Salesperson

    GROUP BY
        s.YearPeriodWeek,
        s.Division,
        s.[Customer Account],
        c.Banner,
        s.Salesperson,
        s.Item,
        CASE
            WHEN s.Salesperson = 'Admin Thl'
                THEN 'Calvin Liu'
            WHEN t.[Sales Manager] IS NULL
                THEN mgr.Manager
            ELSE t.[Sales Manager]
        END
),

/* 6. Original Base grouping */
Base AS (
    SELECT
        s.YearPeriodWeek,
        s.[Customer Account],
        s.Banner,
        s.Division,

        CASE
            WHEN sm.Team = 'NA' THEN 'NA'
            ELSE CONCAT(sm.Division, '-', sm.Team)
        END AS Team,

        s.[Sales Manager],
        s.Item,

        SUM(s.InvoiceQty) AS InvoiceQty,
        SUM(s.BackorderQty) AS BackorderQty,
        SUM(s.[Qty Sold]) AS [Qty Sold]

    FROM SalesHist s

    LEFT JOIN Reporting.datamart.SalesManagers sm
        ON sm.[Sales Manager] = s.[Sales Manager]

    WHERE s.YearPeriodWeek
        BETWEEN '20260401' AND '20260604'

    GROUP BY
        s.YearPeriodWeek,
        s.[Customer Account],
        s.Banner,
        s.Division,
        s.[Sales Manager],
        s.Item,
        CASE
            WHEN sm.Team = 'NA' THEN 'NA'
            ELSE CONCAT(sm.Division, '-', sm.Team)
        END
),

/* 7. Item information */
abc AS (
    SELECT
        b.YearPeriodWeek,
        b.Division,
        b.[Sales Manager],
        b.Banner,
        b.Item,
        i.[Item Name] AS ItemInfo,
        b.InvoiceQty,
        b.BackorderQty,
        b.[Qty Sold] AS TotalDemandQty
    FROM Base b

    LEFT JOIN Reporting.datamart.Items i
        ON b.Item = i.Item
),

/* 8. Original weekly PIVOT 
SELECT
    Division,
    [Sales Manager],
    Banner,
    Item,
    ItemInfo,

    [20260401],
    [20260402],
    [20260403],
    [20260404],

    [20260501],
    [20260502],
    [20260503],
    [20260504],

    [20260601],
    [20260602],
    [20260603],
    [20260604]

FROM abc

PIVOT (
    SUM([Qty Sold])
    FOR YearPeriodWeek IN (
        [20260401],
        [20260402],
        [20260403],
        [20260404],
        [20260501],
        [20260502],
        [20260503],
        [20260504],
        [20260601],
        [20260602],
        [20260603],
        [20260604]
    )
) AS pvt

ORDER BY
    Division,
    [Sales Manager],
    Banner,
    Item;
*/

---8
/* 8. Pivot the three quantity measures */
FinalData AS (
    SELECT
        Division,
        [Sales Manager],
        Banner,
        Item,
        ItemInfo,

        -- April
        SUM(CASE WHEN YearPeriodWeek = '20260401'
            THEN InvoiceQty ELSE 0 END) AS [20260401_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260401'
            THEN BackorderQty ELSE 0 END) AS [20260401_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260401'
            THEN TotalDemandQty ELSE 0 END) AS [20260401_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260402'
            THEN InvoiceQty ELSE 0 END) AS [20260402_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260402'
            THEN BackorderQty ELSE 0 END) AS [20260402_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260402'
            THEN TotalDemandQty ELSE 0 END) AS [20260402_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260403'
            THEN InvoiceQty ELSE 0 END) AS [20260403_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260403'
            THEN BackorderQty ELSE 0 END) AS [20260403_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260403'
            THEN TotalDemandQty ELSE 0 END) AS [20260403_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260404'
            THEN InvoiceQty ELSE 0 END) AS [20260404_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260404'
            THEN BackorderQty ELSE 0 END) AS [20260404_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260404'
            THEN TotalDemandQty ELSE 0 END) AS [20260404_TotalDemandQty],

        -- May
        SUM(CASE WHEN YearPeriodWeek = '20260501'
            THEN InvoiceQty ELSE 0 END) AS [20260501_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260501'
            THEN BackorderQty ELSE 0 END) AS [20260501_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260501'
            THEN TotalDemandQty ELSE 0 END) AS [20260501_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260502'
            THEN InvoiceQty ELSE 0 END) AS [20260502_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260502'
            THEN BackorderQty ELSE 0 END) AS [20260502_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260502'
            THEN TotalDemandQty ELSE 0 END) AS [20260502_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260503'
            THEN InvoiceQty ELSE 0 END) AS [20260503_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260503'
            THEN BackorderQty ELSE 0 END) AS [20260503_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260503'
            THEN TotalDemandQty ELSE 0 END) AS [20260503_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260504'
            THEN InvoiceQty ELSE 0 END) AS [20260504_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260504'
            THEN BackorderQty ELSE 0 END) AS [20260504_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260504'
            THEN TotalDemandQty ELSE 0 END) AS [20260504_TotalDemandQty],

        -- June
        SUM(CASE WHEN YearPeriodWeek = '20260601'
            THEN InvoiceQty ELSE 0 END) AS [20260601_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260601'
            THEN BackorderQty ELSE 0 END) AS [20260601_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260601'
            THEN TotalDemandQty ELSE 0 END) AS [20260601_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260602'
            THEN InvoiceQty ELSE 0 END) AS [20260602_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260602'
            THEN BackorderQty ELSE 0 END) AS [20260602_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260602'
            THEN TotalDemandQty ELSE 0 END) AS [20260602_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260603'
            THEN InvoiceQty ELSE 0 END) AS [20260603_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260603'
            THEN BackorderQty ELSE 0 END) AS [20260603_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260603'
            THEN TotalDemandQty ELSE 0 END) AS [20260603_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260604'
            THEN InvoiceQty ELSE 0 END) AS [20260604_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260604'
            THEN BackorderQty ELSE 0 END) AS [20260604_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260604'
            THEN TotalDemandQty ELSE 0 END) AS [20260604_TotalDemandQty]

    FROM abc
    GROUP BY
        Division,
        [Sales Manager],
        Banner,
        Item,
        ItemInfo
)

SELECT *
FROM FinalData
ORDER BY
    Division,
    [Sales Manager],
    Banner,
    Item;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

WITH FiscalWeek AS (
    SELECT
        CAST(FYEAR AS varchar(4))
        + RIGHT('0' + CAST(FPERIOD AS varchar(2)), 2)
        + RIGHT('0' + CAST(PERIODWEEK AS varchar(2)), 2)
            AS YearPeriodWeek,
        WEEKSTART,
        WEEKEND
    FROM Reporting.snapshots.fiscalweek
),

/* 1. Inventory transaction lookup by lotid */
InventTrans AS (
    SELECT
        lotid,

        MAX(
            CASE
                WHEN inventlocationid IN ('B01C', 'T01C', 'C01C')
                    THEN 1
                ELSE 0
            END
        ) AS IsClearance,

        COUNT(DISTINCT NULLIF(TRIM(inventsiteid), ''))
            AS SiteCount,

        CASE
            WHEN COUNT(DISTINCT NULLIF(TRIM(inventsiteid), '')) = 1
                THEN MAX(NULLIF(TRIM(inventsiteid), ''))
            ELSE NULL
        END AS OrderLineSite

    FROM LH_CSF_D365_Insights.master.inventory_transactions

    WHERE [type] = 'Sales order'

    GROUP BY lotid
),

/* 2. Invoice site lookup: one row per sales order */
InvoiceSite AS (
    SELECT
        ordernumber,

        COUNT(DISTINCT NULLIF(TRIM(printmgmtsiteid), ''))
            AS DivisionCount,

        CASE
            WHEN COUNT(DISTINCT NULLIF(TRIM(printmgmtsiteid), '')) = 1
                THEN MAX(NULLIF(TRIM(printmgmtsiteid), ''))
            ELSE NULL
        END AS InvoiceDivision

    FROM LH_CSF_D365_Insights.master.customer_invoice_header

    GROUP BY ordernumber
),

/* 3. Invoice quantities in inventory units */
InvoiceSales AS (
    SELECT
        fw.YearPeriodWeek,

        COALESCE(
            NULLIF(TRIM(h.printmgmtsiteid), ''),
            NULLIF(TRIM(c.Region), ''),
            NULLIF(TRIM(c.Site), ''),
            'UNMAPPED'
        ) AS Division,

        h.custaccount AS [Customer Account],
        h.salesresponsible AS Salesperson,
        l.itemid AS Item,
        p.inventoryunit AS InventoryUnit,

        SUM(
            CASE
                WHEN p.inventoryunit = l.salesunit
                    THEN l.qty
                ELSE l.qty * u1.factor
            END
        ) AS InvoiceQty

    FROM LH_CSF_D365_Insights.master.customer_invoice_line l

    INNER JOIN LH_CSF_D365_Insights.master.customer_invoice_header h
        ON h.invoicenumber = l.invoicenumber

    LEFT JOIN Reporting.datamart.Customers c
        ON c.[Customer Account] = h.custaccount

    LEFT JOIN LH_CSF_D365_Insights.master.products p
        ON p.itemnumber = l.itemid

    LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion u1
        ON u1.itemid = l.itemid
        AND u1.fromunit = l.salesunit
        AND u1.tounit = p.inventoryunit

    LEFT JOIN InventTrans it
        ON it.lotid = l.inventtransid

    INNER JOIN FiscalWeek fw
        ON CAST(h.invoicedate AS date)
           BETWEEN fw.WEEKSTART AND fw.WEEKEND

    WHERE h.salestype IN ('Sales order', 'Returned order')
      AND ISNULL(it.IsClearance, 0) = 0

    GROUP BY
        fw.YearPeriodWeek,

        COALESCE(
            NULLIF(TRIM(h.printmgmtsiteid), ''),
            NULLIF(TRIM(c.Region), ''),
            NULLIF(TRIM(c.Site), ''),
            'UNMAPPED'
        ),

        h.custaccount,
        h.salesresponsible,
        l.itemid,
        p.inventoryunit
),

/* 4. Total invoiced quantity per order line */
InvoicedByOrderLine AS (
    SELECT
        i.salesorder,
        i.itemid,
        i.inventtransid,

        SUM(
            CASE
                WHEN p.inventoryunit = i.salesunit
                    THEN i.qty
                ELSE i.qty * u1.factor
            END
        ) AS TotalInvoicedQty_inv

    FROM LH_CSF_D365_Insights.master.customer_invoice_line i

    LEFT JOIN LH_CSF_D365_Insights.master.products p
        ON p.itemnumber = i.itemid

    LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion u1
        ON u1.itemid = i.itemid
        AND u1.fromunit = i.salesunit
        AND u1.tounit = p.inventoryunit

    GROUP BY
        i.salesorder,
        i.itemid,
        i.inventtransid
),

/* 5. Backorder quantity: one calculation per sales order line */
BackorderLines AS (
    SELECT
        fw.YearPeriodWeek,

        CASE
            WHEN ISNULL(it.SiteCount, 0) > 1
                THEN 'REVIEW'

            WHEN it.OrderLineSite IS NOT NULL
                THEN it.OrderLineSite

            WHEN ISNULL(ih.DivisionCount, 0) > 1
                THEN 'REVIEW'

            ELSE COALESCE(
                ih.InvoiceDivision,
                NULLIF(TRIM(c.Region), ''),
                NULLIF(TRIM(c.Site), ''),
                'UNMAPPED'
            )
        END AS Division,

        h.custaccount AS [Customer Account],
        h.salesresponsible AS Salesperson,
        l.itemid AS Item,
        p.inventoryunit AS InventoryUnit,

        CASE
            WHEN
                (
                    CASE
                        WHEN p.inventoryunit = l.salesunit
                            THEN l.salesqty
                        ELSE l.salesqty * u1.factor
                    END
                ) - ISNULL(i.TotalInvoicedQty_inv, 0) > 0

            THEN
                (
                    CASE
                        WHEN p.inventoryunit = l.salesunit
                            THEN l.salesqty
                        ELSE l.salesqty * u1.factor
                    END
                ) - ISNULL(i.TotalInvoicedQty_inv, 0)

            ELSE 0
        END AS BackorderQty

    FROM LH_CSF_D365_Insights.master.sales_orders_line l

    INNER JOIN LH_CSF_D365_Insights.master.sales_orders_header h
        ON h.ordernumber = l.ordernumber

    LEFT JOIN Reporting.datamart.Customers c
        ON c.[Customer Account] = h.custaccount

    LEFT JOIN LH_CSF_D365_Insights.master.products p
        ON p.itemnumber = l.itemid

    LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion u1
        ON u1.itemid = l.itemid
        AND u1.fromunit = l.salesunit
        AND u1.tounit = p.inventoryunit

    LEFT JOIN InvoicedByOrderLine i
        ON i.salesorder = l.ordernumber
        AND i.itemid = l.itemid
        AND i.inventtransid = l.inventtransid

    LEFT JOIN InventTrans it
        ON it.lotid = l.inventtransid

    LEFT JOIN InvoiceSite ih
        ON ih.ordernumber = h.ordernumber

    INNER JOIN FiscalWeek fw
        ON CAST(h.createddatetime AS date)
           BETWEEN fw.WEEKSTART AND fw.WEEKEND

    WHERE h.salestype = 'Sales order'
      AND ISNULL(it.IsClearance, 0) = 0
),

/* 6. Aggregate backorders */
BackorderSales AS (
    SELECT
        YearPeriodWeek,
        Division,
        [Customer Account],
        Salesperson,
        Item,
        InventoryUnit,

        SUM(BackorderQty) AS BackorderQty

    FROM BackorderLines

    WHERE BackorderQty > 0

    GROUP BY
        YearPeriodWeek,
        Division,
        [Customer Account],
        Salesperson,
        Item,
        InventoryUnit
),

/* 7. Combine invoice and backorder quantities */
CombinedSales AS (
    SELECT
        YearPeriodWeek,
        Division,
        [Customer Account],
        Salesperson,
        Item,
        InventoryUnit,
        InvoiceQty,
        CAST(0 AS decimal(18,4)) AS BackorderQty

    FROM InvoiceSales

    UNION ALL

    SELECT
        YearPeriodWeek,
        Division,
        [Customer Account],
        Salesperson,
        Item,
        InventoryUnit,
        CAST(0 AS decimal(18,4)) AS InvoiceQty,
        BackorderQty

    FROM BackorderSales
),

/* 8. Original Sales Manager mapping */
SalesHist AS (
    SELECT
        s.YearPeriodWeek,
        s.Division,
        s.[Customer Account],
        c.Banner,

        CASE
            WHEN s.Salesperson = 'Admin Thl'
                THEN 'Calvin Liu'

            WHEN t.[Sales Manager] IS NULL
                THEN mgr.Manager

            ELSE t.[Sales Manager]
        END AS [Sales Manager],

        s.Item,
        s.InventoryUnit,

        SUM(s.InvoiceQty) AS InvoiceQty,
        SUM(s.BackorderQty) AS BackorderQty,

        SUM(
            ISNULL(s.InvoiceQty, 0)
            + ISNULL(s.BackorderQty, 0)
        ) AS TotalDemandQty

    FROM CombinedSales s

    LEFT JOIN Reporting.datamart.Customers c
        ON c.[Customer Account] = s.[Customer Account]

    LEFT JOIN (
        SELECT
            [Customer Account],
            Manager
        FROM Reporting.datamart.CustManagers
        WHERE Manager IN ('Eric Yuen', 'Hanieh Haghi')
    ) mgr
        ON mgr.[Customer Account] = s.[Customer Account]

    LEFT JOIN Reporting.datamart.SalesTeams t
        ON t.Salesperson <> 'Eunice Tsang'
        AND t.Salesperson = s.Salesperson

    GROUP BY
        s.YearPeriodWeek,
        s.Division,
        s.[Customer Account],
        c.Banner,
        s.Item,
        s.InventoryUnit,

        CASE
            WHEN s.Salesperson = 'Admin Thl'
                THEN 'Calvin Liu'

            WHEN t.[Sales Manager] IS NULL
                THEN mgr.Manager

            ELSE t.[Sales Manager]
        END
),

/* 9. Original Base grouping */
Base AS (
    SELECT
        s.YearPeriodWeek,
        s.[Customer Account],
        s.Banner,
        s.Division,

        CASE
            WHEN sm.Team = 'NA'
                THEN 'NA'
            ELSE CONCAT(sm.Division, '-', sm.Team)
        END AS Team,

        s.[Sales Manager],
        s.Item,
        s.InventoryUnit,

        SUM(s.InvoiceQty) AS InvoiceQty,
        SUM(s.BackorderQty) AS BackorderQty,
        SUM(s.TotalDemandQty) AS TotalDemandQty

    FROM SalesHist s

    LEFT JOIN Reporting.datamart.SalesManagers sm
        ON sm.[Sales Manager] = s.[Sales Manager]

    WHERE s.YearPeriodWeek
        BETWEEN '20260401' AND '20260604'

    GROUP BY
        s.YearPeriodWeek,
        s.[Customer Account],
        s.Banner,
        s.Division,
        s.[Sales Manager],
        s.Item,
        s.InventoryUnit,

        CASE
            WHEN sm.Team = 'NA'
                THEN 'NA'
            ELSE CONCAT(sm.Division, '-', sm.Team)
        END
),

/* 10. Item information */
abc AS (
    SELECT
        b.YearPeriodWeek,
        b.Division,
        b.[Sales Manager],
        b.Banner,
        b.Item,
        i.[Item Name] AS ItemInfo,
        b.InventoryUnit,
        b.InvoiceQty,
        b.BackorderQty,
        b.TotalDemandQty

    FROM Base b

    LEFT JOIN Reporting.datamart.Items i
        ON b.Item = i.Item
),

/* 11. Final weekly quantities */
FinalData AS (
    SELECT
        Division,
        [Sales Manager],
        Banner,
        Item,
        ItemInfo,
        InventoryUnit,

        -- April
        SUM(CASE WHEN YearPeriodWeek = '20260401'
            THEN InvoiceQty ELSE 0 END) AS [20260401_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260401'
            THEN BackorderQty ELSE 0 END) AS [20260401_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260401'
            THEN TotalDemandQty ELSE 0 END) AS [20260401_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260402'
            THEN InvoiceQty ELSE 0 END) AS [20260402_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260402'
            THEN BackorderQty ELSE 0 END) AS [20260402_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260402'
            THEN TotalDemandQty ELSE 0 END) AS [20260402_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260403'
            THEN InvoiceQty ELSE 0 END) AS [20260403_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260403'
            THEN BackorderQty ELSE 0 END) AS [20260403_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260403'
            THEN TotalDemandQty ELSE 0 END) AS [20260403_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260404'
            THEN InvoiceQty ELSE 0 END) AS [20260404_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260404'
            THEN BackorderQty ELSE 0 END) AS [20260404_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260404'
            THEN TotalDemandQty ELSE 0 END) AS [20260404_TotalDemandQty],

        -- May
        SUM(CASE WHEN YearPeriodWeek = '20260501'
            THEN InvoiceQty ELSE 0 END) AS [20260501_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260501'
            THEN BackorderQty ELSE 0 END) AS [20260501_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260501'
            THEN TotalDemandQty ELSE 0 END) AS [20260501_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260502'
            THEN InvoiceQty ELSE 0 END) AS [20260502_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260502'
            THEN BackorderQty ELSE 0 END) AS [20260502_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260502'
            THEN TotalDemandQty ELSE 0 END) AS [20260502_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260503'
            THEN InvoiceQty ELSE 0 END) AS [20260503_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260503'
            THEN BackorderQty ELSE 0 END) AS [20260503_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260503'
            THEN TotalDemandQty ELSE 0 END) AS [20260503_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260504'
            THEN InvoiceQty ELSE 0 END) AS [20260504_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260504'
            THEN BackorderQty ELSE 0 END) AS [20260504_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260504'
            THEN TotalDemandQty ELSE 0 END) AS [20260504_TotalDemandQty],

        -- June
        SUM(CASE WHEN YearPeriodWeek = '20260601'
            THEN InvoiceQty ELSE 0 END) AS [20260601_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260601'
            THEN BackorderQty ELSE 0 END) AS [20260601_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260601'
            THEN TotalDemandQty ELSE 0 END) AS [20260601_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260602'
            THEN InvoiceQty ELSE 0 END) AS [20260602_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260602'
            THEN BackorderQty ELSE 0 END) AS [20260602_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260602'
            THEN TotalDemandQty ELSE 0 END) AS [20260602_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260603'
            THEN InvoiceQty ELSE 0 END) AS [20260603_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260603'
            THEN BackorderQty ELSE 0 END) AS [20260603_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260603'
            THEN TotalDemandQty ELSE 0 END) AS [20260603_TotalDemandQty],

        SUM(CASE WHEN YearPeriodWeek = '20260604'
            THEN InvoiceQty ELSE 0 END) AS [20260604_InvoiceQty],
        SUM(CASE WHEN YearPeriodWeek = '20260604'
            THEN BackorderQty ELSE 0 END) AS [20260604_BackorderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260604'
            THEN TotalDemandQty ELSE 0 END) AS [20260604_TotalDemandQty]

    FROM abc

    GROUP BY
        Division,
        [Sales Manager],
        Banner,
        Item,
        ItemInfo,
        InventoryUnit
)

SELECT *
FROM FinalData
ORDER BY
    Division,
    [Sales Manager],
    Banner,
    Item;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

WITH FiscalWeek AS (
    SELECT
        CAST(FYEAR AS varchar(4))
        + RIGHT('0' + CAST(FPERIOD AS varchar(2)), 2)
        + RIGHT('0' + CAST(PERIODWEEK AS varchar(2)), 2)
            AS YearPeriodWeek,
        WEEKSTART,
        WEEKEND
    FROM Reporting.snapshots.fiscalweek
),

/* 1. Identify clearance locations and order-line site */
InventTrans AS (
    SELECT
        lotid,

        MAX(
            CASE
                WHEN inventlocationid IN ('B01C', 'T01C', 'C01C')
                    THEN 1
                ELSE 0
            END
        ) AS IsClearance,

        COUNT(DISTINCT NULLIF(TRIM(inventsiteid), ''))
            AS SiteCount,

        CASE
            WHEN COUNT(DISTINCT NULLIF(TRIM(inventsiteid), '')) = 1
                THEN MAX(NULLIF(TRIM(inventsiteid), ''))
            ELSE NULL
        END AS OrderLineSite

    FROM LH_CSF_D365_Insights.master.inventory_transactions

    WHERE [type] = 'Sales order'

    GROUP BY lotid
),

/* 2. One invoice-site record per sales order */
InvoiceSite AS (
    SELECT
        ordernumber,

        COUNT(DISTINCT NULLIF(TRIM(printmgmtsiteid), ''))
            AS DivisionCount,

        CASE
            WHEN COUNT(DISTINCT NULLIF(TRIM(printmgmtsiteid), '')) = 1
                THEN MAX(NULLIF(TRIM(printmgmtsiteid), ''))
            ELSE NULL
        END AS InvoiceDivision

    FROM LH_CSF_D365_Insights.master.customer_invoice_header

    GROUP BY ordernumber
),

/* 3. Sales Order Qty in Inventory Units */
SalesOrderQty AS (
    SELECT
        fw.YearPeriodWeek,

        CASE
            WHEN ISNULL(it.SiteCount, 0) > 1
                THEN 'REVIEW'

            WHEN it.OrderLineSite IS NOT NULL
                THEN it.OrderLineSite

            WHEN ISNULL(ih.DivisionCount, 0) > 1
                THEN 'REVIEW'

            ELSE COALESCE(
                ih.InvoiceDivision,
                NULLIF(TRIM(c.Region), ''),
                NULLIF(TRIM(c.Site), ''),
                'UNMAPPED'
            )
        END AS Division,

        h.custaccount AS [Customer Account],
        h.salesresponsible AS Salesperson,
        l.itemid AS Item,
        p.inventoryunit AS InventoryUnit,

        SUM(
            CASE
                WHEN p.inventoryunit = l.salesunit
                    THEN l.salesqty
                ELSE l.salesqty * u1.factor
            END
        ) AS SalesOrderQty

    FROM LH_CSF_D365_Insights.master.sales_orders_line l

    INNER JOIN LH_CSF_D365_Insights.master.sales_orders_header h
        ON h.ordernumber = l.ordernumber

    LEFT JOIN Reporting.datamart.Customers c
        ON c.[Customer Account] = h.custaccount

    LEFT JOIN LH_CSF_D365_Insights.master.products p
        ON p.itemnumber = l.itemid

    LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion u1
        ON u1.itemid = l.itemid
        AND u1.fromunit = l.salesunit
        AND u1.tounit = p.inventoryunit

    LEFT JOIN InventTrans it
        ON it.lotid = l.inventtransid

    LEFT JOIN InvoiceSite ih
        ON ih.ordernumber = h.ordernumber

    INNER JOIN FiscalWeek fw
        ON CAST(h.createddatetime AS date)
           BETWEEN fw.WEEKSTART AND fw.WEEKEND

    WHERE h.salestype in ('Sales order','Returned Order')
      AND ISNULL(it.IsClearance, 0) = 0

    GROUP BY
        fw.YearPeriodWeek,

        CASE
            WHEN ISNULL(it.SiteCount, 0) > 1
                THEN 'REVIEW'

            WHEN it.OrderLineSite IS NOT NULL
                THEN it.OrderLineSite

            WHEN ISNULL(ih.DivisionCount, 0) > 1
                THEN 'REVIEW'

            ELSE COALESCE(
                ih.InvoiceDivision,
                NULLIF(TRIM(c.Region), ''),
                NULLIF(TRIM(c.Site), ''),
                'UNMAPPED'
            )
        END,

        h.custaccount,
        h.salesresponsible,
        l.itemid,
        p.inventoryunit
),

/* 4. Invoiced Qty in Inventory Units */
InvoiceQty AS (
    SELECT
        fw.YearPeriodWeek,

        COALESCE(
            NULLIF(TRIM(h.printmgmtsiteid), ''),
            NULLIF(TRIM(c.Region), ''),
            NULLIF(TRIM(c.Site), ''),
            'UNMAPPED'
        ) AS Division,

        h.custaccount AS [Customer Account],
        h.salesresponsible AS Salesperson,
        l.itemid AS Item,
        p.inventoryunit AS InventoryUnit,

        SUM(
            CASE
                WHEN p.inventoryunit = l.salesunit
                    THEN l.qty
                ELSE l.qty * u1.factor
            END
        ) AS InvoiceQty

    FROM LH_CSF_D365_Insights.master.customer_invoice_line l

    INNER JOIN LH_CSF_D365_Insights.master.customer_invoice_header h
        ON h.invoicenumber = l.invoicenumber

    LEFT JOIN Reporting.datamart.Customers c
        ON c.[Customer Account] = h.custaccount

    LEFT JOIN LH_CSF_D365_Insights.master.products p
        ON p.itemnumber = l.itemid

    LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion u1
        ON u1.itemid = l.itemid
        AND u1.fromunit = l.salesunit
        AND u1.tounit = p.inventoryunit

    LEFT JOIN InventTrans it
        ON it.lotid = l.inventtransid

    INNER JOIN FiscalWeek fw
        ON CAST(h.invoicedate AS date)
           BETWEEN fw.WEEKSTART AND fw.WEEKEND

    WHERE h.salestype IN ('Sales order', 'Returned order')
      AND ISNULL(it.IsClearance, 0) = 0

    GROUP BY
        fw.YearPeriodWeek,

        COALESCE(
            NULLIF(TRIM(h.printmgmtsiteid), ''),
            NULLIF(TRIM(c.Region), ''),
            NULLIF(TRIM(c.Site), ''),
            'UNMAPPED'
        ),

        h.custaccount,
        h.salesresponsible,
        l.itemid,
        p.inventoryunit
),

/* 5. Combine Sales Order Qty and Invoice Qty */
CombinedSales AS (
    SELECT
        YearPeriodWeek,
        Division,
        [Customer Account],
        Salesperson,
        Item,
        InventoryUnit,
        SalesOrderQty,
        CAST(0 AS decimal(18,4)) AS InvoiceQty

    FROM SalesOrderQty

    UNION ALL

    SELECT
        YearPeriodWeek,
        Division,
        [Customer Account],
        Salesperson,
        Item,
        InventoryUnit,
        CAST(0 AS decimal(18,4)) AS SalesOrderQty,
        InvoiceQty

    FROM InvoiceQty
),

/* 6. Preserve original Sales Manager mapping */
SalesHist AS (
    SELECT
        s.YearPeriodWeek,
        s.Division,
        s.[Customer Account],
        c.Banner,

        CASE
            WHEN s.Salesperson = 'Admin Thl'
                THEN 'Calvin Liu'

            WHEN t.[Sales Manager] IS NULL
                THEN mgr.Manager

            ELSE t.[Sales Manager]
        END AS [Sales Manager],

        s.Item,
        s.InventoryUnit,

        SUM(s.SalesOrderQty) AS SalesOrderQty,
        SUM(s.InvoiceQty) AS InvoiceQty

    FROM CombinedSales s

    LEFT JOIN Reporting.datamart.Customers c
        ON c.[Customer Account] = s.[Customer Account]

    LEFT JOIN (
        SELECT
            [Customer Account],
            Manager
        FROM Reporting.datamart.CustManagers
        WHERE Manager IN ('Eric Yuen', 'Hanieh Haghi')
    ) mgr
        ON mgr.[Customer Account] = s.[Customer Account]

    LEFT JOIN Reporting.datamart.SalesTeams t
        ON t.Salesperson <> 'Eunice Tsang'
        AND t.Salesperson = s.Salesperson

    GROUP BY
        s.YearPeriodWeek,
        s.Division,
        s.[Customer Account],
        c.Banner,
        s.Item,
        s.InventoryUnit,

        CASE
            WHEN s.Salesperson = 'Admin Thl'
                THEN 'Calvin Liu'

            WHEN t.[Sales Manager] IS NULL
                THEN mgr.Manager

            ELSE t.[Sales Manager]
        END
),

/* 7. Original Base grouping */
Base AS (
    SELECT
        s.YearPeriodWeek,
        s.[Customer Account],
        s.Banner,
        s.Division,

        CASE
            WHEN sm.Team = 'NA'
                THEN 'NA'
            ELSE CONCAT(sm.Division, '-', sm.Team)
        END AS Team,

        s.[Sales Manager],
        s.Item,
        s.InventoryUnit,

        SUM(s.SalesOrderQty) AS SalesOrderQty,
        SUM(s.InvoiceQty) AS InvoiceQty

    FROM SalesHist s

    LEFT JOIN Reporting.datamart.SalesManagers sm
        ON sm.[Sales Manager] = s.[Sales Manager]

    WHERE s.YearPeriodWeek
        BETWEEN '20260401' AND '20260604'

    GROUP BY
        s.YearPeriodWeek,
        s.[Customer Account],
        s.Banner,
        s.Division,
        s.[Sales Manager],
        s.Item,
        s.InventoryUnit,

        CASE
            WHEN sm.Team = 'NA'
                THEN 'NA'
            ELSE CONCAT(sm.Division, '-', sm.Team)
        END
),

/* 8. Item information */
abc AS (
    SELECT
        b.YearPeriodWeek,
        b.Division,
        b.[Sales Manager],
        b.Banner,
        b.Item,
        i.[Item Name] AS ItemInfo,
        b.InventoryUnit,
        b.SalesOrderQty,
        b.InvoiceQty

    FROM Base b

    LEFT JOIN Reporting.datamart.Items i
        ON b.Item = i.Item
),

/* 9. Final weekly report */
FinalData AS (
    SELECT
        Division,
        [Sales Manager],
        Banner,
        Item,
        ItemInfo,
        InventoryUnit,

        -- April
        SUM(CASE WHEN YearPeriodWeek = '20260401'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P4-W1-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260401'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P4-W1-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260402'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P4-W2-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260402'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P4-W2-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260403'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P4-W3-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260403'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P4-W3-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260404'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P4-W4-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260404'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P4-W4-QtyOnInvoice],

        -- May
        SUM(CASE WHEN YearPeriodWeek = '20260501'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P5-W1-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260501'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P5-W1-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260502'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P5-W2-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260502'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P5-W2-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260503'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P5-W3-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260503'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P5-W3-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260504'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P5-W4-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260504'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P5-W4-QtyOnInvoice],

        -- June
        SUM(CASE WHEN YearPeriodWeek = '20260601'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P6-W1-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260601'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P6-W1-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260602'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P6-W2-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260602'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P6-W2-InvoiceQty],

        SUM(CASE WHEN YearPeriodWeek = '20260603'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P6-W3-SalesOrderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260603'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P6-W3-InvoiceQty],

        SUM(CASE WHEN YearPeriodWeek = '20260604'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P6-W4-SalesOrderQty],
        SUM(CASE WHEN YearPeriodWeek = '20260604'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P6-W4-QtyOnInvoice]

    FROM abc

    GROUP BY
        Division,
        [Sales Manager],
        Banner,
        Item,
        ItemInfo,
        InventoryUnit
)

SELECT *
FROM FinalData

ORDER BY
    Division,
    [Sales Manager],
    Banner,
    Item;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## NA Manager

-- CELL ********************

WITH FiscalWeek AS (
    SELECT
        CAST(FYEAR AS varchar(4))
        + RIGHT('0' + CAST(FPERIOD AS varchar(2)), 2)
        + RIGHT('0' + CAST(PERIODWEEK AS varchar(2)), 2)
            AS YearPeriodWeek,
        WEEKSTART,
        WEEKEND
    FROM Reporting.snapshots.fiscalweek
),

/* 1. Identify clearance locations and order-line site */
InventTrans AS (
    SELECT
        lotid,

        MAX(
            CASE
                WHEN inventlocationid IN ('B01C', 'T01C', 'C01C')
                    THEN 1
                ELSE 0
            END
        ) AS IsClearance,

        COUNT(DISTINCT NULLIF(TRIM(inventsiteid), ''))
            AS SiteCount,

        CASE
            WHEN COUNT(DISTINCT NULLIF(TRIM(inventsiteid), '')) = 1
                THEN MAX(NULLIF(TRIM(inventsiteid), ''))
            ELSE NULL
        END AS OrderLineSite

    FROM LH_CSF_D365_Insights.master.inventory_transactions

    WHERE [type] = 'Sales order'

    GROUP BY lotid
),

/* 2. One invoice-site record per sales order */
InvoiceSite AS (
    SELECT
        ordernumber,

        COUNT(DISTINCT NULLIF(TRIM(printmgmtsiteid), ''))
            AS DivisionCount,

        CASE
            WHEN COUNT(DISTINCT NULLIF(TRIM(printmgmtsiteid), '')) = 1
                THEN MAX(NULLIF(TRIM(printmgmtsiteid), ''))
            ELSE NULL
        END AS InvoiceDivision

    FROM LH_CSF_D365_Insights.master.customer_invoice_header

    GROUP BY ordernumber
),

/* 3. Sales Order Qty in Inventory Units */
SalesOrderQty AS (
    SELECT
        fw.YearPeriodWeek,

        CASE
            WHEN ISNULL(it.SiteCount, 0) > 1
                THEN 'REVIEW'

            WHEN it.OrderLineSite IS NOT NULL
                THEN it.OrderLineSite

            WHEN ISNULL(ih.DivisionCount, 0) > 1
                THEN 'REVIEW'

            ELSE COALESCE(
                ih.InvoiceDivision,
                NULLIF(TRIM(c.Region), ''),
                NULLIF(TRIM(c.Site), ''),
                'UNMAPPED'
            )
        END AS Division,

        h.custaccount AS [Customer Account],
        h.salesresponsible AS Salesperson,
        l.itemid AS Item,
        p.inventoryunit AS InventoryUnit,

        SUM(
            CASE
                WHEN p.inventoryunit = l.salesunit
                    THEN l.salesqty
                ELSE l.salesqty * u1.factor
            END
        ) AS SalesOrderQty

    FROM LH_CSF_D365_Insights.master.sales_orders_line l

    INNER JOIN LH_CSF_D365_Insights.master.sales_orders_header h
        ON h.ordernumber = l.ordernumber

    LEFT JOIN Reporting.datamart.Customers c
        ON c.[Customer Account] = h.custaccount

    LEFT JOIN LH_CSF_D365_Insights.master.products p
        ON p.itemnumber = l.itemid

    LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion u1
        ON u1.itemid = l.itemid
        AND u1.fromunit = l.salesunit
        AND u1.tounit = p.inventoryunit

    LEFT JOIN InventTrans it
        ON it.lotid = l.inventtransid

    LEFT JOIN InvoiceSite ih
        ON ih.ordernumber = h.ordernumber

    INNER JOIN FiscalWeek fw
        ON CAST(h.createddatetime AS date)
           BETWEEN fw.WEEKSTART AND fw.WEEKEND

    WHERE h.salestype IN ('Sales order', 'Returned order')
      AND ISNULL(it.IsClearance, 0) = 0

    GROUP BY
        fw.YearPeriodWeek,

        CASE
            WHEN ISNULL(it.SiteCount, 0) > 1
                THEN 'REVIEW'

            WHEN it.OrderLineSite IS NOT NULL
                THEN it.OrderLineSite

            WHEN ISNULL(ih.DivisionCount, 0) > 1
                THEN 'REVIEW'

            ELSE COALESCE(
                ih.InvoiceDivision,
                NULLIF(TRIM(c.Region), ''),
                NULLIF(TRIM(c.Site), ''),
                'UNMAPPED'
            )
        END,

        h.custaccount,
        h.salesresponsible,
        l.itemid,
        p.inventoryunit
),

/* 4. Invoiced Qty in Inventory Units */
InvoiceQty AS (
    SELECT
        fw.YearPeriodWeek,

        COALESCE(
            NULLIF(TRIM(h.printmgmtsiteid), ''),
            NULLIF(TRIM(c.Region), ''),
            NULLIF(TRIM(c.Site), ''),
            'UNMAPPED'
        ) AS Division,

        h.custaccount AS [Customer Account],
        h.salesresponsible AS Salesperson,
        l.itemid AS Item,
        p.inventoryunit AS InventoryUnit,

        SUM(
            CASE
                WHEN p.inventoryunit = l.salesunit
                    THEN l.qty
                ELSE l.qty * u1.factor
            END
        ) AS InvoiceQty

    FROM LH_CSF_D365_Insights.master.customer_invoice_line l

    INNER JOIN LH_CSF_D365_Insights.master.customer_invoice_header h
        ON h.invoicenumber = l.invoicenumber

    LEFT JOIN Reporting.datamart.Customers c
        ON c.[Customer Account] = h.custaccount

    LEFT JOIN LH_CSF_D365_Insights.master.products p
        ON p.itemnumber = l.itemid

    LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion u1
        ON u1.itemid = l.itemid
        AND u1.fromunit = l.salesunit
        AND u1.tounit = p.inventoryunit

    LEFT JOIN InventTrans it
        ON it.lotid = l.inventtransid

    INNER JOIN FiscalWeek fw
        ON CAST(h.invoicedate AS date)
           BETWEEN fw.WEEKSTART AND fw.WEEKEND

    WHERE h.salestype IN ('Sales order', 'Returned order')
      AND ISNULL(it.IsClearance, 0) = 0

    GROUP BY
        fw.YearPeriodWeek,

        COALESCE(
            NULLIF(TRIM(h.printmgmtsiteid), ''),
            NULLIF(TRIM(c.Region), ''),
            NULLIF(TRIM(c.Site), ''),
            'UNMAPPED'
        ),

        h.custaccount,
        h.salesresponsible,
        l.itemid,
        p.inventoryunit
),

/* 5. Combine Sales Order Qty and Invoice Qty */
CombinedSales AS (
    SELECT
        YearPeriodWeek,
        Division,
        [Customer Account],
        Salesperson,
        Item,
        InventoryUnit,
        SalesOrderQty,
        CAST(0 AS decimal(18,4)) AS InvoiceQty
    FROM SalesOrderQty

    UNION ALL

    SELECT
        YearPeriodWeek,
        Division,
        [Customer Account],
        Salesperson,
        Item,
        InventoryUnit,
        CAST(0 AS decimal(18,4)) AS SalesOrderQty,
        InvoiceQty
    FROM InvoiceQty
),

/* 6. Preserve Salesperson-level reporting */
SalesHist AS (
    SELECT
        s.YearPeriodWeek,
        s.Division,
        s.[Customer Account],
        c.Banner,
        s.Salesperson,
        s.Item,
        s.InventoryUnit,

        SUM(s.SalesOrderQty) AS SalesOrderQty,
        SUM(s.InvoiceQty) AS InvoiceQty

    FROM CombinedSales s

    LEFT JOIN Reporting.datamart.Customers c
        ON c.[Customer Account] = s.[Customer Account]

    GROUP BY
        s.YearPeriodWeek,
        s.Division,
        s.[Customer Account],
        c.Banner,
        s.Salesperson,
        s.Item,
        s.InventoryUnit
),

/* 7. Original Base grouping */
Base AS (
    SELECT
        s.YearPeriodWeek,
        s.[Customer Account],
        s.Banner,
        s.Division,
        s.Salesperson,
        s.Item,
        s.InventoryUnit,

        SUM(s.SalesOrderQty) AS SalesOrderQty,
        SUM(s.InvoiceQty) AS InvoiceQty

    FROM SalesHist s

    WHERE s.YearPeriodWeek
    BETWEEN '20260401' AND '20260604'

    GROUP BY
        s.YearPeriodWeek,
        s.[Customer Account],
        s.Banner,
        s.Division,
        s.Salesperson,
        s.Item,
        s.InventoryUnit
),

/* 8. Item information */
abc AS (
    SELECT
        b.YearPeriodWeek,
        b.Division,
        b.Salesperson,
        b.Banner,
        b.Item,
        i.[Item Name] AS ItemInfo,
        b.InventoryUnit,
        b.SalesOrderQty,
        b.InvoiceQty

    FROM Base b

    LEFT JOIN Reporting.datamart.Items i
        ON b.Item = i.Item
),


/* 9. Final weekly report: Q2 2026 */
FinalData AS (
    SELECT
        Division,
        Salesperson,
        Banner,
        Item,
        ItemInfo,
        InventoryUnit,
        
        -- Period 4
        SUM(CASE WHEN YearPeriodWeek = '20260401'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P4-W1-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260401'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P4-W1-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260402'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P4-W2-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260402'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P4-W2-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260403'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P4-W3-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260403'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P4-W3-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260404'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P4-W4-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260404'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P4-W4-QtyOnInvoice],

        -- Period 5
        SUM(CASE WHEN YearPeriodWeek = '20260501'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P5-W1-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260501'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P5-W1-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260502'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P5-W2-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260502'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P5-W2-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260503'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P5-W3-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260503'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P5-W3-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260504'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P5-W4-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260504'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P5-W4-QtyOnInvoice],

        -- Period 6
        SUM(CASE WHEN YearPeriodWeek = '20260601'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P6-W1-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260601'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P6-W1-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260602'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P6-W2-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260602'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P6-W2-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260603'
            THEN SalesOrderQty ELSE 0 END) AS [Q2-P6-W3-QtyOnSalesOrder],
        SUM(CASE WHEN YearPeriodWeek = '20260603'
            THEN InvoiceQty ELSE 0 END) AS [Q2-P6-W3-QtyOnInvoice],

        SUM(CASE WHEN YearPeriodWeek = '20260604'
            THEN SalesOrderQty ELSE 0 END)
            AS [Q2-P6-W4-QtyOnSalesOrder],

        SUM(CASE WHEN YearPeriodWeek = '20260604'
            THEN InvoiceQty ELSE 0 END)
            AS [Q2-P6-W4-QtyOnInvoice]

    FROM abc

    GROUP BY
        Division,
        Salesperson,
        Banner,
        Item,
        ItemInfo,
        InventoryUnit
)

SELECT *
FROM FinalData

ORDER BY
    Division,
    Banner,
    Salesperson,
    Item;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
