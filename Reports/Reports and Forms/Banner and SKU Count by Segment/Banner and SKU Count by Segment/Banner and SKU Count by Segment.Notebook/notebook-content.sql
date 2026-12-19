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

-- CELL ********************

DECLARE @CurrentPeriod INT =
(	
	SELECT fiscalyear*100+fiscalmonth
	FROM master.fiscal_period
	WHERE startdate<=CAST(DATEADD(day,-3,GETDATE()) AS DATE) AND enddate>=CAST(DATEADD(day,-3,GETDATE()) AS DATE)
)


--DROP TABLE IF EXISTS Reporting.master.BannerAndSKUCountBySegment;
DELETE FROM Reporting.master.BannerAndSKUCountBySegment WHERE FiscalOrder>=@CurrentPeriod;

WITH SalesData AS(

	SELECT h.invoicedate,f.fiscalyear,f.fiscalmonth,f.fiscalyear*100+f.fiscalmonth AS fiscalorder,l.itemid,fd.banner,
	CASE WHEN c.lineofbusinessid='LB035' OR fd.industry IN ('Staff','Nonprofit') OR c.employeeresponsible like 'staffsales%' OR c.employeeresponsible='Admin THL'
		THEN '4-Others'
		WHEN fd.types='Food Service' or c.subsegment='T&T-SUSHI' THEN '3-Food Service'
		WHEN c.segmentid='LOBLAW' THEN '1-LCL Group' 
		ELSE '2-Retail Others' END AS segment,
		c.accountnum,
		c.custname
	FROm master.customer_invoice_line l
	INNER JOIN master.customer_invoice_header h ON l.invoicenumber=h.invoicenumber
	LEFT JOIN master.customers c ON c.accountnum=h.custaccount
	LEFT JOIN master.financial_dimension fd On fd.dimensionid=c.defaultdimension
	LEFT JOIN master.fiscal_period f ON f.startdate<=h.invoicedate AND f.enddate>=h.invoicedate
	WHERE l.itemid is not null
)

INSERT INTO Reporting.master.BannerAndSKUCountBySegment

SELECT fiscalyear AS FiscalYear,
CONCAT(fiscalyear,'-',RIGHT(CONCAT('0',fiscalmonth),2)) AS FiscalPeriod,
fiscalorder AS FiscalOrder,
maxinvdate AS DateAsOf,
[Values],
[1-LCL Group],
[2-Retail Others],
[3-Food Service],
[Total]
--INTO Reporting.master.BannerAndSKUCountBySegment
FROM (
	SELECT 'SKU Count' AS [Values],fiscalyear,fiscalmonth,fiscalorder,
	MAX(invoicedate) AS maxinvdate,
	count(distinct CASE WHEN segment like '1%' THEN  itemid ELSE NULL END) AS [1-LCL Group],
	count(distinct CASE WHEN segment like '2%' THEN  itemid ELSE NULL END) AS [2-Retail Others],
	count(distinct CASE WHEN segment like '3%' THEN  itemid ELSE NULL END) AS [3-Food Service],
	count(distinct CASE WHEN segment not like '4%' THEN  itemid ELSE NULL END) AS [Total]
	FROM SalesData
	group by fiscalyear,fiscalmonth,fiscalorder


	UNION ALL

	SELECT 'Banner Count' AS [Values],fiscalyear,fiscalmonth,fiscalorder,
	MAX(invoicedate) AS maxinvdate,
	count(distinct CASE WHEN segment like '1%' THEN  banner ELSE NULL END) AS [1-LCL Group],
	count(distinct CASE WHEN segment like '2%' THEN banner ELSE NULL END) AS [2-Retail Others],
	count(distinct CASE WHEN segment like '3%' THEN banner ELSE NULL END) AS [3-Food Service],
	count(distinct CASE WHEN segment not like '4%' THEN  banner ELSE NULL END) AS [Total]
	FROM SalesData
	group by fiscalyear,fiscalmonth,fiscalorder

	
	UNION ALL

	SELECT 'Customer Count' AS [Values],fiscalyear,fiscalmonth,fiscalorder,
	MAX(invoicedate) AS maxinvdate,
	count(distinct CASE WHEN segment like '1%' THEN  accountnum ELSE NULL END) AS [1-LCL Group],
	count(distinct CASE WHEN segment like '2%' THEN accountnum ELSE NULL END) AS [2-Retail Others],
	count(distinct CASE WHEN segment like '3%' THEN accountnum ELSE NULL END) AS [3-Food Service],
	count(distinct CASE WHEN segment not like '4%' THEN  accountnum ELSE NULL END) AS [Total]
	FROM SalesData
	group by fiscalyear,fiscalmonth,fiscalorder

) AS t
WHERE fiscalorder>=@CurrentPeriod
ORDER BY [Values],fiscalorder




-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
