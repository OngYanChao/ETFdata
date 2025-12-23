# Parallel US ETF Holdings Pull Guide

## Overview

The optimized script can pull **hundreds of funds at once** and supports **parallel execution** to dramatically speed up the multi-year data pull.

## Key Optimizations

1. **Batch size: 500 funds per API call** (vs. 10 before)
   - Reduces API calls by 50x
   - Much faster execution

2. **Parquet format** with snappy compression
   - ~5-10x smaller than CSV
   - Faster to read/write
   - Better for large datasets

3. **Parallelizable by year/date range**
   - Run multiple instances simultaneously
   - Each handles a different time period

## Usage Options

### Option 1: Single Process (Sequential)

Pull all dates in one process:

```bash
python3.10 git_ben/pull_us_etf_holdings_optimized.py
```

**Time estimate**: ~77 hours (310 months × ~15 min/month)

### Option 2: Parallel by Year (RECOMMENDED)

Run multiple instances, each pulling a different year:

```bash
# Terminal 1
python3.10 git_ben/pull_us_etf_holdings_optimized.py --year 2024

# Terminal 2
python3.10 git_ben/pull_us_etf_holdings_optimized.py --year 2023

# Terminal 3
python3.10 git_ben/pull_us_etf_holdings_optimized.py --year 2022

# ... etc
```

**Time estimate with 5 parallel processes**: ~15 hours total

### Option 3: Parallel by Date Range

Custom date ranges for fine-grained parallelization:

```bash
# Process 1: 2020-2024
python3.10 git_ben/pull_us_etf_holdings_optimized.py \
  --start-date 2020-01-31 --end-date 2024-12-31

# Process 2: 2015-2019
python3.10 git_ben/pull_us_etf_holdings_optimized.py \
  --start-date 2015-01-31 --end-date 2019-12-31

# Process 3: 2010-2014
python3.10 git_ben/pull_us_etf_holdings_optimized.py \
  --start-date 2010-01-31 --end-date 2014-12-31

# Process 4: 2005-2009
python3.10 git_ben/pull_us_etf_holdings_optimized.py \
  --start-date 2005-01-31 --end-date 2009-12-31

# Process 5: 2000-2004
python3.10 git_ben/pull_us_etf_holdings_optimized.py \
  --start-date 2000-01-31 --end-date 2004-12-31
```

### Option 4: Test Mode

Test with 10 ETFs and 3 months:

```bash
python3.10 git_ben/pull_us_etf_holdings_optimized.py --test
```

## Recommended Parallel Strategy

For **fastest completion** (~12-15 hours):

### Run 6 parallel processes by time period:

```bash
# Most recent (likely most complete data)
python3.10 git_ben/pull_us_etf_holdings_optimized.py --start-date 2020-01-31 --end-date 2025-10-31 &

# Recent history
python3.10 git_ben/pull_us_etf_holdings_optimized.py --start-date 2015-01-31 --end-date 2019-12-31 &

# Mid-range
python3.10 git_ben/pull_us_etf_holdings_optimized.py --start-date 2010-01-31 --end-date 2014-12-31 &

# Early history
python3.10 git_ben/pull_us_etf_holdings_optimized.py --start-date 2005-01-31 --end-date 2009-12-31 &

# Very early
python3.10 git_ben/pull_us_etf_holdings_optimized.py --start-date 2000-01-31 --end-date 2004-12-31 &
```

Each process logs to the same file, so progress is visible.

## Output Structure

All files saved to: `build/ETF/holdings_parquet/`

Format: `us_etf_holdings_YYYYMM.parquet`

Examples:
- `us_etf_holdings_202410.parquet` - October 2025
- `us_etf_holdings_202001.parquet` - January 2020
- `us_etf_holdings_200001.parquet` - January 2000

**One file per month, all 4,558 ETFs in each file**

## File Sizes (Estimated)

- **Per month**: ~50-200 MB (compressed parquet)
- **Per year**: ~0.6-2.4 GB
- **Full 25 years**: ~15-60 GB total

Actual size depends on:
- Number of ETFs with data that month
- Average holdings per ETF
- Data sparsity in early years

## Progress Monitoring

Check progress:

```bash
# Count files
ls build/ETF/holdings_parquet/*.parquet | wc -l

# Total size
du -sh build/ETF/holdings_parquet/

# View log
tail -f build/ETF/us_etf_holdings_pull.log
```

## Loading Data

Load a single month:

```python
import pandas as pd

# Load October 2024
df = pd.read_parquet('build/ETF/holdings_parquet/us_etf_holdings_202410.parquet')
```

Load multiple months:

```python
import pandas as pd
from pathlib import Path

# Load all 2024 data
files_2024 = Path('build/ETF/holdings_parquet').glob('us_etf_holdings_2024*.parquet')
dfs = [pd.read_parquet(f) for f in files_2024]
df_2024 = pd.concat(dfs, ignore_index=True)
```

Load everything:

```python
import pandas as pd
from pathlib import Path

# Load all data (may be large!)
all_files = Path('build/ETF/holdings_parquet').glob('us_etf_holdings_*.parquet')
all_data = pd.concat([pd.read_parquet(f) for f in all_files], ignore_index=True)
```

## Rate Limiting

The script respects Morningstar's rate limits:
- 60 calls per minute
- Automatic retry with exponential backoff
- Progress saved after each month

With **batch_size=500**, you're making fewer API calls while staying within limits.

## Error Handling

If a pull fails:
1. **Already-pulled months are saved** - No need to re-pull
2. **Rerun the same command** - Script skips completed months
3. **Check the log** for error details: `build/ETF/us_etf_holdings_pull.log`

## Quality Checks After Pull

Once complete, run quality checks:

```python
import pandas as pd
from pathlib import Path

# Check coverage
files = list(Path('build/ETF/holdings_parquet').glob('*.parquet'))
print(f"Total months pulled: {len(files)}")

# Check for missing months
expected_months = pd.date_range('2000-01-31', '2025-10-31', freq='M')
expected_files = [f"us_etf_holdings_{d.strftime('%Y%m')}.parquet" for d in expected_months]
actual_files = [f.name for f in files]
missing = set(expected_files) - set(actual_files)
if missing:
    print(f"Missing months: {sorted(missing)}")

# Check data quality for sample month
sample = pd.read_parquet(files[0])
print(f"\nSample month: {files[0].name}")
print(f"  Holdings records: {len(sample):,}")
print(f"  Unique funds: {sample['investmentId'].nunique()}")
print(f"  Date range: {sample['portfolioDate'].min()} to {sample['portfolioDate'].max()}")
```

## Performance Estimates

### Sequential (1 process)
- Time: ~77 hours
- API calls: ~9,300 (310 months × 30 calls/month)
- When to use: Overnight/weekend pull

### Parallel (5 processes)
- Time: ~15 hours
- API calls: Same total, distributed
- When to use: When you want it done quickly

### Parallel (10 processes) - NOT RECOMMENDED
- May hit rate limits
- No significant time improvement
- Stick to 5-6 parallel processes max

## Token Management

Tokens expire after 24 hours. For multi-day pulls:

1. **Check token before starting**:
   ```bash
   ls -la git_ben/ben_morningstar-*.txt
   ```

2. **Script auto-loads latest token**
   - Will use today's token automatically

3. **For overnight pulls**: Update token next morning if needed
   - Script will fail gracefully
   - Update token, rerun - skips completed months

## Summary

**Recommended approach**:
1. ✅ Test first: `--test` mode
2. ✅ Start with recent data: `--year 2024`
3. ✅ Then parallelize: 5 processes covering 2000-2024
4. ✅ Monitor progress: `tail -f` the log
5. ✅ Quality check after completion

This will get you **25 years of monthly ETF holdings data for 4,558 US ETFs** in ~15-20 hours!
