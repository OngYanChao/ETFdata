/*
This file reads from existing tables from the snowflake database, and creates new tables based on the data there
This file is ran elsewhere manually, and the new tables already exist in the database. This file is just for viewing

Tables in the snowflake database:

  1. lseg_qa.dbo.DS2CtryQtInfo (lines 13-14)
    - Contains ETF metadata with ticker symbols
  2. lseg_qa.dbo.vw_SecurityMappingX (lines 51-54)
    - Maps ETF info codes to security codes
  3. COREDATABASE.JARVIS.LSEG_SECURITYMASTER (line 55)
    - Contains security master data (ID, Name)
  4. lseg_qa.dbo.vw_ds2totalreturn (line 101)
    - Daily total return data
  5. lseg_qa.dbo.vw_ds2pricing (line 104)
    - Daily pricing data (OHLC, volume)
  6. lseg_qa.dbo.vw_ds2mktcap (line 109)
    - Market cap and shares outstanding

Creates the LSEG_ETFBASE and the LSEG_ETF_DAILY tables
The two tables are stored in the snowflake database COREDATABASE, under the JARVIS schema

You can query them with:
  SELECT * FROM COREDATABASE.JARVIS.LSEG_ETFBASE;
  SELECT * FROM COREDATABASE.JARVIS.LSEG_ETF_DAILY
*/

CREATE OR REPLACE TABLE COREDATABASE.JARVIS.LSEG_ETFBASE AS
WITH cleaned_symbols AS (
    SELECT 
        CQI.*,
        -- CQI is used as an alias for the table, lseg_qa.dbo.DS2CtryQtInfo
        --  .* selects all existing columns from that table. The comma after it means "and also add these additional columns..."
        -- Extract clean symbol once 
        CASE 
            WHEN CHARINDEX(':', CQI.DSMNEM) > 0 THEN 
            -- checking if the field DSMNEM contains a colon 
                SUBSTRING(CQI.DSMNEM, CHARINDEX(':', CQI.DSMNEM) + 1, LEN(CQI.DSMNEM))
                -- extracting everything in the string after the colon
            WHEN CHARINDEX('@', CQI.DSMNEM) > 0 THEN 
                SUBSTRING(CQI.DSMNEM, CHARINDEX('@', CQI.DSMNEM) + 1, LEN(CQI.DSMNEM))
            ELSE CQI.DSMNEM
        END AS clean_symbol
        -- if colon or @ not found, use the original value
    FROM lseg_qa.dbo.DS2CtryQtInfo CQI
    WHERE CQI.TypeCode = 'ET'
        AND CQI.ISPRIMQT = 1
        AND CQI.DSMNEM IS NOT NULL
        AND CQI.DSMNEM != ''
),
base_data AS (
    SELECT 
        CS.InfoCode,
        CS.DsCode,
        CS.REGION,
        CS.ISPRIMQT,
        CS.DsQtName,
        CS.StatusCode,
        CS.delistdate,
        CS.PRIMISOCURRCODE,
        CS.DSMNEM,
        CS.clean_symbol,
        -- Create final symbol using the already extracted clean_symbol
        CASE 
            WHEN CS.REGION = 'US' THEN CS.clean_symbol
            ELSE CONCAT(CS.REGION, ':', CS.clean_symbol)
        END AS symbol,
        DMP.SecCode,
        DMP.typ,
        DMP.STARTDATE AS SECCODE_STARTDATE,
        DMP.ENDDATE AS SECCODE_ENDDATE,
        SM.ID,
        SM.Name,
        ROW_NUMBER() OVER (
            PARTITION BY 
                CASE 
                    WHEN CS.REGION = 'US' THEN CS.clean_symbol
                    ELSE CONCAT(CS.REGION, ':', CS.clean_symbol)
                END
            ORDER BY DMP.STARTDATE DESC NULLS LAST
        ) AS rn
    FROM cleaned_symbols CS
    LEFT JOIN lseg_qa.dbo.vw_SecurityMappingX DMP
        ON CS.InfoCode = DMP.VenCode
        AND DMP.VenType = 33
        AND DMP.Rank = 1
    LEFT JOIN COREDATABASE.JARVIS.LSEG_SECURITYMASTER SM
        ON DMP.SecCode = SM.SecCode
        AND DMP.typ = SM.typ
)
SELECT 
    InfoCode,
    DsCode,
    REGION,
    ISPRIMQT,
    DsQtName,
    StatusCode,
    delistdate,
    PRIMISOCURRCODE,
    DSMNEM,
    symbol as RIC,
    SecCode,
    typ,
    SECCODE_STARTDATE,
    SECCODE_ENDDATE,
    ID,
    Name
FROM base_data
WHERE rn = 1;

select count(*) from coredatabase.jarvis.lseg_etfbase;
select * from coredatabase.jarvis.lseg_etfbase limit 100;
select SYMBOL, count(*) as c from lseg_etfbase group by SYMBOL order by c desc;

CREATE OR REPLACE TABLE COREDATABASE.JARVIS.LSEG_ETF_DAILY
CLUSTER BY (DATE, RIC)
AS
WITH base_data AS (
    SELECT 
        ri.INFOCODE,
        TO_DATE(ri.MARKETDATE) as DATE,
        ri.RI,
        p.OPEN_,
        p.HIGH,
        p.LOW,
        p.CLOSE_,
        p.VOLUME,
        p.VWAP,
        mcap.MKTCAP,
        mcap.NUMSHRS,
        mcap.UNADJCLOSE,
        mcap.CURRENCY
    FROM lseg_qa.dbo.vw_ds2totalreturn ri
    INNER JOIN COREDATABASE.JARVIS.LSEG_ETFBASE etf
        ON ri.INFOCODE = etf.InfoCode  -- Join with ETFBASE to get all ETFs
    INNER JOIN lseg_qa.dbo.vw_ds2pricing p
        ON ri.INFOCODE = p.INFOCODE
        AND ri.MARKETDATE = p.MARKETDATE
        AND p.ADJTYPE = 2
        AND p.ISPRIMEXCHQT = 'Y'
    LEFT JOIN lseg_qa.dbo.vw_ds2mktcap mcap
        ON ri.INFOCODE = mcap.INFOCODE
        AND ri.MARKETDATE = mcap.MARKETDATE
    WHERE ri.MARKETDATE >= '2010-01-01'
        AND ri.ISPRIMEXCHQT = 'Y'
),
with_calculations AS (
    SELECT 
        bd.*,
        -- Pre-calculate lag values for efficiency
        LAG(bd.RI) OVER (PARTITION BY bd.INFOCODE ORDER BY bd.DATE) as prev_ri,
        LAG(bd.CLOSE_) OVER (PARTITION BY bd.INFOCODE ORDER BY bd.DATE) as prev_close
    FROM base_data bd
)
SELECT
    wc.INFOCODE,
    etf.RIC,  -- Get RIC from ETFBASE table
    wc.DATE,
    wc.OPEN_ as OPEN,
    wc.HIGH,
    wc.LOW,
    wc.CLOSE_ as CLOSE,
    wc.VOLUME,
    wc.VWAP,
    -- Return calculations with full precision
    CASE 
        WHEN wc.prev_ri IS NOT NULL AND wc.prev_ri != 0
        THEN (wc.RI / wc.prev_ri - 1) * 100
        ELSE NULL 
    END AS changePercent,
    CASE 
        WHEN wc.prev_close IS NOT NULL AND wc.prev_close != 0
        THEN wc.CLOSE_ - wc.prev_close
        ELSE NULL 
    END AS change,
    wc.MKTCAP,
    wc.NUMSHRS,
    wc.UNADJCLOSE,
    wc.CURRENCY
FROM with_calculations wc
INNER JOIN COREDATABASE.JARVIS.LSEG_ETFBASE etf
    ON wc.INFOCODE = etf.InfoCode  -- Join to get the RIC
ORDER BY wc.INFOCODE, wc.DATE;

select count(distinct INFOCODE) from lseg_etf_daily;
select max(date) from coredatabase.jarvis.lseg_etf_daily;

select * from coredatabase.jarvis.lseg_company_info where RIC = 'RLHA.MX';

select DISTINCT CURRENCY from coredatabase.jarvis.lseg_daily where RIC = 'RLHA.MX' limit 5;

select * from coredatabase.jarvis.lseg_etf_daily where RIC = 'SPY' order by date desc limit 100;



