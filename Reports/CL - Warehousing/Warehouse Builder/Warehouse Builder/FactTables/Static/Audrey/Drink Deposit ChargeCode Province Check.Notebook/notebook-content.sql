-- Fabric notebook source

-- METADATA ********************

-- META {
-- META   "kernel_info": {
-- META     "name": "sqldatawarehouse"
-- META   },
-- META   "dependencies": {
-- META     "lakehouse": {
-- META       "default_lakehouse_name": "",
-- META       "default_lakehouse_workspace_id": "",
-- META       "known_lakehouses": []
-- META     }
-- META   }
-- META }

-- CELL ********************


SELECT
    so.ordernumber,
    so.custaccount,
    h.invoicenumber,
    h.deliverylocationid,
    a.chargecodeprovince AS CustomerProvince,
    aw.chargecodeprovince AS WarehouseProvince,
    CASE
        WHEN a.chargecodeprovince IS NULL
        THEN aw.chargecodeprovince
        ELSE a.chargecodeprovince
    END AS ChargeProvinceUsed
FROM LH_CSF_D365_Insights.master.sales_orders_header so
LEFT JOIN LH_CSF_D365_Insights.master.customer_invoice_header h
    ON h.ordernumber = so.ordernumber
LEFT JOIN (
    SELECT *,
           ROW_NUMBER() OVER (
               PARTITION BY locationid
               ORDER BY validto DESC
           ) AS pick
    FROM LH_CSF_D365_Insights.master.customers_address
) a
    ON a.locationid = h.deliverylocationid
   AND a.pick = 1
LEFT JOIN LH_CSF_D365_Insights.master.warehouses_address aw
    ON aw.locationid = h.deliverylocationid
   AND aw.valid = 1
WHERE so.ordernumber = 'SO00172915';


SELECT * FROM LH_CSF_D365_Insights.master.customers_address
WHERE accountnum = 'C003416'


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
