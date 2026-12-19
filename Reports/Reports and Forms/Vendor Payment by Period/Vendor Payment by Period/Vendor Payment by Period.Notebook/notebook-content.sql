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

--DROP TABLE IF EXISTS Reporting.master.VendorPaymentByPeriod;

DELETE FROM Reporting.master.VendorPaymentByPeriod;

INSERT INTO Reporting.master.VendorPaymentByPeriod(
    JournalNum,Voucher,
    FiscalYear,FiscalPeriod,FiscalPeriodOrder,FiscalQuarter,TransDate,
    VendorSite,VendorCode,VendorName,
    OffsetAccount,Amount,Currency,AmountCAD,
    PaymentMethod,ChequeNum,
    Approver,VendorGroupId,VendorGroup
)

SELECT l.journalnum AS JournalNum,
l.voucher AS Voucher,
f.fiscalyear AS FiscalYear,
CONCAT(f.fiscalyear,'-',f.fiscalmonth) AS FiscalPeriod,
f.fiscalyear*100+f.fiscalmonth AS FiscalPeriodOrder,
CONCAT('Q',f.quarter) AS FiscalQuarter,
CAST(l.transdate AS DATE) AS TransDate,
v.inventsiteid AS VendorSite,
l.account AS VendorCode,
v.vendname AS VendorName,
l.offsetaccount AS OffsetAccount,
l.amountcurdebit AS Amount,
l.currencycode AS Currency,
l.amountcurdebit*l.exchrate/100 AS AmountCAD,
l.paymmode AS PaymentMethod,
l.bankchequenum AS ChequeNum,
l.approver AS Approver,
v.vendgroupid AS VendorGroupId,
v.vendgroup AS VendorGroup
--INTO Reporting.master.VendorPaymentByPeriod
FROM master.general_ledger_header h
INNER JOIN master.general_ledger_line l ON h.journalnum=l.journalnum
LEFT JOIN master.vendors v ON v.vendnumber=l.account
LEFT JOIN master.fiscal_period f ON CAST(f.startdate AS DATE)<=CAST(l.transdate AS DATE) AND cAST(f.enddate AS DATE)>=CAST(l.transdate AS DATE)
WHERE h.journaltype='Vendor disbursement'
AND h.posted=1


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
