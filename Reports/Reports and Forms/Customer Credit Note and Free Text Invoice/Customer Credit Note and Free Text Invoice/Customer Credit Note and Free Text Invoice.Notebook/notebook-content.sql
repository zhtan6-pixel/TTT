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

--DROP TABLE IF EXISTS Reporting.master.CustomerCreditNoteFreeTextInvoice;
DELETE FROM Reporting.master.CustomerCreditNoteFreeTextInvoice;

INSERT INTO Reporting.master.CustomerCreditNoteFreeTextInvoice(
	Site,InvNumber,Type,InvoiceDate,Customer,InvoiceAccount,Reason,ReasonComment,[Desc],
	SalesTax,ItemSalesTax,Qty,Unit,UnitPrice,Amount,MainAccount,FinDimension,
	BusinessUnit,Department,Industry,Types,Market,Banner,ItemGroup
)
SELECT ISNULL(h.printmgmtsiteid,c.inventsiteid) AS [Site],
h.invoicenumber AS InvNumber,
CASE WHEN h.salestype='Journal' THEN 'Free Text Invoice'
	WHEN h.salestype='Returned order' THEN 'Credit Note' 
	ELSE NULL END AS Type,
h.invoicedate AS InvoiceDate,
CONCAT(h.custaccount,' - ',c.custname) AS Customer,
CONCAT(h.invoiceaccount,' - ',ci.custname) AS InvoiceAccount,
h.reason AS Reason,
h.reasoncomment AS ReasonComment,
CASE WHEN l.itemid is not null THEN CONCAT(l.itemid,' - ',l.description)
ELSE l.description END AS [Desc],
l.taxgroup AS SalesTax,
l.taxitemgroup AS ItemSalesTax,
l.qty AS Qty,
l.salesunit AS Unit,
l.unitprice AS UnitPrice,
l.lineamount AS Amount,
CASE WHEN ld.mainaccountcode is not null tHEN CONCAT(ld.mainaccountcode,' : ',ld.mainaccount) ELSE NULL END AS MainAccount,
ld.displayvalue AS FinDimension,
CONCAT(ld.businessunitcode,'-',ld.businessunit) AS BusinessUnit,
CONCAT(ld.departmentcode,'-',ld.department) AS Department,
CONCAT(ld.industrycode,'-',ld.industry) AS Industry,
CONCAT(ld.typescode,'-',ld.types) AS Types,
CONCAT(ld.marketcode,'-',ld.market) AS Market,
CONCAT(ld.bannercode,'-',ld.banner) AS Banner,
CONCAT(ld.itemgroupcode,'-',ld.itemgroup) AS ItemGroup
--INTO Reporting.master.CustomerCreditNoteFreeTextInvoice
FROM master.customer_invoice_header h
INNER JOIN master.customer_invoice_line l ON h.invoicenumber=l.invoicenumber
LEFT JOIN master.ledger_dimension ld ON ld.recid=l.ledgerdimension
LEFT JOIN master.customers c ON c.accountnum=h.custaccount
LEFT JOIN master.customers ci ON ci.accountnum=h.invoiceaccount
WHERE h.invoicenumber NOT LIKE 'IN%' 
AND l.description is not null


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
