# Commodity Futures Performance & Risk Analytics
**A SQL-first, self-contained portfolio project using fictional CL and BZ commodity futures transactions.**

This is a desk analytics case study, not a market backtest, trading signal, actual firm data, or a claim of profitability. Every record is reproducible from a Python seed; no external data subscription is required.

## Quick start (Windows / macOS / Linux)

1. Extract this entire ZIP to a directory.
2. Open **dashboard/dashboard.html** in Chrome, Edge, Firefox, or another current browser. It already contains the synthetic dataset; no server, installation or internet connection is needed.
3. Inspect **sql/03_analytics.sql** and **exports/sql_results/**. Q01–Q46 are the 46 business analyses.
4. For a fully reproducible run, open a terminal at this project root. Python 3.10+ is sufficient; no third-party Python packages are needed for the offline demo.

```bash
python src/build_demo.py
python tests/test_project.py
```
Optional dashboard logic test (requires Node.js):
```bash
node tests/test_dashboard.js
```

The build command regenerates the project's synthetic CSVs, replaces data/demo.sqlite, recalculates the CSV exports, and rebuilds the dashboard. Do not store independent data in those generated paths. Change seed or size with `python src/build_demo.py --rows 50000 --seed 42`. The included results use seed 42. The simulation is restricted to the 2025 calendar year.

### MySQL 8.0+ (primary SQL target)
The SQL uses common MySQL 8.0/SQLite constructs. MySQL server, connector and Power BI Desktop were not available in the creation environment; all 46 SQL statements were executed in SQLite, not on a live MySQL server. Use the next steps to verify MySQL on your own machine.

1. Install MySQL Server 8.0+ and MySQL Workbench (optional).
2. In MySQL Workbench or the MySQL command-line client, create a **new, empty** database:
```sql
CREATE DATABASE quant_desk;
```
Do not use a database containing existing tables or views. The Python loader refuses a non-empty database.

3. In your terminal:
```bash
python -m pip install -r requirements-mysql.txt
python src/load_mysql.py
```
Default connection: localhost:3306, user root, database quant_desk. The script prompts for the password instead of writing it to source code. Set MYSQL_HOST, MYSQL_PORT, MYSQL_USER, MYSQL_DATABASE environment variables if needed. MYSQL_PASSWORD is optional; avoid storing secrets or committing them.

Windows PowerShell example:
```powershell
$env:MYSQL_USER="root"
$env:MYSQL_DATABASE="quant_desk"
python src/load_mysql.py
```

The loader creates all eight tables, loads CSVs in batches, creates seven views, benchmarks one selective query before/after explicit indexes, then exports all 46 results. MySQL's foreign-key indexes can reduce the observed improvement relative to SQLite. If setup fails after partially creating the database, use a *new empty database name* before retrying; no automatic DROP is performed.

In Workbench select the quant_desk schema and run blocks in sql/03_analytics.sql one by one. Avoid rerunning schema/index creation against the populated database. To rebuild the included HTML with MySQL-derived records:
```bash
python src/dashboard_mysql.py
```

### Power BI Desktop (Windows)
Use the prepared CSV files in `exports/power_bi/` and the detailed relationship/DAX setup in **docs/POWER_BI.md**. Four report page layouts and metric definitions are provided. The native .pbix file is **not** included because Power BI Desktop was unavailable; the delivered interactive dashboard is a standalone HTML implementation. Complete the report in Power BI before describing it as a Power BI project on a CV.

## What's inside
```
quant-desk-analytics/
├── README.md
├── data/                  # 8 raw CSV tables, manifest, portable SQLite database
├── sql/
│   ├── 00_schema.sql       # normalized relational schema
│   ├── 01_views.sql        # reusable business logic
│   ├── 02_indexes.sql      # 5 explicit indexes
│   └── 03_analytics.sql    # 46 executable, numbered SQL questions and answers
├── src/                   # deterministic generator, loaders, benchmark, dashboard builder
├── dashboard/             # open dashboard.html; template.html is editable source
├── exports/
│   ├── sql_results/        # Q01 through Q46, independently inspectable
│   ├── power_bi/           # BI-ready fact/dimension tables
│   ├── sqlite_benchmark.json
│   └── test_report.txt
├── tests/                 # database verification + dashboard logic test
└── docs/                  # case study, metric dictionary, Power BI setup and interview guide
```

## Data model
- **traders:** 24 fictional participants across Directional, Relative Value and Curve desks, with illustrative capital and lot limits.
- **contracts:** 8 fixed forward contracts (January–April 2026, CL/BZ); all trading occurs in 2025, before the delivery months.
- **instruments:** 20 synthetic instruments; 10 per market.
- **instrument_legs:** signed structure weights; linked to contracts.
- **calendar_days:** all 365 dates in 2025, with weekday indicators.
- **trades:** one record per round-trip position or still-open position, not per fill.
- **fills:** two fills per closed record, one for open; side, lots and execution price.
- **trade_revisions:** sampled revision log with stale values and tied timestamps for deduplication.

Cardinalities: traders 1→many trades; instruments 1→many trades; trades 1→many fills/revisions; instruments many↔many contracts via instrument_legs; calendar 1→many trades on entry and exit dates.

## Business questions covered
- Which traders and instruments have the highest/lowest realized P&L?
- Which traders consistently outperform a peer benchmark?
- How do cumulative net P&L, drawdown and loss streaks evolve?
- Are large orders and end-of-year contract exposures within synthetic limits?
- How does fee drag change economics of calendar structures?
- Which traders never traded a market, and how do we detect that with CROSS JOIN?
- How do we select a latest record when update timestamps tie?
- Can SQL outputs be validated independently and query plans improved?

## Reproducibility and limitations
50,000 positions, 49,500 closed, 500 open, 99,500 fill records, 7,450 audit records, 24 traders, 20 instruments, 2 markets, 4 structure types, 46 SQL analyses, 14 validation tests. See the actual generated manifest, query exports and benchmark for figures; reruns can change timing.

The generator uses invented correlated curves, simplified intraday fill movement, random strategy/trader effects, stress months, $10 per tick per structure lot, and $2 per leg-lot per fill. The defly assumption is the difference of adjacent butterflies: +1,-3,+3,-1. This is not an exchange specification, tick-by-tick execution model, holiday-correct calendar, margin calculator or profit forecast. Open end snapshot has no mark-to-market. Realized P&L excludes the P&L and fees of still-open positions; incurred open fees can be examined separately using Q02. Capital is a fixed synthetic allocation, not margin or deployed capital. The sample desk can lose money; this is intentional.

See docs/CASE_STUDY.md and docs/POWER_BI.md for deeper discussion.
