# Power BI Desktop setup (prepared but not executed)
The provided CSVs are already generated and validated in the offline database. The native Power BI report must be assembled in Power BI Desktop on Windows; no .pbix, .pbit or fabricated screenshot is included.

## Import
Home → Get data → Text/CSV, import these files from exports/power_bi:
- fact_trades.csv
- dim_traders.csv
- dim_instruments.csv
- dim_calendar.csv
- dim_contracts.csv
- open_leg_exposure.csv
- trader_risk_ratios.csv (optional, precomputed full-period ratios)
- fact_daily_desk.csv (optional, full-desk series; does not respond to trader/product filters)
- bridge_instrument_legs.csv (reference, not needed for the report relationships)

Rename Power Query tables exactly as their file stems. Set IDs, quantity, direction, ticks, P&L and fees as Whole Number; tick_size as Decimal; dates as Date, timestamp columns as Date/Time. Treat empty exit and P&L values as null, not zero. Check that no header or record is incorrectly typed. Keep the date dimensions continuous; the weekday flag excludes weekends in risk calculations. These dates do not model exchange holidays.

## Relationships (single direction from dimension to fact)
| One side | Many side | Active |
|---|---|---|
| dim_traders[trader_id] | fact_trades[trader_id] | Yes |
| dim_instruments[instrument_id] | fact_trades[instrument_id] | Yes |
| dim_calendar[trade_day] | fact_trades[exit_day] | Yes |
| dim_calendar[trade_day] | fact_trades[entry_day] | No (optional) |
| dim_traders[trader_id] | open_leg_exposure[trader_id] | Yes |
| dim_contracts[contract_id] | open_leg_exposure[contract_id] | Yes |

Mark dim_calendar as date table using trade_day. Use a Date slicer from dim_calendar[trade_day]; disable auto date/time where appropriate. The open exposure dataset is a fixed end-date snapshot, already aggregated at trader/contract. Do not connect it to the trade date or instrument dimensions. Use synchronized trader/desk slicers there, and separate dim_contracts[market] slicers for exposure. Do not connect the optional full-desk or risk-ratio snapshot to the instrument slicer and imply dynamic filtering.

## DAX measures
Create these measures individually (one at a time). Check default US decimal separators; local Power BI may use semicolons rather than commas.

```DAX
Closed Positions = CALCULATE(COUNTROWS(fact_trades), fact_trades[status] = "CLOSED")

Net PnL = CALCULATE(SUM(fact_trades[net_pnl_usd]), fact_trades[status] = "CLOSED")

Gross PnL = CALCULATE(SUM(fact_trades[gross_pnl_usd]), fact_trades[status] = "CLOSED")

Closed Fees = CALCULATE(SUM(fact_trades[fees_usd]), fact_trades[status] = "CLOSED")

Winning Positions = CALCULATE([Closed Positions], fact_trades[net_pnl_usd] > 0)

Losing Positions = CALCULATE([Closed Positions], fact_trades[net_pnl_usd] < 0)

Scratch Positions = [Closed Positions] - [Winning Positions] - [Losing Positions]

Win Rate = DIVIDE([Winning Positions], [Closed Positions])

Average Net PnL = DIVIDE([Net PnL], [Closed Positions])

Positive Net PnL = CALCULATE([Net PnL], fact_trades[net_pnl_usd] > 0)

Absolute Negative PnL = -CALCULATE([Net PnL], fact_trades[net_pnl_usd] < 0)

Profit Factor = DIVIDE([Positive Net PnL], [Absolute Negative PnL])

Payoff Ratio = DIVIDE(
    DIVIDE([Positive Net PnL], [Winning Positions]),
    DIVIDE([Absolute Negative PnL], [Losing Positions])
)

Closed Structure Lots = CALCULATE(SUM(fact_trades[quantity]), fact_trades[status] = "CLOSED")

Allocated Capital = SUM(dim_traders[capital_usd])

Realized Return on Capital = DIVIDE([Net PnL], [Allocated Capital])

Oversized Closed Trades = COUNTROWS(
    FILTER(fact_trades, fact_trades[status] = "CLOSED" &&
           fact_trades[quantity] > RELATED(dim_traders[max_trade_lots]))
)

Net Contract Lots = SUM(open_leg_exposure[net_leg_lots])

Gross Net Contract Lots = SUMX(open_leg_exposure, ABS(open_leg_exposure[net_leg_lots]))

Leg Limit Breaches = COUNTROWS(
    FILTER(open_leg_exposure,
        ABS(open_leg_exposure[net_leg_lots]) > RELATED(dim_traders[max_net_leg_lots]))
)

Cumulative PnL =
VAR Cutoff = MAX(dim_calendar[trade_day])
RETURN CALCULATE(
    [Net PnL],
    FILTER(ALLSELECTED(dim_calendar[trade_day]), dim_calendar[trade_day] <= Cutoff)
)

Daily Drawdown =
VAR Cutoff = MAX(dim_calendar[trade_day])
VAR VisibleDays = ALLSELECTED(dim_calendar[trade_day])
VAR Peak =
    MAXX(
        FILTER(VisibleDays, dim_calendar[trade_day] <= Cutoff),
        VAR PeakDay = dim_calendar[trade_day]
        RETURN CALCULATE(
            [Net PnL],
            FILTER(VisibleDays, dim_calendar[trade_day] <= PeakDay)
        )
    )
RETURN MAX(0, COALESCE(Peak, 0)) - COALESCE([Cumulative PnL], 0)
```
For the default unfiltered year, validate the cumulative and drawdown plots against Q14/Q17. Validate date slicers before using the DAX in a portfolio; the standalone dashboard and SQL calculations (not the DAX) were executed during project creation. For static full-period maximum drawdown, loss streaks, and risk ratios import Q17/Q20 and trader_risk_ratios.csv as separate clearly labeled snapshot tables. Do not claim these snapshot tables recalculate with arbitrary slicers.

Format PnL/capital/fees as USD currency, Win Rate and Realized Return as percentages (DAX returns fractions), Profit Factor/Payoff Ratio as decimal numbers, quantities as whole numbers.

## Four report pages
1. **Overview.** Five cards: Net PnL, Closed Positions, Win Rate, Profit Factor, Average Net PnL. Line chart with trade_day vs Cumulative PnL. Column chart market vs Net PnL. Month matrix with Net PnL, Closed Positions, Win Rate and Closed Fees.
2. **Trader performance.** Ranked horizontal bar chart of trader_name vs Net PnL; matrix desk/trader with the win rate, PnL, profit factor, payoff ratio, return on allocated capital. Optional full-period risk-ratio table.
3. **Products & structures.** Clustered bars by market and structure_type; instrument matrix with gross PnL, net PnL, fees, volumes. Slicers market and structure_type.
4. **Risk & controls.** Plot Daily Drawdown on trade_day; card Oversized Closed Trades; snapshot table of dim_traders[trader_name], dim_contracts[contract_code], exposure and limit breach; static worst streak Q20 table labeled full-year. Keep exposure snapshot visually separate from time-filtered realized PnL.

Global date/trader/desk/market/structure slicers on pages 1–3; use snapshot-aware filtering on page 4.

## Validation checklist
- Full-year closed record count = 49,500.
- Full-year realized net PnL = -$754,364; gross PnL = $740,440; closed fees = $1,494,804.
- Total win rate rounds to 46.93%.
- Position and exposure results match Q28/Q29/Q31 (net signed leg lots).
- Changing date/market/structure updates trade-based KPIs; fixed snapshot visuals must be explicitly identified.
- Test missing data and zero-denominator cases. Hide or display blank instead of infinity.
- Save your verified native .pbix and screenshots only after implementation.
