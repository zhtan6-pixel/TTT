-- Fabric notebook source

-- METADATA ********************

-- META {
-- META   "kernel_info": {
-- META     "name": "sqldatawarehouse"
-- META   },
-- META   "dependencies": {
-- META     "lakehouse": {
-- META       "default_lakehouse": "29b8ff37-9540-4e15-ab51-ee7e8c34620b",
-- META       "default_lakehouse_name": "LH_CSF_D365_Insights",
-- META       "default_lakehouse_workspace_id": "40954703-5d4a-4ba0-a4b5-284c8857d90f",
-- META       "known_lakehouses": [
-- META         {
-- META           "id": "29b8ff37-9540-4e15-ab51-ee7e8c34620b"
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

TRUNCATE TABLE Reporting.master.SalesQuotation;

INSERT INTO Reporting.master.SalesQuotation

select 
    'CATEGORY' = coalesce(p.itemgroupname, ''),    
    'ITEM NUM' = p.itemnumber,
    'ITEM DESCRIPTION' = p.[name],
    
    'SHELF LIFE' = p.shelflife,
    'COUNTRY OF ORIGIN' = coalesce(p.origcountryid, ''),
    'CASE BARCODE' = coalesce(upc1.upc, ''),
    'RETAIL BARCODE' = coalesce(upc2.upc, ''),
    
    'MASTERCASEUNIT' = coalesce(p.mastercaseunit, ''),
    'SIZE' = coalesce(substring(p.mastercaseunit, 1, len(p.mastercaseunit) - CHARINDEX('X', REVERSE(UPPER(p.mastercaseunit)))-1), ''),
    'PACK' = coalesce(substring(p.mastercaseunit, len(p.mastercaseunit) - CHARINDEX('X', REVERSE(UPPER(p.mastercaseunit))) + 2, len(p.mastercaseunit)), ''),
    'THL Case Cost' = cast(coalesce(c.maxCOGS, 0) as decimal(10,2))
from [LH_CSF_D365_Insights].[master].[products] p
left join (select itemid, upc from [LH_CSF_D365_Insights].[master].[products_upc] where unit = 'CS') upc1  on p.itemnumber = upc1.itemid
left join (select itemid, upc from [LH_CSF_D365_Insights].[master].[products_upc] where unit = 'EA') upc2 on p.itemnumber = upc2.itemid
left join (
    select [ItemNo], [FiscalPeriodOrder], maxCOGS = max([UnitPrice_pur])
    FROM [Reporting].[master].[ItemSearchReportSales]
    where [FiscalPeriodOrder] = (select mth = fiscalyear*100+fiscalmonth from [LH_CSF_D365_Insights].[master].[fiscal_period] where getdate() between startdate and enddate)
    group by [ItemNo], [FiscalPeriodOrder] 
) c 
    on p.itemnumber = c.[ItemNo]
order by p.itemnumber;


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************

--drop table if exists Reporting.master.SalesQuotation
TRUNCATE TABLE Reporting.master.SalesQuotation;

with products as (
    select 
        'CATEGORY' = coalesce(p.itemgroupname, ''),    
        'ITEM NUM' = p.itemnumber,
        'ITEM DESCRIPTION' = p.[name],
    
        'SHELF LIFE' = p.shelflife,
        'COUNTRY OF ORIGIN' = coalesce(p.origcountryid, ''),
        'CASE BARCODE' = coalesce(upc1.upc, ''),
        'RETAIL BARCODE' = coalesce(upc2.upc, ''),
    
        'MASTERCASEUNIT' = coalesce(p.mastercaseunit, ''),
        'SIZE' = coalesce(substring(p.mastercaseunit, 1, len(p.mastercaseunit) - CHARINDEX('X', REVERSE(UPPER(p.mastercaseunit)))-1), ''),
        'PACK' = coalesce(substring(p.mastercaseunit, len(p.mastercaseunit) - CHARINDEX('X', REVERSE(UPPER(p.mastercaseunit))) + 2, len(p.mastercaseunit)), '')
    from [LH_CSF_D365_Insights].[master].[products] p
    left join (select itemid, upc from [LH_CSF_D365_Insights].[master].[products_upc] where unit = 'CS') upc1  on p.itemnumber = upc1.itemid
    left join (select itemid, upc from [LH_CSF_D365_Insights].[master].[products_upc] where unit = 'EA') upc2 on p.itemnumber = upc2.itemid
)
, p_avg as (
    select Site, ItemNo,FiscalPeriod,  AvgCOGS = coalesce(avg(UnitCost_pur) , 0)
    from master.ItemSearchReportSales
    where PurUnit = 'CS'
    and FiscalPeriod = (select p = cast(fiscalyear as varchar(4))+'-'+cast(fiscalmonth as varchar(2)) from [LH_CSF_D365_Insights].[master].[fiscal_period] where getdate() between startdate and enddate)
    group by Site, FiscalPeriod, ItemNo
    
)
, report as (
    select Site = 'BC', products.CATEGORY,	products.[ITEM NUM],	products.[ITEM DESCRIPTION],	products.[SHELF LIFE],	products.[COUNTRY OF ORIGIN],	
        products.[CASE BARCODE],	products.[RETAIL BARCODE],	products.MASTERCASEUNIT,	products.SIZE,	products.PACK, AvgCOGS = coalesce(bc.AvgCOGS, 0)
    from products
    left join (select * from p_avg where Site = 'BC') bc
        on products.[ITEM NUM] = bc.ItemNo
    UNION
    select Site = 'ON', products.CATEGORY,	products.[ITEM NUM],	products.[ITEM DESCRIPTION],	products.[SHELF LIFE],	products.[COUNTRY OF ORIGIN],	
        products.[CASE BARCODE],	products.[RETAIL BARCODE],	products.MASTERCASEUNIT,	products.SIZE,	products.PACK, AvgCOGS = coalesce(bc.AvgCOGS, 0)
    from products
    left join (select * from p_avg where Site = 'ON') bc
        on products.[ITEM NUM] = bc.ItemNo
    UNION
    select Site = 'AB', products.CATEGORY,	products.[ITEM NUM],	products.[ITEM DESCRIPTION],	products.[SHELF LIFE],	products.[COUNTRY OF ORIGIN],	
        products.[CASE BARCODE],	products.[RETAIL BARCODE],	products.MASTERCASEUNIT,	products.SIZE,	products.PACK, AvgCOGS = coalesce(bc.AvgCOGS, 0)
    from products
    left join (select * from p_avg where Site = 'AB') bc
        on products.[ITEM NUM] = bc.ItemNo
)
INSERT INTO Reporting.master.SalesQuotation ( Site, CATEGORY, [ITEM NUM], [ITEM DESCRIPTION], [SHELF LIFE], [COUNTRY OF ORIGIN], [CASE BARCODE], [RETAIL BARCODE], MASTERCASEUNIT, SIZE, PACK, [THL Case Cost])
select Site, CATEGORY, [ITEM NUM], [ITEM DESCRIPTION], [SHELF LIFE], [COUNTRY OF ORIGIN], [CASE BARCODE], [RETAIL BARCODE], MASTERCASEUNIT, SIZE, PACK, 'THL Case Cost' = AvgCOGS
--into Reporting.master.SalesQuotation
from report
order by Site, [ITEM NUM]



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
