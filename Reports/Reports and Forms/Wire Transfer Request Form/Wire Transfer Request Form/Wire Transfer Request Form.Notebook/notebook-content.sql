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

--DROP TABLE IF EXISTS Reporting.master.WireTransferRequestForm;

DELETE FROM Reporting.master.WireTransferRequestForm;

With Invoice AS(
    SELECT offsettransid,STRING_AGG(invoice,', ') AS invoice
    FROM ( 
        SELECT distinct so.accountnum,so.offsettransid,
        CASE WHEN vi.purchid is not null THEN CONCAT(t.invoice,' [PO#',vi.purchid,']')
        WHEN ci.ordernumber is not null THEN CONCAT(t.invoice,' [',ci.ordernumber,']')
        ELSE t.invoice END AS invoice,
        ci.ordernumber
        FROM master.vendor_settlement so
        LEFT JOIN master.vendor_settlement s ON so.transrecid=s.offsettransid
        LEFT JOIN master.vendor_transactions t ON t.recid=so.transrecid
        LEFT JOIN master.vendor_invoice_header vi ON vi.invoiceid=t.invoice AND vi.vendaccount=so.accountnum
        LEFT JOIN (
            SELECT distinct i.invoice,CONCAT(c.ordernumber,'-',costtypecode) AS ordernumber
            FROM [LH_CSF_D365_Insights].[master].[purchase_orders_additional_cost_invoice] i
            LEFT JOIN [LH_CSF_D365_Insights].[master].[purchase_orders_additional_cost] c ON i.costrecid=c.recid 
        ) ci ON ci.invoice=t.invoice
    ) as temp
    GROUP BY offsettransid
)

INSERT INTO Reporting.master.WireTransferRequestForm(
    JournalNum,JournalName,JournalDesc,PostedDate,ModifiedBy,ValueDate,RequestDate,VendorCode,VendorName,VendorAddress,Voucher,
    Amount,Currency,Description,Reference,BankAccount,BankName,BankAddress,RoutingNum,AccountNum,AccountNumEx,TransitNum,SwiftCode,IBAN,PaymentId
)
SELECT h.journalnum AS JournalNum,h.journalname AS JournalName,h.[name] AS JournalDesc,
h.posteddatetime AS PostedDate,h.modifiedby AS ModifiedBy,
CAST(l.transdate AS DATE) AS ValueDate,CAST(DATEADD(day,-2,l.transdate) AS DATE) AS RequestDate,
l.account AS VendorCode,a.description AS VendorName,
CONCAT(a.street,' ',a.city,' ',a.countryregionid,' ',a.zipcode) AS VendorAddress,
l.voucher AS Voucher,CAST(l.amountcurdebit AS Decimal(18,4)) AS Amount,l.currencycode AS Currency,
l.description AS Description,i.invoice AS Reference,
v.bankaccount AS BankAccount,b.addressdesc AS BankName,b.street AS BankAddress,b.routingnumber AS RoutingNum,
b.accountnum AS AccountNum,CONCAT('''',b.accountnum) AS AccountNumEx,
NULL AS TransitNum,b.swiftno AS SwiftCode,b.bankiban AS IBAN,
v.paymid AS PaymentId
-- INTO Reporting.master.WireTransferRequestForm
FROM master.general_ledger_header h
INNER JOIN master.general_ledger_line l ON h.journalnum=l.journalnum
LEFT JOIN master.vendors v ON v.vendnumber=l.account
LEFT JOIN (SELECT * FROM master.vendors_address WHERE isprimary=1 AND valid=1) a ON a.accountnum=l.account
LEFT JOIN master.vendor_bank_accounts b ON b.accountid=v.bankaccount and b.vendaccount = v.vendnumber
LEFT JOIN master.vendor_transactions t ON t.voucher=l.voucher AND t.journalnum=h.journalnum AND l.amountcurdebit=t.transamt
LEFT JOIN Invoice i ON i.offsettransid=t.recid
WHERE h.posted=1 AND l.paymmode='WIRE' AND h.journaltype='Vendor disbursement' 


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.WireTransferRequestFormJourNum;
DELETE FROM Reporting.master.WireTransferRequestFormJourNum;
INSERT INTO Reporting.master.WireTransferRequestFormJourNum (
    JournalNum
)
SELECT distinct JournalNum 
--INTO Reporting.master.WireTransferRequestFormJourNum
FROM Reporting.master.WireTransferRequestForm;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.WireTransferRequestFormBankAcct;
DELETE FROM Reporting.master.WireTransferRequestFormBankAcct;

INSERT INTO Reporting.master.WireTransferRequestFormBankAcct(
    VendorCode,VendorName,TemplateId,PrimaryBankAcct,AccountId,
    BankName,BankAddress,RoutingNum,AccountNum,SwiftCode,IBAN,FirstTimePaym
)
SELECT v.vendnumber AS VendorCode,
v.vendname AS VendorName,
v.paymid AS TemplateId,
CASE WHEN b.accountid=v.bankaccount THEN 1 
	WHEN v.bankaccount IS NOT NULL THEN 0
	ELSE NULL END AS PrimaryBankAcct,
b.accountid AS AccountId,
b.addressdesc AS BankName,
b.street AS BankAddress,
b.routingnumber AS RoutingNum,
b.accountnum AS AccountNum,
b.swiftno AS SwiftCode,
b.bankiban AS IBAN,
CASE WHEN w.VendorCode is null THEN 1 ELSE 0 END AS FirstTimePaym
--INTO Reporting.master.WireTransferRequestFormBankAcct
FROM master.vendors v
LEFT JOIN master.vendor_bank_accounts b ON v.vendnumber=b.vendaccount
LEFT JOIN (SELECT DISTINCT VendorCode FROM Reporting.master.WireTransferRequestForm) w ON w.VendorCode=v.vendnumber

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
