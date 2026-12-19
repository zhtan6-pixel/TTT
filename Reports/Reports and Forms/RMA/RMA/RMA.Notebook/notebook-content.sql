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

IF EXISTS (
    SELECT 1
    FROM Reporting.sys.tables t
    JOIN Reporting.sys.schemas s ON s.schema_id = t.schema_id
    WHERE t.name = 'RMA'
        AND s.name = 'master'
)
TRUNCATE TABLE Reporting.master.RMA;
--DROP TABLE Reporting.master.RMA;

insert into Reporting.master.RMA
SELECT
    rh.rmanumber,
    return_order = rh.ordernumber,
    rl.itemid, 
    rl.itemname,        
    origin_SalesOrder = ol.ordernumber,
    rh.custaccount, 	
    cust_name = rh.salesname, 
    rh.[createddatetime],        
    rh.returnreasoncodeid, 
    rh.salesresponsible,
    dlh.InvoiceNumber,
               
    driver = dlh.AssignTo,
    pickerid = p.USERID, 
    picker = p.PICKER

    , 'period' = cast(f.fiscalyear as varchar(4)) + '-' + iif( f.fiscalmonth > 9 , cast(f.fiscalmonth as varchar(2)), '0'+ cast(f.fiscalmonth as varchar(1)))
-- into Reporting.master.RMA
from LH_CSF_D365_Insights.master.sales_orders_header rh
join LH_CSF_D365_Insights.master.sales_orders_line rl
    ON  rl.ordernumber = rh.ordernumber        
left join LH_CSF_D365_Insights.master.sales_orders_line  ol
    ON  ol.inventtransid = rl.inventtransidreturn        
left join LH_CSF_D365_Insights.wms.RouteDetrackDLH dlh
    on ol.ordernumber = dlh.OrderNumber
left join LH_CSF_D365_Insights.wms.RouteDetrackDLD dld
    on dlh.Id = dld.DLHId and rl.itemid = dld.ItemId        
left join LH_CSF_D365_Insights.wms.PICKORDR p
    on ol.ordernumber = p.PACKSLIP
left join LH_CSF_D365_Insights.[master].[fiscal_period] f
    on rh.[createddatetime] between f.startdate and f.enddate
where rh.salestype = 'Returned order'
order by rh.rmanumber, rl.itemid

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
