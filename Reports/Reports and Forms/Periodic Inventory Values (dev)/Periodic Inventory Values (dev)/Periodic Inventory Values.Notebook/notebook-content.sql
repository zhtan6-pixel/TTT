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

-- MARKDOWN ********************

-- ###### Inventory Transactions Posting

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.InventoryTransPosting;

INSERT INTO Reporting.master.InventoryTransPosting
SELECT t.itemid,t.lotid,t.receipt,t.issue,t.type,t.referenceid,t.qty,t.cwqty,
f1.fiscalyear*100+f1.fiscalmonth AS periodfinancial,t.datefinancial,t.voucher,t.costamountposted,
ISNULL(p1.isposted,0) AS isposted_f,p1.account AS account_f,p1.postingtype AS postingtype_f,
p1.accountoffset AS accountoffset_f ,p1.postingtypeoffset AS postingtypeoffset_f,
f2.fiscalyear*100+f2.fiscalmonth AS periodphysical,t.datephysical,t.voucherphysical,t.costamountphysical,
ISNULL(p2.isposted,0) AS isposted_p,p2.account AS account_p,p2.postingtype AS postingtype_p,
p2.accountoffset AS accountoffset_p ,p2.postingtypeoffset AS postingtypeoffset_p,
t.inventsiteid AS site,t.inventlocationid AS location,t.batchid,CAST(t.expdate AS DATE) AS expiry,
t.recid
--INTO Reporting.master.InventoryTransPosting
FROM master.inventory_transactions t
LEFT JOIN master.fiscal_period f1 ON f1.startdate<=t.datefinancial AND t.datefinancial<=f1.enddate
LEFT JOIN master.fiscal_period f2 ON f2.startdate<=t.datephysical AND t.datephysical<=f2.enddate
LEFT JOIN master.inventory_transactions_posting p1 
ON t.itemid=p1.itemid AND t.lotid=p1.lotid AND t.voucher=p1.voucher AND p1.inventtranspostingtype='Financial'
LEFT JOIN master.inventory_transactions_posting p2
ON t.itemid=p2.itemid AND t.lotid=p2.lotid AND t.voucherphysical=p2.voucher AND p2.inventtranspostingtype='Physical'
WHERE (ISNULL(p1.isposted,0)=1 OR ISNULL(p2.isposted,0)=1)
AND t.recid NOT IN (
    SELECT recid FROM Reporting.master.InventoryTransPosting
)


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.InventoryTransPostingProportion;

INSERT INTO Reporting.master.InventoryTransPostingProportion
SELECT part,vouchertype,voucher,transdate,findim,cost,vouchercost,proportion,itemid,site,location,batchid,expiry,lotid,recid
--INTO Reporting.master.InventoryTransPostingProportion
FROM (

    SELECT 'a1' AS part,'Financial' AS vouchertype,voucher,datefinancial AS transdate,RIGHT(account_f,len(account_f)-7) aS findim,
    costamountposted AS cost,
    SUM(costamountposted)OVER(PARTITION BY voucher,datefinancial,RIGHT(account_f,len(account_f)-7),costamountposted/ABS(costamountposted)) AS vouchercost,
    CAST(costamountposted as decimal(20,8))/SUM(costamountposted)OVER(PARTITION BY voucher,datefinancial,RIGHT(account_f,len(account_f)-7),costamountposted/ABS(costamountposted)) AS proportion,
    itemid,site,location,batchid,expiry,lotid,recid
    FROM Reporting.master.InventoryTransPosting
    WHERE isposted_f=1 AND costamountposted!=0


    UNION ALL

    SELECT 'a2' AS part,'Physical' AS vouchertype,voucherphysical as voucher,datephysical AS transdate,RIGHT(account_p,len(account_p)-7) aS findim,
    costamountphysical AS cost,
    SUM(costamountphysical)OVER(PARTITION BY voucherphysical,datephysical,costamountphysical/ABS(costamountphysical),RIGHT(account_p,len(account_p)-7)) AS vouchercost,
    CAST(costamountphysical as decimal(20,8))/SUM(costamountphysical)OVER(PARTITION BY voucherphysical,datephysical,RIGHT(account_p,len(account_p)-7),costamountphysical/ABS(costamountphysical)) AS proportion,
    itemid,site,location,batchid,expiry,lotid,recid
    FROM Reporting.master.InventoryTransPosting
    WHERE isposted_p=1 AND costamountphysical!=0

    UNION ALL

    SELECT 'a3' AS part,'Physical' AS vouchertype,voucher as voucher,datefinancial AS transdate,RIGHT(account_p,len(account_p)-7) aS findim,
    costamountphysical AS cost,
    SUM(costamountphysical)OVER(PARTITION BY voucherphysical,datephysical,costamountphysical/ABS(costamountphysical),RIGHT(account_p,len(account_p)-7)) AS vouchercost,
    CAST(costamountphysical as decimal(20,8))/SUM(costamountphysical)OVER(PARTITION BY voucherphysical,datephysical,RIGHT(account_p,len(account_p)-7),costamountphysical/ABS(costamountphysical)) AS proportion,
    itemid,site,location,batchid,expiry,lotid,recid
    FROM Reporting.master.InventoryTransPosting
    WHERE isposted_f=1 AND costamountphysical!=0
    AND (voucher like 'INV%' or voucher like 'CNV%' or voucher like 'IVR%')

    UNION ALL

    SELECT 'a4' AS part,'Financial' AS vouchertype,voucher,datefinancial AS transdate,RIGHT(account_f,len(account_f)-7) aS findim,
    costamountposted/SUM(1)OVER(PARTITION BY voucher,datephysical,RIGHT(account_f,len(account_f)-7),costamountposted) AS cost,
    costamountposted AS vouchercost,
    1.0/SUM(1)OVER(PARTITION BY voucher,datephysical,RIGHT(account_f,len(account_f)-7),costamountposted) AS proportion,
    itemid,site,location,batchid,expiry,lotid,recid
    FROM Reporting.master.InventoryTransPosting
    WHERE isposted_f=1 AND costamountposted!=0
    AND voucherphysical like 'IJV%'
    


) AS temp
WHERE CONCAT(part,recid) NOT IN(
    SELECT CONCAT(part,recid) FROM Reporting.master.InventoryTransPostingProportion
)


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.InventoryTransPostingProportionNeg;

INSERT INTO Reporting.master.InventoryTransPostingProportionNeg

SELECT * 
--INTO Reporting.master.InventoryTransPostingProportionNeg
FROM (

    SELECT 'n1' AS part,'Financial' AS vouchertype,voucher,datefinancial AS transdate,RIGHT(account_f,len(account_f)-7) aS findim,
    costamountposted*-1 AS cost,
    SUM(costamountposted*-1)OVER(PARTITION BY voucher,datefinancial,RIGHT(account_f,len(account_f)-7),costamountposted/ABS(costamountposted)) AS vouchercost,
    CAST(costamountposted as decimal(20,8))/SUM(costamountposted)OVER(PARTITION BY voucher,datefinancial,RIGHT(account_f,len(account_f)-7),costamountposted/ABS(costamountposted)) AS proportion,
    itemid,site,location,batchid,expiry,lotid,recid
    FROM Reporting.master.InventoryTransPosting
    WHERE isposted_f=1 AND costamountposted!=0


    UNION ALL

    SELECT 'n2' AS part,'Physical' AS vouchertype,voucherphysical as voucher,datephysical AS transdate,RIGHT(account_p,len(account_p)-7) aS findim,
    costamountphysical*-1 AS cost,
    SUM(costamountphysical*-1)OVER(PARTITION BY voucherphysical,datephysical,costamountphysical/ABS(costamountphysical),RIGHT(account_p,len(account_p)-7)) AS vouchercost,
    CAST(costamountphysical as decimal(20,8))/SUM(costamountphysical)OVER(PARTITION BY voucherphysical,datephysical,RIGHT(account_p,len(account_p)-7),costamountphysical/ABS(costamountphysical)) AS proportion,
    itemid,site,location,batchid,expiry,lotid,recid
    FROM Reporting.master.InventoryTransPosting
    WHERE isposted_p=1 AND costamountphysical!=0

    UNION ALL


    SELECT 'n3' AS part,'Physical' AS vouchertype,voucher as voucher,datefinancial AS transdate,RIGHT(account_p,len(account_p)-7) aS findim,
    costamountphysical*-1 AS cost,
    SUM(costamountphysical*-1)OVER(PARTITION BY voucherphysical,datephysical,costamountphysical/ABS(costamountphysical),RIGHT(account_p,len(account_p)-7)) AS vouchercost,
    CAST(costamountphysical as decimal(20,8))/SUM(costamountphysical)OVER(PARTITION BY voucherphysical,datephysical,RIGHT(account_p,len(account_p)-7),costamountphysical/ABS(costamountphysical)) AS proportion,
    itemid,site,location,batchid,expiry,lotid,recid
    FROM Reporting.master.InventoryTransPosting
    WHERE isposted_f=1 AND costamountphysical!=0
    AND (voucher like 'INV%' or voucher like 'CNV%' or voucher like 'IVR%')

    UNION ALL

    SELECT 'n4' AS part,'Financial' AS vouchertype,voucher,datefinancial AS transdate,RIGHT(account_f,len(account_f)-7) aS findim,
    costamountposted*-1/SUM(1)OVER(PARTITION BY voucher,datephysical,RIGHT(account_f,len(account_f)-7),costamountposted) AS cost,
    costamountposted*-1 AS vouchercost,
    1.0/SUM(1)OVER(PARTITION BY voucher,datephysical,RIGHT(account_f,len(account_f)-7),costamountposted) AS proportion,
    itemid,site,location,batchid,expiry,lotid,recid
    FROM Reporting.master.InventoryTransPosting
    WHERE isposted_f=1 AND costamountposted!=0
    AND voucherphysical like 'IJV%'

) AS temp
WHERE CONCAT(part,recid) NOT IN(
    SELECT CONCAT(part,recid) FROM Reporting.master.InventoryTransPostingProportionNeg
)


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************


DROP TABLE IF EXISTS Reporting.master.InventoryValuesDev;

SELECT * 
INTO Reporting.master.InventoryValuesDev
FROM (
	SELECT t.fiscalyear*100+CAST(RIGHT(t.fiscalperiod,2) AS INT) AS financialperiod,
	t.accountingdate,
	t.voucher,
	t.ledgeraccount,
	t.accountname,
	t.accountingcurrencyamount,
	ISNULL(ISNULL(ISNULL(p.part,n.part),a1.part2),a2.part2) AS part,
	ISNULL(ISNULL(p.vouchercost,n.vouchercost),t.accountingcurrencyamount) AS vouchercost,
	ISNULL(ISNULL(ISNULL(p.itemid,n.itemid),a1.itemid),a2.itemid) as itemid,
	ISNULL(ISNULL(ISNULL(p.site,n.site),a1.site),a2.site) AS site,
	ISNULL(ISNULL(ISNULL(p.location,n.location),a1.location),a2.location) AS location,
	ISNULL(ISNULL(ISNULL(p.batchid,n.batchid),a1.batchid),a2.batchid) AS batchid,
	ISNULL(ISNULL(ISNULL(p.expiry,n.expiry),a1.expiry),a2.expiry) AS expiry,
	ISNULL(ISNULL(ISNULL(p.cost,n.cost),a1.proportion*t.accountingcurrencyamount),a2.proportion*t.accountingcurrencyamount) AS cost,
	ISNULL(ISNULL(ISNULL(p.proportion,n.proportion),a1.proportion),a2.proportion) AS proportion,
	t.recid,
	DENSE_RANK()OVER(PARTITION BY t.recid ORDER BY ISNULL(ISNULL(ISNULL(p.part,n.part),a1.part2),a2.part2) ) AS pick
	
	FROM master.ledger_voucher_transactions t
	LEFT JOIN Reporting.master.InventoryTransPostingProportion p  
		ON p.voucher=t.voucher AND ABS(p.vouchercost-t.accountingcurrencyamount)=0 aND t.accountingdate=p.transdate AND p.findim=RIGHT(t.ledgeraccount,len(t.ledgeraccount)-7)
	LEFT JOIN Reporting.master.InventoryTransPostingProportionNeg n 
		ON n.voucher=t.voucher AND ABS(n.vouchercost-t.accountingcurrencyamount)=0 aND t.accountingdate=n.transdate AND n.findim=RIGHT(t.ledgeraccount,len(t.ledgeraccount)-7) AND p.part is null
	LEFT JOIN (SELECT * ,'z1' AS part2 FROM Reporting.master.InventoryTransPostingProportion) a1 
		ON a1.voucher=t.voucher AND a1.part='a1' AND t.accountingdate=a1.transdate AND a1.findim=RIGHT(t.ledgeraccount,len(t.ledgeraccount)-7) AND ISNULL(p.part,n.part) is null
	LEFT JOIN (SELECT * ,'z2' AS part2 FROM Reporting.master.InventoryTransPostingProportion) a2 
		ON a2.voucher=t.voucher AND a2.part='a2' AND t.accountingdate=a2.transdate AND a2.findim=RIGHT(t.ledgeraccount,len(t.ledgeraccount)-7) AND ISNULL(ISNULL(p.part,n.part),a1.part) is null
	WHERE LEFT(ledgeraccount,6) BETWEEN '070000' AND '070080'
	--AND t.fiscalyear*100+CAST(RIGHT(t.fiscalperiod,2) AS INT)='202506'
	--AND ISNULL(p.itemid,n.itemid)  is  null
	AND t.voucher not like 'IAV%' AND t.voucher not like 'ICL%' AND t.voucher not like 'CHV%'
	--ORDER BY t.recid,t.voucher,t.ledgeraccount
) AS temp 
--WHERE voucher='IJV8023418'
--AND recid='5639507082'
WHERE pick=1



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************


DELETE FROM Reporting.master.InventoryValuesDev
WHERE recid in(
	SELECT recid
	FROM Reporting.master.InventoryValuesDev
	WHERE pick=1
	group by recid
	HAVING ABS(sum(proportion)-1)>0.0001
)
AND proportion!=1

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### 

-- MARKDOWN ********************

-- ###### Financial Adjustment

-- CELL ********************

DROP TABLE IF EXISTS Reporting.master.InventoryValuesDevAdj;
WITH InvAdjPosting AS (

	
	SELECT part,fiscalperiod,voucher,findim,transdate,cost,vouchercost,recordcount,
	CASE WHEN vouchercost=0 THEN CAST(1.0 AS Decimal(20,8))/recordcount ELSE CAST(cost AS decimal(20,8))/vouchercost END AS proportion,
	itemid,[site],[location],batchid,expiry
	FROM (
		SELECT  'adj1' as part,fd.fiscalyear*100+fd.fiscalmonth AS fiscalperiod,
		s.voucher,
		CONCAT(ld.businessunitcode,'-',ld.itemgroupcode) AS findim,
		s.transdate,s.costamountadjustment AS cost,
		SUM(s.costamountadjustment)OVER(PARTITION BY s.voucher,ld.itemgroupcode,ld.businessunitcode) AS vouchercost,
		COUNT(*)OVER(PARTITION BY s.voucher,ld.itemgroupcode,ld.businessunitcode) AS recordcount,
		t.itemid,t.inventsiteid AS [site],t.inventlocationid AS [location],
		t.batchid,t.expdate AS expiry
		FROM master.inventory_settlement s
		LEFT JOIN master.inventory_transactions t ON s.inventtransrecid=t.recid
		LEFT JOIN master.ledger_dimension ld ON s.balancesheetledgerdimension=ld.ledgerdimensionid
		LEFT JOIN master.fiscal_period fd ON fd.startdate<=s.transdate AND s.transdate<=fd.enddate
		WHERE (s.voucher like 'IAV%' or s.voucher like 'ICL%' or s.voucher like 'CHV%')
	) AS temp
	
	
)

SELECT 
	t.fiscalyear*100+CAST(RIGHT(t.fiscalperiod,2) AS INT) AS financialperiod,
	t.accountingdate,
	t.voucher,
	t.ledgeraccount,
	ISNULL(p.findim,p2.findim) AS findim,
	t.accountname,
	t.accountingcurrencyamount,
	ISNULL(p.part,p2.part2) AS part,
	ISNULL(p.vouchercost,t.accountingcurrencyamount) AS vouchercost,
	ISNULL(p.itemid,p2.itemid) AS itemid,
	ISNULL(p.site,p2.site) AS [site],
	ISNULL(p.location,p2.location) AS location,
    ISNULL(p.batchid,p2.batchid) AS batchid,
	ISNULL(p.expiry,p2.expiry) AS expiry,
	ISNULL(p.cost,t.accountingcurrencyamount*p2.proportion) AS cost,
	ISNULL(p.proportion,p2.proportion) AS proportion,
	t.recid,
	1 as pick
INTO Reporting.master.InventoryValuesDevAdj
FROM master.ledger_voucher_transactions t
LEFT JOIN InvAdjPosting p ON p.voucher=t.voucher AND p.transdate=t.accountingdate AND ABS(p.vouchercost-t.accountingcurrencyamount)=0 AND RIGHT(t.ledgeraccount,6)=p.findim
LEFT JOIN (SELECT *, 'adj2' AS part2 FROM InvAdjPosting) p2 
	ON p2.voucher=t.voucher AND p2.transdate=t.accountingdate AND RIGHT(t.ledgeraccount,6)=p2.findim AND p.part is null
WHERE LEFT(t.ledgeraccount,6) BETWEEN '070000' AND '070080'
AND (t.voucher like 'IAV%' OR t.voucher like 'ICL%' or t.voucher like 'CHV%')



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Final

-- CELL ********************

DROP TABLE IF EXISTS Reporting.master.PeriodicInventoryValuesTrans;

SELECT LEFT(financialperiod,4) AS FiscalYear,
CONCAT(LEFT(financialperiod,4),'-',RIGHT(financialperiod,2)) AS FiscalPeriod,
financialperiod AS FiscalPeriodOrder,
accountingdate AS TransDate,
mainacct AS MainAcct,
accountname AS MainAcctName,
ledgeraccount AS LedgerAcct,
amount AS Amount
itemid AS ItemNo,
site AS Site,
location AS Loc,
batchid AS Batch,
expiry AS Expiry,
voucher AS Voucher,
postingamount AS PostingAmt,
proportion AS Proportion,
recid
INTO Reporting.master.PeriodicInventoryValuesTrans
FROM (

	SELECT financialperiod,accountingdate,voucher,LEFT(ledgeraccount,6) AS mainacct,
	accountname,
	ledgeraccount,
	ISNULL(cost,accountingcurrencyamount) AS amount,
	itemid,
	CASE WHEN site is not null then site
		WHEN RIGHT(LEFT(ledgeraccount,9),2)='02' THEN 'BC'
		WHEN RIGHT(LEFT(ledgeraccount,9),2)='03' THEN 'ON'
		WHEN RIGHT(LEFT(ledgeraccount,9),2)='04' THEN 'AB'
		ELSE NULL END AS site,
	CASE WHEN location is not null then location
		WHEN RIGHT(LEFT(ledgeraccount,9),2)='02' AND LEFT(ledgeraccount,6)='070020' THEN 'BCGIT'
		WHEN RIGHT(LEFT(ledgeraccount,9),2)='03' AND LEFT(ledgeraccount,6)='070020' THEN 'ONGIT'
		WHEN RIGHT(LEFT(ledgeraccount,9),2)='04' AND LEFT(ledgeraccount,6)='070020' THEN 'ABGIT'
		ELSE NULL END AS location,
	batchid,
	expiry,
	accountingcurrencyamount AS postingamount,
	ISNULL(proportion,1) AS proportion,
	recid
	FROM Reporting.master.InventoryValuesDev



	UNION ALL

	SELECT financialperiod,accountingdate,voucher,LEFT(ledgeraccount,6) AS mainacct,
	accountname,
	ledgeraccount,
	ISNULL(cost,accountingcurrencyamount) AS amount,
	itemid,
	site,
	location,
	batchid,
	expiry,
	accountingcurrencyamount AS postingamount,
	ISNULL(proportion,1) AS proportion,
	recid
	FROM Reporting.master.InventoryValuesDevAdj

) AS temp





-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ###### Financial & Physical Amount by Loc

-- CELL ********************


DECLARE @CurrentPeriodOrder INT;

SET @CurrentPeriodOrder = (
    SELECT fc.fiscalyear*100+fc.fiscalmonth
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -0, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);


--DROP TABLE IF EXISTS Reporting.master.PeriodicInventoryValuesFinPhyAmt;
DELETE FROM Reporting.master.PeriodicInventoryValuesFinPhyAmt
WHERE FiscalPeriodOrder>=@CurrentPeriodOrder;



INSERT INTO Reporting.master.PeriodicInventoryValuesFinPhyAmt

SELECT fiscalyear AS FiscalYear,
CONCAT(fiscalyear,'-',RIGHT(CONCAT('0',fiscalmonth),2)) AS FiscalPeriod,
fiscalyear*100+fiscalmonth AS FiscalPeriodOrder,
CAST(startdate AS DATE) AS PeriodStartDate,
CAST(enddate AS DATE) AS PeriodEndDate,
itemid AS ItemNo,
name AS ItemName,
inventsiteid AS [Site],
CASE WHEN inventlocationid IN ('B01A','C01A','T01A') THEN 'Main'
    WHEN inventlocationid IN ('BCT','ABT','ONT') THEN 'Transit'
    WHEN inventlocationid IN ('ABGIT','BCGIT','ONGIT') THEN 'Goods in transit'
    WHEN inventlocationid IN ('B01GC','B01GT','C01GB','C01GT','T01GB','T01GC') THEN 'Group buy'
    WHEN inventlocationid IN ('B05A', 'B07A', 'HCOLD', 'B10A', 'B15A','T06A', 'T08A', 'T15A') THEN '3rd party'
    WHEN inventlocationid IN ('T17A','B14A') THEN 'LCL DC'
    WHEN inventlocationid IN ('B01C','T01C','C01C') THEN 'Short dated'
    WHEN inventlocationid IN ('B01D','T01D','C01D') THEN 'Damaged'
    ELSE 'Others' END AS LocType,
inventlocationid AS Loc,
MAX(transdate) AS DateAsOf,
SUM(CASE WHEN transtype!='Physical' THEN qty ELSE 0 END) AS FinancialQty_inv,
SUM(CASE WHEN transtype!='Physical' THEN qty_pur ELSE 0 END) AS FinancialQty_pur,
SUM(CASE WHEN transtype!='Physical' THEN cost ELSE 0 END) AS FinancialAmt,
SUM(CASE WHEN transtype='Physical' THEN qty ELSE 0 END) AS PhysicalQty_inv,
SUM(CASE WHEN transtype='Physical' THEN qty_pur ELSE 0 END) AS PhysicalQty_pur,
SUM(CASE WHEN transtype='Physical' THEN cost ELSE 0 END) AS PhysicalAmt,
SUM(CASE WHEN transtype!='Physical' THEN qty ELSE 0 END)+SUM(CASE WHEN transtype='Physical' THEN qty ELSE 0 END) AS TotalQty_inv,
SUM(CASE WHEN transtype!='Physical' THEN qty_pur ELSE 0 END) + SUM(CASE WHEN transtype='Physical' THEN qty_pur ELSE 0 END) AS TotalQty_pur,
SUM(CASE WHEN transtype!='Physical' THEN cost ELSE 0 END)+ SUM(CASE WHEN transtype='Physical' THEN cost ELSE 0 END) AS TotalAmt
--INTO Reporting.master.PeriodicInventoryValuesFinPhyAmt
FROM (

    SELECT f.fiscalyear,f.fiscalmonth,f.startdate,f.enddate,
    i.itemid,
    p.name,
    i.inventsiteid,
    i.inventlocationid,
    i.batchid,
    i.expdate,
    i.qty,
    i.qty/ISNULL(u.factor,1) AS qty_pur,
    CASE WHEN datefinancial <= enddate AND datefinancial!='1900-01-01'
        THEN costamountposted
        WHEN datephysical<= enddate AND datephysical!='1900-01-01'
        THEN costamountphysical
        ELSE 0 END AS cost,
    CASE WHEN datefinancial <= enddate AND datefinancial!='1900-01-01'
        THEN i.datefinancial
        WHEN datephysical<= enddate AND datephysical!='1900-01-01'
        THEN i.datephysical
        ELSE NULL END AS transdate,
    CASE WHEN datefinancial <= enddate AND datefinancial!='1900-01-01'
        THEN 'Financial'
        WHEN datephysical<= enddate AND datephysical!='1900-01-01'
        THEN 'Physical'
        ELSE NULL END AS transtype,
    i.recid
    FROM master.fiscal_period f
    LEFT JOIN (
        SELECT itemid,inventsiteid,inventlocationid,
        datephysical,costamountphysical,
        datefinancial,costamountposted,
        batchid,expdate,qty,
        recid
        FROM master.inventory_transactions
        WHERE datephysical!='1900-01-01' or datefinancial!='1900-01-01'
    ) i ON i.datephysical<=f.enddate OR  i.datefinancial<=f.enddate
    LEFT JOIN master.products p ON p.itemnumber=i.itemid
    LEFT JOIN master.products_unit_conversion u ON u.itemid=i.itemid AND u.fromunit=p.purchaseunit AND u.tounit=p.inventoryunit
    WHERE p.itemgroupid!='300'
    --ORDER BY i.datephysical desc,i.datefinancial desc

    UNION ALL

    SELECT f.fiscalyear,f.fiscalmonth,f.startdate,f.enddate,s.itemid,p.name,t.inventsiteid,t.inventlocationid,
    t.batchid,t.expdate,0 AS qty,0 AS qty_pur,s.costamountadjustment as cost,s.transdate,
    'Adjustment' AS transtype,t.recid
    FROM master.fiscal_period f
    LEFT JOIN master.inventory_settlement s ON s.transdate<=f.enddate
    LEFT JOIN master.products p ON p.itemnumber=s.itemid
    LEFT JOIN master.inventory_transactions t ON t.recid=s.inventtransrecid
    WHERE LEFT(s.voucher,3)!='PRV'
    AND p.itemgroupid!='300'

) t

WHERE fiscalyear>=2026
AND fiscalyear*100+fiscalmonth=@CurrentPeriodOrder
group by fiscalyear,fiscalmonth,startdate,enddate,itemid,name,inventsiteid,inventlocationid
HAVING SUM(CASE WHEN transtype!='Physical' THEN qty ELSE 0 END)!=0 OR
SUM(CASE WHEN transtype!='Physical' THEN cost ELSE 0 END) !=0 OR
SUM(CASE WHEN transtype='Physical' THEN qty ELSE 0 END) !=0 OR
SUM(CASE WHEN transtype='Physical' THEN cost ELSE 0 END)!=0


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
