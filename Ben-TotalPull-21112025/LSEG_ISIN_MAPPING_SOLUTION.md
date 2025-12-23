# LSEG to Morningstar ISIN Mapping Solution

## Problem Statement

LSEG ETFBASE dataset contains 15,802 active ETFs with RIC codes, but:
- RIC format in ETFBASE is **non-standard** (uses `CA:`, `AU:`, `DE:` prefixes)
- No ISIN field in the ETFBASE dataset
- Need ISINs to map to Morningstar SecId for holdings data

## Solution: Two-Tier Systematic Approach

### Architecture

```
LSEG ETFBASE (15,802 ETFs)
         |
         v
    ┌─────────────────────┐
    │  Tier 1: Direct     │
    │  RIC Conversion     │  <- Fast, uses batch API calls
    │  (Western markets)  │     100 RICs per call
    └─────────────────────┘
         |
         v (if no ISIN found)
    ┌─────────────────────┐
    │  Tier 2: Name       │
    │  Search Fallback    │  <- Uses ld.discovery.search()
    │  (Asian markets)    │     LSEG's official discovery API
    └─────────────────────┘
         |
         v
   ISIN + Proper RIC mapping
```

### Tier 1: Direct RIC Suffix Conversion

**Approach**: Convert LSEG ETFBASE RIC format to proper Reuters RIC format using discovered exchange mappings.

**Discovery Method** (`git_ben/discover_ric_format_mapping.py`):
1. Test each region with known exchange suffixes from Reuters documentation
2. Validate by making actual API calls
3. Record only mappings with ≥80% success rate
4. Save to `build/ETF/ric_format_mappings_discovered.csv`

**Reliable Mappings Discovered** (12 regions, 10,742 ETFs):

| Region | ETFs  | Prefix in Data | Proper Suffix | Example Conversion        |
|--------|-------|----------------|---------------|---------------------------|
| US     | 4,567 | (none)         | (none)        | `AAA` → `AAA`            |
| CA     | 1,770 | `CA:`          | `.TO`         | `CA:ABHI` → `ABHI.TO`    |
| DE     | 1,556 | `DE:`          | `.DE`         | `DE:10AI` → `10AI.DE`    |
| GB     | 1,087 | `GB:`          | `.L`          | `GB:30GB` → `30GB.L`     |
| AU     | 432   | `AU:`          | `.AX`         | `AU:A200X` → `A200.AX`   |
| CH     | 441   | `CH:`          | `.S`          | `CH:xxx` → `xxx.S`       |
| FR     | 427   | `FR:`          | `.PA`         | `FR:xxx` → `xxx.PA`      |
| ZA     | 119   | `ZA:`          | `.J`          | `ZA:xxx` → `xxx.J`       |
| VN     | 18    | `VN:`          | `.HM`         | `VN:xxx` → `xxx.HM`      |
| Others | 325   | Various        | Various       |                           |

**Special Transformations**:
- **Australian ETFs**: Strip trailing 'X' before adding `.AX`
  - `AU:A200X` → `A200` → `A200.AX` ✅
  - `AU:1GOVX` → `1GOV` → `1GOV.AX` ✅

**API Method**: Batch calls using `ld.get_data(universe=[list of 100 RICs], fields=['TR.ISIN'])`

**Performance**: ~106 API calls for 10,620 ETFs (vs 10,620 individual calls)

### Tier 2: Name-Based Search Fallback

**Approach**: For regions where RIC format couldn't be systematically determined (mainly Asian markets: CN, JP, KR, TW, HK, SG, IN, etc.)

**Why Needed**:
- Asian markets use **numeric RIC codes** (e.g., `589950.SS` for China, `1498.T` for Japan)
- LSEG ETFBASE stores internal codes (`CN:1FU`, `JP:AMON`) that are NOT the actual Reuters RICs
- No systematic mapping exists between ETFBASE codes and numeric RICs

**Method**:
1. Use `ld.discovery.search(etf_name)` to query LSEG's instrument database
2. Filter results to `BusinessEntity == 'QUOTExFUND'` (actual traded instruments)
3. Use intelligent matching:
   - Name similarity score (using SequenceMatcher)
   - ISIN country code validation (boost score if matches region)
   - Take best match above 0.5 threshold
4. Extract proper RIC and ISIN from search result

**Example**:
```python
# CN:1FU in LSEG ETFBASE
# Name: "Fullgoal STAR 100 Index ETF"

search_result = ld.discovery.search("Fullgoal STAR 100")
# Returns: RIC = 589950.SS, ISIN = CNE1000073L4
```

**Regions Requiring Tier 2** (5,060 ETFs):
- CN (1,324), KR (1,031), JP (353), BR (405), TW (300), HK (217), IN (290), and others

## Implementation Scripts

### 1. Discovery Script
**File**: `git_ben/discover_ric_format_mapping.py`
**Purpose**: Test and discover proper RIC format for each region
**Output**: `build/ETF/ric_format_mappings_discovered.csv`
**Run**: `python3.10 git_ben/discover_ric_format_mapping.py`

### 2. Batch-Optimized Production Script
**File**: `git_ben/pull_isin_two_tier_batched.py`
**Purpose**: Production ISIN mapping with rate limit handling
**Features**:
- Batch API calls (100 RICs per call for Tier 1)
- Exponential backoff on rate limits
- Resume capability (skips already-mapped ISINs)
- 2-second delays between batches

**Run**: `python3.10 git_ben/pull_isin_two_tier_batched.py`

## Rate Limiting Considerations

### LSEG API Limits (Observed)
- Approximately **1,000-1,500 requests** before throttling
- Throttling lasts **~1 hour**
- Error message: "Too many requests, please try again later"

### Mitigation Strategies
1. **Batch calls**: 100 RICs per request reduces calls by 100x
2. **Conservative delays**: 2 seconds between batch calls
3. **Exponential backoff**: 60s, 120s, 240s delays on rate limit errors
4. **Resume capability**: Save progress every 500 ETFs
5. **Run during off-peak hours**: Less competition for API quota

### Estimated Runtime (with batching)
- **Tier 1**: 10,620 ETFs ÷ 100 per batch × 2s delay = **~4 minutes**
- **Tier 2**: 5,060 ETFs × 0.5s per search = **~42 minutes**
- **Total**: ~46 minutes (vs 28 minutes that hit rate limits)

## Expected Coverage

### Tier 1 (High Confidence)
- **Western markets**: 10,742 ETFs (68% of total)
- **Expected success**: 85-95% (some delisted/data issues)
- **Estimated ISINs**: ~9,500

### Tier 2 (Medium Confidence)
- **Asian & other markets**: 5,060 ETFs (32% of total)
- **Expected success**: 40-60% (depends on name matching accuracy)
- **Estimated ISINs**: ~2,500

### Total Projected Coverage
- **Target**: 12,000+ ISINs (76% of 15,802 ETFs)
- **Current**: 784 ISINs (5%) - partial run before rate limits

## Files Created

| File | Purpose |
|------|---------|
| `discover_ric_format_mapping.py` | Discover exchange suffix mappings |
| `ric_format_mappings_discovered.csv` | Discovered mappings (data-driven) |
| `pull_isin_two_tier_batched.py` | Production script (batch-optimized) |
| `ric_to_isin_batched_YYYYMMDD_HHMMSS.csv` | Final ISIN mapping output |
| `test_lseg_connection.py` | Quick connection test |

## Next Steps After ISIN Mapping

Once ISINs are obtained:

### 1. Merge with LSEG ETFBASE
```python
import pandas as pd

# Load LSEG data
lseg_df = pd.read_parquet('build/ETF/LSEG_ETFBASE_20251024_173146 (1).parquet')

# Load ISIN mapping
isin_map = pd.read_csv('build/ETF/ric_to_isin_batched_YYYYMMDD_HHMMSS.csv')

# Merge
merged = lseg_df.merge(
    isin_map[['ric_stored', 'ISIN', 'ric_proper']],
    left_on='ric',
    right_on='ric_stored',
    how='left'
)

print(f"ISIN coverage: {merged['ISIN'].notna().sum()} / {len(merged)}")
```

### 2. Map ISIN to Morningstar SecId
```python
import morningstar_data as md
from morningstar_data.direct import InvestmentIdentifier

# Use ISINs to lookup Morningstar SecId
def get_secid_from_isin(isin):
    try:
        investment = InvestmentIdentifier(isin=isin)
        result = md.direct.lookup.investments(investment=investment)
        if not result.empty:
            return result['SecId'].iloc[0]
    except:
        pass
    return None

# Map all ISINs
merged['SecId'] = merged['ISIN'].apply(
    lambda x: get_secid_from_isin(x) if pd.notna(x) else None
)
```

### 3. Pull Holdings Data
```python
# Create fund list for holdings pull
fund_list = merged[merged['SecId'].notna()][['SecId', 'ric', 'ISIN', 'name']]
fund_list = fund_list.rename(columns={'SecId': 'InvestmentId'})
fund_list.to_csv('build/ETF/etf_list_for_holdings_pull.csv', index=False)

# Use existing holdings puller
# python git_ben/pull_holdings_by_fund.py --input build/ETF/etf_list_for_holdings_pull.csv
```

## Troubleshooting

### Rate Limit Errors
**Symptom**: "Too many requests, please try again later"
**Solution**:
1. Wait 1-2 hours for limits to reset
2. Increase `RATE_LIMIT_DELAY` from 2s to 5s
3. Reduce `BATCH_SIZE` from 100 to 50
4. Run during off-peak hours (evening/weekend)

### Low Coverage in Specific Regions
**Symptom**: Tier 1 returning 0 ISINs for a region with discovered mapping
**Diagnosis**:
1. Check if mapping file exists and loads correctly
2. Test manual conversion for sample RIC
3. Verify exchange suffix is correct

**Solution**: Re-run discovery script for that region with more samples

### Tier 2 Returns Wrong Matches
**Symptom**: ISIN country code doesn't match ETF region
**Solution**: Adjust match threshold in `select_best_match()` from 0.5 to 0.7

## API Reference

### LSEG Data Library Functions Used

1. **`ld.open_session()`** - Opens desktop session with Workspace
2. **`ld.get_data(universe, fields)`** - Bulk data retrieval (supports batching)
3. **`ld.discovery.search(keyword)`** - Search LSEG instrument database
4. **`ld.close_session()`** - Clean session closure

### Key Data Fields

- **TR.ISIN** - International Securities Identification Number
- **TR.RIC** - Reuters Instrument Code (proper format)
- **TR.ExchangeCode** - Exchange identifier
- **TR.CommonName** - Security name

## Success Metrics

✅ **Systematic approach**: No hard-coded mappings, uses LSEG's own APIs
✅ **Data-driven**: Mappings discovered through testing, not assumed
✅ **Robust**: Two-tier fallback ensures maximum coverage
✅ **Resumable**: Can recover from interruptions
✅ **Rate-limit aware**: Batch processing and retry logic

## Status

**Date**: 2025-11-03
**ISINs Mapped**: 784 (partial - rate limited)
**Next Run**: Batch-optimized script ready
**Estimated Full Coverage**: 12,000+ ISINs (76%)
