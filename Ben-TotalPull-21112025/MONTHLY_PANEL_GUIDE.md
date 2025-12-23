# ETF Monthly Panel Data Pull Guide

**Created:** November 2, 2025
**Script:** `git_ben/pull_etf_monthly_panel.py`

---

## Overview

This script pulls comprehensive monthly time-series data for all 4,558 US ETFs from 2000-2025:

1. **Monthly Returns** - Fund-month panel with monthly return data
2. **Operations Data** - TNA/AUM, NAV, Shares Outstanding (time series)
3. **Fees & Expenses** - Management fees, expense ratios, turnover

Adapted from China mutual fund scripts for the ETF universe.

---

## Quick Start

### Test Mode (10 ETFs, 2024-2025)
```bash
python3.10 git_ben/pull_etf_monthly_panel.py --test
```

### Full Pull (All 4,558 ETFs, 2000-2025)
```bash
python3.10 git_ben/pull_etf_monthly_panel.py
```

### Custom Date Range
```bash
python3.10 git_ben/pull_etf_monthly_panel.py --start 2020-01-01 --end 2025-10-31
```

---

## What Gets Pulled

### 1. Monthly Returns
- **Data source:** `direct.get_returns()` with `Frequency.monthly`
- **Format:** ETF-month panel
- **Columns:** `Id`, `Date`, `Monthly Return`, `Name`, `ric`
- **Expected rows:** ~4,558 ETFs × 310 months = ~1.4M observations
- **Time range:** 2000-01 to 2025-10 (actual coverage varies by ETF inception date)

### 2. Operations Data
- **Data source:** `direct.get_investment_data()` with dataset `0026-0034`
- **Contains:**
  - NAV (Net Asset Value)
  - Fund Size (Total Net Assets / AUM)
  - Shares Outstanding
  - Various date fields for each metric
- **Format:** Multiple records per ETF (time series)
- **Note:** Object columns converted to strings for parquet compatibility

### 3. Fees and Expenses
- **Data source:** `direct.get_investment_data()` with dataset `0026-0058`
- **Contains:**
  - Management Fee
  - Expense Ratios (Prospectus Net/Gross, Annual Report)
  - 12b-1 Fee
  - Turnover ratios
  - Performance fees
- **Format:** One or more records per ETF
- **Note:** Object columns converted to strings for parquet compatibility

---

## Output

### Directory Structure
```
build/ETF/monthly_panel/
├── etf_monthly_returns_TIMESTAMP.parquet
├── etf_monthly_returns_TIMESTAMP.csv
├── etf_operations_tna_nav_TIMESTAMP.parquet
├── etf_operations_tna_nav_TIMESTAMP.csv
├── etf_fees_expenses_TIMESTAMP.parquet
└── etf_fees_expenses_TIMESTAMP.csv
```

### File Sizes (Estimated for Full Pull)
- **Returns:** ~100-200 MB (compressed parquet), ~1.4M rows
- **Operations:** ~500 MB - 1 GB (time series data)
- **Fees:** ~50-100 MB (mostly static data)

---

## Performance

### Test Mode (10 ETFs, 2024-2025)
- **Duration:** ~30 seconds
- **API calls:** ~3 batches
- **Output:**
  - 220 return observations
  - 10 operation records
  - 10 fee records

### Full Pull (4,558 ETFs, 2000-2025)
- **Estimated duration:** 30-60 minutes
- **API calls:** ~30 batches (500 ETFs per batch)
- **Rate limiting:** 1 second between batches
- **Batch size:** 500 (configurable with `--batch-size`)

---

## Usage Examples

### Example 1: Full Historical Pull
```bash
# Pull all data from 2000 to today
python3.10 git_ben/pull_etf_monthly_panel.py

# Monitor progress
tail -f build/ETF/etf_monthly_panel_pull.log
```

### Example 2: Recent Data Only
```bash
# Pull last 5 years
python3.10 git_ben/pull_etf_monthly_panel.py \
  --start 2020-01-01 \
  --end 2025-10-31
```

### Example 3: Test Before Full Run
```bash
# Test with 10 popular ETFs
python3.10 git_ben/pull_etf_monthly_panel.py --test

# Check output
ls -lh build/ETF/monthly_panel/
python3.10 -c "
import pandas as pd
df = pd.read_parquet('build/ETF/monthly_panel/etf_monthly_returns_*.parquet')
print(df.head())
print(f'Shape: {df.shape}')
"
```

---

## Loading the Data

### Monthly Returns
```python
import pandas as pd
from pathlib import Path

# Load most recent returns file
returns_file = sorted(Path('build/ETF/monthly_panel').glob('etf_monthly_returns_*.parquet'))[-1]
returns = pd.read_parquet(returns_file)

print(f"Returns data: {len(returns):,} observations")
print(f"ETFs: {returns['Id'].nunique()}")
print(f"Date range: {returns['Date'].min()} to {returns['Date'].max()}")
print(f"\nColumns: {returns.columns.tolist()}")
```

### Operations (TNA/AUM/NAV)
```python
# Load operations data
ops_file = sorted(Path('build/ETF/monthly_panel').glob('etf_operations_*.parquet'))[-1]
operations = pd.read_parquet(ops_file)

print(f"Operations data: {len(operations):,} records")
print(f"Columns: {operations.columns.tolist()[:20]}")

# Note: Date columns may need parsing
# Check column names for date-related fields
date_cols = [c for c in operations.columns if 'date' in c.lower()]
print(f"\nDate columns: {date_cols}")
```

### Fees
```python
# Load fees data
fees_file = sorted(Path('build/ETF/monthly_panel').glob('etf_fees_*.parquet'))[-1]
fees = pd.read_parquet(fees_file)

print(f"Fees data: {len(fees):,} records")
print(f"Columns: {fees.columns.tolist()}")
```

---

## Data Quality Checks

After pulling, verify completeness:

```python
import pandas as pd
from pathlib import Path

# Load returns
returns_file = sorted(Path('build/ETF/monthly_panel').glob('etf_monthly_returns_*.parquet'))[-1]
returns = pd.read_parquet(returns_file)

# Check coverage
print("Data Quality Report")
print("=" * 60)
print(f"Total observations: {len(returns):,}")
print(f"Unique ETFs: {returns['Id'].nunique():,}")
print(f"Date range: {returns['Date'].min()} to {returns['Date'].max()}")

# Coverage by year
if 'Date' in returns.columns:
    returns['year'] = pd.to_datetime(returns['Date']).dt.year
    coverage = returns.groupby('year').agg({
        'Id': 'nunique',
        'Monthly Return': 'count'
    }).rename(columns={'Id': 'ETFs', 'Monthly Return': 'Observations'})
    print("\nCoverage by year:")
    print(coverage)

# Missing data
print(f"\nMissing returns: {returns['Monthly Return'].isna().sum():,} ({returns['Monthly Return'].isna().mean()*100:.1f}%)")
```

---

## Notes

### Rate Limiting
- Script respects Morningstar API limits (60 calls/minute)
- 1 second delay between batches
- Automatic retry with exponential backoff (inherited from `pull_morningstar_data_robust`)

### Token Management
- Auto-loads most recent token from `git_ben/ben_morningstar-*.txt`
- Tokens expire after 24 hours
- For long pulls: update token if needed and rerun (safe - won't duplicate data)

### Error Handling
- Failed ETFs tracked separately for each data type
- Script continues even if some batches fail
- Check log file for details: `build/ETF/etf_monthly_panel_pull.log`

### Data Format Notes
- **Object columns** in operations/fees are converted to strings for parquet compatibility
- Some columns may contain list-like data (e.g., Manager names)
- Check CSV files for easier inspection of raw data structure

---

## Comparison with Holdings Data

You now have two complementary datasets:

| Data Type | Coverage | Files | Use Case |
|-----------|----------|-------|----------|
| **Holdings** | 310 months, 4,558 ETFs | 7.9 GB (310 parquet files) | Security-level holdings analysis |
| **Monthly Panel** | 310 months, 4,558 ETFs | ~1 GB total (3 parquet files) | Return/performance analysis, TNA tracking |

### Suggested Workflow
1. Use **monthly panel** for:
   - Return calculations and performance metrics
   - Fund size (TNA/AUM) analysis
   - Expense ratio trends

2. Use **holdings data** for:
   - Portfolio composition analysis
   - Security-level exposure
   - Overlap analysis between funds

3. **Merge** both datasets:
```python
# Merge returns with holdings for a specific month
holdings_202410 = pd.read_parquet('build/ETF/holdings_parquet/us_etf_holdings_202410.parquet')
returns = pd.read_parquet('build/ETF/monthly_panel/etf_monthly_returns_*.parquet')

# Filter returns for October 2024
returns_oct = returns[returns['Date'] == '2024-10-31']

# Merge
merged = holdings_202410.merge(
    returns_oct[['Id', 'Monthly Return']],
    left_on='investmentId',
    right_on='Id',
    how='left'
)
```

---

## Summary

**To pull all monthly panel data:**
```bash
python3.10 git_ben/pull_etf_monthly_panel.py
```

**Expected result:**
- ~1.4M monthly return observations
- Operations time series for 4,558 ETFs
- Fee/expense data for all ETFs
- 3 parquet files + 3 CSV files
- ~30-60 minutes runtime

**Output location:** `build/ETF/monthly_panel/`
