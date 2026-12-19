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

--DROP TABLE IF EXISTS Reporting.master.DrinkDepositReport;
DECLARE @CurrentFiscalYear INT;

SET @CurrentFiscalYear = (
    SELECT fc.fiscalyear
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -3, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

DECLARE @CurrentFiscalMonth INT;

SET @CurrentFiscalMonth = (
    SELECT fc.fiscalmonth
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -3, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

DELETE FROM Reporting.master.DrinkDepositReport
WHERE FiscalYear=@CurrentFiscalYear
AND FiscalMonth=@CurrentFiscalMonth;


WITH Invoice AS(
    SELECT fc.fiscalyear AS FiscalYear,
    fc.fiscalmonth AS FiscalMonth,
    h.invoicenumber AS InvoiceNum,
    CAST(h.invoicedate AS DATE) AS InvoiceDate,
    h.ordernumber AS OrderNum,
    h.salestype AS OrderType,
    l.linenum AS LineNum,
    CONCAT(l.itemid ,' - ',p.[name]) AS Item,
    l.qty AS SalesQty,
    l.salesunit AS SalesUnit,
    CASE WHEN l.salesunit!=p.inventoryunit THEN u.factor*l.qty ELSE l.qty END AS InvQty,
    p.inventoryunit AS InvUnit,
    CASE WHEN l.salesunit!=p.inventoryunit THEN u.factor*l.qty*p.innermultiple ELSE l.qty*p.innermultiple END AS DepositQty,
    CASE WHEN a.chargecodeprovince is null THEN aw.chargecodeprovince ELSE a.chargecodeprovince END AS ChargeProvince,
    p.chargesgroup AS ChargesGroup,
    p.chargevolume AS ChargeVolume,
    p.innermultiple AS InnerMultiple,
    l.returndispositioncodeid AS ReturnDisposition
    FROM LH_CSF_D365_Insights.master.customer_invoice_line l 
    INNER JOIN LH_CSF_D365_Insights.master.customer_invoice_header h ON l.invoicenumber=h.invoicenumber
    LEFT JOIN LH_CSF_D365_Insights.master.fiscal_period fc ON CAST(fc.startdate AS DATE)<=CAST(h.invoicedate AS DATE) AND CAST(fc.enddate AS DATE)>=CAST(h.invoicedate AS DATE)
    LEFT JOIN LH_CSF_D365_Insights.master.sales_orders_header so ON so.ordernumber=h.ordernumber
    --LEFT JOIN LH_CSF_D365_Insights.master.customers_address a ON a.locationid=h.deliverylocationid AND a.validfrom<=so.createddatetime AND a.validto>=so.createddatetime
    --LEFT JOIN LH_CSF_D365_Insights.master.warehouses_address aw ON aw.locationid=h.deliverylocationid AND aw.validfrom<=so.createddatetime AND aw.validto>=so.createddatetime
    LEFT JOIN (SELECT *,ROW_NUMBER()OVER(PARTITION BY locationid ORDER BY validto DESC) AS pick
        FROM LH_CSF_D365_Insights.master.customers_address) a 
        ON a.locationid=h.deliverylocationid AND a.pick=1
    LEFT JOIN LH_CSF_D365_Insights.master.warehouses_address aw ON aw.locationid=h.deliverylocationid AND aw.valid=1
    LEFT JOIN LH_CSF_D365_Insights.master.products p ON p.itemnumber=l.itemid
    LEFT JOIN LH_CSF_D365_Insights.master.products_unit_conversion u ON u.itemid=l.itemid AND p.inventoryunit=u.tounit AND u.fromunit=l.salesunit
    WHERE p.chargesgroup is not null  
    AND CASE WHEN a.chargecodeprovince is null THEN aw.chargecodeprovince ELSE a.chargecodeprovince END IN ('BC','AB')
),
DKFee AS (

    /*
    -- old fee lock in
    SELECT  ch.ChargeCodeProvince AS chargecodeprovince,
    RIGHT(ch.ChargesCode,LEN(ch.ChargesCode)-3) AS feetype,
    ch.ChargesCode AS chargescode,
    ch.ChargesGroup AS chargesgroup,
    ch.ChargeVolume AS chargevolume,
    ch.Unit AS unit,
    ch.InnerMultiple AS innermultiple,
    ch.[Value] AS fee
    FROM [LH_CSF_D365_Insights].master.drink_deposit_snapshot ch
    WHERE updateon='2026-01-01'
    */
    
    -- current fee
    SELECT  ch.csf_chargecodeprovince AS chargecodeprovince,
    RIGHT(cl.chargescode,LEN(cl.chargescode)-3) AS feetype,
    cl.chargescode,
    ch.itemrelation AS chargesgroup,
    cl.chargevolume,
    cl.unit,
    cl.innermultiple,
    cl.[value] AS fee
    FROM [LH_CSF_D365_Insights].[master].[customers_auto_charges_header] ch
    INNER JOIN [LH_CSF_D365_Insights].[master].[customers_auto_charges_line] cl ON ch.recid=cl.headerrecid
    WHERE ch.[level]='Line'
)

INSERT INTO Reporting.master.DrinkDepositReport (
    FiscalYear,FiscalMonth,InvoiceNum,InvoiceDate,OrderNum,OrderType,Item,SalesQty,SalesUnit,
    InvQty,InvUnit,DepositQty,ChargeProvince,ChargesGroup,ChargeVolume,InnerMultiple,ReturnDisposition,
    BOTTLE_ChargeProvince_system,CRF_ChargeProvince_system,BOTTLE_fee_calculated,CRF_fee_calculated,Charge_fee_calculated,
    BOTTLE_fee_system,CRF_fee_system,Charge_fee_system,BOTTLE_calculated,CRF_calculated,Charge_calculated,BOTTLE_system,CRF_system,Charge_system
)

SELECT FiscalYear,FiscalMonth,InvoiceNum,InvoiceDate,OrderNum,OrderType,
Item,
SalesQty,SalesUnit,
InvQty,InvUnit,DepositQty,ChargeProvince,ChargesGroup,ChargeVolume,InnerMultiple,ReturnDisposition,
LEFT(c.markupcode,2) AS BOTTLE_ChargeProvince_system,
LEFT(c2.markupcode,2) AS CRF_ChargeProvince_system,
CASE WHEN ReturnDisposition='CC' THEN 0 ELSE f.fee/InnerMultiple END AS BOTTLE_fee_calculated,
CASE WHEN ReturnDisposition='CC' THEN 0 ELSE f2.fee/InnerMultiple END AS CRF_fee_calculated,
CASE WHEN ReturnDisposition='CC' THEN 0 ELSE (f.fee+f2.fee)/InnerMultiple END AS Charge_fee_calculated,
c.value/InnerMultiple AS BOTTLE_fee_system,
c2.value/InnerMultiple AS CRF_fee_system,
(c.value+c2.value)/InnerMultiple AS Charge_fee_system,
CASE WHEN ReturnDisposition='CC' THEN NULL ELSE f.fee*i.InvQty END AS BOTTLE_calculated,
CASE WHEN ReturnDisposition='CC' THEN NULL ELSE f2.fee*i.InvQty END AS CRF_calculated,
CASE WHEN ReturnDisposition='CC' THEN NULL ELSE f.fee*i.InvQty+f2.fee*i.InvQty END AS Charge_calculated,
c.calculatedamount AS BOTTLE_system,
c2.calculatedamount AS CRF_system,
c.calculatedamount+c2.calculatedamount AS Charge_system
--INTO Reporting.master.DrinkDepositReport
FROM Invoice i 
LEFT JOIN (SELECT * FROM DKFee WHERE feetype='BOTTLE') f 
    ON i.ChargeProvince=f.chargecodeprovince AND f.chargesgroup=i.ChargesGroup AND f.chargevolume=i.ChargeVolume AND i.InnerMultiple=f.innermultiple 
LEFT JOIN (SELECT * FROM DKFee WHERE feetype='CRF*') f2
    ON i.ChargeProvince=f2.chargecodeprovince AND f2.chargesgroup=i.ChargesGroup AND f2.chargevolume=i.ChargeVolume AND i.InnerMultiple=f2.innermultiple
LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.sales_orders_auto_charges 
    WHERE reftable='Customer invoice transactions'
    AND RIGHT(markupcode,len(markupcode)-3)='BOTTLE'
    ) c ON c.invoiceid=i.InvoiceNum AND c.reflinenum=i.LineNum AND c.itemid=LEFT(i.Item,6) 
LEFT JOIN (SELECT * FROM LH_CSF_D365_Insights.master.sales_orders_auto_charges 
    WHERE reftable='Customer invoice transactions'
    AND RIGHT(markupcode,len(markupcode)-3)='CRF*'
    ) c2 ON c2.invoiceid=i.InvoiceNum AND c2.reflinenum=i.LineNum AND c2.itemid=LEFT(i.Item,6) 
WHERE i.FiscalYear=@CurrentFiscalYear
AND i.FiscalMonth=@CurrentFiscalMonth

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

DECLARE @CurrentFiscalYear INT;

SET @CurrentFiscalYear = (
    SELECT fc.fiscalyear
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -3, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

DECLARE @CurrentFiscalMonth INT;

SET @CurrentFiscalMonth = (
    SELECT fc.fiscalmonth
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -3, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

INSERT INTO Reporting.master.DrinkDepositReport (
    FiscalYear,FiscalMonth,InvoiceNum,InvoiceDate,OrderNum,OrderType,Item,SalesQty,SalesUnit,
    InvQty,InvUnit,DepositQty,ChargeProvince,ChargesGroup,ChargeVolume,InnerMultiple,ReturnDisposition,
    BOTTLE_ChargeProvince_system,CRF_ChargeProvince_system,BOTTLE_fee_calculated,CRF_fee_calculated,Charge_fee_calculated,
    BOTTLE_fee_system,CRF_fee_system,Charge_fee_system,BOTTLE_calculated,CRF_calculated,Charge_calculated,BOTTLE_system,CRF_system,Charge_system
)
SELECT DISTINCT r.FiscalYear,r.FiscalMonth,
NULL AS InvoiceNum,
d.calendar_date AS InvoiceDate,
NULL AS OrderNum,
NULL AS OrderType,
NULL AS Item,
NULL AS SalesQty,
NULL AS SalesUnit,
NULL AS InvQty,
NULL AS InvUnit,
NULL AS DepositQty,
r.ChargeProvince,
NULL AS ChargesGroup,
NULL AS ChargeVolume,
NULL AS InnerMultiple,
NULL AS ReturnDisposition,
NULL AS BOTTLE_ChargeProvince_system,
NULL AS CRF_ChargeProvince_system,
NULL AS BOTTLE_fee_calculated,
NULL AS CRF_fee_calculated,
NULL AS Charge_fee_calculated,
NULL AS BOTTLE_fee_system,
NULL AS CRF_fee_system,
NULL AS Charge_fee_system,
NULL AS BOTTLE_calculated,
NULL AS CRF_calculated,
NULL AS Charge_calculated,
NULL AS BOTTLE_system,
NULL AS CRF_system,
NULL AS Charge_system
FROM Reporting.master.DrinkDepositReport r
LEFT JOIN (
SELECT 
    f.fiscalyear,
    f.fiscalmonth,
    DATEADD(day, n.value, f.startdate) AS calendar_date
FROM master.fiscal_period f
CROSS APPLY GENERATE_SERIES(0, DATEDIFF(day, f.startdate, f.enddate)) AS n
) d ON r.FiscalYear=d.fiscalyear AND r.FiscalMonth=d.fiscalmonth
WHERE CONCAT(r.FiscalYear,r.FiscalMonth,CAST(d.calendar_date AS DATE),r.ChargeProvince) NOT IN (
    SELECT CONCAT(FiscalYear,FiscalMonth,InvoiceDate,ChargeProvince) 
    FROM Reporting.master.DrinkDepositReport
)
AND r.FiscalYear=@CurrentFiscalYear
ANd r.FiscalMonth=@CurrentFiscalMonth 
ORDER BY r.FiscalYear,r.FiscalMonth,d.calendar_date

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.master.DrinkDepositProducts;
DELETE FROM Reporting.master.DrinkDepositProducts;
INSERT INTO Reporting.master.DrinkDepositProducts(
    Subcategory,ItemCode,SearchName,ItemName,EncorpReg,AbcrcReg,InventoryUnit,ChargesGroup,ChargeVolume,InnerMultiple,UOM,Conversion

)
SELECT subcategory AS Subcategory,
itemnumber AS ItemCode,
searchname AS SearchName,
[name] AS ItemName,
p.encorpreg AS EncorpReg,
p.abcrcreg AS AbcrcReg,
inventoryunit AS InventoryUnit,
chargesgroup AS ChargesGroup,
chargevolume AS ChargeVolume,
innermultiple AS InnerMultiple,
uomseqgroupid AS UOM,
CAST(CONCAT('1 - ',STRING_AGG(CAST(factor AS INT),' - ')WITHIN GROUP (ORDER BY factor)) AS VARCHAR(100)) AS Conversion
--INTO Reporting.master.DrinkDepositProducts
FROM master.products p 
LEFT JOIN master.products_unit_conversion u ON p.itemnumber=u.itemid AND u.tounit=p.inventoryunit
wHERE p.category like '01%' AND p.subcategory not like '01-02%' --chargesgroup is not null
GROUP BY subcategory,itemnumber,searchname,[name],inventoryunit,chargesgroup,chargevolume,innermultiple,
uomseqgroupid,p.encorpreg,p.abcrcreg
order by itemnumber

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
