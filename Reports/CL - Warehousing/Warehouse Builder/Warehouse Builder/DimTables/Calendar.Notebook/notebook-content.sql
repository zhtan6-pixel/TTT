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

--DROP TABLE IF EXISTS Reporting.datamart.CalendarFull;

TRUNCATE TABLE Reporting.datamart.CalendarFull;

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @fiscweek SMALLINT,
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
    @fiscweek =[FWEEK]
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND];


WITH 

FISCALWEEK AS (
SELECT
    [FYEAR] AS [year],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
    CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
    [FWEEK] AS [fiscweek],
    CAST([WEEKSTART] AS DATE) AS [weekstart],
    CAST([WEEKEND] AS DATE) AS [weekend]
FROM Reporting.snapshots.fiscalweek
)



INSERT INTO Reporting.datamart.CalendarFull
SELECT 
	[year] + [period] + '0' + [periodweek] AS [Key],
    [year] + '-P' + [period] AS [YearPeriod],
	CAST([year] AS SMALLINT) AS [Year],
	'P' + [period] AS [Period],
    'W' + [periodweek] AS [Week],
    [weekstart] AS [Week Start],
    [weekend] AS [Week End],
    (CASE
        WHEN [fiscweek] <= @fiscweek THEN 1
        ELSE 0
    END) AS [YearToFiscWeek]
--INTO Reporting.datamart.CalendarFull
FROM FISCALWEEK

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.Calendar;

TRUNCATE TABLE Reporting.datamart.Calendar;

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @fiscweek SMALLINT,
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
    @fiscweek =[FWEEK]
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND];


WITH 

FISCALWEEK AS (
SELECT
    [FYEAR] AS [year],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
    CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
    [FWEEK] AS [fiscweek],
    CAST([WEEKSTART] AS DATE) AS [weekstart],
    CAST([WEEKEND] AS DATE) AS [weekend]
FROM Reporting.snapshots.fiscalweek
WHERE FYEAR BETWEEN @year - 1 AND @year
)



INSERT INTO Reporting.datamart.Calendar
SELECT 
	[year] + [period] + '0' + [periodweek] AS [Key],
	CAST([year] AS SMALLINT) AS [Year],
	'P' + [period] AS [Period],
    'W' + [periodweek] AS [Week],
    [weekstart] AS [Week Start],
    [weekend] AS [Week End],
    (CASE
        WHEN [fiscweek] <= @fiscweek THEN 1
        ELSE 0
    END) AS [YearToFiscWeek]
--INTO Reporting.datamart.Calendar
FROM FISCALWEEK

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.YrPrd_Calendar;

TRUNCATE TABLE Reporting.datamart.YrPrd_Calendar;

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE,
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)

SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
	@week = [PERIODWEEK]
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND]


SELECT TOP 1
    @start = [WEEKSTART]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FPERIOD] = @period
ORDER BY [FYEAR], [FPERIOD];

WITH 
FISCALWEEK AS (
SELECT DISTINCT
    [FYEAR] AS [year],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
    MIN([WEEKSTART]) OVER (PARTITION BY [FYEAR], [FPERIOD]) AS [periodstart],
    MAX([WEEKEND]) OVER (PARTITION BY [FYEAR], [FPERIOD]) AS [periodend]
FROM Reporting.snapshots.fiscalweek
WHERE FYEAR BETWEEN @year - 2 AND @year
)


INSERT INTO Reporting.datamart.YrPrd_Calendar
SELECT 
	[year] + [period] AS [YearPeriod],
	CAST([year] AS SMALLINT) AS [Year],
	'P' + [period] AS [Period],
    [periodstart] AS [Period Start],
    [periodend] AS [Period End]
--INTO Reporting.datamart.YrPrd_Calendar
FROM FISCALWEEK

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.[2QCalendar]

TRUNCATE TABLE Reporting.datamart.[2QCalendar];


DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearperiod CHAR(6), 
    @year CHAR(4), @period SMALLINT, @week SMALLINT,
    @quarter SMALLINT, @range SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)


SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
	@week = [PERIODWEEK],
	@quarter = [FQUARTER]
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND]


SELECT TOP 1
    @start = [WEEKSTART]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FPERIOD] = @period
ORDER BY [FYEAR], [FPERIOD];



WITH 

FISCALWEEK AS (
SELECT 
	[FYEAR] AS [year], 
	[FPERIOD] AS [fisperiod],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
	CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
    [WEEKSTART] AS [weekstart], [WEEKEND] AS [weekend],
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [key]
FROM (
		SELECT
			*, 
			MAX(CASE WHEN (CASE WHEN [FYEAR] = @year AND [FQUARTER] = @quarter THEN 1 ELSE 0 END) = 1 THEN [quarterseq] END) OVER () AS [quarteranchor],
			MAX(CASE WHEN (CASE WHEN [FYEAR] = @year AND [FPERIOD] = @period THEN 1 ELSE 0 END) = 1 THEN [periodseq] END) OVER () AS [periodanchor]
		FROM (
				SELECT
					*,
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FQUARTER]) AS [quarterseq],
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FPERIOD]) AS [periodseq]
				FROM Reporting.snapshots.fiscalweek
		) sr1 
	)sr2
WHERE 
	[periodseq] <= [periodanchor]
	--AND ([quarteranchor] - 2) <= [quarterseq] AND [quarterseq] <= [quarteranchor]
	AND ([quarteranchor] - 3) <= [quarterseq] AND [quarterseq] <= [quarteranchor]
)

INSERT INTO Reporting.datamart.[2QCalendar]
SELECT	
	[key] AS [Key],
    [year] + '-P' + [period] AS [YearPeriod],
    [year] AS [Year],
    'P' + [period] AS [Period],
    'W' + [periodweek] AS [Week],
    (CASE 
        WHEN [period] = @period THEN 1 
        WHEN [period] = @period - 1 THEN 2 
        ELSE 0 
    END) AS [CurrPeriodFilter]
--INTO Reporting.datamart.[2QCalendar]
FROM FISCALWEEK 


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.[7PrdCalendar]

TRUNCATE TABLE Reporting.datamart.[7PrdCalendar];

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearperiod CHAR(6), 
    @year CHAR(4), @period SMALLINT, @week SMALLINT,
    @quarter SMALLINT, @fisweek SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)


SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
	@fisweek = [FWEEK],
	@quarter = [FQUARTER]
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND]


SELECT TOP 1
    @start = [WEEKSTART]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FPERIOD] = @period
ORDER BY [FYEAR], [FPERIOD];

WITH 
FISCALWEEK AS (
SELECT 
	[FYEAR] AS [year], 
	[FPERIOD] AS [fisperiod], [FWEEK] AS [fisweek],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
	CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
    [WEEKSTART] AS [weekstart], [WEEKEND] AS [weekend],
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [key]
FROM (
		SELECT
			*,
			MAX(CASE WHEN (CASE WHEN [FYEAR] = @year AND [FPERIOD] = @period THEN 1 ELSE 0 END) = 1 THEN [periodseq] END) OVER () AS [periodanchor]
		FROM (
				SELECT
					*,
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FPERIOD]) AS [periodseq]
				FROM Reporting.snapshots.fiscalweek
		) sr1 
	)sr2
WHERE ([periodanchor] - 3) <= [periodseq] AND [periodseq] <= ([periodanchor] + 3)
)


INSERT INTO Reporting.datamart.[7PrdCalendar]
SELECT	
	[key] AS [Key],
    [year] + '-P' + [period] AS [YearPeriod],
	[year] + '-P' + [period] + '-W' + [periodweek] AS [Fiscal],
    [year] AS [Year],
    'P' + [period] AS [Period],
    'W' + [periodweek] AS [Week],
	(CASE
        WHEN [fisweek] = @fisweek THEN 1
        ELSE 0
    END) AS [CurrFiscFilter]
--INTO Reporting.datamart.[7PrdCalendar]
FROM FISCALWEEK


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.[2PrdCalendar]

TRUNCATE TABLE Reporting.datamart.[2PrdCalendar];

DECLARE 
	@asofdate DATE = CAST(GETDATE() AS DATE),
    @end DATE, @start DATE, @yearperiod CHAR(6), 
    @year CHAR(4), @period SMALLINT, @week SMALLINT,
    @quarter SMALLINT, @fisweek SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
	SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
	SET @end = DATEADD(DAY, -1, @asofdate)


SELECT
    @year = [FYEAR],
	@period = [FPERIOD],
	@fisweek = [FWEEK],
	@quarter = [FQUARTER]
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND]


SELECT TOP 1
    @start = [WEEKSTART]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FPERIOD] = @period
ORDER BY [FYEAR], [FPERIOD];

WITH 
FISCALWEEK AS (
SELECT 
	[FYEAR] AS [year], 
	DATEDIFF(DAY, [WEEKSTART], [WEEKEND]) + 1 AS [daysinweek],
	[FPERIOD] AS [fisperiod], [FWEEK] AS [fisweek],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
	CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
    [WEEKSTART] AS [weekstart], [WEEKEND] AS [weekend],
	CAST([FYEAR] * 10000 + [FPERIOD] * 100 + [PERIODWEEK] AS CHAR(8)) AS [key]
FROM (
		SELECT
			*,
			MAX(CASE WHEN (CASE WHEN [FYEAR] = @year AND [FPERIOD] = @period THEN 1 ELSE 0 END) = 1 THEN [periodseq] END) OVER () AS [periodanchor]
		FROM (
				SELECT
					*,
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FQUARTER]) AS [quarterseq],
					DENSE_RANK() OVER (ORDER BY [FYEAR], [FPERIOD]) AS [periodseq]
				FROM Reporting.snapshots.fiscalweek
		) sr1 
	)sr2
WHERE ([periodanchor] - 1) <= [periodseq] AND [periodseq] <= [periodanchor]
)


INSERT INTO Reporting.datamart.[2PrdCalendar]
SELECT	
	[key] AS [Key], [year] AS [Year], 
	'P' + [period] AS [Period],
	'W' + [periodweek] AS [Week], 
	[year] + '-P' + [period] + '-W' + [periodweek] AS [Fiscal],
	[daysinweek] AS [DaysInWeek],
    (CASE WHEN [fisweek] = @fisweek THEN 1
		WHEN [fisweek] <= @fisweek -1 THEN 2
        ELSE 0
    END) AS [CurrFiscFilter]
--INTO Reporting.datamart.[2PrdCalendar]
FROM FISCALWEEK
ORDER BY [Key]

-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.datamart.[PTDCalendar];


TRUNCATE TABLE Reporting.datamart.[PTDCalendar]


DECLARE
    @asofdate DATE = CAST(GETDATE() AS DATE),
    @start DATE, @end DATE,
    @year CHAR(4), @period SMALLINT, @week SMALLINT;

IF DATEPART(WEEKDAY, @asofdate) = 2
    SET @end = DATEADD(DAY, -2, @asofdate)
ELSE
    SET @end = DATEADD(DAY, -1, @asofdate)

SELECT
    @year = [FYEAR],
    @period = [FPERIOD],
    @week = [PERIODWEEK]
FROM Reporting.snapshots.fiscalweek
WHERE @end BETWEEN [WEEKSTART] AND [WEEKEND];


SELECT TOP 1
    @start = [WEEKSTART]
FROM Reporting.snapshots.fiscalweek
WHERE [FYEAR] = @year AND [FPERIOD] = @period
ORDER BY [FYEAR], [FPERIOD];



WITH 
FISCALWEEK AS (
SELECT
    [FYEAR] AS [year],
    RIGHT('0' + CAST([FPERIOD] AS VARCHAR(2)), 2) AS [period],
    CAST([PERIODWEEK] AS CHAR(1)) AS [periodweek],
    [WEEKSTART] AS [weekstart],
    [WEEKEND] AS [weekend]
FROM Reporting.snapshots.fiscalweek
WHERE [WEEKSTART] <= @end AND [WEEKEND] >= @start
),

InvDate AS (
SELECT DISTINCT
	CAST(Line.[invoicedate] AS DATE) AS [Date]
FROM [LH_CSF_D365_Insights].[master].customer_invoice_line Line
WHERE 
	@start <= CAST(Line.[invoicedate] AS DATE)
	AND CAST(Line.[invoicedate] AS DATE) <= @end
)


INSERT INTO Reporting.datamart.[PTDCalendar]
SELECT 
    [Date],
    [year] + [period] + '0' + [periodweek] AS [Key],
    [year] AS [Year],
    'P' + [period] AS [Period],
    'W' + [periodweek] AS [Week]
--INTO Reporting.datamart.[PTDCalendar]
FROM InvDate
LEFT JOIN FISCALWEEK
    ON [Date] BETWEEN [weekstart] AND [weekend]
ORDER BY [Date]


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse"
-- META }
