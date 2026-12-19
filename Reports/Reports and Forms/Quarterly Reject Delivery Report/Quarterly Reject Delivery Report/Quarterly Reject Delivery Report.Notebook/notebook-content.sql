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
-- META           "id": "ebce9a5a-4772-88cf-4219-d1795d4bcc61",
-- META           "type": "Datawarehouse"
-- META         },
-- META         {
-- META           "id": "bab79c5a-9e28-4d56-9143-a3a8d74d6c49",
-- META           "type": "Lakewarehouse"
-- META         }
-- META       ]
-- META     }
-- META   }
-- META }

-- CELL ********************


DECLARE @CurrentFiscalQuarter VARCHAR;

SET @CurrentFiscalQuarter = (
    SELECT CONCAT(fc.fiscalyear,'-Q',fc.quarter)
    FROM [LH_CSF_D365_Insights].[master].[fiscal_period] fc
    WHERE DATEADD(DAY, -7, CAST(GETDATE() AS DATE)) BETWEEN startdate AND enddate
);

--DROP TABLE IF EXISTS Reporting.master.QuarterlyRejectDeliveryReport;

DELETE FROM Reporting.master.QuarterlyRejectDeliveryReport
WHERE FiscalQuarter>=@CurrentFiscalQuarter;

INSERT INTO Reporting.master.QuarterlyRejectDeliveryReport
SELECT CONCAT(f.fiscalyear,'-Q',f.quarter) AS FiscalQuarter,
CAST(CONCAT(FORMAT(f.startdate,'yyyy MMM dd'),' - ',FORMAT(f.enddate,'MMM dd')) AS VARCHAR(25)) AS QuarterDesc,
h.CompanySite,h.AccountNumber,
p.USERID AS PickerID,p.PICKER AS PickerName,h.AssignTo AS DriverName,h.DLDate AS DeliveryDate,
h.InvoiceNumber,h.OrderNumber,d.SKU,
d.ItemDesc,d.Quantity,d.UnitOfMeasure,d.RejectQuantity,d.ItemRejectReason
--INTO Reporting.master.QuarterlyRejectDeliveryReport
FROm wms.RouteDetrackDLD d
LEFT JOIN wms.RouteDetrackDLH h ON d.DLHId=h.Id
LEFT JOIN wms.PICKORDR p ON p.PACKSLIP=h.OrderNumber
LEFT JOIN (
	SELECT fiscalyear,quarter, MIN(startdate) AS startdate,MAX(enddate) AS enddate
	FROM master.fiscal_period
	GROUP BY fiscalyear,quarter
	) f ON f.startdate<=h.DLDate AND f.enddate>=h.DLDate
WHERE d.RejectQuantity>0
AND CONCAT(f.fiscalyear,'-Q',f.quarter)>=@CurrentFiscalQuarter

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
