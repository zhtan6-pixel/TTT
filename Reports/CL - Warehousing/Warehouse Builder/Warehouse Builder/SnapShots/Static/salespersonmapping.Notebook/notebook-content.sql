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

DROP TABLE IF EXISTS Reporting.snapshots.salespersonmapping;

WITH

Dataset AS (

SELECT DISTINCT 
	'AB' AS [site],
	RTRIM([CODESLSP]) AS [salespersoncode],
	(CASE WHEN CHARINDEX(' ', MAPNAME) <> 0 

		THEN LEFT(MAPNAME, 1) + 
			 LOWER(SUBSTRING(MAPNAME, 2, CHARINDEX(' ', MAPNAME) - 1)) + 
			 SUBSTRING(MAPNAME, CHARINDEX(' ', MAPNAME) + 1, 1) + 
			 LOWER(SUBSTRING(MAPNAME, CHARINDEX(' ', MAPNAME) + 2, LEN(MAPNAME)))
		ELSE LEFT(MAPNAME, 1) + LOWER(SUBSTRING(MAPNAME, 2, LEN(MAPNAME)))

	END) AS [salesperson]
FROM [LH_CSF_D365_Insights].[candasnapshots].[ARSAPMAP]
WHERE LEFT([CODESLSP], 1) NOT IN ('C', 'D', 'E') AND RTRIM([CODESLSP]) <> 'ZBC'

UNION ALL

SELECT DISTINCT 
	'BC' AS [site],
	RTRIM([CODESLSP]) AS [salespersoncode],
	(CASE WHEN CHARINDEX(' ', MAPNAME) <> 0 

		THEN LEFT(MAPNAME, 1) + 
			 LOWER(SUBSTRING(MAPNAME, 2, CHARINDEX(' ', MAPNAME) - 1)) + 
			 SUBSTRING(MAPNAME, CHARINDEX(' ', MAPNAME) + 1, 1) + 
			 LOWER(SUBSTRING(MAPNAME, CHARINDEX(' ', MAPNAME) + 2, LEN(MAPNAME)))
		ELSE LEFT(MAPNAME, 1) + LOWER(SUBSTRING(MAPNAME, 2, LEN(MAPNAME)))

	END) AS [salesperson]
FROM [LH_CSF_D365_Insights].[candasnapshots].[ARSAPMAP]
WHERE LEFT([CODESLSP], 1) NOT IN ('C', 'D', 'E') AND RTRIM([CODESLSP]) <> 'ZAB'

UNION ALL

SELECT DISTINCT 
	'ON' AS [site],
	RTRIM([CODESLSP]) AS [salespersoncode],
	(CASE WHEN CHARINDEX(' ', MAPNAME) <> 0 

		THEN LEFT(MAPNAME, 1) + 
			 LOWER(SUBSTRING(MAPNAME, 2, CHARINDEX(' ', MAPNAME) - 1)) + 
			 SUBSTRING(MAPNAME, CHARINDEX(' ', MAPNAME) + 1, 1) + 
			 LOWER(SUBSTRING(MAPNAME, CHARINDEX(' ', MAPNAME) + 2, LEN(MAPNAME)))
		ELSE LEFT(MAPNAME, 1) + LOWER(SUBSTRING(MAPNAME, 2, LEN(MAPNAME)))

	END) AS [salesperson]
FROM [LH_CSF_D365_Insights].[sixsnapshots].[ARSAPMAP]
WHERE LEFT([CODESLSP], 1) NOT IN ('C', 'D', 'E')

UNION ALL

SELECT
	'ON' AS [site],
	'HBORH' AS [salespersoncode],
	'Roddy Hui' AS [salesperson]

UNION ALL

SELECT
	'ON' AS [site],
	'OMOJD' AS [salespersoncode],
	'Jayden Chan' AS [salesperson]

UNION ALL

SELECT
	'ON' AS [site],
	'SFOJD' AS [salespersoncode],
	'Jayden Chan' AS [salesperson]

UNION ALL

SELECT
	'ON' AS [site],
	'FSOO' AS [salespersoncode],
	'Office' AS [salesperson]

UNION ALL

SELECT
	'ON' AS [site],
	'SFOO' AS [salespersoncode],
	'Office' AS [salesperson]
)


SELECT 
	RTRIM([site]) AS [site],
	RTRIM([salesperson]) AS [salesperson],
	RTRIM([salespersoncode]) AS [salespersoncode]
INTO Reporting.snapshots.salespersonmapping
FROM Dataset


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- CELL ********************

WITH 
transactions AS (
    SELECT * FROM (
        VALUES
            (9, 3,  '2020-03-20', 150),
            (10, 4, '2020-03-20', 150),
            (11, 5, '2020-03-20', 150),
            (1, 1,  '2020-01-15', 150),
            (2, 1,  '2020-02-10', 150),
            (3, 2,  '2020-01-16', 150),
            (4, 2,  '2020-02-25', 150),
            (5, 3,  '2020-01-10', 150),
            (6, 3,  '2020-02-20', 150),
            (7, 4,  '2020-01-20', 150),
            (8, 5,  '2020-02-20', 150)
    ) AS t(order_id, cust_id, order_date, amount)
),

-- Cohort của từng khách hàng
CustomerCohort AS (
    SELECT 
        cust_id,
        MIN(DATEPART(YEAR, order_date)) AS FirstYear,
        MIN(DATEPART(MONTH, order_date)) AS FirstMonth,
        MIN(order_date) AS FirstInvoiceDateEver
    FROM transactions
    GROUP BY cust_id
),

-- Activity theo tháng
CustomerMonthActivity AS (
    SELECT 
        cust_id,
        DATEPART(YEAR, order_date) AS activity_year,
        DATEPART(MONTH, order_date) AS activity_month,
        MIN(order_date) AS FirstInvoiceDateInMonth,
        MAX(order_date) AS LastInvoiceDateInMonth,
        COUNT(*) AS InvoiceCountInMonth,
        SUM(amount) AS TotalAmountInMonth
    FROM transactions
    GROUP BY cust_id, DATEPART(YEAR, order_date), DATEPART(MONTH, order_date)
),

-- Tạo 3 tháng follow-up cho mỗi cohort
CohortFollowUp AS (
    SELECT 
        cc.cust_id,
        cc.FirstYear,
        cc.FirstMonth,
        cc.FirstInvoiceDateEver,
        
        -- Tạo các tháng follow-up: 0 (tháng đầu), 1, 2, 3
        f.months_after_cohort,
        
        -- Tính năm và tháng của follow-up
        CASE 
            WHEN cc.FirstMonth + f.months_after_cohort <= 12 
            THEN cc.FirstYear
            ELSE cc.FirstYear + 1
        END AS follow_up_year,
        
        CASE 
            WHEN cc.FirstMonth + f.months_after_cohort <= 12 
            THEN cc.FirstMonth + f.months_after_cohort
            ELSE cc.FirstMonth + f.months_after_cohort - 12
        END AS follow_up_month
    FROM CustomerCohort cc
    CROSS APPLY (
        VALUES (0), (1), (2), (3)  
    ) AS f(months_after_cohort)
)

-- Kết hợp với activity
SELECT 
    cf.cust_id,
    CONCAT(cf.FirstYear, '-', RIGHT('00' + CAST(cf.FirstMonth AS VARCHAR(2)), 2)) AS Cohort,
    cf.months_after_cohort,
    CONCAT(cf.follow_up_year, '-', RIGHT('00' + CAST(cf.follow_up_month AS VARCHAR(2)), 2)) AS FollowUpMonth,
    
    cma.activity_year,
    cma.activity_month,
    cma.FirstInvoiceDateInMonth,
    cma.LastInvoiceDateInMonth,
    cma.InvoiceCountInMonth,
    cma.TotalAmountInMonth,
    
    -- NewCustomer flag (tháng đầu tiên)
    CASE WHEN cf.months_after_cohort = 0 THEN 1 ELSE 0 END AS NewCustomer,
    
    -- Retain flag (có activity và không phải tháng đầu)
    CASE 
        WHEN cma.cust_id IS NOT NULL AND cf.months_after_cohort > 0 THEN 1
        ELSE 0
    END AS Retain,
    
    -- Kiểm tra xem follow-up month có tồn tại trong data không
    CASE 
        WHEN cf.months_after_cohort > 0 AND cma.cust_id IS NULL THEN 'Churned'
        WHEN cf.months_after_cohort > 0 AND cma.cust_id IS NOT NULL THEN 'Retained'
        WHEN cf.months_after_cohort = 0 THEN 'New'
        ELSE 'No Data'
    END AS Status
    
FROM CohortFollowUp cf
LEFT JOIN CustomerMonthActivity cma 
    ON cf.cust_id = cma.cust_id
    AND cf.follow_up_year = cma.activity_year
    AND cf.follow_up_month = cma.activity_month

ORDER BY cf.cust_id, cf.months_after_cohort;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

WITH 
transactions AS (
    SELECT * FROM (
        VALUES
            (9, 3,  '2020-03-20', 150),
            (10, 4, '2020-03-20', 150),
            (11, 5, '2020-03-20', 150),
            (1, 1,  '2020-01-15', 150),
            (2, 1,  '2020-02-10', 150),
            (3, 2,  '2020-01-16', 150),
            (4, 2,  '2020-02-25', 150),
            (5, 3,  '2020-01-10', 150),
            (6, 3,  '2020-02-20', 150),
            (7, 4,  '2020-01-20', 150),
            (8, 5,  '2020-02-20', 150)
    ) AS t(order_id, cust_id, order_date, amount)
),

-- Cohort của từng khách hàng
CustomerCohort AS (
    SELECT 
        cust_id,
        MIN(DATEPART(YEAR, order_date)) AS FirstYear,
        MIN(DATEPART(MONTH, order_date)) AS FirstMonth,
        MIN(order_date) AS FirstInvoiceDateEver
    FROM transactions
    GROUP BY cust_id
),

-- Activity theo tháng
CustomerMonthActivity AS (
    SELECT 
        cust_id,
        DATEPART(YEAR, order_date) AS activity_year,
        DATEPART(MONTH, order_date) AS activity_month,
        MIN(order_date) AS FirstInvoiceDateInMonth,
        MAX(order_date) AS LastInvoiceDateInMonth,
        COUNT(*) AS InvoiceCountInMonth,
        SUM(amount) AS TotalAmountInMonth
    FROM transactions
    GROUP BY cust_id, DATEPART(YEAR, order_date), DATEPART(MONTH, order_date)
)


    SELECT 
        cc.cust_id,
        cc.FirstYear,
        cc.FirstMonth,
        cc.FirstInvoiceDateEver,
        
        -- Tạo các tháng follow-up: 0 (tháng đầu), 1, 2, 3
        f.months_after_cohort,
        
        -- Tính năm và tháng của follow-up
        CASE 
            WHEN cc.FirstMonth + f.months_after_cohort <= 12 
            THEN cc.FirstYear
            ELSE cc.FirstYear + 1
        END AS follow_up_year,
        
        CASE 
            WHEN cc.FirstMonth + f.months_after_cohort <= 12 
            THEN cc.FirstMonth + f.months_after_cohort
            ELSE cc.FirstMonth + f.months_after_cohort - 12
        END AS follow_up_month
    FROM CustomerCohort cc
    CROSS APPLY (
        VALUES (0), (1), (2), (3)  
    ) AS f(months_after_cohort)


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

WITH 
transactions AS (
    SELECT * FROM (
        VALUES
            (9, 3,  '2020-03-20', 150),
            (10, 4, '2020-03-20', 150),
            (11, 5, '2020-03-20', 150),
            (1, 1,  '2020-01-15', 150),
            (2, 1,  '2020-02-10', 150),
            (3, 2,  '2020-01-16', 150),
            (4, 2,  '2020-02-25', 150),
            (5, 3,  '2020-01-10', 150),
            (6, 3,  '2020-02-20', 150),
            (7, 4,  '2020-01-20', 150),
            (8, 5,  '2020-02-20', 150)
    ) AS t(order_id, cust_id, order_date, amount)
)

select --month(a.order_date), a.cust_id 
 month(this_month.order_date) month_date, count(last_month.cust_id) from transactions this_month
left join transactions last_month on this_month.cust_id=last_month.cust_id and datediff(month, last_month.order_date, this_month.order_date)=1
group by  month(this_month.order_date)


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
