# Case study and metric specification

## Business objective
A hypothetical commodity derivatives desk needs to consolidate executed transactions, compare trader performance fairly, understand what costs remove from gross PnL, and identify control exceptions. Data is fictional; the project demonstrates analytics engineering and business interpretation, not a viable trading strategy.

## Derivative representation
A position's quantity is in lots of the structure. BUY maps to direction +1 (long structure) and SELL to -1 (short structure).
- Outright: [+1]
- Calendar spread: [+1,-1]
- Butterfly: [+1,-2,+1]
- Defly (chosen convention): [+1,-3,+3,-1] = adjacent butterfly difference

If legs A,B,C have prices 72.00,72.20,72.30, fly price A-2B+C = -0.10. A long 3-lot fly has exposures +3,-6,+3 contracts. A synthetic 2-tick favorable move with $10 tick value gives $60 gross PnL; one entry and one exit each charge 3 lots × 4 absolute leg ratios × $2 = $24, hence net realized PnL $12.

For open structure position, net signed leg lots = sum(net structure lots × signed leg ratio), grouped by trader and contract. A flat structure can still be composed of different underlying exposures; gross exposure is the sum of absolute *net* leg positions, not exchange margin. Total structure lots cannot be compared as though all structures had identical economic exposure.

## Metric dictionary
| KPI | Formula / interpretation |
|---|---|
| Closed positions | Count status CLOSED |
| Open positions | Count status OPEN, snapshot at period end |
| Fill count | Count fills; not count of round trips |
| Gross PnL | Direction × (exit_ticks - entry_ticks) × quantity × $10 |
| Closed fees | Sum entry and exit fees for closed positions |
| Net realized PnL | Gross less closed fees |
| Average trade net PnL | Net realized PnL / closed positions |
| Win rate | Count positive net PnL / all closed positions, scratches in denominator |
| Loss rate | Count negative net PnL / all closed positions |
| Scratch rate | Count exactly zero net PnL / all closed positions |
| Profit factor | Sum positive net trade PnL / abs(sum negative net trade PnL); undefined if no losses |
| Payoff ratio | Avg positive net trade PnL / avg absolute losing PnL |
| Profitable days | Active exit days with daily net PnL > 0 |
| Monthly win rate | Profitable months / active months |
| Cumulative daily realized PnL | Running sum of net realized PnL by exit date |
| Daily drawdown | max(0, realized high-water mark) minus current cumulative realized PnL |
| Maximum drawdown | Max daily drawdown; not an intraday or mark-to-market drawdown |
| Rolling average | Trailing 20 weekday sessions; early window uses available history |
| Loss streak | Consecutive negative closed trade PnLs ordered by exit timestamp and trade ID; zero breaks streak |
| Return on capital | Net realized PnL / fixed fictional allocated capital; not actual invested capital or margin |
| Sharpe ratio | Mean weekday realized return / population daily return std × sqrt(252); zero risk-free rate |
| Sortino ratio | Mean weekday realized return / sqrt(mean(min(return,0)^2)) × sqrt(252); zero target |
| Trade-size breach | Quantity greater than fictional max lot limit |
| Exposure limit breach | Absolute net leg lots exceeds trader/contract limit at fixed year-end snapshot |
| Market concentration | Closed structure lots in market / total closed structure lots; volume proxy only |
| Net contract exposure | Sum signed open structure lots × signed leg ratios |
| Gross net leg exposure | Sum absolute net contract positions, by trader/contract |

Return denominators are fixed allocated capital, and zero-return weekdays are included in risk ratios. This is a simplified realized PnL risk analysis. It omits variation margin, mark-to-market and intraday exposure. Annualization is an illustrative convention, not a reliable estimate of real investment performance.

## Query catalogue map (evidence)
- Q01–Q09: executive KPIs, win/loss, profit factor, payoff, desk return, benchmarks.
- Q10–Q18: daily/monthly aggregations, consistency, cumulative series, LAG, rolling window, drawdowns.
- Q19–Q21: loss streaks (gaps/islands) and prior-trade effects.
- Q22–Q27: CL/BZ conditional splits, structures, direction, fees, CROSS JOIN anti-join.
- Q28–Q36: signed positions, leg exposure, synthetic limits, activity flags, concentration and quantity buckets.
- Q37–Q40: ROW_NUMBER deduplication with tie handling, reconciliation controls.
- Q41–Q46: return on capital, risk ratio inputs, monthly volume, NTILE, top instruments, fee attribution.

## Interview talking points
1. Why did you use trade and fill tables separately? A round-trip is not a fill. Fills drive signed position; realized PnL is attributed to closed trades.
2. Why is filtering losing trades before ROW_NUMBER wrong? It removes non-loss trades that should break streaks. Number the entire sequence before isolating continuous negative runs.
3. How do you handle tied updates? ROW_NUMBER ordered by updated_at DESC and record_id DESC gives a deterministic latest record.
4. How is a fly decomposed for exposure? Multiply signed net structure lots by each leg ratio, then net on identical underlying contracts.
5. How do you validate the data? Recompute PnL from prices; reconcile signed fills/fees; compare exposure computed from open trades to exposure computed from fills; independently compute drawdown/streaks; test foreign keys.
6. What did index timing measure? One repeated, warm-cache, selective lookup with identical results before/after; the plan changed from scan to index search. The included measurement is SQLite only. MySQL measurement must be run locally.
7. Why is simulation a limitation? A controlled dataset exercises SQL logic, not real-world predictive power. No real order book, slippage calibration, expiration rolls, exchange holidays, mark-to-market or historical strategy returns are available.
8. Why not use ML? The objective is descriptive analytics, deterministic controls and SQL engineering. ML would introduce an unnecessary validation problem for fictional data.

## Resume wording after inspecting the project
- Built a SQL-first commodity futures analytics pipeline using Python and a MySQL-compatible relational schema, generating 50,000 reproducible simulated positions and 99,500 fills across WTI/Brent and four curve structures; normalized data across eight linked tables.
- Implemented 46 analytical queries with CTEs, window functions, conditional aggregation and gaps-and-islands logic to calculate realized PnL, drawdown, risk-adjusted performance, loss streaks and leg-level exposure; validated calculations through 14 automated database tests.
- Developed a four-view interactive performance and risk dashboard with dynamic trader/product/date filters and reconciled SQL exports; benchmarked a selective indexed SQLite lookup and prepared BI-ready exports for Power BI.

Once you have actually executed the MySQL loader, change "MySQL-compatible schema" to "MySQL database" and add the measured MySQL benchmark percentage if meaningful. When you have built the native Power BI report, replace the generic dashboard wording with Power BI. Do not describe the SQLite benchmark as MySQL optimization, and do not claim desk profits.
