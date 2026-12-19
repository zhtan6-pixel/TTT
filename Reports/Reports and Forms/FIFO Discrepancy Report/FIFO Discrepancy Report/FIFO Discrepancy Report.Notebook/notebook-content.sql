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

--DROP TABLE IF EXISTS Reporting.master.FIFODiscrepancyReport;
DELETE FROM Reporting.master.FIFODiscrepancyReport;
INSERT INTO Reporting.master.FIFODiscrepancyReport (

    Site,Warehouse,ItemNo,ItemName,ItemSearchName,Planner,Customer,OrderNum,YearPhysical,MonthPhysical,DatePhysical,PhysicalVoucher,TimePicked,
    Qty_inv,Unit_inv,Qty_pur,Unit_pur,BatchNum,ExpiryDate,
    NextOrderNum,NextBatch,NextBatchExpiryDate,NextTimePicked,Pick

)
SELECT * 
--INTO Reporting.master.FIFODiscrepancyReport
FROM (
	SELECT t.inventsiteid AS Site,
	t.inventlocationid AS Warehouse,
	t.itemid AS ItemNo,
	p.name AS ItemName,
	CONCAT(t.itemid,' - ',p.name,' (',p.searchname,')') AS ItemSearchName,
    ISNULL(vn.planner,'VACANT') AS Planner,
	CONCAT(h.custaccount,' - ',c.custname) AS Customer,
	t.referenceid AS OrderNum,
    DATEPART(year,t.datephysical) AS YearPhysical,
    CAST(FORMAT(t.datephysical,'yyyy-MM') AS VARCHAR(10)) AS MonthPhysical,
	t.datephysical AS DatePhysical,
	t.voucherphysical AS PhysicalVoucher,
	v.createddatetime AS TimePicked,
	t.qty*-1 AS Qty_inv,
	p.inventoryunit AS Unit_inv,
	t.qty/ISNULL(u.factor,1)*-1 AS Qty_pur,
	p.purchaseunit AS Unit_pur,
	t.batchid AS BatchNum,
	CAST(t.expdate AS DATE) AS ExpiryDate,
	LAG(t.referenceid)OVER(PARTITION BY t.inventsiteid,t.inventlocationid,t.itemid ORDER BY v.createddatetime DESC,t.expdate DESC) AS NextOrderNum,
	LAG(t.batchid)OVER(PARTITION BY t.inventsiteid,t.inventlocationid,t.itemid ORDER BY v.createddatetime DESC,t.expdate dESC) AS NextBatch,
	LAG(CAST(t.expdate AS DATE))OVER(PARTITION BY t.inventsiteid,t.inventlocationid,t.itemid ORDER BY v.createddatetime DESC,t.expdate DESC) AS NextBatchExpiryDate,
	LAG(v.createddatetime)OVER(PARTITION BY t.inventsiteid,t.inventlocationid,t.itemid ORDER BY v.createddatetime DESC,t.expdate DESC) AS NextTimePicked,
    DATEDIFF(month,t.datephysical,GETDATE())+1 AS Pick
	FROM master.inventory_transactions t
	LEFT JOIN master.products p ON p.itemnumber=t.itemid
    LEFT JOIN master.vendors vn ON p.primaryvendorid=vn.vendnumber
	LEFT JOIN master.products_unit_conversion u ON u.itemid=t.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
	LEFT JOIN (
		SELECt distinct voucher,createddatetime 
		FROm master.ledger_voucher_transactions
		WHERE voucher like 'SPV%'
	) v ON v.voucher=voucherphysical
	LEFT JOIN master.sales_orders_header h On h.ordernumber=t.referenceid
	LEFT JOIN master.customers c ON c.accountnum=h.custaccount
	WHERE issue in ('Sold','Deducted')
	AND t.type='Sales order'

--	ORDER BY v.createddatetime DESC,t.expdate DESC
) AS temp
WHERE NextBatchExpiryDate<ExpiryDate
ORDER BY DatePhysical DESC



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

/*SELECT itemid,name,site,min(CASE WHEN LocationType='Main' THEN expdate ELSE NULL END ) AS MainExpDate,
sum(CASE WHEN LocationType='Main' THEN physicalinvent ELSE NULL END ) AS MainQty,
STRING_AGG(CASE WHEN LocationType='Main' THEN inventbatchid ELSE NULL END,', ')WITHIN GROUP(ORDER BY inventbatchid) AS MainBatch,
min(CASE WHEN LocationType='3rd Party' THEN expdate ELSE NULL END ) AS ThirdPartyExpDate,
sum(CASE WHEN LocationType='3rd Party' THEN physicalinvent ELSE NULL END ) AS ThirdPartyQty,
STRING_AGG(CASE WHEN LocationType='3rd Party' THEN inventbatchid ELSE NULL END,', ')WITHIN GROUP(ORDER BY inventbatchid) AS ThirdPartyBatch
FROM (
SELECT itemid,p.name,site,location,physicalinvent,inventbatchid,CAST(expdate AS DATE) AS expdate,
CASE WHEN w.name like '%DAMAGE%' THEN 'Damage'
        WHEN w.name like '%ON HOLD%'  THEN 'On Hold'
        WHEN UPPER(w.name) like '%GROUP BUY%' OR UPPER(w.name) like '%GROUP BY%' THEN 'Group Buy'
        WHEN w.name like '%SHORT DATED%' THEN 'Short Dated'
        WHEN w.name like '%MAIN%'  THEN 'Main'
        WHEN i.location IN ('B14A','T17A') THEN 'LCL'
        WHEN i.location IN ('B05A', 'B07A', 'HCOLD', 'B10A','T06A','T08A','T15A','B15A')  THEN '3rd Party'     
        WHEN w.inventlocationtype IN ('Transit','GIT') THEN 'GIT and Transit'
        ELSE 'Others' END  AS LocationType,
DENSE_RANK()OVER(PARTITION BY itemid, site,CASE WHEN w.name like '%DAMAGE%' THEN 'Damage'
        WHEN w.name like '%ON HOLD%'  THEN 'On Hold'
        WHEN UPPER(w.name) like '%GROUP BUY%' OR UPPER(w.name) like '%GROUP BY%' THEN 'Group Buy'
        WHEN w.name like '%SHORT DATED%' THEN 'Short Dated'
        WHEN w.name like '%MAIN%'  THEN 'Main'
        WHEN i.location IN ('B14A','T17A') THEN 'LCL'
        WHEN i.location IN ('B05A', 'B07A', 'HCOLD', 'B10A','T06A','T08A','T15A','B15A')  THEN '3rd Party'     
        WHEN w.inventlocationtype IN ('Transit','GIT') THEN 'GIT and Transit'
        ELSE 'Others' END ORDER BY expdate) AS Pick
FROM master.inventory_onhand i
LEFT JOIN master.warehouses w ON w.inventlocationid=i.location
LEFT JOIN master.products p On i.itemid=p.itemnumber
WHERE physicalinvent>0
--ORDER BY site,location, expdate
) AS temp
WHERE Pick=1
GROUP BY itemid,site,name
HAVING min(CASE WHEN LocationType='3rd Party' THEN expdate ELSE NULL END )<min(CASE WHEN LocationType='Main' THEN expdate ELSE NULL END )
ORDER BY min(CASE WHEN LocationType='3rd Party' THEN expdate ELSE NULL END )*/

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
