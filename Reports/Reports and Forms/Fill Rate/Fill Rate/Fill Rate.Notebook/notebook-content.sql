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
-- META         }
-- META       ]
-- META     }
-- META   }
-- META }

-- CELL ********************

-- Welcome to your new notebook
-- Type here in the cell editor to add code!


drop table if exists Reporting.master.FillRate

select 
--top 100
	sol.ordernumber, linenum_so = sol.linenum, itemid_so = sol.itemid, salesstatus_so = soh.salesstatus, salesunit_so = sol.salesunit, 
	qty_so = sol.salesqty, amt_so = sol.netamount,	sol.cwqty, 


	cih.invoicenumber, linenum_inv = cil.linenum, itemid_inv = cil.itemid, salestype_inv = cih.salestype, salesunit_inv = cil.salesunit,
	qty_inv = cil.qty, amt_inv = cil.lineamount, 
	
	item_desc = coalesce(p.productdescription, 'N/A'), cwunit = coalesce(sol.cwunit, 'N/A'),
	category = p.itemgroupname, p.brand,
	
	cil.invoicedate,
	customer_name = c.custname, customer_number = c.accountnum, 
	vendor_name = coalesce(v.vendname, 'N/A'), vendor_number = coalesce(v.vendnumber, 'N/A'), 
	planner = coalesce(v.planner, 'N/A'), planner_id = coalesce(v.plannerid, 'N/A'), 
	
	sales_rep = soh.salesresponsible, 
	sales_manager = coalesce(CASE WHEN w.title='Sales Manager' THEN c.employeeresponsible ELSE w.salesmanager END, 'N/A'),
		
	CASE WHEN c.custname like '%- A' OR c.custname like '%- B' OR cih.custaccount='C003798' THEN 'AB' ELSE cih.printmgmtsiteid END AS [Site],
	fw.fiscalyear,	fw.quarter,	fw.fiscalmonth,	fw.fiscalweek,	fw.week
into Reporting.master.FillRate
from [LH_CSF_D365_Insights].[master].[sales_orders_header] soh 
join [LH_CSF_D365_Insights].[master].[sales_orders_line] sol on soh.ordernumber = sol.ordernumber 
left join [LH_CSF_D365_Insights].[master].[customer_invoice_header] cih on soh.ordernumber = cih.ordernumber 
left join [LH_CSF_D365_Insights].[master].[customer_invoice_line] cil on cih.invoicenumber = cil.invoicenumber and cil.linenum = sol.linenum and cil.itemid = sol.itemid
left join Reporting.[master].[FiscalWeek] fw on cih.invoicedate >= fw.startdate and cih.invoicedate <= fw.enddate
	left join [LH_CSF_D365_Insights].[master].products p on sol.itemid = p.itemnumber
	left join [LH_CSF_D365_Insights].[master].customers c on cih.custaccount  = c.accountnum
	
	left join [LH_CSF_D365_Insights].[master].vendors v on p.primaryvendorid = v.vendnumber -- use primary vendor for now; need to check 
	left join [LH_CSF_D365_Insights].master.workers w ON w.personnelnumber=c.emprespnumber 
	--	left join [LH_CSF_D365_Insights].[master].[products_unit_conversion] puc on cil.itemid = puc.itemid and cil.salesunit = puc.fromunit
where soh.salesstatus = 'Invoiced' and sol.salesstatus = 'Invoiced'
and cih.invoicedate between '20260101' and '20260530'
--and cil.qty > sol.salesqty
--and soh.ordernumber = 'SO00020584'-- and sol.linenum = 24
--order by cih.invoicenumber, cil.linenum


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
