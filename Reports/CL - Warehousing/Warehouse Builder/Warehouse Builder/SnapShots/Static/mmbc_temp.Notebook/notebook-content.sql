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

--SELECT 
--	a.*
--FROM Reporting.snapshots.[2024_mmbc_audit] a
--LWDT
--LEFT JOIN [master].products p
--	ON a.itemsearchname = p.itemnumber
WITH

BC_MatDesc AS (
SELECT 
    RTRIM(OPTFIELD) AS OPTFIELD, RTRIM([VALUE]) AS [VALUE], RTRIM([VDESC]) AS [VDESC] 
FROM [cannew].[CSOPTFD] WHERE OPTFIELD IN ('MM01MAT', 'MM02MAT','MM03MAT', 'MM04MAT')
),


MatWeight AS (
SELECT
    itemid, 
    ISNULL(mmbcweight1, 0) AS mmbcweight1,
    ISNULL(mmbcweight2, 0) AS mmbcweight2,
    ISNULL(mmbcweight3, 0) AS mmbcweight3,
    ISNULL(mmbcweight4, 0) AS mmbcweight4,
    ISNULL(mmbcweight5, 0) AS mmbcweight5, 
    ISNULL(mmbcweight6, 0) AS mmbcweight6
FROM (
        SELECT 
            itemid, CAST(mmbcweight AS DECIMAL(19, 5)) [value],
            CONCAT('mmbcweight',ROW_NUMBER() OVER (PARTITION BY itemid ORDER BY mmbcmaterial)) AS [merged]
        FROM Reporting.snapshots.[2026_mmbc_audit]
        WHERE itemid IS NOT NULL AND mmbcweight != 0
    )t 
PIVOT (MAX([value]) FOR [merged] IN (mmbcweight1, mmbcweight2, mmbcweight3, mmbcweight4, mmbcweight5, mmbcweight6)) t
),


MatDesc AS (
SELECT
    itemid, [mmbcmaterial1], mmbcmaterial2, mmbcmaterial3, mmbcmaterial4, mmbcmaterial5, mmbcmaterial6
FROM (
        SELECT 
            itemid, mmbcmaterial AS [value],
            CONCAT('mmbcmaterial',ROW_NUMBER() OVER (PARTITION BY itemid ORDER BY mmbcmaterial)) AS [merged]
        FROM Reporting.snapshots.[2026_mmbc_audit]
        WHERE itemid IS NOT NULL AND mmbcweight != 0
    )t 
PIVOT (MAX([value]) FOR [merged] IN ([mmbcmaterial1], mmbcmaterial2, mmbcmaterial3, mmbcmaterial4, mmbcmaterial5, mmbcmaterial6)) t

)

SELECT
    '2026' AS [yearaudit], 
    d.itemid, [mmbcmaterial1], mmbcmaterial2,mmbcmaterial3,mmbcmaterial4,mmbcmaterial5,mmbcmaterial6,
    ISNULL(mmbcweight1, 0) AS mmbcweight1,
    ISNULL(mmbcweight2, 0) AS mmbcweight2,
    ISNULL(mmbcweight3, 0) AS mmbcweight3,
    ISNULL(mmbcweight4, 0) AS mmbcweight4,
    ISNULL(mmbcweight5, 0) AS mmbcweight5, 
    ISNULL(mmbcweight6, 0) AS mmbcweight6
INTO Reporting.snapshots.mmbc_audit
FROM MatDesc d 
LEFT JOIN MatWeight w
    ON d.itemid = w.itemid




-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }

-- CELL ********************

--SELECT 
--	a.*
--FROM Reporting.snapshots.[2024_mmbc_audit] a
--LWDT
--LEFT JOIN [master].products p
--	ON a.itemsearchname = p.itemnumber
WITH

BC_MatDesc AS (
SELECT 
    RTRIM(OPTFIELD) AS OPTFIELD, RTRIM([VALUE]) AS [VALUE], RTRIM([VDESC]) AS [VDESC] 
FROM [cannew].[CSOPTFD] WHERE OPTFIELD IN ('MM01MAT', 'MM02MAT','MM03MAT', 'MM04MAT')
)

INSERT INTO Reporting.snapshots.mmbc_audit (
    yearaudit,
    itemid,
    mmbcmaterial1, mmbcmaterial2, mmbcmaterial3, mmbcmaterial4,
    mmbcmaterial5, mmbcmaterial6,
    mmbcweight1,   mmbcweight2,   mmbcweight3,
    mmbcweight4,   mmbcweight5,   mmbcweight6
)
SELECT 
	'2025' AS [yearaudit],
	COALESCE(p.itemnumber, RTRIM(bci.[VALUE]), RTRIM(oni.[VALUE]), a.itemsearchname) AS itemid,
	m1.[VDESC] AS mmbcmaterial1, m2.[VDESC] AS mmbcmaterial2,
	m3.[VDESC] AS mmbcmaterial3, m4.[VDESC] AS mmbcmaterial4,  
    NULL AS mmbcmaterial5, NULL AS mmbcmaterial6,
	CAST(a.mmbcweight1 AS DECIMAL(19, 5)) AS mmbcweight1, 
	CAST(a.mmbcweight2 AS DECIMAL(19, 5)) AS mmbcweight2, 
	CAST(a.mmbcweight3 AS DECIMAL(19, 5)) AS mmbcweight3, 
	CAST(a.mmbcweight4 AS DECIMAL(19, 5)) AS mmbcweight4,
    CAST(0 AS DECIMAL(19, 5)) AS mmbcweight5,
    CAST(0 AS DECIMAL(19, 5)) AS mmbcweight6
FROM Reporting.snapshots.[2024_mmbc_audit] a
LEFT JOIN BC_MatDesc m1 ON m1.OPTFIELD = 'MM01MAT' AND m1.[VALUE] = a.mmbcmaterial1
LEFT JOIN BC_MatDesc m2 ON m2.OPTFIELD = 'MM02MAT' AND m2.[VALUE] = a.mmbcmaterial1
LEFT JOIN BC_MatDesc m3 ON m3.OPTFIELD = 'MM03MAT' AND m3.[VALUE] = a.mmbcmaterial1
LEFT JOIN BC_MatDesc m4 ON m4.OPTFIELD = 'MM04MAT' AND m4.[VALUE] = a.mmbcmaterial1
LEFT JOIN [master].products p ON a.itemsearchname = p.searchname
LEFT JOIN cannew.ICITEMO bci ON bci.OPTFIELD = 'UNIQUECODE' AND a.itemsearchname = bci.ITEMNO
LEFT JOIN sixnew.ICITEMO oni ON oni.OPTFIELD = 'UNIQUECODE' AND a.itemsearchname = oni.ITEMNO


-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": true,
-- META   "editable": false
-- META }

-- CELL ********************

--DROP TABLE IF EXISTS Reporting.snapshots.mmbc_temp;

TRUNCATE TABLE Reporting.snapshots.mmbc_temp;

WITH

BC_SageExtNum AS (
SELECT 
	itemid, externalitemid
FROM (
	SELECT
		RTRIM(ITEMNO) AS itemid, RTRIM(VENDITEMNO) AS externalitemid,
		ROW_NUMBER() OVER (PARTITION BY ITEMNO, VENDITEMNO ORDER BY REC DESC) AS rn
	FROM (
		SELECT DISTINCT 
			ITEMNO, NULLIF(VENDITEMNO, '') AS VENDITEMNO, AUDTDATE+AUDTTIME AS REC
		FROM [LH_CSF_D365_Insights].cannew.POPORL
		WHERE NULLIF(VENDITEMNO, '') LIKE '[0^9]%' AND RIGHT(RTRIM(NULLIF(VENDITEMNO, '')), 2) LIKE '[0^9]%'
		) src1
	)src2
WHERE rn = 1

),

BC_SageItemVendInfo AS (
SELECT
    itemsearchname, [name], category, upc, iv.itemid, brand, ior, externalitemid,
    vendsearchname, [UNIQUEVENDOR] AS vendnum, [vendname], [VENDORTYPE] AS vendgroupid
FROM (
SELECT
    itemsearchname, [name], category, [PRODUCTUPC] AS upc, [UNIQUECODE] AS itemid, [BRANDENG] AS brand, 
    vendsearchname, RTRIM(VENDNAME) AS [vendname], OPTFIELD, NULLIF(LTRIM(RTRIM([VALUE])), '') AS [VALUE],
	CASE WHEN [IOR] = 1 THEN 'yes' ELSE 'no' END AS ior
FROM (
        SELECT 
			RTRIM(I.ITEMNO) AS itemsearchname, RTRIM(I.[DESC]) AS [name], RTRIM(VENDNUM) AS vendsearchname,
			RTRIM(C.[DESC]) AS category, OPTFIELD, NULLIF(LTRIM(RTRIM([VALUE])), '') AS [VALUE]
        FROM [LH_CSF_D365_Insights].cannew.ICITEM I
		LEFT JOIN [LH_CSF_D365_Insights].cannew.ICCATG C
			ON I.CATEGORY = C.CATEGORY
        LEFT JOIN [LH_CSF_D365_Insights].cannew.ICITMV IV
			ON I.ITEMNO = IV.ITEMNO AND VENDTYPE = 1
        LEFT JOIN [LH_CSF_D365_Insights].cannew.ICITEMO O
            ON I.ITEMNO = O.ITEMNO
        WHERE OPTFIELD IN ('PRODUCTUPC','UNIQUECODE','IOR', 'BRANDENG')
    ) src1
PIVOT (MAX([VALUE]) FOR OPTFIELD IN ([PRODUCTUPC], [UNIQUECODE], [IOR], [BRANDENG])) AS i
LEFT JOIN [LH_CSF_D365_Insights].cannew.APVEN A
    ON i.vendsearchname = A.VENDORID
LEFT JOIN [LH_CSF_D365_Insights].cannew.APVENO O
	ON A.VENDORID = O.VENDORID
WHERE OPTFIELD IN ('VENDORTYPE', 'UNIQUEVENDOR')
) src2
PIVOT (MAX([VALUE]) FOR OPTFIELD IN ([VENDORTYPE], [UNIQUEVENDOR])) AS iv 
LEFT JOIN BC_SageExtNum ex
	ON ex.itemid = iv.itemid
),


BC_SageSales AS (
SELECT
	fiscalyear, fiscalmonth, RTRIM(ITEM) AS ITEM, RTRIM(CUSTOMER) AS CUSTOMER, 
	NULLIF(RTRIM(ORDNUMBER),'') AS ORDNUMBER, RTRIM(INVNUM) AS INVNUM, QTY, [TYPE], SHPSTATE
FROM (
	SELECT
		INVFISCYR AS fiscalyear, INVFISCPER AS fiscalmonth, ITEM, 
		(CASE WHEN SALESPER1 IN ('ZBC','ZAB','ZON') THEN 'Staff' ELSE ih.CUSTOMER END) AS CUSTOMER,
		ih.INVNUMBER AS INVNUM, ih.ORDNUMBER, QTYSHIPPED * UNITCONV AS QTY, 'INV' AS [TYPE], SHPSTATE
	FROM [LH_CSF_D365_Insights].cannew.OEINVH ih 
	INNER JOIN [LH_CSF_D365_Insights].cannew.OEINVD id
		ON ih.INVUNIQ = id.INVUNIQ
		AND id.LINETYPE = 1 
		AND id.CATEGORY <> 'DP' 
	WHERE QTYSHIPPED <> 	0 AND INVFISCYR = '2025' AND SALESPER1 NOT IN ('OMOO','SF','CSF')

	UNION ALL

	SELECT
		CRDFISCYR AS fiscalyear, CRDFISCPER AS fiscalmonth, ITEM, 
		(CASE WHEN SALESPER1 IN ('ZBC','ZAB','ZON') THEN 'Staff' ELSE ch.CUSTOMER END) AS CUSTOMER,
		ch.CRDNUMBER AS INVNUM, ch.ORDNUMBER, -1 * QTYRETURN * UNITCONV AS QTY, 'CRD' AS [TYPE], SHPSTATE
	FROM [LH_CSF_D365_Insights].cannew.OECRDH ch 
	INNER JOIN [LH_CSF_D365_Insights].cannew.OECRDD cd
		ON ch.CRDUNIQ = cd.CRDUNIQ
		AND cd.LINETYPE = 1 
		AND cd.CATEGORY <> 'DP' 
	WHERE QTYRETURN <> 0 AND CRDFISCYR = '2025' AND ch.SALESPER1 NOT IN ('OMOO','SF','CSF')
	)src
WHERE LEFT(ITEM,2) NOT IN ('RB','DB')
AND CUSTOMER NOT IN (SELECT DISTINCT [Sage Customer] FROM Reporting.datamart.Customers WHERE Banner = 'WALMART')
),

BC_Data AS (
SELECT
	CAST(fiscalyear AS SMALLINT) AS fiscalyear, fiscalmonth, COALESCE(p.itemnumber, si.itemid) AS [itemid], 
	CASE WHEN CUSTOMER = 'Staff' THEN 'Staff' ELSE COALESCE(c.[Type], RTRIM([VDESC])) END AS [types],
	COALESCE( NULLIF(LTRIM(RTRIM(s.SHPSTATE)), ''), NULLIF(LTRIM(RTRIM(sh.SHIP_PROV)), ''), NULLIF(LTRIM(RTRIM(AR.CODESTTE)), '')) AS soldtoprov, 
	SUM(QTY) AS [qty]
FROM BC_SageSales s
LEFT JOIN [LH_CSF_D365_Insights].[master].products p
	ON s.ITEM = p.searchname
LEFT JOIN (SELECT DISTINCT itemsearchname, itemid FROM BC_SageItemVendInfo) si
	ON s.ITEM = si.itemsearchname
LEFT JOIN LH_CSF_D365_Insights.cannew.ARCUS AR
	ON s.CUSTOMER = AR.IDCUST
LEFT JOIN [LH_CSF_D365_Insights].cannew.ARCUSO ARO
	ON AR.IDCUST = ARO.IDCUST AND OPTFIELD = 'MARKET'
LEFT JOIN [LH_CSF_D365_Insights].cannew.CSOPTFD CS
	ON CS.OPTFIELD = ARO.OPTFIELD AND ARO.[VALUE] = CS.[VALUE]
LEFT JOIN (SELECT DISTINCT [Region], [Sage Customer], [Type] FROM Reporting.datamart.[Customers]) c
    ON [Region] <> 'ON' AND CUSTOMER = c.[Sage Customer]
LEFT JOIN (
		SELECT * FROM (
		SELECT PACKSLIP, SHIP_PROV,
		ROW_NUMBER() OVER (PARTITION BY PACKSLIP ORDER BY ROWID DESC) AS rn
		FROM  LH_CSF_D365_Insights.wms.SHIPHIST) src WHERE rn = 1
	) sh
	ON sh.PACKSLIP = s.ORDNUMBER
GROUP BY fiscalyear, fiscalmonth, (CASE WHEN CUSTOMER = 'Staff' THEN 'Staff' ELSE COALESCE(c.[Type], RTRIM([VDESC])) END), COALESCE(p.itemnumber, si.itemid),
COALESCE( NULLIF(LTRIM(RTRIM(s.SHPSTATE)), ''), NULLIF(LTRIM(RTRIM(sh.SHIP_PROV)), ''), NULLIF(LTRIM(RTRIM(AR.CODESTTE)), ''))
),


ON_SageExtNum AS (
SELECT 
	ITEMNO, VENDITEMNO
FROM (
	SELECT
		RTRIM(ITEMNO) AS ITEMNO, RTRIM(VENDITEMNO) AS VENDITEMNO,
		ROW_NUMBER() OVER (PARTITION BY ITEMNO, VENDITEMNO ORDER BY REC DESC) AS rn
	FROM (
		SELECT DISTINCT 
			ITEMNO, NULLIF(VENDITEMNO, '') AS VENDITEMNO, AUDTDATE+AUDTTIME AS REC
		FROM [LH_CSF_D365_Insights].sixnew.POPORL
		WHERE 
		NULLIF(VENDITEMNO, '') LIKE '[0^9]%'
		AND RIGHT(RTRIM(NULLIF(VENDITEMNO, '')), 2) LIKE '[0^9]%'
		) src1
	)src2
WHERE rn = 1

),

ON_SageItemVendInfo AS (

SELECT
    itemsearchname, [name], category, upc, iv.itemid, brand, ior, externalitemid,
    vendsearchname, [UNIQUEVENDOR] AS vendnum, [vendname], [VENDORTYPE] AS vendgroupid
FROM (
SELECT
    itemsearchname, [name], category, [PRODUCTUPC] AS upc, [UNIQUECODE] AS itemid, [BRANDENG] AS brand, 
    vendsearchname, RTRIM(VENDNAME) AS [vendname], OPTFIELD, NULLIF(LTRIM(RTRIM([VALUE])), '') AS [VALUE],
	CASE WHEN [IOR] = 1 THEN 'yes' ELSE 'no' END AS ior
FROM (
        SELECT 
			RTRIM(I.ITEMNO) AS itemsearchname, RTRIM(I.[DESC]) AS [name], RTRIM(VENDNUM) AS vendsearchname,
			RTRIM(C.[DESC]) AS category, OPTFIELD, NULLIF(LTRIM(RTRIM([VALUE])), '') AS [VALUE]
        FROM [LH_CSF_D365_Insights].sixnew.ICITEM I
		LEFT JOIN [LH_CSF_D365_Insights].sixnew.ICCATG C
			ON I.CATEGORY = C.CATEGORY
        LEFT JOIN [LH_CSF_D365_Insights].sixnew.ICITMV IV
			ON I.ITEMNO = IV.ITEMNO AND VENDTYPE = 1
        LEFT JOIN [LH_CSF_D365_Insights].sixnew.ICITEMO O
            ON I.ITEMNO = O.ITEMNO
        WHERE OPTFIELD IN ('PRODUCTUPC','UNIQUECODE','IOR', 'BRANDENG')
    ) src1
PIVOT (MAX([VALUE]) FOR OPTFIELD IN ([PRODUCTUPC], [UNIQUECODE], [IOR], [BRANDENG])) AS i
LEFT JOIN [LH_CSF_D365_Insights].sixnew.APVEN A
    ON i.vendsearchname = A.VENDORID
LEFT JOIN [LH_CSF_D365_Insights].sixnew.APVENO O
	ON A.VENDORID = O.VENDORID
WHERE OPTFIELD IN ('VENDORTYPE', 'UNIQUEVENDOR')
) src2
PIVOT (MAX([VALUE]) FOR OPTFIELD IN ([VENDORTYPE], [UNIQUEVENDOR])) AS iv 
LEFT JOIN BC_SageExtNum ex
	ON ex.itemid = iv.itemid
),

ON_SageSales AS (
SELECT
	fiscalyear, fiscalmonth, RTRIM(ITEM) AS ITEM, RTRIM(CUSTOMER) AS CUSTOMER, 
	NULLIF(RTRIM(ORDNUMBER),'') AS ORDNUMBER, RTRIM(INVNUM) AS INVNUM, QTY, [TYPE], RTRIM(SHPSTATE) AS SHPSTATE
FROM (
	SELECT
		INVFISCYR AS fiscalyear, INVFISCPER AS fiscalmonth, ITEM, 
		(CASE WHEN SALESPER1 IN ('ZBC','ZAB','ZON') THEN 'Staff' ELSE ih.CUSTOMER END) AS CUSTOMER,
		ih.INVNUMBER AS INVNUM, ih.ORDNUMBER, QTYSHIPPED * UNITCONV AS QTY, 'INV' AS [TYPE], SHPSTATE
	FROM [LH_CSF_D365_Insights].sixnew.OEINVH ih 
	INNER JOIN [LH_CSF_D365_Insights].sixnew.OEINVD id
		ON ih.INVUNIQ = id.INVUNIQ
		AND id.LINETYPE = 1 
		AND id.CATEGORY <> 'DP' 
	WHERE QTYSHIPPED <> 0 AND INVFISCYR = '2025' AND SALESPER1 NOT IN ('OMOO','SF','CSF')

	UNION ALL

	SELECT
		CRDFISCYR AS fiscalyear, CRDFISCPER AS fiscalmonth, ITEM, 		
		(CASE WHEN SALESPER1 IN ('ZBC','ZAB','ZON') THEN 'Staff' ELSE ch.CUSTOMER END) AS CUSTOMER,
		ch.CRDNUMBER AS INVNUM, ch.ORDNUMBER, -1 * QTYRETURN * UNITCONV AS QTY, 'CRD' AS [TYPE], SHPSTATE
	FROM [LH_CSF_D365_Insights].sixnew.OECRDH ch 
	INNER JOIN [LH_CSF_D365_Insights].sixnew.OECRDD cd
		ON ch.CRDUNIQ = cd.CRDUNIQ
		AND cd.LINETYPE = 1 
		AND cd.CATEGORY <> 'DP' 
	WHERE QTYRETURN <> 0 AND CRDFISCYR = '2025' AND ch.SALESPER1 NOT IN ('OMOO','SF','CSF')
	)src 
WHERE LEFT(ITEM,2) NOT IN ('RB','DB') 
AND CUSTOMER NOT IN (SELECT DISTINCT [Sage Customer] FROM Reporting.datamart.Customers WHERE Banner = 'WALMART')
),

ON_Data AS (
SELECT
	fiscalyear, fiscalmonth, [itemid], [types], soldtoprov, SUM([qty]) AS [qty]
FROM (
	SELECT
		CAST(fiscalyear AS SMALLINT) AS fiscalyear, fiscalmonth, COALESCE(p.itemnumber, si.itemid) AS [itemid], 
		COALESCE(c.[Type], 
					(CASE
						WHEN LEFT(CODESLSP1, 2) = 'FS' OR CODESLSP1 IN ('OMOTOTCK','OMOTOTSB') THEN 'Food Service'
						WHEN LEFT(CODESLSP1, 2) IN ('WM', 'OM', 'NA', 'HB') AND CODESLSP1 NOT IN ('OMOTOTCK','OMOTOTSB') THEN 'Grocery'
						WHEN LEFT(CODESLSP1, 2) = 'SF'THEN 'Seafood' WHEN CUSTOMER = 'Staff' THEN 'Staff'
					END)) AS [types],
		COALESCE( NULLIF(LTRIM(RTRIM(s.SHPSTATE)), ''), NULLIF(LTRIM(RTRIM(sh.SHIP_PROV)), ''), NULLIF(LTRIM(RTRIM(AR.CODESTTE)), '')) AS soldtoprov, 
		QTY AS [qty]
	FROM ON_SageSales s
	LEFT JOIN [LH_CSF_D365_Insights].[master].products p
		ON s.ITEM = p.searchname
	LEFT JOIN (SELECT DISTINCT itemsearchname, itemid FROM ON_SageItemVendInfo) si
		ON s.ITEM = si.itemsearchname
	LEFT JOIN LH_CSF_D365_Insights.sixnew.ARCUS AR
		ON s.CUSTOMER = AR.IDCUST
	LEFT JOIN (SELECT DISTINCT [Region], [Sage Customer], [Type] FROM Reporting.datamart.[Customers]) c
		ON [Region] = 'ON' AND CUSTOMER = c.[Sage Customer]
	LEFT JOIN (
			SELECT * FROM (
			SELECT PACKSLIP, SHIP_PROV,
			ROW_NUMBER() OVER (PARTITION BY PACKSLIP ORDER BY ROWID DESC) AS rn
			FROM  LH_CSF_D365_Insights.wms.SHIPHIST) src WHERE rn = 1
		) sh
		ON sh.PACKSLIP = s.ORDNUMBER
	)sr 
GROUP BY fiscalyear, fiscalmonth, [itemid], [types], soldtoprov
),

D365_Data AS (
SELECT
	fiscalyear, fiscalmonth, l.[itemid], [Type] AS [types],
	(CASE WHEN salestype = 'Returned order' THEN h.printmgmtsiteid ELSE COALESCE(adr1.[state], adr2.[state]) END) AS soldtoprov,
	SUM([qty] * ISNULL([factor], 1)) AS [qty]
FROM [LH_CSF_D365_Insights].[master].customer_invoice_line l
INNER JOIN [LH_CSF_D365_Insights].[master].customer_invoice_header h
	ON h.[invoicenumber] = l.[invoicenumber]
	AND ([salestype] = 'Sales order' OR [salestype] = 'Returned order')
INNER JOIN LH_CSF_D365_Insights.[master].fiscal_period f
	ON fiscalyear = '2025'
	AND startdate <= l.[invoicedate] AND l.[invoicedate] <= enddate 
LEFT JOIN [LH_CSF_D365_Insights].[master].[products] i
	ON l.[itemid] = i.[itemnumber]
LEFT JOIN [LH_CSF_D365_Insights].[master].[products_unit_conversion] uom
	ON l.[itemid] = uom.[itemid]
	AND l.[salesunit] = uom.[fromunit]
	AND uom.[tounit] = i.inventoryunit
LEFT JOIN (SELECT DISTINCT [Customer Account], [Type] FROM Reporting.datamart.[Customers]) cust
    ON [custaccount] = cust.[Customer Account]
LEFT JOIN [LH_CSF_D365_Insights].[master].packing_slip_header ps
	ON ps.[salesid] = h.ordernumber
LEFT JOIN (
		SELECT
			[locationid], [validfrom], [validto],
			(CASE WHEN [state] IS NULL THEN LAG([state]) OVER (PARTITION BY locationid, accountnum ORDER BY recid DESC) ELSE [state] END) AS [state]
		FROM [LH_CSF_D365_Insights].[master].[customers_address] 
	) adr1
	ON ps.deliverylocationid = adr1.[locationid] 
	AND [validfrom] <= [deliverydate] AND [deliverydate] <= [validto]
LEFT JOIN (
		SELECT * FROM (
			SELECT
				[locationid], [state], ROW_NUMBER() OVER (PARTITION BY locationid, accountnum ORDER BY recid DESC) AS rn
			FROM [LH_CSF_D365_Insights].[master].[customers_address]) sr WHERE rn = 1
	) adr2
	ON adr1.[state] IS NULL
	AND COALESCE(ps.deliverylocationid, h.deliverylocationid) = adr2.[locationid]
WHERE [custaccount] NOT IN (SELECT DISTINCT [Customer Account] FROM Reporting.datamart.Customers WHERE Banner = 'WALMART' OR Salesperson IS NULL)
GROUP BY fiscalyear, fiscalmonth, l.[itemid], [Type], (CASE WHEN salestype = 'Returned order' THEN h.printmgmtsiteid ELSE COALESCE(adr1.[state], adr2.[state]) END)
),

SingledVend AS (
SELECT
	itemid, vendorid
FROM (
	SELECT
		itemid, vendorid, ROW_NUMBER() OVER (PARTITION BY itemid ORDER BY recid DESC) AS rn
	FROM [LH_CSF_D365_Insights].[master].products_approved_vendor
	WHERE valid = 1
	) sr 
WHERE rn = 1
),

Dataset AS (
	SELECT * FROM BC_Data 
	UNION ALL 
	SELECT * FROM ON_Data 
	UNION ALL 
	SELECT * FROM D365_Data
) 

INSERT INTO Reporting.snapshots.mmbc_temp
SELECT 
	d.fiscalyear, d.fiscalmonth, d.itemid, 
	COALESCE(p.[name], bciv.[name], oniv.[name]) AS [name],
	COALESCE(p.itemgroupname, bciv.[category], oniv.[category]) AS [category],
	COALESCE(p.[brand], bciv.[brand], oniv.[brand]) AS [brand],
	COALESCE(p.primaryvendorid, sv.vendorid, bciv.[vendnum], oniv.[vendnum]) AS primaryvendorid, 
	COALESCE(v.vendname, bciv.vendname, oniv.vendname) AS primaryvendorname, 
	COALESCE(v.vendgroupid, bciv.vendgroupid, oniv.vendgroupid) AS vendgroupid,
	COALESCE(vex.externalitemid, bciv.externalitemid, oniv.externalitemid) AS externalitemid,
	COALESCE(u.upc, bciv.upc, oniv.upc) AS upc, 
	COALESCE(p.ior, bciv.ior, oniv.ior) AS ior, 
	d.[types], 
	(CASE 
		WHEN d.soldtoprov IN ('L6Y 5S5', 'ONTARIO') THEN 'ON' WHEN d.soldtoprov = 'V6C 0C3'THEN 'BC' 
		ELSE d.soldtoprov
	END) AS soldtoprov, d.qty, 'EA' AS unit
--INTO Reporting.snapshots.mmbc_temp
FROM Dataset d
LEFT JOIN [LH_CSF_D365_Insights].[master].products p
	ON d.itemid =  p.itemnumber
LEFT JOIN [LH_CSF_D365_Insights].[master].products_upc u
	ON u.[type] = 'Product UPC' AND u.itemid = p.itemnumber
LEFT JOIN SingledVend sv
	ON p.primaryvendorid IS NULL AND d.[itemid] = sv.itemid 
LEFT JOIN [LH_CSF_D365_Insights].[master].vendors v
	ON v.vendnumber = COALESCE(p.primaryvendorid, sv.vendorid)
LEFT JOIN [LH_CSF_D365_Insights].[master].products_vendor_external_description vex
	ON vex.itemid = p.itemnumber AND vex.vendrelation = p.primaryvendorid
LEFT JOIN BC_SageItemVendInfo bciv
	ON d.itemid =  bciv.itemid
LEFT JOIN ON_SageItemVendInfo oniv
	ON d.itemid =  oniv.itemid
WHERE p.itemgroupname NOT IN ('Raw Material', 'Service Fee', 'MARKETING MATERIAL')





-- METADATA ********************

-- META {
-- META   "language": "sql",
-- META   "language_group": "sqldatawarehouse",
-- META   "frozen": false,
-- META   "editable": true
-- META }
