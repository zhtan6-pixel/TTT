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

--DROP TABLE IF EXISTS Reporting.master.ItemSalesReportbyTeam;

TRUNCATE TABLE Reporting.master.ItemSalesReportbyTeam;

DECLARE @CurrentFiscalYear INT;

SET @CurrentFiscalYear = (
    SELECT fc.fiscalyear
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -0, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

INSERT INTO Reporting.master.ItemSalesReportbyTeam(
	Site,FiscalYear,FiscalPeriod,FiscalPeriodOrder,
	Planner,Vendor,ItemNo,Item,Searchname,SageItemNo,SalesOrder,InvoiceDate,InvoiceNum,PurUnit,Qty_pur,QtyBO_pur,
	[Group],Market,Types,Banner,Team,TeamOrder


)
SELECT s.Site,s.FiscalYear,s.FiscalPeriod,s.FiscalPeriodOrder,
ISNULL(v.planner,'VACANT') AS Planner,
CONCAT(v.vendnumber,' - ',v.vendname) AS Vendor,
s.ItemNo,s.Item,
CONCAT(s.ItemNo,' - ',p.name,' (',p.searchname,')') AS Searchname,
p.searchname AS SageItemNo,
s.SalesOrder,s.InvoiceDate,s.InvoiceNum,s.PurUnit,s.Qty_pur,s.QtyBO_pur,
s.[Group],
s.Market,
s.Types,
s.Banner,
CASE WHEN s.Banner IN ('WALMART','LOBLAW','GFS') THEN CONCAT('National - ',s.Banner)
	WHEN s.Banner IN ('SYSCO','GOODFOOD','SOJA','PARKLAND','FANTUAN') THEN 'National - Others'
	WHEN s.Types='Food Service' THEN 'Food Service'
	WHEN s.Types='Seafood' THEN s.Market
	WHEN s.Banner IN ('TNT') THEN 'Asian - TNT'
	WHEN s.Market='Asian' THEN 'Asian'
	WHEN s.Market='Mainstream' THEN 'Mainstream'
	ELSE s.Market END AS Team,
CASE WHEN s.Banner IN ('LOBLAW') THEN 1
	WHEN s.Banner IN ('WALMART') THEN 2
	WHEN s.Banner IN ('GFS') THEN 3
	WHEN s.Banner IN ('SYSCO','GOODFOOD','SOJA','PARKLAND','FANTUAN') THEN 4
	WHEN s.Types='Food Service' THEN 8
	WHEN s.Types='Seafood' AND s.Market='Mainstream' THEN 5
	WHEN s.Types='Seafood' AND s.Market='Asian' THEN 7
	WHEN s.Banner IN ('TNT') THEN 6
	WHEN s.Market='Asian' THEN 7
	WHEN s.Market='Mainstream' THEN 5
	ELSE NULL END AS TeamOrder
--INTO Reporting.master.ItemSalesReportbyTeam
FROM Reporting.master.ItemSearchReportSalesTmp s
LEFT JOIN master.products p On p.itemnumber=s.ItemNo
LEFT JOIN master.vendors v ON v.vendnumber=p.primaryvendorid
--WHERE FiscalYear>=@CurrentFiscalYear-10

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
