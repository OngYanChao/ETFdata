# ETF Identifier Mapping Strategy for Morningstar

## Problem Statement

We have LSEG ETFBASE data with **15,802 active ETFs** containing:
- ✅ RIC (ticker symbols) - 100% coverage
- ✅ 8-character ID codes - 91% coverage
- ✅ LSEG internal codes (seccode, dscode, infocode)
- ❌ **NO ISIN identifiers**

We need to map these to **Morningstar SecId** (format: F00000XXXX) to pull holdings data.

---

## Solution Options

### OPTION 1: Use Morningstar's Lookup/Search API ⭐ RECOMMENDED

According to Morningstar Analytics Lab documentation, there are built-in functions for identifier mapping:

#### A. `direct.lookup()` or `direct.search()`
**Purpose**: Search for investments by ticker, name, or other identifiers

**Test this first:**
```python
from morningstar_data import direct

# Try looking up by ticker
result = direct.lookup("SPY")  # or direct.search("SPY")

# Expected output: DataFrame with columns including:
# - SecId (what we need!)
# - FundId
# - Name
# - Ticker
# - ISIN (possibly)
```

#### B. `direct.get_investment_identifier()`
**Purpose**: Map external identifiers to Morningstar SecId/FundId

**Test this:**
```python
# Try different identifier types
result = direct.get_investment_identifier(
    identifier="SPY",
    identifier_type="Ticker"  # or "RIC", "ISIN", etc.
)
```

#### C. `direct.get_universe()`
**Purpose**: Get complete ETF universe with all identifiers

**Test this:**
```python
# Get full ETF universe
etf_universe = direct.get_universe(asset_type="ETF")
# or asset_type="ETE" for Exchange Traded Equity

# Expected columns: SecId, FundId, Ticker, Name, ISIN, etc.
# Then join on Ticker (RIC) with LSEG data
```

**Action Required:**
1. Install morningstar-data package if not already installed
2. Run the test script: `python git_ben/test_identifier_lookup.py`
3. This will test all lookup functions and save results to `output/`

---

### OPTION 2: Use LSEG SecCode to Get ISINs

The LSEG `seccode` field (97% coverage) can be used to retrieve ISINs from other LSEG/Refinitiv datasets.

**Steps:**
1. **Contact LSEG/Refinitiv Support** - Ask for ISIN mapping file using seccode
2. Query their API endpoint (if you have access) for ISIN lookup by seccode
3. Once you have ISINs, use Morningstar lookup to map ISIN → SecId

**LSEG Data Products that contain ISINs:**
- LSEG DataScope Select
- LSEG Tick History
- LSEG Refinitiv Eikon
- LSEG Security Master File

**Contact:** LSEG customer support or your LSEG account manager

---

### OPTION 3: Manual Cross-Reference Database

If APIs aren't available, create a mapping file manually using public sources:

**Data Sources:**
1. **ETF.com** - Has ticker → ISIN mappings for most US ETFs
2. **JustETF** - European ETF database with ISIN
3. **Bloomberg Terminal** - If you have access: `DES <ticker> <GO>` → ISIN field
4. **FactSet** - Ticker to ISIN mapping service
5. **Yahoo Finance** - Limited ISIN data but has some
6. **Morningstar.com** (public website) - Can look up ticker and find SecId/ISIN

**Process:**
1. Export unique RIC symbols from LSEG data
2. Use web scraping or manual lookup to find ISIN/SecId
3. Create mapping table: `ric_to_morningstar_mapping.csv`
4. Join with LSEG data before pulling holdings

---

### OPTION 4: Partial Solution - Start with US ETFs Only

Focus on US market (4,567 ETFs = 29% of total) where ticker mapping is easier:

**Why this works:**
- US tickers are standardized and widely available
- Morningstar's US coverage is most comprehensive
- Many public sources map US ticker → ISIN

**Steps:**
1. Extract US ETFs: `df[df['region'] == 'US']`
2. Use ticker symbols to look up in Morningstar
3. Expand to other markets later

---

## Recommended Workflow

### Phase 1: Test Morningstar Lookup (TODAY)

```bash
# Run the test script I created
python git_ben/test_identifier_lookup.py
```

This will tell us which lookup functions are available.

### Phase 2A: If Lookup Works (BEST CASE)

```python
# Read LSEG data
lseg_df = pd.read_parquet('build/ETF/LSEG_ETFBASE_20251024_173146 (1).parquet')
active_etfs = lseg_df[lseg_df['statuscode'] == 'A'].copy()

# Get Morningstar identifiers using ticker/RIC
morningstar_ids = []
for ric in active_etfs['ric'].unique():
    try:
        result = direct.lookup(ric)  # or whatever function works
        if not result.empty:
            morningstar_ids.append({
                'ric': ric,
                'SecId': result['SecId'].iloc[0],
                'FundId': result.get('FundId', [None]).iloc[0],
                'ISIN': result.get('ISIN', [None]).iloc[0]
            })
    except:
        pass

# Create mapping
mapping_df = pd.DataFrame(morningstar_ids)
mapping_df.to_csv('build/ETF/ric_to_secid_mapping.csv', index=False)

# Merge with LSEG data
final_df = active_etfs.merge(mapping_df, on='ric', how='left')

# Extract SecIds for holdings pull
secids_to_pull = final_df['SecId'].dropna().unique().tolist()

# Use existing code to pull holdings
python git_ben/pull_holdings_by_fund.py --sec-ids secids_to_pull
```

### Phase 2B: If Lookup Doesn't Work (BACKUP PLAN)

1. **Get ISINs from LSEG**: Contact LSEG support for seccode → ISIN mapping
2. **Use Morningstar lookup with ISIN**: Most financial systems accept ISIN
3. **Manual mapping for key markets**: Focus on US, UK, EU first

---

## Next Steps

**IMMEDIATE (today):**
1. ✅ Token saved: `git_ben/ben_morningstar-2025-10-25.txt`
2. ✅ ETF list created: `build/ETF/etf_list_for_morningstar.csv`
3. ⏳ **Run test script to check lookup capabilities**
   ```bash
   python git_ben/test_identifier_lookup.py
   ```

**AFTER TEST RESULTS:**
- If lookup works → Proceed with automated mapping (Phase 2A)
- If lookup fails → Contact LSEG for ISIN data (Phase 2B)

---

## Contact Information

**Morningstar Support:**
- Analytics Lab: https://docs-analyticslab.morningstar.com/
- Support email: (check your Morningstar account for contact)
- Ask specifically about: "Ticker/RIC to SecId mapping" or "ETF universe endpoint"

**LSEG/Refinitiv Support:**
- Ask for: "ISIN lookup using seccode/infocode from ETFBASE dataset"
- Mention you need this for cross-referencing with Morningstar data

---

## Files Created

1. `build/ETF/etf_list_for_morningstar.csv` - Full active ETF list from LSEG
2. `git_ben/test_identifier_lookup.py` - Test script for lookup functions
3. `build/ETF/MAPPING_STRATEGY.md` - This document

---

## Success Criteria

✅ We need to obtain Morningstar SecId for at least 80% of the 15,802 active ETFs
✅ Prioritize US (4,567), Canada (1,770), Germany (1,556), China (1,324) = 9,217 ETFs (58%)
✅ Once we have SecIds, use existing code (`pull_holdings_by_fund.py`) to pull holdings

---

## Questions to Ask Morningstar Support

If test script doesn't reveal lookup functions:

1. "How can I map external ticker symbols (RIC codes) to Morningstar SecId?"
2. "Is there an ETF universe endpoint that returns SecId, Ticker, and ISIN?"
3. "Can I search for investments by ticker and retrieve their SecId?"
4. "What is the recommended workflow for importing external fund lists into Morningstar Direct?"
5. "Do you have a batch identifier lookup service for converting tickers to SecIds?"
