-- Fabric notebook source

-- METADATA ********************

-- META {
-- META   "kernel_info": {
-- META     "name": "sqldatawarehouse"
-- META   },
-- META   "dependencies": {
-- META     "warehouse": {
-- META       "default_warehouse": "ebce9a5a-4772-88cf-4219-d1795d4bcc61",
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

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year VARCHAR(4), @currperiod SMALLINT, 
    @periodstart DATE, @yearperiod VARCHAR(6),
    @targetColumn SYSNAME, @sql NVARCHAR(MAX);

SELECT
    @year = FYEAR,
    @currperiod = FPERIOD,
    @periodstart = MIN(WEEKSTART),
    @yearperiod = FYEAR * 100 + FPERIOD
FROM Reporting.snapshots.fiscalweek
WHERE @asofdate BETWEEN WEEKSTART AND WEEKEND
GROUP BY FYEAR, FPERIOD;

IF @asofdate != @periodStart
BEGIN
    PRINT 'Skip update';
    RETURN;
END;

SET @targetColumn =
    QUOTENAME('owner' + RIGHT('0' + CAST(@currperiod AS VARCHAR(2)), 2) + 'name');

SET @sql = N'
WITH InactiveCust AS (
    SELECT 
        yearperiod,
        accountnum,
        employeeresponsible,
        CASE 
            WHEN employeeresponsible IN (''Admin Thl'', ''Admin THL'') THEN
                MAX(
                    CASE 
                        WHEN employeeresponsible NOT IN (''Admin Thl'', ''Admin THL'') 
                        THEN employeeresponsible 
                    END
                ) OVER (
                    PARTITION BY accountnum
                    ORDER BY yearperiod
                    ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
                )
            ELSE employeeresponsible
        END AS pickedsalesperson
    FROM Reporting.snapshots.customershist
)

UPDATE b
SET b.' + @targetColumn + ' = b2.ownernameUPDATE
FROM Reporting.snapshots.budgetori b
INNER JOIN (
    SELECT
        b.searchname, b.site, b.type,
        b.attribute, b.code,
        CASE
            WHEN b.searchname LIKE ''NEW%'' THEN w.name
            WHEN c.employeeresponsible IN (''Admin Thl'', ''Admin THL'') 
                THEN ic.pickedsalesperson
            ELSE c.employeeresponsible
        END AS ownernameUPDATE
    FROM Reporting.snapshots.budgetori b
    LEFT JOIN LH_CSF_D365_Insights.master.customers c
        ON c.accountnum = b.searchname
    LEFT JOIN InactiveCust ic
        ON ic.accountnum = b.searchname
        AND ic.yearperiod = ' + @yearperiod + '
    LEFT JOIN LH_CSF_D365_Insights.master.workers w
        ON b.searchname LIKE ''NEW%''
        AND SUBSTRING(b.searchname,5,LEN(b.searchname)) = REPLACE(w.name,'' '','''')
    WHERE b.year = ' + @year + '
) b2
    ON b.year = ' + @year + '
    AND b.searchname = b2.searchname
    AND b.site = b2.site
    AND b.type = b2.type
    AND b.attribute = b2.attribute
    AND b.code = b2.code
WHERE b.' + @targetColumn + ' = ''TBD'';
';

EXEC sys.sp_executesql @sql;


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }
