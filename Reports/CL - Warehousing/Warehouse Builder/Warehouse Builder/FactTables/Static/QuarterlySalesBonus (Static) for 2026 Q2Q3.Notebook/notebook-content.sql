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

-- MARKDOWN ********************

-- ###### QuarterlySalesBonus_Budget

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.QuarterlySalesBonus_Budget

TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_Budget

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 28, WEEKEND);


WITH

FISCALWEEK AS (
SELECT DISTINCT
	[FYEAR] * 100 + [FPERIOD] AS [yearperiod],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FQUARTER] = @quarter
), 

Cust AS (
SELECT 
	[Business Unit], [Customer Account],[Type], [Banner]
FROM [Reporting].[datamart].[Customers]
),

Manager AS (                                  
SELECT  
	[Customer Account], [Manager]
FROM Reporting.datamart.CustManagers
WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')                        ---for Eunice Tsange's 

),         


Bud AS (
	SELECT 
		CAST([period] AS SMALLINT) AS [Period], [Site], 
		[Customer Account], [Salesperson],
		ISNULL([Net Sales], 0) AS [Budget Sales],
		ISNULL([Net Profit], 0) AS [Budget Profit]
	FROM (
		SELECT
			[year] * 100 + [period] AS [YearPeriod], 
			[site] AS [Site],
			[searchname] AS [Customer Account],
			[salesperson] AS [Salesperson], 
			[type] AS [Type],
			[attribute] AS [Attribute],
			[amount] AS [Amount]
		FROM [Reporting].snapshots.[budgetori]
		CROSS APPLY (
			VALUES
				('01', owner01name, netperd01),
				('02', owner02name, netperd02),
				('03', owner03name, netperd03),
				('04', owner04name, netperd04),
				('05', owner05name, netperd05),
				('06', owner06name, netperd06),
				('07', owner07name, netperd07),
				('08', owner08name, netperd08),
				('09', owner09name, netperd09),
				('10', owner10name, netperd10),
				('11', owner11name, netperd11),
				('12', owner12name, netperd12),
				('13', owner13name, netperd13)
		) AS T0 ([period], [salesperson], [amount])
		WHERE 
			[type] = 'S' AND [code] = 'BUD' AND [year] = @year 
	) AS B4BUDGET 
	PIVOT ( SUM([Amount]) FOR [Attribute] IN ([Net Sales], [Net Profit]) ) AS PIVBUDGET
	INNER JOIN FISCALWEEK ON [YearPeriod] = [yearperiod]
),

Enriched AS (      
SELECT  
	[Period], b.[Customer Account], 
	(CASE WHEN b.[Salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE b.[Salesperson] END) AS [Salesperson], 
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'ON'        --Is this logic still work?6.11
		ELSE [Business Unit]		
	END) AS [Business Unit],
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'Food Service'
		ELSE [Type]		
	END) AS [Type],
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'OTHER'
		ELSE [Banner]
	END) AS [Banner],
	(CASE
		WHEN b.[Customer Account] LIKE 'NEW.%' THEN 'Kenneth Look'  
		WHEN b.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager], 
	SUM([Budget Sales]) AS [Budget Sales],
    SUM([Budget Profit]) AS [Budget Profit]
FROM Bud b
LEFT JOIN Cust c
	ON b.[Customer Account] = c.[Customer Account]
LEFT JOIN Manager m
	ON b.[Customer Account] = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = (CASE WHEN b.[Salesperson] = 'Cco' THEN 'Calvin Liu' ELSE b.[Salesperson] END)
--WHERE b.[Customer Account] 
--	NOT IN (SELECT DISTINCT
--				b.searchname
--			FROM Reporting.snapshots.customershist c
--			LEFT JOIN [Reporting].snapshots.[budgetori] b
--				ON b.searchname = c.accountnum
--				AND yearperiod = '202603'
--			WHERE [year] = '2026' AND employeeresponsible LIKE 'Admin%')

GROUP BY 
	[Period], [Business Unit], b.[Customer Account], b.[Salesperson], 
	[Manager], [Type], [Banner], [Sales Manager]
)



INSERT INTO Reporting.datamart.QuarterlySalesBonus_Budget 

SELECT 
    [Business Unit], 
    [Banner], 
    [Type],
    [Salesperson], 
    [Sales Manager], 
    [Period],
    SUM([Budget Sales]) AS [Budget Sales],
    SUM([Budget Profit]) AS [Budget Profit]
--INTO Reporting.datamart.QuarterlySalesBonus_Budget
FROM Enriched
GROUP BY 
	[Business Unit], [Banner], [Type],
	[Salesperson], [Sales Manager], [Period]



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- MARKDOWN ********************

-- ###### QuarterlySalesBonus_GLSalesDeduction

-- CELL ********************

--SALES - GL ACCOUNT

--DROP TABLE IF EXISTS Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction;

TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT, @periodstart SMALLINT, @periodend SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 28, WEEKEND);

SELECT
	@periodstart = MIN(FPERIOD),
	@periodend = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;

WITH 

Salesper AS (
SELECT DISTINCT 
	(CASE WHEN c.employeeresponsible = 'Calvin Liu' THEN 'CalvinLiu - Cco' ELSE c.employeeresponsible END) AS employeeresponsible, 
	d.[banner], 
    d.[businessunit],
    d.[types], 
    (CASE WHEN [Manager] IS NULL THEN t.[Sales Manager] ELSE [Manager] END) AS [manager]
FROM [LH_CSF_D365_Insights].[master].customers c
LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d
	ON dimensionid = defaultdimension
LEFT JOIN Reporting.datamart.CustManagers m
    ON [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	AND accountnum = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] != 'Eunice Tsang'
	AND t.[Salesperson] = (CASE WHEN c.employeeresponsible = 'Calvin Liu' THEN 'CalvinLiu - Cco' ELSE c.employeeresponsible END)
WHERE c.employeeresponsible IS NOT NULL AND custclassification != 'Staff'
),

DealSheet AS (         ----this is using national business unit from leger dimension to match customer's business unit financial dimension
SELECT 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], 
	[Period], [Salesperson], [Sales Manager], Amount/NULLIF(SalesperCnt,0) AS Amount
FROM (
SELECT 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], 
	[Period], employeeresponsible AS [Salesperson], [manager] AS [Sales Manager],
	COUNT(employeeresponsible) OVER (PARTITION BY [Business Unit], [Banner], [Period]) AS [SalesperCnt],
	SUM([Amount]) AS [Amount]
FROM (
	SELECT	
		(CASE 
			WHEN l.[banner] IN 
					(SELECT DISTINCT d.[banner] FROM [LH_CSF_D365_Insights].[master].customers c
					 LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d ON dimensionid = defaultdimension
					 WHERE d.[businessunit] = 'National') THEN 'National'
			ELSE l.[businessunit]
		END) AS [Business Unit], 
		[banner] AS [Banner], [types] AS [Type],
		LEFT(ledgeraccount, 6) AS [GL Account],
		'Deal Sheet' AS [GL Account Name],
		CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period], 
		accountingcurrencyamount AS [Amount]
	FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
	LEFT JOIN [LH_CSF_D365_Insights].[master].[ledger_dimension] l
		ON l.ledgerdimensionid = v.ledgerdimension
	WHERE 
		LEFT(ledgeraccount, 6) IN ('200240', '200260') AND fiscalyear = @year
		AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) BETWEEN @periodstart AND @periodend
	) a
	LEFT JOIN Salesper s
		ON a.[Business Unit] = s.[businessunit]
		AND a.[Banner] = s.[banner] AND a.[Type] = s.[types]
	GROUP BY 
		[Business Unit], [Banner], employeeresponsible, [Type],
		[GL Account], [GL Account Name], [Period], [manager]
) b
),


SalesDisc AS (
SELECT
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], [Period], src.[Salesperson], 
	(CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END) AS [Sales Manager], 
	SUM([Amount]) AS [Amount]
FROM (
SELECT 
    (CASE 
		WHEN d.[banner] IN 
				(SELECT DISTINCT d.[banner] FROM [LH_CSF_D365_Insights].[master].customers c
				 LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d ON dimensionid = defaultdimension
				 WHERE d.[businessunit] = 'National') THEN 'National'
		ELSE d.[businessunit]
	END) AS [Business Unit], d.[banner] AS [Banner], d.[types] AS [Type], ct.accountnum AS [Customer Account],
	(CASE
		WHEN (CASE WHEN ih.salesresponsible IS NULL THEN ch.[employeeresponsible] ELSE ih.salesresponsible END) ='Calvin Liu'
			THEN 'CalvinLiu - Cco' ELSE (CASE WHEN ih.salesresponsible IS NULL THEN ch.[employeeresponsible] ELSE ih.salesresponsible END)
	END) AS Salesperson, 
    LEFT([ledgeraccount], 6) AS [GL Account], 'Sales Disc' AS [GL Account Name],
	CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period], accountingcurrencyamount AS [Amount]
FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
LEFT JOIN [LH_CSF_D365_Insights].[master].[customer_transactions] ct
    ON v.[voucher] = ct.[voucher]
LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d
	ON dimensionid = ct.defaultdimension
LEFT JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header ih
    ON transtype = 'Sales order'
    AND ct.invoice  = ih.invoicenumber
LEFT JOIN [Reporting].snapshots.customershist ch
    ON transtype != 'Sales order'
	AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) = CAST(RIGHT([yearperiod], 2) AS SMALLINT)
    AND ct.accountnum  = ch.accountnum
WHERE 
    LEFT(ledgeraccount, 6) IN ('200160', '200180') AND fiscalyear = @year
    AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) BETWEEN @periodstart AND @periodend
) src
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON src.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = src.[Salesperson]
GROUP BY 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], [Period], src.[Salesperson], 
	(CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END)
),

SalesMisc AS (
SELECT
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], [Period], src.[Salesperson], 
	(CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END) AS [Sales Manager], 
	SUM([Amount]) AS [Amount]
FROM (
SELECT 
    (CASE 
		WHEN d.[banner] IN 
				(SELECT DISTINCT d.[banner] FROM [LH_CSF_D365_Insights].[master].customers c
				 LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d ON dimensionid = defaultdimension
				 WHERE d.[businessunit] = 'National') THEN 'National'
		ELSE d.[businessunit]
	END) AS [Business Unit], d.[banner] AS [Banner], d.[types] AS [Type], ct.accountnum AS [Customer Account],
	(CASE
		WHEN (CASE WHEN ih.salesresponsible IS NULL THEN ch.[employeeresponsible] ELSE ih.salesresponsible END) ='Calvin Liu'
			THEN 'CalvinLiu - Cco' ELSE (CASE WHEN ih.salesresponsible IS NULL THEN ch.[employeeresponsible] ELSE ih.salesresponsible END)
	END) AS Salesperson, 
    LEFT([ledgeraccount], 6) AS [GL Account], 'Sales Misc' AS [GL Account Name],
	CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period], accountingcurrencyamount AS [Amount]
FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
LEFT JOIN [LH_CSF_D365_Insights].[master].[customer_transactions] ct
    ON v.[voucher] = ct.[voucher]
LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d
	ON dimensionid = ct.defaultdimension
LEFT JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header ih
    ON transtype = 'Sales order'
    AND ct.invoice  = ih.invoicenumber
LEFT JOIN [Reporting].snapshots.customershist ch
    ON transtype != 'Sales order'
	AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) = CAST(RIGHT([yearperiod], 2) AS SMALLINT)
    AND ct.accountnum  = ch.accountnum
WHERE 
    LEFT(ledgeraccount, 6) IN ('200120') AND fiscalyear = @year
    AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) BETWEEN @periodstart AND @periodend
) src
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON src.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = src.[Salesperson]
GROUP BY 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], [Period], src.[Salesperson], 
	(CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END)
),

AddRebates AS (  ------------this is using national business unit from leger dimension to match customer's business unit financial dimension
SELECT 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], 
	[Period], [Salesperson], [Sales Manager], Amount/NULLIF(SalesperCnt,0) AS Amount
FROM (
SELECT 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], 
	[Period], employeeresponsible AS [Salesperson], [manager] AS [Sales Manager],
	COUNT(employeeresponsible) OVER (PARTITION BY [Business Unit], [Banner], [Period]) AS [SalesperCnt],
	SUM([Amount]) AS [Amount]
FROM (
		SELECT	
			(CASE 
				WHEN l.[banner] IN 
						(SELECT DISTINCT d.[banner] FROM [LH_CSF_D365_Insights].[master].customers c
						 LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d ON dimensionid = defaultdimension
						 WHERE d.[businessunit] = 'National') THEN 'National'
				WHEN l.[banner] = 'RCWC' THEN 'BC' ELSE l.[businessunit]
			END) AS [Business Unit], 
			[banner] AS [Banner], [types] AS [Type],
			LEFT(ledgeraccount, 6) AS [GL Account],
			'Add Rebates' AS [GL Account Name],
			CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period], 
			accountingcurrencyamount AS [Amount]
		FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
		LEFT JOIN [LH_CSF_D365_Insights].[master].[ledger_dimension] l
			ON l.ledgerdimensionid = v.ledgerdimension
		WHERE 
			LEFT(ledgeraccount, 6) IN ('200200') 
			AND transactiontype IS NOT NULL -- take out system calculated SO rebate
			AND (description not like 'PwBIAdj%' OR description is null) -- take out return SO rebate
			AND fiscalyear = @year 
			AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) BETWEEN @periodstart AND @periodend
	) a
	LEFT JOIN Salesper s
		ON a.[Business Unit] = s.[businessunit]
		AND a.[Banner] = s.[banner] AND a.[Type] = s.[types]
	GROUP BY 
		[Business Unit], [Banner], employeeresponsible, [Type],
		[GL Account], [GL Account Name], [Period], [manager]
	HAVING SUM([Amount])!=0
) b

),

/*BadDebt AS (

-- 1. MAPPED 
SELECT
    [Business Unit],
    [Banner],
    [Type],
    [GL Account],
    [GL Account Name],
    [Period],
    src.[Salesperson], 
    (CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END) AS [Sales Manager], 
    SUM([Amount]) AS [Amount]
FROM (
    SELECT 
        (CASE 
            WHEN d.[banner] IN 
                (SELECT DISTINCT d.[banner] 
                 FROM [LH_CSF_D365_Insights].[master].customers c
                 LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d 
                    ON dimensionid = defaultdimension
                 WHERE d.[businessunit] = 'National') 
            THEN 'National'
            ELSE d.[businessunit]
        END) AS [Business Unit], 
        d.[banner] AS [Banner], 
        d.[types] AS [Type], 
        ct.accountnum AS [Customer Account],

        (CASE
            WHEN (CASE WHEN ih.salesresponsible IS NULL 
                       THEN ch.[employeeresponsible] 
                       ELSE ih.salesresponsible END) = 'Calvin Liu'
            THEN 'CalvinLiu - Cco'
            ELSE (CASE WHEN ih.salesresponsible IS NULL 
                       THEN ch.[employeeresponsible] 
                       ELSE ih.salesresponsible END)
        END) AS Salesperson, 

        LEFT([ledgeraccount], 6) AS [GL Account], 
        'Bad Debt' AS [GL Account Name],

        CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period], 
        accountingcurrencyamount AS [Amount]

    FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
    LEFT JOIN [LH_CSF_D365_Insights].[master].[customer_transactions] ct
        ON v.[voucher] = ct.[voucher]
    LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d
        ON dimensionid = ct.defaultdimension
    LEFT JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header ih
        ON transtype = 'Sales order'
        AND ct.invoice = ih.invoicenumber
    LEFT JOIN [Reporting].snapshots.customershist ch
        ON transtype != 'Sales order'
        AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) = CAST(RIGHT([yearperiod], 2) AS SMALLINT)
        AND ct.accountnum = ch.accountnum

    WHERE 
        LEFT(ledgeraccount, 6) = '250000'
        AND ct.accountnum IS NOT NULL   --  only mapped
        AND fiscalyear = @year
        AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) 
            BETWEEN @periodstart AND @periodend
) src

LEFT JOIN (
    SELECT [Customer Account], [Manager]
    FROM Reporting.datamart.CustManagers
    WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
) mgr
    ON src.[Customer Account] = mgr.[Customer Account]

LEFT JOIN Reporting.datamart.SalesTeams t
    ON t.[Salesperson] <> 'Eunice Tsang'
    AND t.[Salesperson] = src.[Salesperson]

GROUP BY 
    [Business Unit], 
    [Banner], 
    [Type], 
    [GL Account], 
    [GL Account Name], 
    [Period], 
    src.[Salesperson], 
    (CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END)


UNION ALL


-- 2. UNMAPPED (fallback like DealSheet)
SELECT 
    [Business Unit], 
    [Banner], 
    [Type],
    [GL Account], 
    [GL Account Name],
    [Period], 
    employeeresponsible AS [Salesperson], 
    [manager] AS [Sales Manager], 
    Amount / SalesperCnt AS Amount
FROM (
    SELECT 
        a.[Business Unit], 
        a.[Banner], 
        a.[Type],
        a.[GL Account], 
        a.[GL Account Name],
        a.[Period],
        s.employeeresponsible,
        s.[manager],
        COUNT(s.employeeresponsible) OVER (
            PARTITION BY a.[Business Unit], a.[Banner], a.[Period]
        ) AS SalesperCnt,
        SUM(a.[Amount]) AS Amount
    FROM (
        SELECT    
            (CASE 
                WHEN l.[banner] IN 
                    (SELECT DISTINCT d.[banner] 
                     FROM [LH_CSF_D365_Insights].[master].customers c
                     LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d 
                        ON dimensionid = defaultdimension
                     WHERE d.[businessunit] = 'National') 
                THEN 'National'
                ELSE l.[businessunit]
            END) AS [Business Unit], 
            l.[banner] AS [Banner], 
            l.[types] AS [Type],
            LEFT(ledgeraccount, 6) AS [GL Account],
            'Bad Debt' AS [GL Account Name],
            CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period],
            accountingcurrencyamount AS [Amount]

        FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
        LEFT JOIN [LH_CSF_D365_Insights].[master].[ledger_dimension] l
            ON l.ledgerdimensionid = v.ledgerdimension

        LEFT JOIN [LH_CSF_D365_Insights].[master].[customer_transactions] ct
            ON v.[voucher] = ct.[voucher]

        WHERE 
            LEFT(ledgeraccount, 6) = '250000'
            AND ct.accountnum IS NULL   -- fallback only
            AND fiscalyear = @year
            AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) 
                BETWEEN @periodstart AND @periodend
    ) a

    LEFT JOIN Salesper s
        ON a.[Business Unit] = s.[businessunit]
        AND a.[Banner] = s.[banner]
        AND a.[Type] = s.[types]

    GROUP BY 
        a.[Business Unit], 
        a.[Banner], 
        a.[Type],
        a.[GL Account], 
        a.[GL Account Name],
        a.[Period],
        s.employeeresponsible,
        s.[manager]
) x
),
*/
Combined AS (

SELECT * FROM AddRebates

UNION ALL

SELECT * FROM SalesDisc

UNION ALL

SELECT * FROM SalesMisc

UNION ALL

SELECT * FROM DealSheet

--UNION ALL

--SELECT * FROM BadDebt
)

INSERT INTO Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction ----------so this table has National business unit

SELECT
    [Business Unit], 
    [Banner], 
    [Type], 
    [Salesperson], 
    [Sales Manager], 
    [Period],
    ISNULL([Add Rebates], 0) AS [Add Rebates],
    ISNULL([Sales Misc], 0) AS [Sales Misc],
    ISNULL([Sales Disc], 0) AS [Sales Disc],
    ISNULL([Deal Sheet], 0) AS [Deal Sheet]
    --ISNULL([Bad Debt], 0) AS [Bad Debt]


--INTO Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction
FROM (
	SELECT
		[Business Unit], [Banner], [Type], [GL Account Name], 
		[Salesperson], [Sales Manager], [Period],
		SUM([Amount]) AS [Amount]
	FROM Combined
	GROUP BY 
		[Business Unit], [Banner], [Type], [GL Account Name], 
		[Salesperson], [Sales Manager], [Period]
	) AS src
PIVOT ( SUM([Amount]) FOR [GL Account Name] IN ([Sales Misc], [Sales Disc], [Deal Sheet], [Add Rebates])) AS pv



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- MARKDOWN ********************

-- ## QuarterlySalesBonus_Base

-- CELL ********************

--SALES BONUS DATA BASE

--DROP TABLE IF EXISTS Reporting.datamart.[QuarterlySalesBonus_Base]

TRUNCATE TABLE Reporting.datamart.[QuarterlySalesBonus_Base];

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT, @startperiod SMALLINT, @endperiod SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 28, WEEKEND);

SELECT
	@startperiod = MIN(FPERIOD),
	@endperiod = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;

WITH

FiscCalendar AS (

SELECT 
    [FYEAR] AS [Year], [FPERIOD] AS [Period],
    CAST(FYEAR*10000 + FPERIOD*100 + [PERIODWEEK] AS CHAR(8)) AS [Key]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND @quarter = [FQUARTER] 

),

CostVarPct AS (
    SELECT * FROM (
        VALUES
            ('SYSCO', 0.015),
            ('LOBLAW', 0.015),
            ('GFS', 0.06),
            ('PARKLAND', 0.005),
            ('Food Service', 0.02),
            ('Seafood', 0.015),
            ('AM - Others', 0.02),
            ('SOJA', 0.025),
            ('FANTUAN', 0.01),
            ('Mainstream', 0.025),
            ('AM - TnT', 0.01),
            ('WALMART', 0.025),
            ('GOODFOOD', 0.01),
			('NonProfit', 0)
    ) AS tbl ([CostVarGrp], [CostVarPct])
),

CostVarGrp AS (
SELECT  
	c.[Customer Account], c.[CostVarGrp], CostVarPct
FROM 
	(
	SELECT 
		[Customer Account],
		(CASE
			WHEN [Banner] = 'LOBLAW' THEN 'LOBLAW'
			WHEN [Banner] = 'WALMART' THEN 'WALMART'
			WHEN [Banner] = 'SYSCO' THEN 'SYSCO'
			WHEN [Banner] = 'GFS' THEN 'GFS'
			WHEN [Banner] = 'GOODFOOD' THEN 'GOODFOOD'
			WHEN [Banner] = 'SOJA' THEN 'SOJA'
			WHEN [Banner] = 'PARKLAND' THEN 'PARKLAND'
			WHEN [Banner] = 'FANTUAN' THEN 'FANTUAN'
			WHEN [Type] = 'Seafood' THEN 'Seafood'
			WHEN [Type] = 'Food Service' THEN 'Food Service'
			WHEN [Banner] = 'TNT' AND [Type] <> 'Food Service' THEN 'AM - TnT'
			WHEN [Market] = 'Asian' AND [Banner] <> 'TNT' THEN 'AM - Others'
			WHEN [Market] = 'Mainstream' THEN 'Mainstream'
		END) AS [CostVarGrp]
	FROM [Reporting].datamart.Customers
	) c
LEFT JOIN CostVarPct v
	ON c.[CostVarGrp] = v.[CostVarGrp]
),

D365 AS (                           ---------NO National Business unit
	SELECT
		[Year], [Period], [Business Unit], [Item], s.[Customer Account], 
		(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END) AS [Salesperson], 
		(CASE
			WHEN s.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
			WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
		END) AS [Sales Manager], 
		[Type], [Banner],
		SUM(([Gross Sales]-[Rebates]) * ISNULL([CostVarPct], 0)) AS [Cost Variance],
		SUM([Gross Sales]) AS [Gross Sales],
		SUM([Rebates]) AS [Rebates],
		SUM([Cost]) AS [Cost]
	FROM Reporting.datamart.[SalesInvoices-StatCost] s
	INNER JOIN FiscCalendar f 
		ON s.[Key] = f.[Key]
	LEFT JOIN [Reporting].[snapshots].customershist ch
		ON s.[Customer Account] = ch.accountnum
		AND s.[Key] LIKE [yearperiod] + '%'
	LEFT JOIN [Reporting].[datamart].[Customers] c
		ON c.[Customer Account] = s.[Customer Account]
	LEFT JOIN (
			SELECT [Customer Account], [Manager]
			FROM Reporting.datamart.CustManagers
			WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
		) mgr
		ON s.[Customer Account] = mgr.[Customer Account]
	LEFT JOIN Reporting.datamart.SalesTeams t
		ON t.[Salesperson] <> 'Eunice Tsang'
		AND t.[Salesperson] = (CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END)
	LEFT JOIN CostVarGrp cv
		ON cv.[Customer Account] = s.[Customer Account]
	WHERE 
		[Location] NOT IN ('C01C','B01C','T01C') -- take out clearence location
		AND s.[Salesperson] NOT LIKE 'Admin%' AND s.[Salesperson] NOT LIKE 'staffsales%'
	GROUP BY 
		[Year], [Period], s.[Salesperson], c.[Region], [Item], [Banner], [Sales Manager], 
		s.[Customer Account], [employeeresponsible], [Type], [Business Unit], [Manager]
),


Sales AS (    -----there is no national businuess unit in this CTE
SELECT
    [Year], [Period], [Customer Account],
	(CASE 
		WHEN [Sales Manager] IN ('Yan Liu', 'Eunhee Jung') THEN 'BC' 
		WHEN [Sales Manager] IN ('Kenneth Look', 'Joey Zhao') THEN 'ON'   --may need to add Joey Zhao 6.5
		ELSE [Business Unit]
	END) AS [Business Unit], 
	(CASE 
		WHEN [Sales Manager] IN ('Yan Liu', 'Eunhee Jung', 'Kenneth Look','Joey Zhao') THEN 'OTHER' --Change KL to JZ or add JZ 6.5
		ELSE [Banner]
	END) AS [Banner],
	(CASE 
		WHEN [Sales Manager] IN ('Yan Liu', 'Eunhee Jung', 'Kenneth Look','Joey Zhao') THEN 'Food Service' -- June 5: may need to add Joey Zhao 6.5
		ELSE [Type]
	END) AS [Type], [Salesperson], [Sales Manager],
    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
    SUM([Cost]) AS [Cost],
	SUM([Cost Variance]) AS [Cost Variance]
FROM D365
GROUP BY [Year], [Period], [Customer Account], [Business Unit], [Salesperson], [Type], [Banner], [Sales Manager]
),


SalesperBase AS (       ------ has national business unit
SELECT DISTINCT 
	[Business Unit], [Banner], [Type],
	[Salesperson], [Sales Manager], [Year], [Period],[Customer Account]
FROM (
	SELECT DISTINCT 
		[Business Unit], [Banner], [Customer Account]
		[Type], [Salesperson], [Sales Manager] 
	FROM Sales

	UNION ALL

	SELECT DISTINCT
		[Business Unit], [Banner],    ---SalesperBase national business unit comes from here
		[Type], [Salesperson], [Sales Manager] 
	FROM Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction

	UNION ALL

	SELECT DISTINCT
		[Business Unit], [Banner], [Type],
		[Salesperson], [Sales Manager]
	FROM Reporting.datamart.QuarterlySalesBonus_Budget
	) src
	CROSS APPLY (SELECT DISTINCT [Year], [Period] FROM FiscCalendar) Calendar
),



SalesPiv AS (              ------------- has national Business Unit
SELECT
	[Business Unit], [Banner], [Type], 
	[Customer Account],
	[Sales Manager], [Salesperson], [Period],
	ISNULL([Gross Sales], 0) AS [Gross Sales], 
	ISNULL([Rebates], 0) AS [Rebates], 
	ISNULL([Cost], 0) AS [Cost],
	ISNULL([Cost Variance], 0) AS [Cost Variance]
FROM (
	SELECT 
		[Business Unit], [Banner], [Type], [Sales Manager], 
		[Salesperson], [Period], [Value], [Attribute]
	FROM (
		SELECT 
			p.[Year], p.[Period], p.[Business Unit], p.[Banner], 
			p.[Type],p.[Customer Account], p.[Sales Manager], p.[Salesperson],
			CAST( ISNULL([Gross Sales], 0) AS DECIMAL(19,3) ) AS [Gross Sales],
			CAST( ISNULL([Rebates], 0) AS DECIMAL(19,3) ) AS [Rebates],
			CAST( ISNULL([Cost], 0) AS DECIMAL(19,3) ) AS [Cost], 
			CAST( ISNULL([Cost Variance], 0) AS DECIMAL(19,3) ) AS [Cost Variance]
		FROM SalesperBase p      ---national business unit comes from here, so there are null result for salespiv which ledger dimension business unit are national
		LEFT JOIN Sales s
			ON p.[Year] = s.[Year] AND p.[Period] = s.[Period]
			AND p.[Business Unit] = s.[Business Unit] 
			AND p.[Banner] = s.[Banner] AND p.[Type] = s.[Type] 
			AND ISNULL(p.[Customer Account],'') = ISNULL(s.[Customer Account],'')
			AND p.[Sales Manager] = s.[Sales Manager] 
			AND p.[Salesperson] = s.[Salesperson]
		) src1 
	UNPIVOT ([Value] FOR [Attribute] IN ([Gross Sales], [Rebates], [Cost], [Cost Variance])) unpiv
	) src2
PIVOT (SUM([Value]) FOR [Attribute] 
		   IN ([Cust Count], [Sku], [Gross Sales], [Rebates], [Cost], [Cost Variance])) piv
)

INSERT INTO Reporting.datamart.[QuarterlySalesBonus_Base]  ---- this table has national business unit
SELECT
	sp.[Business Unit], sp.[Banner], sp.[Type], 
	sp.[Sales Manager], sp.[Salesperson], sp.[Period],
    [Gross Sales], [Rebates], [Cost], [Cost Variance],
	ISNULL([Add Rebates], 0) AS [Add Rebates],
	ISNULL([Sales Misc], 0) AS [Sales Misc],
	ISNULL([Sales Disc], 0) AS [Sales Disc],
	ISNULL([Deal Sheet], 0) AS [Deal Sheet],
	--ISNULL([Bad Debt], 0) AS [Bad Debt],
	ISNULL([Budget Sales], 0) AS [Budget Sales],
	ISNULL([Budget Profit], 0) AS [Budget Profit]
--INTO Reporting.datamart.[QuarterlySalesBonus_Base]
FROM SalesPiv sp                                                    ---------------------so deal sheet, additional rebates that has national business unit can't match to salesperson's sale
LEFT JOIN Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction g
	ON sp.[Period] = g.[Period] AND sp.[Business Unit] = g.[Business Unit]
	AND sp.[Banner] = g.[Banner] AND sp.[Type] = g.[Type]
	AND sp.[Sales Manager] = g.[Sales Manager] AND sp.[Salesperson] = g.[Salesperson]
LEFT JOIN Reporting.datamart.QuarterlySalesBonus_Budget b
	ON sp.[Period] = b.[Period] AND sp.[Business Unit] = b.[Business Unit]
	AND sp.[Banner] = b.[Banner] AND sp.[Type] = b.[Type]
	AND sp.[Sales Manager] = b.[Sales Manager] AND sp.[Salesperson] = b.[Salesperson]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- MARKDOWN ********************

-- Q1&Q2 Deduction

-- CELL ********************

--SALES - GL ACCOUNT

DROP TABLE IF EXISTS Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction_Q1Q2;

--TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction_Q1Q2

DECLARE
    @year SMALLINT = 2026,
    @periodstart SMALLINT = 1,
    @periodend SMALLINT = 6;

WITH 

Salesper AS (
SELECT DISTINCT 
	(CASE WHEN c.employeeresponsible = 'Calvin Liu' THEN 'CalvinLiu - Cco' ELSE c.employeeresponsible END) AS employeeresponsible, 
	d.[banner], 
    d.[businessunit],
    d.[types], 
    (CASE WHEN [Manager] IS NULL THEN t.[Sales Manager] ELSE [Manager] END) AS [manager]
FROM [LH_CSF_D365_Insights].[master].customers c
LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d
	ON dimensionid = defaultdimension
LEFT JOIN Reporting.datamart.CustManagers m
    ON [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	AND accountnum = m.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] != 'Eunice Tsang'
	AND t.[Salesperson] = (CASE WHEN c.employeeresponsible = 'Calvin Liu' THEN 'CalvinLiu - Cco' ELSE c.employeeresponsible END)
WHERE c.employeeresponsible IS NOT NULL AND custclassification != 'Staff'
),

DealSheet AS (         ----this is using national business unit from leger dimension to match customer's business unit financial dimension
SELECT 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], 
	[Period], [Salesperson], [Sales Manager], Amount/NULLIF(SalesperCnt,0) AS Amount
FROM (
SELECT 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], 
	[Period], employeeresponsible AS [Salesperson], [manager] AS [Sales Manager],
	COUNT(employeeresponsible) OVER (PARTITION BY [Business Unit], [Banner], [Period]) AS [SalesperCnt],
	SUM([Amount]) AS [Amount]
FROM (
	SELECT	
		(CASE 
			WHEN l.[banner] IN 
					(SELECT DISTINCT d.[banner] FROM [LH_CSF_D365_Insights].[master].customers c
					 LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d ON dimensionid = defaultdimension
					 WHERE d.[businessunit] = 'National') THEN 'National'
			ELSE l.[businessunit]
		END) AS [Business Unit], 
		[banner] AS [Banner], [types] AS [Type],
		LEFT(ledgeraccount, 6) AS [GL Account],
		'Deal Sheet' AS [GL Account Name],
		CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period], 
		accountingcurrencyamount AS [Amount]
	FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
	LEFT JOIN [LH_CSF_D365_Insights].[master].[ledger_dimension] l
		ON l.ledgerdimensionid = v.ledgerdimension
	WHERE 
		LEFT(ledgeraccount, 6) IN ('200240', '200260') AND fiscalyear = @year
		AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) BETWEEN @periodstart AND @periodend
	) a
	LEFT JOIN Salesper s
		ON a.[Business Unit] = s.[businessunit]
		AND a.[Banner] = s.[banner] AND a.[Type] = s.[types]
	GROUP BY 
		[Business Unit], [Banner], employeeresponsible, [Type],
		[GL Account], [GL Account Name], [Period], [manager]
) b
),


SalesDisc AS (
SELECT
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], [Period], src.[Salesperson], 
	(CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END) AS [Sales Manager], 
	SUM([Amount]) AS [Amount]
FROM (
SELECT 
    (CASE 
		WHEN d.[banner] IN 
				(SELECT DISTINCT d.[banner] FROM [LH_CSF_D365_Insights].[master].customers c
				 LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d ON dimensionid = defaultdimension
				 WHERE d.[businessunit] = 'National') THEN 'National'
		ELSE d.[businessunit]
	END) AS [Business Unit], d.[banner] AS [Banner], d.[types] AS [Type], ct.accountnum AS [Customer Account],
	(CASE
		WHEN (CASE WHEN ih.salesresponsible IS NULL THEN ch.[employeeresponsible] ELSE ih.salesresponsible END) ='Calvin Liu'
			THEN 'CalvinLiu - Cco' ELSE (CASE WHEN ih.salesresponsible IS NULL THEN ch.[employeeresponsible] ELSE ih.salesresponsible END)
	END) AS Salesperson, 
    LEFT([ledgeraccount], 6) AS [GL Account], 'Sales Disc' AS [GL Account Name],
	CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period], accountingcurrencyamount AS [Amount]
FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
LEFT JOIN [LH_CSF_D365_Insights].[master].[customer_transactions] ct
    ON v.[voucher] = ct.[voucher]
LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d
	ON dimensionid = ct.defaultdimension
LEFT JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header ih
    ON transtype = 'Sales order'
    AND ct.invoice  = ih.invoicenumber
LEFT JOIN [Reporting].snapshots.customershist ch
    ON transtype != 'Sales order'
	AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) = CAST(RIGHT([yearperiod], 2) AS SMALLINT)
    AND ct.accountnum  = ch.accountnum
WHERE 
    LEFT(ledgeraccount, 6) IN ('200160', '200180') AND fiscalyear = @year
    AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) BETWEEN @periodstart AND @periodend
) src
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON src.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = src.[Salesperson]
GROUP BY 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], [Period], src.[Salesperson], 
	(CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END)
),

SalesMisc AS (
SELECT
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], [Period], src.[Salesperson], 
	(CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END) AS [Sales Manager], 
	SUM([Amount]) AS [Amount]
FROM (
SELECT 
    (CASE 
		WHEN d.[banner] IN 
				(SELECT DISTINCT d.[banner] FROM [LH_CSF_D365_Insights].[master].customers c
				 LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d ON dimensionid = defaultdimension
				 WHERE d.[businessunit] = 'National') THEN 'National'
		ELSE d.[businessunit]
	END) AS [Business Unit], d.[banner] AS [Banner], d.[types] AS [Type], ct.accountnum AS [Customer Account],
	(CASE
		WHEN (CASE WHEN ih.salesresponsible IS NULL THEN ch.[employeeresponsible] ELSE ih.salesresponsible END) ='Calvin Liu'
			THEN 'CalvinLiu - Cco' ELSE (CASE WHEN ih.salesresponsible IS NULL THEN ch.[employeeresponsible] ELSE ih.salesresponsible END)
	END) AS Salesperson, 
    LEFT([ledgeraccount], 6) AS [GL Account], 'Sales Misc' AS [GL Account Name],
	CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period], accountingcurrencyamount AS [Amount]
FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
LEFT JOIN [LH_CSF_D365_Insights].[master].[customer_transactions] ct
    ON v.[voucher] = ct.[voucher]
LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d
	ON dimensionid = ct.defaultdimension
LEFT JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header ih
    ON transtype = 'Sales order'
    AND ct.invoice  = ih.invoicenumber
LEFT JOIN [Reporting].snapshots.customershist ch
    ON transtype != 'Sales order'
	AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) = CAST(RIGHT([yearperiod], 2) AS SMALLINT)
    AND ct.accountnum  = ch.accountnum
WHERE 
    LEFT(ledgeraccount, 6) IN ('200120') AND fiscalyear = @year
    AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) BETWEEN @periodstart AND @periodend
) src
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON src.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = src.[Salesperson]
GROUP BY 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], [Period], src.[Salesperson], 
	(CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END)
),

AddRebates AS (  ------------this is using national business unit from leger dimension to match customer's business unit financial dimension
SELECT 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], 
	[Period], [Salesperson], [Sales Manager], Amount/NULLIF(SalesperCnt,0) AS Amount
FROM (
SELECT 
	[Business Unit], [Banner], [Type], [GL Account], [GL Account Name], 
	[Period], employeeresponsible AS [Salesperson], [manager] AS [Sales Manager],
	COUNT(employeeresponsible) OVER (PARTITION BY [Business Unit], [Banner], [Period]) AS [SalesperCnt],
	SUM([Amount]) AS [Amount]
FROM (
		SELECT	
			(CASE 
				WHEN l.[banner] IN 
						(SELECT DISTINCT d.[banner] FROM [LH_CSF_D365_Insights].[master].customers c
						 LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d ON dimensionid = defaultdimension
						 WHERE d.[businessunit] = 'National') THEN 'National'
				WHEN l.[banner] = 'RCWC' THEN 'BC' ELSE l.[businessunit]
			END) AS [Business Unit], 
			[banner] AS [Banner], [types] AS [Type],
			LEFT(ledgeraccount, 6) AS [GL Account],
			'Add Rebates' AS [GL Account Name],
			CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period], 
			accountingcurrencyamount AS [Amount]
		FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
		LEFT JOIN [LH_CSF_D365_Insights].[master].[ledger_dimension] l
			ON l.ledgerdimensionid = v.ledgerdimension
		WHERE 
			LEFT(ledgeraccount, 6) IN ('200200') 
			AND transactiontype IS NOT NULL -- take out system calculated SO rebate
			AND (description not like 'PwBIAdj%' OR description is null) -- take out return SO rebate
			AND fiscalyear = @year 
			AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) BETWEEN @periodstart AND @periodend
	) a
	LEFT JOIN Salesper s
		ON a.[Business Unit] = s.[businessunit]
		AND a.[Banner] = s.[banner] AND a.[Type] = s.[types]
	GROUP BY 
		[Business Unit], [Banner], employeeresponsible, [Type],
		[GL Account], [GL Account Name], [Period], [manager]
	HAVING SUM([Amount])!=0
) b

),

/*BadDebt AS (

-- 1. MAPPED 
SELECT
    [Business Unit],
    [Banner],
    [Type],
    [GL Account],
    [GL Account Name],
    [Period],
    src.[Salesperson], 
    (CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END) AS [Sales Manager], 
    SUM([Amount]) AS [Amount]
FROM (
    SELECT 
        (CASE 
            WHEN d.[banner] IN 
                (SELECT DISTINCT d.[banner] 
                 FROM [LH_CSF_D365_Insights].[master].customers c
                 LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d 
                    ON dimensionid = defaultdimension
                 WHERE d.[businessunit] = 'National') 
            THEN 'National'
            ELSE d.[businessunit]
        END) AS [Business Unit], 
        d.[banner] AS [Banner], 
        d.[types] AS [Type], 
        ct.accountnum AS [Customer Account],

        (CASE
            WHEN (CASE WHEN ih.salesresponsible IS NULL 
                       THEN ch.[employeeresponsible] 
                       ELSE ih.salesresponsible END) = 'Calvin Liu'
            THEN 'CalvinLiu - Cco'
            ELSE (CASE WHEN ih.salesresponsible IS NULL 
                       THEN ch.[employeeresponsible] 
                       ELSE ih.salesresponsible END)
        END) AS Salesperson, 

        LEFT([ledgeraccount], 6) AS [GL Account], 
        'Bad Debt' AS [GL Account Name],

        CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period], 
        accountingcurrencyamount AS [Amount]

    FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
    LEFT JOIN [LH_CSF_D365_Insights].[master].[customer_transactions] ct
        ON v.[voucher] = ct.[voucher]
    LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d
        ON dimensionid = ct.defaultdimension
    LEFT JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header ih
        ON transtype = 'Sales order'
        AND ct.invoice = ih.invoicenumber
    LEFT JOIN [Reporting].snapshots.customershist ch
        ON transtype != 'Sales order'
        AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) = CAST(RIGHT([yearperiod], 2) AS SMALLINT)
        AND ct.accountnum = ch.accountnum

    WHERE 
        LEFT(ledgeraccount, 6) = '250000'
        AND ct.accountnum IS NOT NULL   --  only mapped
        AND fiscalyear = @year
        AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) 
            BETWEEN @periodstart AND @periodend
) src

LEFT JOIN (
    SELECT [Customer Account], [Manager]
    FROM Reporting.datamart.CustManagers
    WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
) mgr
    ON src.[Customer Account] = mgr.[Customer Account]

LEFT JOIN Reporting.datamart.SalesTeams t
    ON t.[Salesperson] <> 'Eunice Tsang'
    AND t.[Salesperson] = src.[Salesperson]

GROUP BY 
    [Business Unit], 
    [Banner], 
    [Type], 
    [GL Account], 
    [GL Account Name], 
    [Period], 
    src.[Salesperson], 
    (CASE WHEN t.[Sales Manager] IS NULL THEN [Manager] ELSE t.[Sales Manager] END)


UNION ALL


-- 2. UNMAPPED (fallback like DealSheet)
SELECT 
    [Business Unit], 
    [Banner], 
    [Type],
    [GL Account], 
    [GL Account Name],
    [Period], 
    employeeresponsible AS [Salesperson], 
    [manager] AS [Sales Manager], 
    Amount / SalesperCnt AS Amount
FROM (
    SELECT 
        a.[Business Unit], 
        a.[Banner], 
        a.[Type],
        a.[GL Account], 
        a.[GL Account Name],
        a.[Period],
        s.employeeresponsible,
        s.[manager],
        COUNT(s.employeeresponsible) OVER (
            PARTITION BY a.[Business Unit], a.[Banner], a.[Period]
        ) AS SalesperCnt,
        SUM(a.[Amount]) AS Amount
    FROM (
        SELECT    
            (CASE 
                WHEN l.[banner] IN 
                    (SELECT DISTINCT d.[banner] 
                     FROM [LH_CSF_D365_Insights].[master].customers c
                     LEFT JOIN [LH_CSF_D365_Insights].[master].financial_dimension d 
                        ON dimensionid = defaultdimension
                     WHERE d.[businessunit] = 'National') 
                THEN 'National'
                ELSE l.[businessunit]
            END) AS [Business Unit], 
            l.[banner] AS [Banner], 
            l.[types] AS [Type],
            LEFT(ledgeraccount, 6) AS [GL Account],
            'Bad Debt' AS [GL Account Name],
            CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) AS [Period],
            accountingcurrencyamount AS [Amount]

        FROM [LH_CSF_D365_Insights].[master].[ledger_voucher_transactions] v
        LEFT JOIN [LH_CSF_D365_Insights].[master].[ledger_dimension] l
            ON l.ledgerdimensionid = v.ledgerdimension

        LEFT JOIN [LH_CSF_D365_Insights].[master].[customer_transactions] ct
            ON v.[voucher] = ct.[voucher]

        WHERE 
            LEFT(ledgeraccount, 6) = '250000'
            AND ct.accountnum IS NULL   -- fallback only
            AND fiscalyear = @year
            AND CAST(RIGHT(fiscalperiod, 2) AS SMALLINT) 
                BETWEEN @periodstart AND @periodend
    ) a

    LEFT JOIN Salesper s
        ON a.[Business Unit] = s.[businessunit]
        AND a.[Banner] = s.[banner]
        AND a.[Type] = s.[types]

    GROUP BY 
        a.[Business Unit], 
        a.[Banner], 
        a.[Type],
        a.[GL Account], 
        a.[GL Account Name],
        a.[Period],
        s.employeeresponsible,
        s.[manager]
) x
),
*/
Combined AS (

SELECT * FROM AddRebates

UNION ALL

SELECT * FROM SalesDisc

UNION ALL

SELECT * FROM SalesMisc

UNION ALL

SELECT * FROM DealSheet

--UNION ALL

--SELECT * FROM BadDebt
)

--INSERT INTO Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction_Q1Q2 ----------so this table has National business unit

SELECT
    [Business Unit], 
    [Banner], 
    [Type], 
    [Salesperson], 
    [Sales Manager], 
    [Period],
    ISNULL([Add Rebates], 0) AS [Add Rebates],
    ISNULL([Sales Misc], 0) AS [Sales Misc],
    ISNULL([Sales Disc], 0) AS [Sales Disc],
    ISNULL([Deal Sheet], 0) AS [Deal Sheet]
    --ISNULL([Bad Debt], 0) AS [Bad Debt]


INTO Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction_Q1Q2
FROM (
	SELECT
		[Business Unit], [Banner], [Type], [GL Account Name], 
		[Salesperson], [Sales Manager], [Period],
		SUM([Amount]) AS [Amount]
	FROM Combined
	GROUP BY 
		[Business Unit], [Banner], [Type], [GL Account Name], 
		[Salesperson], [Sales Manager], [Period]
	) AS src
PIVOT ( SUM([Amount]) FOR [GL Account Name] IN ([Sales Misc], [Sales Disc], [Deal Sheet], [Add Rebates])) AS pv



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- ## Sales Bonus BaseQ1&Q2

-- CELL ********************

--SALES BONUS DATA BASE

DROP TABLE IF EXISTS Reporting.datamart.[QuarterlySalesBonus_Base_Q1Q2]

--TRUNCATE TABLE Reporting.datamart.[QuarterlySalesBonus_Base_Q1Q2];

DECLARE
    @year SMALLINT = 2026,
    @startperiod SMALLINT = 1,
    @endperiod SMALLINT = 6;

WITH

FiscCalendar AS (

SELECT
    [FYEAR] AS [Year],
    [FPERIOD] AS [Period],
    CAST(FYEAR*10000 + FPERIOD*100 + [PERIODWEEK] AS CHAR(8)) AS [Key]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year
    AND [FPERIOD] BETWEEN @startperiod AND @endperiod

),

CostVarPct AS (
    SELECT * FROM (
        VALUES
            ('SYSCO', 0.015),
            ('LOBLAW', 0.015),
            ('GFS', 0.06),
            ('PARKLAND', 0.005),
            ('Food Service', 0.02),
            ('Seafood', 0.015),
            ('AM - Others', 0.02),
            ('SOJA', 0.025),
            ('FANTUAN', 0.01),
            ('Mainstream', 0.025),
            ('AM - TnT', 0.01),
            ('WALMART', 0.025),
            ('GOODFOOD', 0.01),
			('NonProfit', 0)
    ) AS tbl ([CostVarGrp], [CostVarPct])
),

CostVarGrp AS (
SELECT  
	c.[Customer Account], c.[CostVarGrp], CostVarPct
FROM 
	(
	SELECT 
		[Customer Account],
		(CASE
			WHEN [Banner] = 'LOBLAW' THEN 'LOBLAW'
			WHEN [Banner] = 'WALMART' THEN 'WALMART'
			WHEN [Banner] = 'SYSCO' THEN 'SYSCO'
			WHEN [Banner] = 'GFS' THEN 'GFS'
			WHEN [Banner] = 'GOODFOOD' THEN 'GOODFOOD'
			WHEN [Banner] = 'SOJA' THEN 'SOJA'
			WHEN [Banner] = 'PARKLAND' THEN 'PARKLAND'
			WHEN [Banner] = 'FANTUAN' THEN 'FANTUAN'
			WHEN [Type] = 'Seafood' THEN 'Seafood'
			WHEN [Type] = 'Food Service' THEN 'Food Service'
			WHEN [Banner] = 'TNT' AND [Type] <> 'Food Service' THEN 'AM - TnT'
			WHEN [Market] = 'Asian' AND [Banner] <> 'TNT' THEN 'AM - Others'
			WHEN [Market] = 'Mainstream' THEN 'Mainstream'
		END) AS [CostVarGrp]
	FROM [Reporting].datamart.Customers
	) c
LEFT JOIN CostVarPct v
	ON c.[CostVarGrp] = v.[CostVarGrp]
),

D365 AS (                           ---------NO National Business unit
	SELECT
		[Year], [Period], [Business Unit], [Item], s.[Customer Account], 
		(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END) AS [Salesperson], 
		(CASE
			WHEN s.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
			WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
		END) AS [Sales Manager], 
		[Type], [Banner],
		SUM(([Gross Sales]-[Rebates]) * ISNULL([CostVarPct], 0)) AS [Cost Variance],
		SUM([Gross Sales]) AS [Gross Sales],
		SUM([Rebates]) AS [Rebates],
		SUM([Cost]) AS [Cost]
	FROM Reporting.datamart.[SalesInvoices-StatCost] s
	INNER JOIN FiscCalendar f 
		ON s.[Key] = f.[Key]
	LEFT JOIN [Reporting].[snapshots].customershist ch
		ON s.[Customer Account] = ch.accountnum
		AND s.[Key] LIKE [yearperiod] + '%'
	LEFT JOIN [Reporting].[datamart].[Customers] c
		ON c.[Customer Account] = s.[Customer Account]
	LEFT JOIN (
			SELECT [Customer Account], [Manager]
			FROM Reporting.datamart.CustManagers
			WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
		) mgr
		ON s.[Customer Account] = mgr.[Customer Account]
	LEFT JOIN Reporting.datamart.SalesTeams t
		ON t.[Salesperson] <> 'Eunice Tsang'
		AND t.[Salesperson] = (CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END)
	LEFT JOIN CostVarGrp cv
		ON cv.[Customer Account] = s.[Customer Account]
	WHERE 
		[Location] NOT IN ('C01C','B01C','T01C') -- take out clearence location
		AND s.[Salesperson] NOT LIKE 'Admin%' AND s.[Salesperson] NOT LIKE 'staffsales%'
	GROUP BY 
		[Year], [Period], s.[Salesperson], c.[Region], [Item], [Banner], [Sales Manager], 
		s.[Customer Account], [employeeresponsible], [Type], [Business Unit], [Manager]
),


Sales AS (    -----there is no national businuess unit in this CTE
SELECT
    [Year], [Period], 
	(CASE 
		WHEN [Sales Manager] IN ('Yan Liu', 'Eunhee Jung') THEN 'BC' 
		WHEN [Sales Manager] IN ('Kenneth Look', 'Joey Zhao') THEN 'ON'   --may need to add Joey Zhao 6.5
		ELSE [Business Unit]
	END) AS [Business Unit], 
	(CASE 
		WHEN [Sales Manager] IN ('Yan Liu', 'Eunhee Jung', 'Kenneth Look','Joey Zhao') THEN 'OTHER' --Change KL to JZ or add JZ 6.5
		ELSE [Banner]
	END) AS [Banner],
	(CASE 
		WHEN [Sales Manager] IN ('Yan Liu', 'Eunhee Jung', 'Kenneth Look','Joey Zhao') THEN 'Food Service' -- June 5: may need to add Joey Zhao 6.5
		ELSE [Type]
	END) AS [Type], [Salesperson], [Sales Manager],
    SUM([Gross Sales]) AS [Gross Sales],
	SUM([Rebates]) AS [Rebates],
    SUM([Cost]) AS [Cost],
	SUM([Cost Variance]) AS [Cost Variance]
FROM D365
GROUP BY [Year], [Period], [Business Unit], [Salesperson], [Type], [Banner], [Sales Manager]
),


SalesperBase AS (       ------ has national business unit
SELECT DISTINCT 
	[Business Unit], [Banner], [Type],
	[Salesperson], [Sales Manager], [Year], [Period]
FROM (
	SELECT DISTINCT 
		[Business Unit], [Banner], 
		[Type], [Salesperson], [Sales Manager] 
	FROM Sales

	UNION ALL

	SELECT DISTINCT
		[Business Unit], [Banner],    ---SalesperBase national business unit comes from here
		[Type], [Salesperson], [Sales Manager] 
	FROM Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction_Q1Q2

	UNION ALL

	SELECT DISTINCT
		[Business Unit], [Banner], [Type],
		[Salesperson], [Sales Manager]
	FROM Reporting.datamart.QuarterlySalesBonus_Budget
	) src
	CROSS APPLY (SELECT DISTINCT [Year], [Period] FROM FiscCalendar) Calendar
),



SalesPiv AS (              ------------- has national Business Unit
SELECT
	[Business Unit], [Banner], [Type], 
	[Sales Manager], [Salesperson], [Period],
	ISNULL([Gross Sales], 0) AS [Gross Sales], 
	ISNULL([Rebates], 0) AS [Rebates], 
	ISNULL([Cost], 0) AS [Cost],
	ISNULL([Cost Variance], 0) AS [Cost Variance]
FROM (
	SELECT 
		[Business Unit], [Banner], [Type], [Sales Manager], 
		[Salesperson], [Period], [Value], [Attribute]
	FROM (
		SELECT 
			p.[Year], p.[Period], p.[Business Unit], p.[Banner], 
			p.[Type], p.[Sales Manager], p.[Salesperson],
			CAST( ISNULL([Gross Sales], 0) AS DECIMAL(19,3) ) AS [Gross Sales],
			CAST( ISNULL([Rebates], 0) AS DECIMAL(19,3) ) AS [Rebates],
			CAST( ISNULL([Cost], 0) AS DECIMAL(19,3) ) AS [Cost], 
			CAST( ISNULL([Cost Variance], 0) AS DECIMAL(19,3) ) AS [Cost Variance]
		FROM SalesperBase p      ---national business unit comes from here, so there are null result for salespiv which ledger dimension business unit are national
		LEFT JOIN Sales s
			ON p.[Year] = s.[Year] AND p.[Period] = s.[Period]
			AND p.[Business Unit] = s.[Business Unit] 
			AND p.[Banner] = s.[Banner] AND p.[Type] = s.[Type] 
			AND p.[Sales Manager] = s.[Sales Manager] AND p.[Salesperson] = s.[Salesperson]
		) src1 
	UNPIVOT ([Value] FOR [Attribute] IN ([Gross Sales], [Rebates], [Cost], [Cost Variance])) unpiv
	) src2
PIVOT (SUM([Value]) FOR [Attribute] 
		   IN ([Cust Count], [Sku], [Gross Sales], [Rebates], [Cost], [Cost Variance])) piv
)

--INSERT INTO Reporting.datamart.[QuarterlySalesBonus_Base_Q1Q2]  ---- this table has national business unit
SELECT
	sp.[Business Unit], sp.[Banner], sp.[Type], 
	sp.[Sales Manager], sp.[Salesperson], sp.[Period],
    [Gross Sales], [Rebates], [Cost], [Cost Variance],
	ISNULL([Add Rebates], 0) AS [Add Rebates],
	ISNULL([Sales Misc], 0) AS [Sales Misc],
	ISNULL([Sales Disc], 0) AS [Sales Disc],
	ISNULL([Deal Sheet], 0) AS [Deal Sheet]
	--ISNULL([Bad Debt], 0) AS [Bad Debt],

INTO Reporting.datamart.[QuarterlySalesBonus_Base_Q1Q2]
FROM SalesPiv sp                                                    ---------------------so deal sheet, additional rebates that has national business unit can't match to salesperson's sale
LEFT JOIN Reporting.datamart.QuarterlySalesBonus_GLSalesDeduction_Q1Q2 g
	ON sp.[Period] = g.[Period] AND sp.[Business Unit] = g.[Business Unit]
	AND sp.[Banner] = g.[Banner] AND sp.[Type] = g.[Type]
	AND sp.[Sales Manager] = g.[Sales Manager] AND sp.[Salesperson] = g.[Salesperson]
	

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- ## QuarterlySalesBonus_SalespersonAvgDaysToPay (archive)

-- CELL ********************

TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_SalespersonAvgDaysToPay;


DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE), @startdate DATE, @enddate DATE,
    @year SMALLINT, @quarter SMALLINT, @startperiod SMALLINT, @endperiod SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 14, WEEKEND);

SELECT
    @startdate = MIN(WEEKSTART),
    @enddate = MAX(WEEKEND),
	@startperiod = MIN(FPERIOD),
	@endperiod = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;


WITH 


Cust AS (
SELECT DISTINCT
	[Region], [Sage Customer],
	[Type], [Market], [Segment], 
	[Sub-Segment], [Banner]
FROM [Reporting].[datamart].[Customers]
),

LY_Base AS (
SELECT
	CAST(ar.CNTPERD AS SMALLINT) AS [Period], 
	(CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) AS [Salesperson],
    t.[Sales Manager], ar.AVGDAYSPAY AS [AvgDaysPay],
	(CASE WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') ELSE CONCAT(Division,'-',Team) END) AS Team,
	(CASE WHEN Team = 'FS' THEN 'FS' WHEN Team = 'NA' THEN 'NA' ELSE 'Retails' END) AS [Flag]
FROM LH_CSF_D365_Insights.cannew.ARCSM ar 
LEFT JOIN LH_CSF_D365_Insights.candasnapshots.ARCUS_HIST ah
	ON ar.CNTYR = FYEAR AND ar.CNTPERD = FPERIOD
	AND ar.IDCUST = ah.IDCUST
LEFT JOIN LH_CSF_D365_Insights.cannew.ARCUSO ao
	ON ar.IDCUST = ao.IDCUST
	AND OPTFIELD = 'CLIENT'
LEFT JOIN Reporting.snapshots.salespersonmapping m
	ON RTRIM([VALUE]) = m.[site]
	AND ah.CODESLSP1 = m.[salespersoncode]
INNER JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang' 
	AND t.[Salesperson] = (CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) 
LEFT JOIN Reporting.datamart.[SalesManagers] mgr
	ON mgr.[Sales Manager] = t.[Sales Manager]
WHERE 
    ar.CNTYR = @year - 1 AND salesperson NOT IN ('Staff Purchase', 'Office')
    AND CAST(RTRIM(ar.CNTPERD) AS SMALLINT) BETWEEN @startperiod AND @endperiod

UNION ALL

SELECT
	CAST(ar.CNTPERD AS SMALLINT) AS [Period], 
	(CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) AS [Salesperson],
    t.[Sales Manager], ar.AVGDAYSPAY AS [AvgDaysPay],
	(CASE WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') ELSE CONCAT(Division,'-',Team) END) AS Team, 
	(CASE WHEN Team = 'FS' THEN 'FS' WHEN Team = 'NA' THEN 'NA' ELSE 'Retails' END) AS [Flag]
FROM LH_CSF_D365_Insights.sixnew.ARCSM ar 
LEFT JOIN LH_CSF_D365_Insights.sixsnapshots.ARCUS_HIST ah
	ON ar.CNTYR = FYEAR AND ar.CNTPERD = FPERIOD
	AND ar.IDCUST = ah.IDCUST
LEFT JOIN LH_CSF_D365_Insights.sixnew.ARCUSO ao
	ON ar.IDCUST = ao.IDCUST
	AND OPTFIELD = 'CLIENT'
LEFT JOIN Reporting.snapshots.salespersonmapping m
	ON 'ON' = m.[site]
	AND ah.CODESLSP1 = m.[salespersoncode]
INNER JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang' 
	AND t.[Salesperson] = (CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) 
LEFT JOIN Reporting.datamart.[SalesManagers] mgr
	ON mgr.[Sales Manager] = t.[Sales Manager]
WHERE 
    ar.CNTYR = @year - 1 AND salesperson NOT IN ('Staff Purchase', 'Office')
    AND CAST(RTRIM(ar.CNTPERD) AS SMALLINT) BETWEEN @startperiod AND @endperiod
),

CY_Base AS (
SELECT 
    fiscalmonth AS [Period], 
    (CASE WHEN [salesresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco' ELSE [salesresponsible] END) AS [Salesperson],
    (CASE WHEN [Manager] IS NULL THEN t.[Sales Manager] ELSE [Manager] END) AS [Sales Manager], 
    DATEDIFF( DAY, CAST([invoicedate] AS DATE), CAST([transdate] AS DATE)) AS [AvgDaysPay],
	(CASE WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') ELSE CONCAT(Division,'-',Team) END) AS Team, 
	(CASE WHEN Team = 'FS' THEN 'FS' WHEN Team = 'NA' THEN 'NA' ELSE 'Retails' END) AS [Flag]
FROM [LH_CSF_D365_Insights].[master].[customer_invoice_header]
INNER JOIN [LH_CSF_D365_Insights].[master].fiscal_period
	ON invoicedate BETWEEN startdate AND enddate
	AND fiscalyear = @year AND fiscalmonth BETWEEN @startperiod AND @endperiod
LEFT JOIN [LH_CSF_D365_Insights].[master].[customer_settlement] cs
    ON [voucher] = offsettransvoucher
    AND [custaccount] = cs.accountnum
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON [custaccount] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang' 
	AND t.[Salesperson] = (CASE WHEN [salesresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco' ELSE [salesresponsible] END)
LEFT JOIN Reporting.datamart.[SalesManagers] m
	ON m.[Sales Manager] = (CASE WHEN [Manager] IS NULL THEN t.[Sales Manager] ELSE [Manager] END)
WHERE 
    paymterm NOT IN ('COD','CBD') AND Team != 'OFF'
	AND invoiceamount+settleamountmst = 0 AND invoiceamount <> 0 
    AND ([salestype] = 'Sales order' OR [salestype] = 'Returned order')
),

LY AS (
SELECT    
    (CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Anne Hui (LCL)' ELSE [Salesperson] END) AS [Salesperson], 
    [Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM LY_Base
GROUP BY [Period], [Salesperson]

UNION ALL

SELECT
	'Jennifer Juan' AS [Salesperson],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM LY_Base
WHERE [Flag] = 'NA'
GROUP BY [Period]

),

CY AS (

SELECT    
    (CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Anne Hui (LCL)' ELSE [Salesperson] END) AS [Salesperson], 
    [Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM CY_Base
GROUP BY [Period], [Salesperson]

UNION ALL

SELECT
	'Jennifer Juan' AS [Salesperson],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM CY_Base
WHERE [Flag] = 'NA'
GROUP BY [Period]

)


INSERT INTO Reporting.datamart.QuarterlySalesBonus_SalespersonAvgDaysToPay
SELECT
	c.[Salesperson], c.[Period],
    ISNULL(l.[AvgDaysPay], 0) AS [LY AvgDaysToPay],
    c.[AvgDaysPay] AS [CY AvgDaysToPay]
FROM CY c
LEFT JOIN LY l
    ON c.[Period] = l.[Period]
    AND c.[Salesperson] = l.[Salesperson]
ORDER BY c.[Salesperson], c.[Period]
 

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- ## QuarterlySalesBonus_ManagerAvgDaysToPay (archive)

-- CELL ********************

TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_ManagerAvgDaysToPay;


DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE), @startdate DATE, @enddate DATE,
    @year SMALLINT, @quarter SMALLINT, @startperiod SMALLINT, @endperiod SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 28, WEEKEND);

SELECT
    @startdate = MIN(WEEKSTART),
    @enddate = MAX(WEEKEND),
	@startperiod = MIN(FPERIOD),
	@endperiod = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;


WITH 


Cust AS (
SELECT DISTINCT
	[Region], [Sage Customer],
	[Type], [Market], [Segment], 
	[Sub-Segment], [Banner]
FROM [Reporting].[datamart].[Customers]
),

LY_Base AS (
SELECT
	CAST(ar.CNTPERD AS SMALLINT) AS [Period], 
	(CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) AS [Salesperson],
    t.[Sales Manager], ar.AVGDAYSPAY AS [AvgDaysPay],
	(CASE WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') ELSE CONCAT(Division,'-',Team) END) AS Team,  
	(CASE WHEN Team = 'FS' THEN 'FS' WHEN Team = 'NA' THEN 'NA' ELSE 'Retails' END) AS [Flag]
FROM LH_CSF_D365_Insights.cannew.ARCSM ar 
LEFT JOIN LH_CSF_D365_Insights.candasnapshots.ARCUS_HIST ah
	ON ar.CNTYR = FYEAR AND ar.CNTPERD = FPERIOD
	AND ar.IDCUST = ah.IDCUST
LEFT JOIN LH_CSF_D365_Insights.cannew.ARCUSO ao
	ON ar.IDCUST = ao.IDCUST
	AND OPTFIELD = 'CLIENT'
LEFT JOIN Reporting.snapshots.salespersonmapping m
	ON RTRIM([VALUE]) = m.[site]
	AND ah.CODESLSP1 = m.[salespersoncode]
INNER JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang' 
	AND t.[Salesperson] = (CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) 
LEFT JOIN Reporting.datamart.[SalesManagers] mgr
	ON mgr.[Sales Manager] = t.[Sales Manager]
WHERE 
    ar.CNTYR = @year - 1 AND salesperson NOT IN ('Staff Purchase', 'Office')
    AND CAST(RTRIM(ar.CNTPERD) AS SMALLINT) BETWEEN @startperiod AND @endperiod

UNION ALL

SELECT
	CAST(ar.CNTPERD AS SMALLINT) AS [Period], 
	(CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) AS [Salesperson],
    t.[Sales Manager], ar.AVGDAYSPAY AS [AvgDaysPay],
	(CASE WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') ELSE CONCAT(Division,'-',Team) END) AS Team, 
	(CASE WHEN Team = 'FS' THEN 'FS' WHEN Team = 'NA' THEN 'NA' ELSE 'Retails' END) AS [Flag]
FROM LH_CSF_D365_Insights.sixnew.ARCSM ar 
LEFT JOIN LH_CSF_D365_Insights.sixsnapshots.ARCUS_HIST ah
	ON ar.CNTYR = FYEAR AND ar.CNTPERD = FPERIOD
	AND ar.IDCUST = ah.IDCUST
LEFT JOIN LH_CSF_D365_Insights.sixnew.ARCUSO ao
	ON ar.IDCUST = ao.IDCUST
	AND OPTFIELD = 'CLIENT'
LEFT JOIN Reporting.snapshots.salespersonmapping m
	ON 'ON' = m.[site]
	AND ah.CODESLSP1 = m.[salespersoncode]
INNER JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang' 
	AND t.[Salesperson] = (CASE WHEN [salesperson] = 'Cco' THEN 'CalvinLiu - Cco' ELSE [salesperson] END) 
LEFT JOIN Reporting.datamart.[SalesManagers] mgr
	ON mgr.[Sales Manager] = t.[Sales Manager]
WHERE 
    ar.CNTYR = @year - 1 AND salesperson NOT IN ('Staff Purchase', 'Office')
    AND CAST(RTRIM(ar.CNTPERD) AS SMALLINT) BETWEEN @startperiod AND @endperiod
),

CY_Base AS (
SELECT 
    fiscalmonth AS [Period], 
    (CASE WHEN [salesresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco' ELSE [salesresponsible] END) AS [Salesperson],
    (CASE WHEN [Manager] IS NULL THEN t.[Sales Manager] ELSE [Manager] END) AS [Sales Manager], 
    DATEDIFF( DAY, CAST([invoicedate] AS DATE), CAST([transdate] AS DATE)) AS [AvgDaysPay],
	(CASE WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') ELSE CONCAT(Division,'-',Team) END) AS Team, 
	(CASE WHEN Team = 'FS' THEN 'FS' WHEN Team = 'NA' THEN 'NA' ELSE 'Retails' END) AS [Flag]
FROM [LH_CSF_D365_Insights].[master].[customer_invoice_header]
INNER JOIN [LH_CSF_D365_Insights].[master].fiscal_period
	ON invoicedate BETWEEN startdate AND enddate
	AND fiscalyear = @year AND fiscalmonth BETWEEN @startperiod AND @endperiod
LEFT JOIN [LH_CSF_D365_Insights].[master].[customer_settlement] cs
    ON [voucher] = offsettransvoucher
    AND [custaccount] = cs.accountnum
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON [custaccount] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang' 
	AND t.[Salesperson] = (CASE WHEN [salesresponsible] = 'Calvin Liu' THEN 'CalvinLiu - Cco' ELSE [salesresponsible] END)
LEFT JOIN Reporting.datamart.[SalesManagers] m
	ON m.[Sales Manager] = (CASE WHEN [Manager] IS NULL THEN t.[Sales Manager] ELSE [Manager] END)
WHERE 
    paymterm NOT IN ('COD','CBD') AND Team != 'OFF'
	AND invoiceamount+settleamountmst = 0 AND invoiceamount <> 0 
    AND ([salestype] = 'Sales order' OR [salestype] = 'Returned order')
),

LY AS (
SELECT
	(CASE WHEN [Flag] = 'Retails' THEN 'Eric Yuen' WHEN [Flag] = 'NA' THEN 'Anne Hui (NA)' END) AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM LY_Base
WHERE [Flag] != 'FS'
GROUP BY [Period], (CASE WHEN [Flag] = 'Retails' THEN 'Eric Yuen' WHEN [Flag] = 'NA' THEN 'Anne Hui (NA)' END)

UNION ALL


SELECT -- NA Team
	(CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Anne Hui (LCL)' ELSE [Salesperson] END) AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM LY_Base
WHERE [Flag] = 'NA' AND [Salesperson] != 'CalvinLiu - Cco'
GROUP BY [Period], (CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Anne Hui (LCL)' ELSE [Salesperson] END)


UNION ALL

SELECT --Lucy Hu & Others
	(CASE WHEN Team = 'East-AM' THEN 'Lucy Hu' ELSE [Sales Manager] END) AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM LY_Base
WHERE [Flag] != 'NA' AND [Sales Manager] NOT IN ('Eric Yuen')
GROUP BY [Period], (CASE WHEN Team = 'East-AM' THEN 'Lucy Hu' ELSE [Sales Manager] END)


UNION ALL

SELECT --Jonathan Kwan
	'Jonathan Kwan' AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM LY_Base
WHERE Team = 'East-AM'
GROUP BY [Period]

UNION ALL

SELECT --Sophia Kang
	'Sophia Kang' AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM LY_Base
WHERE [Sales Manager] = 'Sophia Kang'
GROUP BY [Period]
),

CY AS (

SELECT
	(CASE WHEN [Flag] = 'Retails' THEN 'Eric Yuen' WHEN [Flag] = 'NA' THEN 'Anne Hui (NA)' END) AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM CY_Base
WHERE [Flag] != 'FS'
GROUP BY [Period], (CASE WHEN [Flag] = 'Retails' THEN 'Eric Yuen' WHEN [Flag] = 'NA' THEN 'Anne Hui (NA)' END)

UNION ALL


SELECT -- NA Team
	(CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Anne Hui (LCL)' ELSE [Salesperson] END) AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM CY_Base
WHERE [Flag] = 'NA' AND [Salesperson] != 'CalvinLiu - Cco'
GROUP BY [Period], (CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Anne Hui (LCL)' ELSE [Salesperson] END)


UNION ALL

SELECT --Lucy Hu & Kenneth Look & Others
	 (CASE WHEN Team = 'East-AM' THEN 'Lucy Hu' WHEN Team = 'East-FS' THEN 'Kenneth Look' ELSE [Sales Manager] END) AS [Sales Manager],
	[Period], CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM CY_Base
WHERE [Flag] != 'NA' AND [Sales Manager] NOT IN ('Eric Yuen')
GROUP BY [Period], (CASE WHEN Team = 'East-AM' THEN 'Lucy Hu' WHEN Team = 'East-FS' THEN 'Kenneth Look' ELSE [Sales Manager] END)



UNION ALL

SELECT --Jonathan Kwan
	'Jonathan Kwan' AS [Sales Manager], [Period], 
	CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM CY_Base
WHERE Team = 'East-AM'
GROUP BY [Period]

UNION ALL

SELECT --Sophia Kang
	[Sales Manager], [Period], 
	CAST(AVG([AvgDaysPay]) AS SMALLINT) AS [AvgDaysPay]
FROM CY_Base
WHERE [Sales Manager] IN ('Joey Zhao', 'Sophia Kang')
GROUP BY [Sales Manager], [Period]

)


INSERT INTO Reporting.datamart.QuarterlySalesBonus_ManagerAvgDaysToPay
SELECT
	c.[Sales Manager], c.[Period],
    ISNULL(l.[AvgDaysPay], 0) AS [LY AvgDaysToPay],
    c.[AvgDaysPay] AS [CY AvgDaysToPay]
FROM CY c
LEFT JOIN LY l
    ON c.[Period] = l.[Period]
    AND c.[Sales Manager] = l.[Sales Manager]
ORDER BY c.[Sales Manager], c.[Period]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- ## QuarterlySalesBonus_Salesperson

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.QuarterlySalesBonus_Salesperson;

TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_Salesperson;

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT, @startperiod SMALLINT, @endperiod SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 28, WEEKEND);

SELECT
	@startperiod = MIN(FPERIOD),
	@endperiod = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;


WITH

Calendar AS (
SELECT DISTINCT
    [FYEAR] AS [Year], [FPERIOD] AS [Period],
	FYEAR*10000 + FPERIOD*100 + [PERIODWEEK] AS [Key]
FROM Reporting.snapshots.fiscalweek
WHERE
	[FYEAR] IN (@year - 1, @year)
    AND @startperiod <= [FPERIOD] AND [FPERIOD] <= @endperiod
),


SkuBase AS (

SELECT 
	[Year], [Period], [salesperson] AS [Salesperson],
	(CASE 
		WHEN [salesperson] = 'Office' THEN 'Calvin Liu'
		WHEN t.[Sales Manager] IS NULL AND c.[Customer Account] IS NULL THEN t.[Sales Manager]
		ELSE t.[Sales Manager] 
	END) AS [Sales Manager],
	[item] AS [Item]
FROM Reporting.snapshots.sagesalesinvoices s            
INNER JOIN Calendar f
	ON f.[Key] = s.[key]
LEFT JOIN Reporting.snapshots.salespersonmapping pm
	ON pm.[site] = s.[site]
	AND pm.[salespersoncode] = s.[salespersoncode]
LEFT JOIN [Reporting].[datamart].[Customers] c
	ON c.[Customer Account] = [customeraccount]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = [salesperson]
WHERE [location] NOT IN ('C01C','B01C','T01C')

UNION ALL

SELECT
	[Year], [Period],
	(CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END) AS [Salesperson], 
	(CASE
		WHEN s.[Salesperson] = 'Admin Thl' OR ([Manager] IS NULL AND [Sales Manager] IS NULL) THEN 'Calvin Liu'
		WHEN [Sales Manager] IS NULL THEN [Manager] ELSE [Sales Manager]
	END) AS [Sales Manager], [Item]
	
FROM Reporting.datamart.[SalesInvoices-StatCost] s
INNER JOIN Calendar f
	ON f.[Key] = s.[Key]
LEFT JOIN [Reporting].[snapshots].customershist ch
	ON s.[Customer Account] = ch.accountnum
	AND s.[Key] LIKE [yearperiod] + '%'
LEFT JOIN [Reporting].[datamart].[Customers] c
	ON c.[Customer Account] = s.[Customer Account]
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON s.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = (CASE WHEN s.[Salesperson] IS NULL THEN [employeeresponsible] ELSE s.[Salesperson] END)
WHERE [Location] NOT IN ('C01C','B01C','T01C')
),

Sku AS (

SELECT
    [Salesperson], [Period],
	CAST(ISNULL([LY Sku], 0) AS SMALLINT) AS [LY Sku], 
	CAST(ISNULL([CY Sku], 0) AS SMALLINT) AS [CY Sku]
FROM (
	SELECT 
		[Salesperson], [Period], [Value], 
		CONCAT([YR],' ', Attribute) AS [Merge]
	FROM (
		SELECT 
			(CASE WHEN [Year] = @year THEN 'CY' ELSE 'LY' END) AS [YR], 
			[Period], [Salesperson], COUNT(DISTINCT [Item]) AS [Sku]
		FROM SkuBase
		WHERE [Salesperson] NOT LIKE 'staff%'
		GROUP BY [Year], [Period], [Salesperson]
		) Src UNPIVOT ([Value] FOR Attribute IN ([Sku])) AS A /*UNPIVOT*/) UNPIV
PIVOT (SUM([Value]) FOR [Merge] IN ([LY Sku], [CY Sku])) AS PivotResult
),

BonusBase AS (

SELECT
	(CASE WHEN [Salesperson] = 'Eunice Tsang' THEN 'Eric Yuen' ELSE s.[Sales Manager] END) AS [Sales Manager],
	(CASE 
		WHEN Team = 'NA' THEN CONCAT(Team, '-Retails')    
		WHEN [Salesperson] = 'Eunice Tsang' THEN 'West-AM'
		ELSE CONCAT(Division,'-',Team) 
	END) AS Team, [Salesperson], [Period], 
	SUM([Budget Sales]) AS [Budget Sales],
	SUM([Budget Profit]) AS [Budget Profit],
	SUM([Gross Sales]) AS [Gross Sales],
	SUM([Cost]+[Cost Variance]) AS [Net Cost],
	SUM([Rebates]+[Add Rebates]) AS [Net Rebates],
	SUM([Sales Misc]+[Sales Disc]+[Deal Sheet]) AS [SalesDeduciton-GL]
FROM Reporting.datamart.QuarterlySalesBonus_Base s
LEFT JOIN Reporting.datamart.SalesManagers m
	ON s.[Sales Manager] = m.[Sales Manager]
WHERE Team != 'OFF' 
GROUP BY 
	[Salesperson], [Period],
	(CASE WHEN [Salesperson] = 'Eunice Tsang' THEN 'Eric Yuen' ELSE s.[Sales Manager] END),
	(CASE WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') WHEN [Salesperson] = 'Eunice Tsang' THEN 'West-AM' ELSE CONCAT(Division,'-',Team) END)
),

Bonus AS (

SELECT
	b.Team, [Sales Manager], b.[Salesperson], b.[Period], 
	[Gross Sales]-[Net Rebates]-[SalesDeduciton-GL] AS [Net Sales], 
	([Gross Sales]-[Net Rebates]-[SalesDeduciton-GL]-[Net Cost])+ISNULL([A&P Support], 0) AS [Net Profit],    ---A&P Support
	[Budget Sales], [Budget Profit]
FROM BonusBase b
LEFT JOIN (
		SELECT 
			[Period], [Salesperson], [Team], SUM(Amount) AS [A&P Support]
		FROM Reporting.datamart.[AdvertisingAndPromotionSupportBySalespersons]
		GROUP BY [Period], [Salesperson], [Team]
	) ap
	ON b.[Period] = ap.[Period] 
	AND b.Team = ap.Team
	AND b.[Salesperson] = ap.[Salesperson]
)


INSERT INTO Reporting.datamart.QuarterlySalesBonus_Salesperson
SELECT	
	[Team], 
	[Sales Manager], 
	s.[Salesperson], 
	s.[Period],
	[Net Sales],
	[Net Profit],
	[Budget Sales], 
	[Budget Profit], 
	ISNULL([LY Sku], 0) AS [LY Sku], 
	ISNULL([CY Sku], 0) AS [CY Sku],
	ISNULL([LY AvgDaysToPay], 0) AS [LY AvgDaysToPay], 
	ISNULL([CY AvgDaysToPay], 0) AS [CY AvgDaysToPay]
--INTO Reporting.datamart.QuarterlySalesBonus_Salesperson
FROM(
	SELECT 
		(CASE WHEN [Salesperson] = 'Anne Hui' THEN 'Jennifer Juan' ELSE [Salesperson] END) AS [Salesperson], 
		[Sales Manager], [Team], [Period], [Net Sales], [Net Profit], [Budget Sales], [Budget Profit]
	FROM Bonus b
	) s
LEFT JOIN Sku k
	ON [Team] NOT LIKE '%FS'
	AND s.[Period] = k.[Period]
	AND s.[Salesperson] = k.[Salesperson]
LEFT JOIN Reporting.datamart.QuarterlySalesBonus_SalespersonAvgDaysToPay ar         
	AND s.[Period] = ar.[Period]
	AND s.[Salesperson] = ar.[Salesperson]
ORDER BY s.[Salesperson], s.[Period]

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- MARKDOWN ********************

-- ## QuarterlySalesBonus_Managers

-- CELL ********************


--DROP TABLE IF EXISTS Reporting.datamart.QuarterlySalesBonus_Managers;

TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_Managers;

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT, @startperiod SMALLINT, @endperiod SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 28, WEEKEND);

SELECT
	@startperiod = MIN(FPERIOD),
	@endperiod = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;

WITH

Calendar AS (
SELECT DISTINCT
    [FYEAR] AS [Year], [FPERIOD] AS [Period],
	FYEAR*10000 + FPERIOD*100 + [PERIODWEEK] AS [Key]
FROM Reporting.snapshots.fiscalweek
WHERE
	[FYEAR] IN (@year - 1, @year)
    AND @startperiod <= [FPERIOD] AND [FPERIOD] <= @endperiod
),

-- =========================================
-- COMMON CTEs
-- =========================================
BonusBase AS (
    SELECT
        s.[Sales Manager],
        s.[Salesperson],
        s.[Period],

        CASE 
            WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') 
            ELSE CONCAT(Division, '-', Team) 
        END AS Team,

        CASE 
            WHEN Team = 'FS' THEN 'FS'
            WHEN Team = 'NA' THEN 'NA'
            ELSE 'Retails'
        END AS [Flag],

        SUM([Budget Sales]) AS [Budget Sales],
        SUM([Budget Profit]) AS [Budget Profit],
        SUM([Gross Sales]) AS [Gross Sales],
        SUM([Cost] + [Cost Variance]) AS [Net Cost],
        SUM([Rebates] + [Add Rebates]) AS [Net Rebates],
        SUM([Sales Misc] + [Sales Disc] + [Deal Sheet]) AS [SalesDeduciton-GL]

    FROM Reporting.datamart.[QuarterlySalesBonus_Base] s
    LEFT JOIN Reporting.datamart.[SalesManagers] m
        ON s.[Sales Manager] = m.[Sales Manager]
    WHERE Team != 'OFF'
    GROUP BY
        s.[Sales Manager], s.[Salesperson], s.[Period],
        CASE 
            WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') 
            ELSE CONCAT(Division, '-', Team) 
        END,
        CASE 
            WHEN Team = 'FS' THEN 'FS'
            WHEN Team = 'NA' THEN 'NA'
            ELSE 'Retails'
        END
),

-- Add Top Manager once (avoid repetition)
BaseWithTop AS (
    SELECT *,
        CASE 
            WHEN [Flag] = 'FS' THEN 'Kenneth Look'
            WHEN [Flag] = 'Retails' THEN 'Eric Yuen'
            WHEN [Flag] = 'NA' THEN 'Anne Hui (NA)'
            ELSE [Sales Manager]
        END AS [Top Manager]
    FROM BonusBase
),

Dataset AS (

-- =========================
-- 1. Standard Manager rollup
-- =========================
SELECT
    [Period],
    Team,
    [Sales Manager],
    [Top Manager],

    SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL]) AS [Net Sales],
    SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL] - [Net Cost]) AS [Net Profit],

    (CASE 
        WHEN SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL]) = 0 THEN 0
        ELSE 
            SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL] - [Net Cost])
            / SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL])
    END) AS [Net Margin%],

    SUM([Budget Sales]) AS [Budget Sales],
    SUM([Budget Profit]) AS [Budget Profit]

FROM BaseWithTop
WHERE [Salesperson] NOT IN ('CalvinLiu - Cco')
  AND [Flag] != 'NA'
  AND Team != 'East-AM'
GROUP BY
    [Period], Team, [Sales Manager], [Top Manager]


UNION ALL

-- =========================
-- 2. NA Special logic
-- =========================
SELECT
    [Period],
    Team,
    [Salesperson] AS [Sales Manager],
    'Anne Hui (NA)' AS [Top Manager],

    SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL]) AS [Net Sales],
    SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL] - [Net Cost]) AS [Net Profit],

    (CASE 
        WHEN SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL]) = 0 THEN 0
        ELSE 
            SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL] - [Net Cost])
            / SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL])
    END )AS [Net Margin%],

    SUM([Budget Sales]),
    SUM([Budget Profit])

FROM BaseWithTop
WHERE [Flag] = 'NA'
  AND [Salesperson] NOT IN ('CalvinLiu - Cco', 'Anne Hui')
GROUP BY
    [Period], Team, [Salesperson]


UNION ALL

-- =========================
-- 3. East-AM override
-- =========================
SELECT
    [Period],
    Team,
    CASE 
        WHEN Team = 'East-AM' THEN 'Lucy Hu'
        ELSE [Sales Manager]
    END AS [Sales Manager],
    [Top Manager],

    SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL]) AS [Net Sales],
    SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL] - [Net Cost]) AS [Net Profit],

    CASE 
        WHEN SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL]) = 0 THEN 0
        ELSE 
            SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL] - [Net Cost])
            / SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL])
    END AS [Net Margin%],

    SUM([Budget Sales]),
    SUM([Budget Profit])

FROM BaseWithTop
WHERE Team = 'East-AM'
  AND [Sales Manager] NOT IN ('Eric Yuen')
GROUP BY
    [Period], Team, [Top Manager],
    CASE 
        WHEN Team = 'East-AM' THEN 'Lucy Hu'
        ELSE [Sales Manager]
    END


UNION ALL

-- =========================
-- 4. Specific managers
-- =========================
SELECT
    [Period],
    Team,
    [Sales Manager],
    [Top Manager],

    SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL])AS [Net Sales],
    SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL] - [Net Cost]) AS [Net Profit],

    (CASE 
        WHEN SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL]) = 0 THEN 0
        ELSE 
            SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL] - [Net Cost])
            / SUM([Gross Sales] - [Net Rebates] - [SalesDeduciton-GL])
    END) AS [Net Margin%],
    SUM([Budget Sales]),
    SUM([Budget Profit])

FROM BaseWithTop
WHERE [Sales Manager] IN (/*'Joey Zhao',*/ 'Sophia Kang', 'Jonathan Kwan')
GROUP BY
    [Period], Team, [Sales Manager], [Top Manager]
)


-- =========================================
-- FINAL OUTPUT
-- =========================================
INSERT INTO Reporting.datamart.QuarterlySalesBonus_Managers 
SELECT
    d.Team,
    d.[Top Manager],
    d.[Sales Manager],
    d.[Period],
    d.[Net Sales],
    d.[Net Profit],
    d.[Budget Sales],
    d.[Budget Profit],
    ISNULL(k.[LY Sku], 0) AS [LY Sku],
    ISNULL(k.[CY Sku], 0) AS [CY Sku]
    --ISNULL(ar.[LY AvgDaysToPay], 0) AS [LY AvgDaysToPay],
    --ISNULL(ar.[CY AvgDaysToPay], 0) AS [CY AvgDaysToPay]
--INTO Reporting.datamart.QuarterlySalesBonus_Managers
FROM Dataset d
LEFT JOIN Reporting.datamart.QuarterlySalesBonus_Salesperson k
    ON d.[Period] = k.[Period]
   AND d.[Sales Manager] = k.[Salesperson]
   AND k.[Salesperson] IN ('Anne Hui (LCL)', 'Kishore Kutty','Justin Hui')

/*LEFT JOIN Reporting.datamart.QuarterlySalesBonus_ManagerAvgDaysToPay ar
    ON d.[Period] = ar.[Period]
   AND d.[Sales Manager] = ar.[Sales Manager]*/
ORDER BY [Top Manager],[Sales Manager],[Period]



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- MARKDOWN ********************

-- ## AR Balance 90 days/ 120 days

-- CELL ********************

DROP TABLE IF EXISTS Reporting.master.SalesBonusARBalance;

DECLARE @CurrentFY INT;

SELECT @CurrentFY = fiscalyear
FROM LH_CSF_D365_Insights.master.fiscal_period
WHERE CAST(GETDATE() AS DATE)<=enddate AND startdate<=CAST(GETDATE() AS DATE);

SELECT FiscalPeriodOrder AS fiscalperiod,
CASE WHEN ch.employeeresponsible like 'staff%' THEN 'Staff THL'
	WHEN ch.employeeresponsible ='Eunice Tsang' AND NOT(fd.market='Mainstream' AND fd.businessunit='BC') THEN 'Eric Yuen'
	WHEN w.title='Sales Representative' THEN w.salesmanager
	WHEN w.title='Sales Manager' THEN w.name  
	ELSE ch.employeeresponsible END AS salesmanager,
ch.employeeresponsible AS salesresponsible,
LEFT(OrderCustomer,7) AS custaccount,
/*CASE WHEN SUM(CASE WHEN DATEDIFF(day,TransDate,PeriodEndDate)>90 THEN OpenAmt ELSE 0 END)>0 
	THEN SUM(CASE WHEN DATEDIFF(day,TransDate,PeriodEndDate)>90 THEN OpenAmt ELSE 0 END)
	ELSE 0 END AS aging90,
CASE WHEN SUM(CASE WHEN DATEDIFF(day,TransDate,PeriodEndDate)>120 THEN OpenAmt ELSE 0 END)>0 
	THEN SUM(CASE WHEN DATEDIFF(day,TransDate,PeriodEndDate)>120 THEN OpenAmt ELSE 0 END)
	ELSE 0 END AS aging120*/
SUM(CASE WHEN DATEDIFF(day,TransDate,PeriodEndDate)>90 THEN OpenAmt ELSE 0 END) AS aging90,
SUM(CASE WHEN DATEDIFF(day,TransDate,PeriodEndDate)>120 THEN OpenAmt ELSE 0 END) AS aging120
INTO Reporting.master.SalesBonusARBalance
FROm Reporting.master.PeriodicCustomerAgingReport a
LEFT JOIN [Reporting].snapshots.customershist ch ON a.FiscalPeriodOrder=ch.yearperiod AND LEFT(a.OrderCustomer,7)=ch.accountnum
LEFT JOIN LH_CSF_D365_Insights.master.workers w ON w.name=ch.employeeresponsible AND w.personnelnumber!='000234'
LEFT JOIN LH_CSF_D365_Insights.master.customers c On c.accountnum=LEFT(OrderCustomer,7)
LEFT JOIN LH_CSF_D365_Insights.master.financial_dimension fd On c.defaultdimension=fd.dimensionid
WHERE LEFT(FiscalPeriodOrder,4)=@CurrentFY
AND a.Segment!='LOBLAW' 
AND a.Banner NOT IN ('SOBEYS','OVERWAITEA','WALMART')
AND OpenAmt!=0
GROUP BY FiscalPeriodOrder,LEFT(OrderCustomer,7),ch.employeeresponsible,
CASE WHEN ch.employeeresponsible like 'staff%' THEN 'Staff THL'
	WHEN ch.employeeresponsible ='Eunice Tsang' AND NOT(fd.market='Mainstream' AND fd.businessunit='BC') THEN 'Eric Yuen'
	WHEN w.title='Sales Representative' THEN w.salesmanager
	WHEN w.title='Sales Manager' THEN w.name  
	ELSE ch.employeeresponsible END


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## AR Balance By Salesperson

-- CELL ********************

DROP TABLE IF EXISTS Reporting.master.SalesBonusARBalanceBySalesperson;

SELECT b.fiscalperiod AS FiscalPeriod,
CASE WHEN b.salesmanager IN ('Justin Hui','Kishore Kutty','Anne Hui') THEN 'NA-Retails' ELSE CONCAT(m.Division,'-',m.Team) END AS Team,
CASE WHEN b.salesmanager IN ('Justin Hui','Kishore Kutty') THEN 'Anne Hui' ELSE b.salesmanager END AS SalesManager,
CASE WHEN b.salesresponsible='Anne Hui' THEN 'Jennifer Juan' ELSE b.salesresponsible END AS Salesperson,
SUM(b.aging90) AS Aging90,
SUM(b.aging120) AS Aging120
INTO Reporting.master.SalesBonusARBalanceBySalesperson
FROM Reporting.master.SalesBonusARBalance b
LEFT JOIN Reporting.datamart.[SalesManagers] m ON m.[Sales Manager]= b.salesmanager 
WHERE b.salesmanager !='Staff THL'
AND b.salesresponsible NOT IN ('Admin Thl','CalvinLiu - Cco')
GROUP BY b.fiscalperiod,m.Division,m.Team,b.salesmanager,b.salesresponsible
HAVING SUM(b.aging90)!=0 OR SUM(b.aging120)!=0
ORDER BY CONCAT(m.Division,'-',m.Team),b.salesmanager,b.salesresponsible


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## AR Balance By Manager

-- MARKDOWN ********************

-- ### don't use this one:

-- CELL ********************

DROP TABLE IF EXISTS Reporting.master.SalesBonusARBalanceBySalesManager;

SELECT * 
INTO Reporting.master.SalesBonusARBalanceBySalesManager
FROM (
    SELECT fiscalperiod AS FiscalPeriod,'Anne Hui (NA)' AS SalesManager,
    sum(aging90) AS Aging90,
    sum(aging120) AS Aging120
    FROM Reporting.master.SalesBonusARBalance
    WHERE salesmanager IN ('Anne Hui','Kishore Kutty','Justin Hui')
    Group by fiscalperiod

    UNION ALL

    SELECT fiscalperiod AS FiscalPeriod,
    'Kenneth Look' AS SalesManager,
    sum(aging90) AS Aging90,sum(aging120) AS Aging120
    FROM Reporting.master.SalesBonusARBalance
    WHERE salesmanager IN ('Joey Zhao','Kenneth Look','Eunhee Jung','Yan Liu')
    Group by fiscalperiod

    UNION ALL


    SELECT fiscalperiod AS FiscalPeriod,'Eric Yuen' AS SalesManager,
    sum(aging90) AS Aging90,sum(aging120) AS Aging120
    FROM Reporting.master.SalesBonusARBalance
    WHERE salesmanager IN ('Eric Yuen','Lucy Hu','Jonathan Kwan','Sophia Kang','Hanieh Haghi','Edmond Peng')
    Group by fiscalperiod

    UNION ALL 


    SELECT fiscalperiod AS FiscalPeriod,salesmanager AS SalesManager,
    sum(aging90) AS Aging90,sum(aging120) AS Aging120
    FROM Reporting.master.SalesBonusARBalance
    WHERE salesmanager NOT IN ('Anne Hui','Eric Yuen','Kenneth Look','CalvinLiu - Cco','Staff THL','Admin Thl')
    Group by fiscalperiod,salesmanager
    HAVING sum(aging90)!=0 OR sum(aging120)!=0
) AS Temp

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- MARKDOWN ********************

-- ### 7.6 updates for Lucy hu's special case


-- CELL ********************

DROP TABLE IF EXISTS Reporting.master.SalesBonusARBalanceBySalesManager;

SELECT *
INTO Reporting.master.SalesBonusARBalanceBySalesManager
FROM
(
    ------------------------------------------------------------------
    -- Anne Hui
    ------------------------------------------------------------------
    SELECT
        fiscalperiod AS FiscalPeriod,
        'Anne Hui (NA)' AS SalesManager,
        SUM(aging90) AS Aging90,
        SUM(aging120) AS Aging120
    FROM Reporting.master.SalesBonusARBalance
    WHERE salesmanager IN ('Anne Hui','Kishore Kutty','Justin Hui')
    GROUP BY fiscalperiod

    UNION ALL

    ------------------------------------------------------------------
    -- Kenneth Look
    ------------------------------------------------------------------
    SELECT
        fiscalperiod AS FiscalPeriod,
        'Kenneth Look' AS SalesManager,
        SUM(aging90) AS Aging90,
        SUM(aging120) AS Aging120
    FROM Reporting.master.SalesBonusARBalance
    WHERE salesmanager IN ('Joey Zhao','Kenneth Look','Eunhee Jung','Yan Liu')
    GROUP BY fiscalperiod

    UNION ALL

    ------------------------------------------------------------------
    -- Lucy Hu
    ------------------------------------------------------------------
    SELECT
        fiscalperiod AS FiscalPeriod,
        'Lucy Hu' AS SalesManager,
        SUM(aging90) AS Aging90,
        SUM(aging120) AS Aging120
    FROM Reporting.master.SalesBonusARBalance
    WHERE salesmanager IN ('Lucy Hu','Jonathan Kwan','Sophia Kang')
    GROUP BY fiscalperiod

    UNION ALL

    ------------------------------------------------------------------
    -- Eric Yuen
    ------------------------------------------------------------------
    SELECT
        fiscalperiod AS FiscalPeriod,
        'Eric Yuen' AS SalesManager,
        SUM(aging90) AS Aging90,
        SUM(aging120) AS Aging120
    FROM Reporting.master.SalesBonusARBalance
    WHERE salesmanager IN (
        'Eric Yuen',
        'Lucy Hu',
        'Jonathan Kwan',
        'Sophia Kang',
        'Hanieh Haghi',
        'Edmond Peng'
    )
    GROUP BY fiscalperiod

    UNION ALL

    ------------------------------------------------------------------
    -- Individual managers
    ------------------------------------------------------------------
    SELECT
        fiscalperiod AS FiscalPeriod,
        salesmanager AS SalesManager,
        SUM(aging90) AS Aging90,
        SUM(aging120) AS Aging120
    FROM Reporting.master.SalesBonusARBalance
    WHERE salesmanager NOT IN (
        'Anne Hui',
        'Eric Yuen',
        'Kenneth Look',
        'CalvinLiu - Cco',
        'Staff THL',
        'Admin Thl'
    )
    GROUP BY
        fiscalperiod,
        salesmanager
    HAVING
        SUM(aging90) <> 0
        OR SUM(aging120) <> 0
) AS Temp;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## Sales + AR Balance Final

-- CELL ********************

--Director , NA and Sales Rep Final Dataset (Q2)

--Director,Sales Rep Final Dataset (Q3)--Upeated 2026.10.7

SELECT  CASE WHEN m.Team like '%FS' THEN 'Food Service'
	WHEN m.Team like 'NA%' THEN 'National'
	ELSE 'Retail' END AS Department,
CASE WHEN m.Team like '%FS' THEN 'Kenneth Look'
	WHEN m.Team like 'NA%' THEN 'Anne Hui'
	ELSE 'Eric Yuen' END AS SalesDirector,
m.Team,m.[Sales Manager],
m.Salesperson,
m.Period,
m.[Net Sales],
m.[Net Profit],
m.[Budget Sales],
m.[Budget Profit],
m.[LY Sku],
m.[CY Sku],
ISNULL(b.Aging90,0) AS Aging90,
ISNULL(b.Aging120,0) AS Aging120
FROM Reporting.datamart.QuarterlySalesBonus_Salesperson m
LEFT JOIN Reporting.master.SalesBonusARBalanceBySalesperson b ON 
	CASE WHEN m.Salesperson='Eunice Tsang' THEN CONCAT(m.[Sales Manager],m.Salesperson) ELSE m.Salesperson END=
	CASE WHEN b.Salesperson ='Eunice Tsang' THEN CONCAT(b.SalesManager,b.Salesperson) ELSE b.Salesperson END
	AND m.Period=CAST(RIGHT(b.FiscalPeriod,2) AS INT)
WHERE m.Salesperson!='CalvinLiu - Cco'
ORDER BY m.Salesperson,m.Team,m.[Sales Manager],
m.Period




-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- CELL ********************

---NEW NA Manager
----Updated for Q3 NA Final 2026.10.7 (because Ron is under Justin Hui, and Justin Hui shows as Salesperson rather than SalesManager in his own sale)
WITH SalesData AS
(
    -- Original rows
    SELECT
        Team,
        [Sales Manager],
        Salesperson,
        Period,
        [Net Sales],
        [Net Profit],
        [Budget Sales],
        [Budget Profit],
        [LY Sku],
        [CY Sku]
    FROM Reporting.datamart.QuarterlySalesBonus_Salesperson

    UNION ALL

    -- Copy Ron's sales to Justin
    SELECT
        Team,
        [Sales Manager],
        'Justin Hui' AS Salesperson,
        Period,
        [Net Sales],
        [Net Profit],
        [Budget Sales],
        [Budget Profit],
        [LY Sku],
        [CY Sku]
    FROM Reporting.datamart.QuarterlySalesBonus_Salesperson
    WHERE Salesperson = 'Ron Oclarino'
)

SELECT
    CASE
        WHEN m.Team LIKE '%FS' THEN 'Food Service'
        WHEN m.Team LIKE 'NA%' THEN 'National'
        ELSE 'Retail'
    END AS Department,

    CASE
        WHEN m.Team LIKE '%FS' THEN 'Kenneth Look'
        WHEN m.Team LIKE 'NA%' THEN 'Anne Hui'
        ELSE 'Eric Yuen'
    END AS SalesDirector,

    m.Team,
    m.[Sales Manager],
    m.Salesperson,
    m.Period,

    SUM(m.[Net Sales]) AS [Net Sales],
    SUM(m.[Net Profit]) AS [Net Profit],
    SUM(m.[Budget Sales]) AS [Budget Sales],
    SUM(m.[Budget Profit]) AS [Budget Profit],
    SUM(m.[LY Sku]) AS [LY Sku],
    SUM(m.[CY Sku]) AS [CY Sku],

    ISNULL(MAX(b.Aging90),0) AS Aging90,
    ISNULL(MAX(b.Aging120),0) AS Aging120

FROM SalesData m

LEFT JOIN Reporting.master.SalesBonusARBalanceBySalesperson b
    ON CASE
           WHEN m.Salesperson = 'Eunice Tsang'
           THEN CONCAT(m.[Sales Manager], m.Salesperson)
           ELSE m.Salesperson
       END =
       CASE
           WHEN b.Salesperson = 'Eunice Tsang'
           THEN CONCAT(b.SalesManager, b.Salesperson)
           ELSE b.Salesperson
       END
    AND m.Period = CAST(RIGHT(b.FiscalPeriod,2) AS INT)

WHERE m.Salesperson <> 'CalvinLiu - Cco'

GROUP BY
    CASE
        WHEN m.Team LIKE '%FS' THEN 'Food Service'
        WHEN m.Team LIKE 'NA%' THEN 'National'
        ELSE 'Retail'
    END,
    CASE
        WHEN m.Team LIKE '%FS' THEN 'Kenneth Look'
        WHEN m.Team LIKE 'NA%' THEN 'Anne Hui'
        ELSE 'Eric Yuen'
    END,
    m.Team,
    m.[Sales Manager],
    m.Salesperson,
    m.Period

ORDER BY
    m.Salesperson,
    m.Team,
    m.[Sales Manager],
    m.Period;

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--Manager & Team Leader Final
SELECT  
m.Team,
m.[Top Manager],
m.[Sales Manager],
m.Period,
m.[Net Sales],
m.[Net Profit],
m.[Budget Sales],
m.[Budget Profit],
m.[LY Sku],
m.[CY Sku],
ISNULL(b.Aging90,0) AS Aging90,
ISNULL(b.Aging120,0) AS Aging120
FROM Reporting.datamart.QuarterlySalesBonus_Managers m
LEFT JOIN Reporting.master.SalesBonusARBalanceBySalesManager b ON 
	m.[Sales Manager]=b.SalesManager
	AND m.Period=CAST(RIGHT(b.FiscalPeriod,2) AS INT)
ORDER BY m.Team,m.[Sales Manager],m.Period

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- MARKDOWN ********************

-- ## CLEARANCE

-- CELL ********************

-- CLEARANCE

--DROP TABLE IF EXISTS Reporting.datamart.QuarterlySalesBonus_ClearancePerformance;

--TRUNCATE TABLE Reporting.datamart.QuarterlySalesBonus_ClearancePerformance;

DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT, @startperiod SMALLINT, @endperiod SMALLINT;


SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 14, WEEKEND);

/*
SET @year=2026;
SET @quarter=2;
*/
SELECT
	@startperiod = MIN(FPERIOD),
	@endperiod = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;


WITH 

FISCALWEEK AS (
SELECT
	[FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS [keyseq],
	[WEEKSTART] AS [weekstart], [WEEKEND] AS [weekend],
	MAX([WEEKEND]) OVER (PARTITION BY [FYEAR], [FQUARTER]) AS anchor
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FQUARTER] = @quarter
),

ClearanceLocCost AS (

SELECT 
    [inventsiteid] AS [Site], 
    SUM(qty) AS [TotalClearanceQty],
    SUM(costamountphysical) AS [TotaClearancePhyCogs]
FROM (
    SELECT 
	    h.journalid, [keyseq], l.itemid, l.inventsiteid, l.inventlocationid, costamountphysical, 
	    (CASE WHEN l.cwqty = 0 THEN l.qty/COALESCE([factor], 1) ELSE l.cwqty/COALESCE([factor], 1) END) AS qty
    FROM [LH_CSF_D365_Insights].[master].inventory_journal_header h
    INNER JOIN [LH_CSF_D365_Insights].[master].inventory_journal_line l
	    ON journalnameid = 'SM' AND h.journalid = l.journalid
	    AND l.inventlocationid IN ('C01C', 'T01C', 'B01C')
    INNER JOIN FISCALWEEK
	    ON [weekstart] <= transdate AND transdate <= [weekend]
    LEFT JOIN [LH_CSF_D365_Insights].[master].inventory_transactions t
        ON l.lotid = t.lotid
    LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i
        ON l.[itemid] = i.[itemnumber]
    LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom
        ON l.[itemid] = uom.[itemid]
        AND uom.[tounit] = i.inventoryunit
	    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)
    ) src
GROUP BY inventsiteid
),

Sales AS (
SELECT
    it.[inventsiteid] AS [Site], [salesresponsible] AS [Salesperson], sm.Division,
    (CASE 
		WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') 
		ELSE CONCAT(sm.Division,'-', CASE WHEN [salesresponsible] = 'Eunice Tsang' THEN 'AM' ELSE Team END) 
	END) AS Team, 
	COALESCE(t.[Sales Manager], CASE WHEN [Manager] = 'Hanieh Haghi' THEN 'Eric Yuen' ELSE [Manager] END) AS [Sales Manager], 
    SUM(CASE 
            WHEN (CASE WHEN [iscwproduct] = 1 THEN -1*ISNULL(it.[cwqty], 1) ELSE 0 END) <> 0 
                THEN (CASE WHEN [iscwproduct] = 1 THEN -1*ISNULL(it.[cwqty], 1) ELSE 0 END) 
            ELSE -1*(ISNULL(it.[qty], 0)/ISNULL(uom.[factor], 1)) 
        END) AS [QtySold], 
    -1*SUM(costamountphysical) AS [Cogs]
FROM [LH_CSF_D365_Insights].[master].customer_invoice_line l
INNER JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header h
    ON h.[ordernumber] = l.[salesorder]
    AND [salestype] IN ('Sales order', 'Returned order')
INNER JOIN FISCALWEEK
    ON CAST(l.[invoicedate] AS DATE) BETWEEN [weekstart] AND [weekend]
LEFT JOIN [LH_CSF_D365_Insights].[master].[inventory_transactions] it
    ON it.[lotid] = l.[inventtransid]
    AND it.[itemid] = l.[itemid]
    AND it.[type] = 'Sales order'
    AND (it.[issue] = 'Sold' OR it.[receipt] = 'Purchased')
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i
    ON l.[itemid] = i.[itemnumber]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom
    ON l.[itemid] = uom.[itemid]
    AND uom.[tounit] = it.[unit]
    AND uom.[fromunit] = RIGHT(i.[uomseqgroupid],2)
LEFT JOIN [LH_CSF_D365_Insights].[master].[customers] c
    ON h.[custaccount] = c.[accountnum]
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON h.[custaccount] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = [salesresponsible]
INNER JOIN Reporting.datamart.SalesManagers sm
	ON Team IN ('AM', 'MM')
	AND sm.[Sales Manager] = COALESCE(t.[Sales Manager], [Manager])
WHERE   
    it.[inventlocationid] IN ('B01C', 'T01C', 'C01C') 
    AND [salesresponsible] NOT IN ('Eric Yuen','Lucy Hu','Hanieh Haghi','Edmond Peng')
GROUP BY 
    it.[inventsiteid], [salesresponsible], sm.Division,
    (CASE 
        WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') 
	    ELSE CONCAT(sm.Division,'-', CASE WHEN [salesresponsible] = 'Eunice Tsang' THEN 'AM' ELSE Team END) 
    END),
    COALESCE(t.[Sales Manager], CASE WHEN [Manager] = 'Hanieh Haghi' THEN 'Eric Yuen' ELSE [Manager] END)

)

--INSERT INTO Reporting.datamart.QuarterlySalesBonus_ClearancePerformance
SELECT
  Division,
  Team, [Sales Manager], [Salesperson], [Qty Sold], [Total Clearance Qty], [Cogs], 
    [Tota Clearance Cogs]/COUNT([Salesperson]) OVER (PARTITION BY Division) AS [Clearance Cogs Target],
    1.0*[Cogs]/ NULLIF([Tota Clearance Cogs]/COUNT([Salesperson]) OVER (PARTITION BY Division), 0) AS [Clearance Cogs Perfomance]
--INTO Reporting.datamart.QuarterlySalesBonus_ClearancePerformance
FROM (
    SELECT 
        Division, Team, [Salesperson], [Sales Manager],
        SUM([QtySold]) AS [Qty Sold],
        SUM(COALESCE([TotalClearanceQty], 0)) AS [Total Clearance Qty],
        SUM([Cogs]) AS [Cogs],
        SUM(COALESCE([TotaClearancePhyCogs], 0)) AS [Tota Clearance Cogs]
    FROM Sales s
    LEFT JOIN ClearanceLocCost c
        ON s.[Site] = c.[Site]
    GROUP BY Division, Team, [Salesperson], [Sales Manager]
) src





-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- MARKDOWN ********************

-- ## BRAND PENETRATION

-- CELL ********************

--BRAND PENETRATION
DROP TABLE IF EXISTS Reporting.datamart.QuarterlySalesBonus_BrandPenetrationPerformance


DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @year SMALLINT, @quarter SMALLINT, @startperiod SMALLINT, @endperiod SMALLINT;

SELECT TOP 1
    @year = FYEAR,
    @quarter = FQUARTER
FROM Reporting.snapshots.fiscalweek
WHERE PERIODEND = 1 AND @asofdate <= DATEADD(DAY, 14, WEEKEND);

/*
SET @year=2026;
SET @quarter=2;
*/

SELECT
	@startperiod = MIN(FPERIOD),
	@endperiod = MAX(FPERIOD)
FROM Reporting.snapshots.fiscalweek
WHERE @year = FYEAR AND @quarter = FQUARTER;


WITH

FiscCalendar AS (

SELECT 
    [FYEAR] AS [Year], [FPERIOD] AS [Period], 
	[FYEAR] * 100 + FPERIOD AS [YearPeriod],
    FYEAR*10000 + FPERIOD*100 + [PERIODWEEK] AS [Key]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND @quarter = [FQUARTER] 
),


Base AS (
SELECT  
	(CASE WHEN [Business Unit] != 'ON' THEN 'West' ELSE 'East' END) AS [Division], 
	COALESCE(maincustomeraccount, s.[Customer Account]) AS [Customer Account], 
	(CASE 
		WHEN Team = 'NA' THEN CONCAT(Team, '-Retails') 
		ELSE CONCAT(sm.Division,'-', CASE WHEN s.Salesperson = 'Eunice Tsang' THEN 'AM' ELSE Team END) 
	END) AS Team, 
	COALESCE(t.[Sales Manager], CASE WHEN [Manager] = 'Hanieh Haghi' THEN 'Eric Yuen' ELSE [Manager] END) AS [Sales Manager], 
	s.[Item], s.Salesperson, (CASE WHEN i.Item IS NULL THEN 0 ELSE 1 END) AS [Flag]
FROM Reporting.datamart.[SalesInvoices-StatCost] s
INNER JOIN FiscCalendar f 
	ON s.[Key] = f.[Key]
LEFT JOIN [Reporting].[datamart].[Customers] c
	ON c.[Customer Account] = s.[Customer Account]
LEFT JOIN (
		SELECT [Customer Account], [Manager]
		FROM Reporting.datamart.CustManagers
		WHERE [Manager] IN ('Eric Yuen', 'Hanieh Haghi')
	) mgr
	ON s.[Customer Account] = mgr.[Customer Account]
LEFT JOIN Reporting.datamart.SalesTeams t
	ON t.[Salesperson] <> 'Eunice Tsang'
	AND t.[Salesperson] = s.Salesperson
INNER JOIN Reporting.datamart.SalesManagers sm
	ON Team IN ('AM', 'MM')
	AND sm.[Sales Manager] = COALESCE(t.[Sales Manager], [Manager])
LEFT JOIN [Reporting].[snapshots].[CustomerMainAccountClone] cl
	ON s.[Customer Account] = customeraccount
LEFT JOIN Reporting.snapshots.ItemListForPenetrationProgram i
    ON (CASE WHEN [Business Unit] != 'ON' THEN 'West' ELSE 'East' END) = i.Division
   AND s.Item = i.Item
WHERE [Location] NOT IN ('C01C','B01C','T01C') AND [Banner] != 'TNT'
AND s.Salesperson NOT IN ('Eric Yuen','Lucy Hu','Hanieh Haghi','Edmond Peng')
),


SalespersonBase AS (
SELECT DISTINCT
    Division, Team, [Sales Manager], Salesperson
FROM Base
),

ProgramTotalItem AS (
SELECT
	Division, COUNT(DISTINCT Item) AS [TotalItemCount]
FROM Reporting.snapshots.ItemListForPenetrationProgram
GROUP BY Division
),

CustSalesItemCount AS (
SELECT
    Division, Salesperson, [Customer Account],
    COUNT(DISTINCT CASE WHEN [Flag] = 1 THEN Item END) AS ItemCount
FROM Base
GROUP BY Division, Salesperson, [Customer Account]
),

CustItemBucketSummary AS (
SELECT
    Division, Salesperson,
    SUM(CASE WHEN ItemCount >= 10 AND Division = 'West' THEN 1 ELSE 0 END) AS NumCust_10Plus_ItemsWest,
	SUM(CASE WHEN ItemCount >= 11 AND Division = 'East' THEN 1 ELSE 0 END) AS NumCust_11Plus_ItemsEast
FROM CustSalesItemCount
GROUP BY Division, Salesperson
),

TotalTransCustCount AS (
SELECT
    Division, Salesperson,
    COUNT(DISTINCT [Customer Account]) AS [TotalTransCustCount]
FROM Base
GROUP BY  Division, Salesperson
)


SELECT
    s.Division, s.Team, s.[Sales Manager], s.Salesperson, 
	t.[TotalItemCount], tc.[TotalTransCustCount], NumCust_10Plus_ItemsWest, NumCust_11Plus_ItemsEast
INTO Reporting.datamart.QuarterlySalesBonus_BrandPenetrationPerformance
FROM SalespersonBase s
INNER JOIN (
		SELECT
			Division, COUNT(DISTINCT Item) AS [TotalItemCount]
		FROM Reporting.snapshots.ItemListForPenetrationProgram
		GROUP BY Division
	) t
    ON s.Division = t.Division
LEFT JOIN TotalTransCustCount tc
    ON s.Division = tc.Division 
	AND s.Salesperson = tc.Salesperson
LEFT JOIN CustItemBucketSummary cb
    ON s.Division = cb.Division
   AND s.Salesperson = cb.Salesperson



-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }
