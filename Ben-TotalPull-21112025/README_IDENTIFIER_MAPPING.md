# ETF Identifier Mapping - RIC to Morningstar SecId

## Overview

Successfully identified the method to map RIC (ticker symbols) from LSEG ETFBASE data to Morningstar SecId using Morningstar's **`lookup.investments()`** API function.

## Solution Found ✅

### Morningstar API Function: `lookup.investments()`

**Documentation**: https://docs-analyticslab.morningstar.com/latest/morningstar_data/lookup.html

```python
import morningstar_data as md
from morningstar_data.direct import InvestmentIdentifier

# Look up by ticker
investment = InvestmentIdentifier(ticker="SPY")
result = md.direct.lookup.investments(investment=investment)

# Result contains: SecId, FundId, ISIN, CUSIP, Name, Exchange, etc.
```

### Key Features

- **Input**: Ticker symbol, optionally with currency and exchange
- **Output**: DataFrame with:
  - `SecId` - Morningstar's unique security identifier (what we need!)
  - `FundId` - Fund-level identifier
  - `ISIN` - International identifier
  - `CUSIP` - North American identifier
  - `Name`, `Exchange`, `Country`, etc.

## Automated Mapping Script

**Location**: `git_ben/map_ric_to_secid.py`

### What It Does

1. **Loads LSEG ETFBASE data** (15,802 active ETFs)
2. **Tests with sample tickers** (SPY, QQQ, IVV, etc.)
3. **Maps all RIC symbols** to Morningstar SecId using `lookup.investments()`
4. **Handles rate limiting** and retries
5. **Saves mapping file**: `build/ETF/ric_to_secid_mapping.csv`
6. **Generates reports** on coverage and missing mappings

### Usage

```bash
# Run the mapping script
python git_ben/map_ric_to_secid.py
```

**What to expect:**
1. Script loads LSEG data (15,802 active ETFs)
2. Tests with 10 sample tickers to verify API access
3. Asks for confirmation before proceeding with full mapping
4. Maps all tickers (estimated 2-5 hours with rate limiting)
5. Saves results to `build/ETF/ric_to_secid_mapping.csv`

### Output Files

1. **`build/ETF/ric_to_secid_mapping.csv`** - Main mapping file
   - Columns: `ric`, `SecId`, `FundId`, `ISIN`, `CUSIP`, `Name`, `Exchange`, `Currency`, `Country`, etc.
   - Use this to join with LSEG data

2. **`build/ETF/test_mapping_sample.csv`** - Test results from sample tickers
   - Verify API is working before full run

3. **`build/ETF/missing_mappings.csv`** - Tickers that couldn't be mapped
   - For follow-up investigation or manual mapping

## Workflow After Mapping

### Step 1: Run Mapping Script

```bash
python git_ben/map_ric_to_secid.py
```

### Step 2: Merge with LSEG Data

```python
import pandas as pd

# Load LSEG data
lseg_df = pd.read_parquet('build/ETF/LSEG_ETFBASE_20251024_173146 (1).parquet')
active_etfs = lseg_df[lseg_df['statuscode'] == 'A']

# Load mapping
mapping = pd.read_csv('build/ETF/ric_to_secid_mapping.csv')

# Merge to get SecIds
etfs_with_secid = active_etfs.merge(mapping[['ric', 'SecId', 'FundId', 'ISIN']], on='ric', how='left')

# Extract SecIds for holdings pull
secids = etfs_with_secid['SecId'].dropna().unique().tolist()
print(f"Ready to pull holdings for {len(secids):,} ETFs")
```

### Step 3: Pull Holdings Data

Create a fund list CSV:

```python
# Create metadata file for holdings pull
fund_metadata = etfs_with_secid[['SecId', 'ric', 'name', 'region']].dropna(subset=['SecId'])
fund_metadata = fund_metadata.rename(columns={'SecId': 'InvestmentId'})
fund_metadata.to_csv('build/ETF/etf_metadata_for_pull.csv', index=False)
```

Then use your existing code:

```bash
# Use the existing holdings puller
python git_ben/pull_holdings_by_fund.py --input build/ETF/etf_metadata_for_pull.csv
```

## Expected Coverage

Based on similar projects and Morningstar's global coverage:

- **US ETFs (4,567)**: ~95% coverage expected
- **Canada (1,770)**: ~90% coverage
- **Europe (DE/GB/FR: ~3,270)**: ~85% coverage
- **Asia (CN/JP/HK: ~1,894)**: ~70% coverage
- **Other markets**: Variable, 40-80%

**Overall estimate**: 75-85% of the 15,802 ETFs should map successfully

## Handling Failed Mappings

For ETFs that don't map automatically:

### Option 1: Add Currency/Exchange Filters

Some tickers may need additional parameters:

```python
# More specific lookup
investment = InvestmentIdentifier(
    ticker="XXX",
    base_currency="Canadian Dollar",
    exchange="Toronto Stock Exchange"
)
```

### Option 2: Search by Name

For failed tickers, try keyword search:

```python
# Search by name instead of ticker
result = md.direct.lookup.investments(
    keyword="Vanguard S&P 500",
    count=10
)
```

### Option 3: Manual Lookup

For critical ETFs, manually look up on:
- Morningstar.com (get SecId from URL or fund page)
- Create supplemental mapping file
- Merge with automated mappings

## Rate Limiting Considerations

The script includes conservative rate limiting:

- **Pauses every 100 requests** (2 seconds)
- **Retry logic** (3 attempts per ticker)
- **Error handling** for API failures

**Estimated time**: 2-5 hours for full 15,802 ETFs

If you hit rate limits, adjust in the script:
```python
# Increase pause frequency
if idx % 50 == 0:  # Pause more frequently
    time.sleep(5)  # Longer pauses
```

## Troubleshooting

### Error: "No module named 'morningstar_data'"

The morningstar-data package should already be installed based on your existing scripts. If not:

```bash
pip install morningstar-data
```

Check which Python environment your other scripts use:
```bash
# Find where test_token.py runs successfully
head -1 git_ben/test_token.py
```

### Error: "Authentication failed"

Ensure you're using today's token:
```bash
# Check token date
ls -la git_ben/ben_morningstar-*.txt
```

Token file should be: `ben_morningstar-2025-10-25.txt`

### Error: "Too many requests" / Rate limiting

Increase delays in the script:
```python
time.sleep(5)  # Increase from 2 seconds
```

Or reduce batch size before pauses:
```python
if idx % 50 == 0:  # Instead of 100
```

## Next Steps After Mapping

1. ✅ **Run mapping script**: `python git_ben/map_ric_to_secid.py`
2. ✅ **Review coverage**: Check statistics in output
3. ✅ **Prepare metadata file**: Create fund list with SecIds
4. ✅ **Pull holdings**: Use existing `pull_holdings_by_fund.py`
5. ✅ **Set date range**: Pull monthly holdings from 2000-01 to 2025-10

## Timeline Estimate

- **Mapping (one-time)**: 2-5 hours
- **Holdings pull**: Depends on number of ETFs and date range
  - ~15,000 ETFs × 300 months = 4.5M fund-month combinations
  - At 60 calls/minute, batches of 10: ~7,500 hours = 313 days continuous
  - **Recommendation**: Start with subset or specific date ranges

### Suggested Approach

**Phase 1**: Map identifiers (this script)
**Phase 2**: Pull holdings for US ETFs only (4,567 × 0.95 = ~4,300 ETFs)
**Phase 3**: Pull holdings for major markets (US, CA, EU, CN = ~9,000 ETFs)
**Phase 4**: Expand to remaining markets

## Files Summary

| File | Purpose |
|------|---------|
| `git_ben/map_ric_to_secid.py` | Main mapping script |
| `build/ETF/ric_to_secid_mapping.csv` | Output: RIC → SecId mapping |
| `build/ETF/test_mapping_sample.csv` | Test results |
| `build/ETF/missing_mappings.csv` | Failed mappings for review |
| `build/ETF/MAPPING_STRATEGY.md` | Strategy document |
| `build/ETF/README_IDENTIFIER_MAPPING.md` | This file |

## Support

**Morningstar API Issues:**
- Documentation: https://docs-analyticslab.morningstar.com/
- Check your Morningstar account for support contact

**Script Issues:**
- Check logs in output
- Review `build/ETF/missing_mappings.csv` for patterns
- Contact Morningstar support for specific tickers that fail

---

**Status**: Ready to run
**Last Updated**: 2025-10-25
**Token**: ✅ Saved for today
