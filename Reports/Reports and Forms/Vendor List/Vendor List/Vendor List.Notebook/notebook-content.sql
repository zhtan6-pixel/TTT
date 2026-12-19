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

--DROP TABLE IF EXISTS Reporting.master.VendorListExpPosting;
DELETE FROM Reporting.master.VendorListExpPosting;

INSERT INTO Reporting.master.VendorListExpPosting
SELECT CONCAT(v.vendgroupid,' - ',v.vendgroup)AS VendorGroup,
v.vendnumber AS VendorCode,
v.vendname AS VendorName,
ISNULL(ISNULL(p.inventaccounttype,p1.inventaccounttype),p2.inventaccounttype) AS AccountType,
ISNULL(ISNULL(p.custvendcode,p1.custvendcode),p2.custvendcode) AS AccountCode,
ISNULL(ISNULL(ld.mainaccountcode,ld1.mainaccountcode),ld2.mainaccountcode) AS MainAcct,
ISNULL(ISNULL(ld.mainaccount,ld1.mainaccount),ld2.mainaccount) AS MainAcctName,
fd.businessunit AS BusinessUnit,
v.paymid
--INTO Reporting.master.VendorListExpPosting
FROM master.vendors v 
LEFT JOIN (
    SELECT * 
    FROM master.ledger_posting 
    WHERE inventaccounttype='Purchase expenditure for expense' AND itemcode='All' AND custvendcode='Table'
) p ON v.vendnumber=p.custvendrelation
LEFT JOIN (
    SELECT * 
    FROM master.ledger_posting 
    WHERE inventaccounttype='Purchase expenditure for expense' AND itemcode='All' AND custvendcode='Group'
) p1 ON v.vendgroupid=p.custvendrelation
LEFT JOIN (
    SELECT * 
    FROM master.ledger_posting 
    WHERE inventaccounttype='Purchase expenditure for expense' AND itemcode='All' AND custvendcode='All'
) p2 ON 1=1
LEFT JOIN master.ledger_dimension ld ON ld.ledgerdimensionid=p.ledgerdimension
LEFT JOIN master.ledger_dimension ld1 ON ld1.ledgerdimensionid=p1.ledgerdimension
LEFT JOIN master.ledger_dimension ld2 ON ld2.ledgerdimensionid=p2.ledgerdimension
LEFT JOIN master.financial_dimension fd ON fd.dimensionid = v.defaultdimension



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
