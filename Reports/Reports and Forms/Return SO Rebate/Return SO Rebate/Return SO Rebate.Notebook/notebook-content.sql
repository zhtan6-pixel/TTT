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

-- Return rebate

--DROP TABLE IF EXISTS Reporting.master.ReturnSORebate;
DELETE From Reporting.master.ReturnSORebate;

INSERT INTO Reporting.master.ReturnSORebate
SELECT CONCAT(f.fiscalyear,'-',RIGHT(CONCAT('0',f.fiscalmonth),2)) AS FiscalPeriod,
h.voucher AS Voucher,
h.invoicenumber AS InvoiceNum,
h.ordernumber AS ReturnOrder,
h.custaccount AS OrderCustomer,
h.invoiceaccount AS InvoiceCustomer,
h.invoicedate AS InvDate,
l.itemid AS ItemNo,
l.description AS ItemDesc,
l.qty AS Qty,
l.salesunit AS Unit,
l.lineamount AS LineAmt,
r.rebategroupid AS RebateGrp,
g.description AS RebateDesc,
g.rebaterate AS RebateRate,
l.lineamount*g.rebaterate/100 AS RebateReturn,
CONCAT('120100',v.ledgeraccount) AS Account,
CONCAT('200200',v.ledgeraccount,p.itemgroupid) AS OffsetAccount,

CONCAT('PwBIAdj_',r.rebategroupid,'_Rebate ',h.invoicenumber) AS Description,
l.recid
--INTO Reporting.master.ReturnSORebate
FROM master.customer_invoice_line l
INNER JOIN master.customer_invoice_header h ON l.invoicenumber=h.invoicenumber
LEFT JOIN master.fiscal_period f ON f.startdate<=h.invoicedate AND f.enddate>=h.invoicedate
LEFT JOIN master.customers c ON c.accountnum=h.custaccount 
LEFT JOIN master.products p ON p.itemnumber=l.itemid
INNER JOIN master.customers_rebate_group r ON r.accountnum=c.accountnum
LEFT JOIN (
	SELECT * FROM Reporting.master.RebateGroupAndRate
	WHERE active=1
) g On g.rebategroupid=r.rebategroupid AND h.invoicedate>=g.rebatefromdate AND h.invoicedate<=g.rebatetodate
LEFT JOIN (
	
	SELECT distinct RIGHT(LEFT(ledgeraccount,30),LEN(LEFT(ledgeraccount,30))-6) AS ledgeraccount ,voucher
	FROM master.ledger_voucher_transactions 
	WHERE accountname='Sales'

) v ON v.voucher=h.voucher
WHERE h.salestype='Returned order' AND lineamount!=0 AND g.rebaterate!=0
AND h.invoicedate<CAST(GETDATE() AS DATE)

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
