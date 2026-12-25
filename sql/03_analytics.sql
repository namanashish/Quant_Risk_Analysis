-- Each query is standalone. Run against 00_schema + loaded data + 01_views.
-- Q01 | Executive desk KPIs
SELECT COUNT(*) AS closed_trades, SUM(net_pnl_usd) AS net_pnl,
SUM(gross_pnl_usd) AS gross_pnl,SUM(fees_usd) AS fees,
ROUND(AVG(net_pnl_usd),2) AS avg_trade_pnl,
ROUND(100.0*SUM(CASE WHEN net_pnl_usd>0 THEN 1 ELSE 0 END)/NULLIF(COUNT(*),0),2) AS win_rate_pct
FROM v_closed;

-- Q02 | Status and volume
SELECT status,COUNT(*) AS trade_records,SUM(quantity) AS structure_lots,SUM(fees_usd) AS incurred_fees
FROM trades GROUP BY status;

-- Q03 | Trader leaderboard
SELECT trader_id,trader_name,desk,COUNT(*) AS closed_trades,SUM(net_pnl_usd) AS net_pnl,
DENSE_RANK() OVER(ORDER BY SUM(net_pnl_usd) DESC) AS pnl_rank
FROM v_closed GROUP BY trader_id,trader_name,desk ORDER BY pnl_rank,trader_id;

-- Q04 | Trader win, loss and scratch rates
SELECT trader_id,COUNT(*) AS trades,
ROUND(100.0*SUM(CASE WHEN net_pnl_usd>0 THEN 1 ELSE 0 END)/COUNT(*),2) AS win_rate,
ROUND(100.0*SUM(CASE WHEN net_pnl_usd<0 THEN 1 ELSE 0 END)/COUNT(*),2) AS loss_rate,
ROUND(100.0*SUM(CASE WHEN net_pnl_usd=0 THEN 1 ELSE 0 END)/COUNT(*),2) AS scratch_rate
FROM v_closed GROUP BY trader_id;

-- Q05 | Profit factor (net positive PnL / absolute net negative PnL)
SELECT trader_id,
ROUND(1.0*SUM(CASE WHEN net_pnl_usd>0 THEN net_pnl_usd ELSE 0 END)/
NULLIF(-SUM(CASE WHEN net_pnl_usd<0 THEN net_pnl_usd ELSE 0 END),0),3) AS profit_factor
FROM v_closed GROUP BY trader_id;

-- Q06 | Average winner versus loser
SELECT trader_id,
ROUND(AVG(CASE WHEN net_pnl_usd>0 THEN net_pnl_usd END),2) AS avg_win,
ROUND(AVG(CASE WHEN net_pnl_usd<0 THEN -net_pnl_usd END),2) AS avg_loss,
ROUND(AVG(CASE WHEN net_pnl_usd>0 THEN net_pnl_usd END)/
NULLIF(AVG(CASE WHEN net_pnl_usd<0 THEN -net_pnl_usd END),0),2) AS payoff_ratio
FROM v_closed GROUP BY trader_id;

-- Q07 | Desk profitability and return on allocated capital
WITH p AS (SELECT desk,SUM(net_pnl_usd) AS net_pnl,COUNT(*) AS trades FROM v_closed GROUP BY desk),
c AS (SELECT desk,SUM(capital_usd) AS capital FROM traders GROUP BY desk)
SELECT c.desk,c.capital,p.trades,p.net_pnl,ROUND(100.0*p.net_pnl/c.capital,2) AS realized_return_pct
FROM c LEFT JOIN p ON c.desk=p.desk;

-- Q08 | Above/below equal-weight trader PnL benchmark
WITH totals AS (SELECT trader_id,SUM(net_pnl_usd) AS net_pnl FROM v_closed GROUP BY trader_id),
all_traders AS (SELECT r.trader_id,COALESCE(t.net_pnl,0) AS net_pnl FROM traders r LEFT JOIN totals t ON r.trader_id=t.trader_id)
SELECT trader_id,net_pnl,ROUND(AVG(net_pnl) OVER(),2) AS firm_average,
ROUND(net_pnl-AVG(net_pnl) OVER(),2) AS excess_pnl FROM all_traders ORDER BY excess_pnl DESC;

-- Q09 | Trader performance relative to own desk
WITH p AS (SELECT r.trader_id,r.desk,COALESCE(SUM(v.net_pnl_usd),0) AS net_pnl FROM traders r
LEFT JOIN v_closed v ON r.trader_id=v.trader_id GROUP BY r.trader_id,r.desk)
SELECT *,ROUND(AVG(net_pnl) OVER(PARTITION BY desk),2) AS desk_avg,
RANK() OVER(PARTITION BY desk ORDER BY net_pnl DESC) AS desk_rank FROM p;

-- Q10 | Trader daily PnL
SELECT * FROM v_daily_trader ORDER BY trader_id,trade_day;

-- Q11 | Profitable, losing and flat active days
SELECT trader_id,COUNT(*) AS active_days,
SUM(CASE WHEN daily_pnl>0 THEN 1 ELSE 0 END) AS profitable_days,
SUM(CASE WHEN daily_pnl<0 THEN 1 ELSE 0 END) AS losing_days,
SUM(CASE WHEN daily_pnl=0 THEN 1 ELSE 0 END) AS flat_days,
ROUND(AVG(daily_pnl),2) AS avg_active_day_pnl
FROM v_daily_trader GROUP BY trader_id;

-- Q12 | Monthly trader performance
SELECT trader_id,SUBSTR(exit_day,1,7) AS month_key,COUNT(*) AS trades,SUM(net_pnl_usd) AS monthly_pnl
FROM v_closed GROUP BY trader_id,SUBSTR(exit_day,1,7) ORDER BY trader_id,month_key;

-- Q13 | Monthly consistency across active months
WITH m AS (SELECT trader_id,SUBSTR(exit_day,1,7) AS month_key,SUM(net_pnl_usd) AS pnl
FROM v_closed GROUP BY trader_id,SUBSTR(exit_day,1,7))
SELECT trader_id,COUNT(*) AS active_months,
SUM(CASE WHEN pnl>0 THEN 1 ELSE 0 END) AS profitable_months,
ROUND(100.0*SUM(CASE WHEN pnl>0 THEN 1 ELSE 0 END)/COUNT(*),2) AS monthly_win_rate,
ROUND(AVG(pnl),2) AS avg_monthly_pnl FROM m
GROUP BY trader_id HAVING COUNT(*)>=3 ORDER BY monthly_win_rate DESC,avg_monthly_pnl DESC;

-- Q14 | Cumulative daily desk PnL
SELECT trade_day,daily_pnl,SUM(daily_pnl) OVER(ORDER BY trade_day ROWS UNBOUNDED PRECEDING) AS cumulative_pnl
FROM v_daily_desk ORDER BY trade_day;

-- Q15 | Month-over-month change
WITH m AS (SELECT SUBSTR(trade_day,1,7) AS month_key,SUM(daily_pnl) AS monthly_pnl
FROM v_daily_desk GROUP BY SUBSTR(trade_day,1,7)),
p AS (SELECT *,LAG(monthly_pnl) OVER(ORDER BY month_key) AS prior_pnl FROM m)
SELECT *,monthly_pnl-prior_pnl AS change_usd FROM p ORDER BY month_key;

-- Q16 | 20-session moving average PnL
SELECT trade_day,daily_pnl,
ROUND(AVG(daily_pnl) OVER(ORDER BY trade_day ROWS BETWEEN 19 PRECEDING AND CURRENT ROW),2) AS rolling_20_session_avg
FROM v_daily_desk ORDER BY trade_day;

-- Q17 | Desk drawdown series from zero baseline
WITH equity AS (SELECT trade_day,daily_pnl,SUM(daily_pnl) OVER(ORDER BY trade_day ROWS UNBOUNDED PRECEDING) AS equity_pnl FROM v_daily_desk),
peaks AS (SELECT *,MAX(equity_pnl) OVER(ORDER BY trade_day ROWS UNBOUNDED PRECEDING) AS observed_peak FROM equity)
SELECT trade_day,daily_pnl,equity_pnl,
CASE WHEN observed_peak>0 THEN observed_peak ELSE 0 END AS peak,
(CASE WHEN observed_peak>0 THEN observed_peak ELSE 0 END)-equity_pnl AS drawdown_usd
FROM peaks ORDER BY trade_day;

-- Q18 | Trader maximum daily realized drawdown from zero
WITH eq AS (SELECT trader_id,trade_day,SUM(daily_pnl) OVER(PARTITION BY trader_id ORDER BY trade_day ROWS UNBOUNDED PRECEDING) AS eq_pnl FROM v_daily_trader),
peaks AS (SELECT *,MAX(eq_pnl) OVER(PARTITION BY trader_id ORDER BY trade_day ROWS UNBOUNDED PRECEDING) AS peak FROM eq)
SELECT trader_id,MAX((CASE WHEN peak>0 THEN peak ELSE 0 END)-eq_pnl) AS max_drawdown_usd
FROM peaks GROUP BY trader_id ORDER BY max_drawdown_usd DESC;

-- Q19 | Consecutive losing trades (gaps and islands; order all trades first)
WITH seq AS (SELECT trader_id,trade_id,exit_ts,net_pnl_usd,
ROW_NUMBER() OVER(PARTITION BY trader_id ORDER BY exit_ts,trade_id) AS seq_all,
ROW_NUMBER() OVER(PARTITION BY trader_id,CASE WHEN net_pnl_usd<0 THEN 1 ELSE 0 END ORDER BY exit_ts,trade_id) AS seq_type
FROM v_closed),
streaks AS (SELECT trader_id,seq_all-seq_type AS grp,MIN(exit_ts) AS start_time,MAX(exit_ts) AS end_time,
COUNT(*) AS streak_length,SUM(net_pnl_usd) AS total_loss FROM seq WHERE net_pnl_usd<0
GROUP BY trader_id,seq_all-seq_type)
SELECT * FROM streaks WHERE streak_length>=3 ORDER BY streak_length DESC,total_loss;

-- Q20 | Worst loss streak per trader (deterministic tie-break)
WITH seq AS (SELECT trader_id,trade_id,exit_ts,net_pnl_usd,
ROW_NUMBER() OVER(PARTITION BY trader_id ORDER BY exit_ts,trade_id) AS a,
ROW_NUMBER() OVER(PARTITION BY trader_id,CASE WHEN net_pnl_usd<0 THEN 1 ELSE 0 END ORDER BY exit_ts,trade_id) AS b FROM v_closed),
s AS (SELECT trader_id,a-b AS grp,MIN(exit_ts) AS start_time,MAX(exit_ts) AS end_time,
COUNT(*) AS streak_length,SUM(net_pnl_usd) AS total_loss FROM seq WHERE net_pnl_usd<0 GROUP BY trader_id,a-b),
r AS (SELECT *,ROW_NUMBER() OVER(PARTITION BY trader_id ORDER BY streak_length DESC,total_loss,start_time,grp) AS rn FROM s)
SELECT trader_id,start_time,end_time,streak_length,total_loss FROM r WHERE rn=1 ORDER BY streak_length DESC;

-- Q21 | Performance immediately after a winning or losing trade
WITH h AS (SELECT trader_id,net_pnl_usd,LAG(net_pnl_usd) OVER(PARTITION BY trader_id ORDER BY exit_ts,trade_id) AS prior_pnl FROM v_closed)
SELECT CASE WHEN prior_pnl<0 THEN 'After loss' WHEN prior_pnl>0 THEN 'After win' ELSE 'After scratch' END AS prior_result,
COUNT(*) AS trades,ROUND(AVG(net_pnl_usd),2) AS next_trade_avg FROM h WHERE prior_pnl IS NOT NULL
GROUP BY CASE WHEN prior_pnl<0 THEN 'After loss' WHEN prior_pnl>0 THEN 'After win' ELSE 'After scratch' END;

-- Q22 | Trade count and PnL by market CL vs BZ
SELECT market,COUNT(*) AS trades,SUM(net_pnl_usd) AS pnl,SUM(quantity) AS closed_structure_lots,
ROUND(100.0*SUM(CASE WHEN net_pnl_usd>0 THEN 1 ELSE 0 END)/COUNT(*),2) AS win_rate
FROM v_closed GROUP BY market;

-- Q23 | CL/BZ split per trader using conditional aggregation
SELECT trader_id,SUM(CASE WHEN market='CL' THEN net_pnl_usd ELSE 0 END) AS cl_pnl,
SUM(CASE WHEN market='BZ' THEN net_pnl_usd ELSE 0 END) AS bz_pnl,
SUM(CASE WHEN market='CL' THEN 1 ELSE 0 END) AS cl_trades,
SUM(CASE WHEN market='BZ' THEN 1 ELSE 0 END) AS bz_trades
FROM v_closed GROUP BY trader_id;

-- Q24 | Structure performance by market
SELECT market,structure_type,COUNT(*) AS trades,SUM(net_pnl_usd) AS pnl,SUM(fees_usd) AS fees,
ROUND(AVG(net_pnl_usd),2) AS avg_trade_pnl FROM v_closed GROUP BY market,structure_type ORDER BY market,pnl DESC;

-- Q25 | Long vs short results
SELECT market,structure_type,CASE WHEN direction=1 THEN 'Long' ELSE 'Short' END AS direction_name,
COUNT(*) AS trades,SUM(net_pnl_usd) AS pnl FROM v_closed GROUP BY market,structure_type,direction;

-- Q26 | Instrument-level profit and fee drag
SELECT instrument_id,instrument_code,SUM(gross_pnl_usd) AS gross_pnl,
SUM(fees_usd) AS fee_drag,SUM(net_pnl_usd) AS net_pnl,
ROUND(1.0*SUM(fees_usd)/NULLIF(SUM(quantity),0),2) AS fee_per_structure_lot
FROM v_closed GROUP BY instrument_id,instrument_code ORDER BY net_pnl DESC;

-- Q27 | Markets never traded by each trader (CROSS JOIN anti-join)
WITH markets AS (SELECT DISTINCT market FROM instruments),
participation AS (SELECT DISTINCT trader_id,market FROM v_trade_fact)
SELECT r.trader_id,r.trader_name,m.market FROM traders r CROSS JOIN markets m
LEFT JOIN participation p ON r.trader_id=p.trader_id AND m.market=p.market
WHERE p.trader_id IS NULL ORDER BY r.trader_id,m.market;

-- Q28 | End-of-period open positions by structure
SELECT p.trader_id,i.market,i.instrument_code,p.net_lots
FROM v_open_structure_positions p JOIN instruments i ON p.instrument_id=i.instrument_id
ORDER BY p.trader_id,i.market,i.instrument_code;

-- Q29 | Open outright-equivalent contract exposures
SELECT * FROM v_open_leg_exposure WHERE net_leg_lots<>0 ORDER BY trader_id,market,contract_code;

-- Q30 | End-of-period gross and signed exposure by market (lots, not margin)
SELECT market,SUM(ABS(net_leg_lots)) AS gross_net_leg_lots,SUM(net_leg_lots) AS signed_net_leg_lots
FROM v_open_leg_exposure GROUP BY market;

-- Q31 | Exposure limit flags per trader and underlying contract
SELECT e.trader_id,e.market,e.contract_code,e.net_leg_lots,r.max_net_leg_lots
FROM v_open_leg_exposure e JOIN traders r ON e.trader_id=r.trader_id
WHERE ABS(e.net_leg_lots)>r.max_net_leg_lots ORDER BY ABS(e.net_leg_lots) DESC;

-- Q32 | Oversized trade flags
SELECT trade_id,trader_id,entry_ts,quantity,max_trade_lots,market,structure_type
FROM v_trade_fact WHERE quantity>max_trade_lots ORDER BY quantity DESC,trade_id;

-- Q33 | High-volume day flag (2x trader active-day average)
WITH a AS (SELECT *,AVG(trades) OVER(PARTITION BY trader_id) AS avg_daily_trades FROM v_daily_trader)
SELECT trader_id,trade_day,trades,ROUND(avg_daily_trades,2) AS avg_daily_trades,daily_pnl
FROM a WHERE trades>2*avg_daily_trades ORDER BY trades DESC;

-- Q34 | Daily PnL losses beyond 1% of allocated capital (illustrative limit)
SELECT d.trader_id,d.trade_day,d.daily_pnl,r.capital_usd,
ROUND(100.0*d.daily_pnl/r.capital_usd,3) AS return_pct FROM v_daily_trader d
JOIN traders r ON d.trader_id=r.trader_id WHERE d.daily_pnl < -0.01*r.capital_usd
ORDER BY return_pct;

-- Q35 | Market concentration by closed traded volume (structure lots; not notional)
WITH volumes AS (SELECT trader_id,market,SUM(quantity) AS lots FROM v_closed GROUP BY trader_id,market)
SELECT *,ROUND(100.0*lots/SUM(lots) OVER(PARTITION BY trader_id),2) AS share_pct
FROM volumes ORDER BY trader_id,share_pct DESC;

-- Q36 | Position-size versus profitability buckets
SELECT CASE WHEN quantity<=2 THEN '1-2' WHEN quantity<=5 THEN '3-5' ELSE '6+' END AS size_bucket,
COUNT(*) AS trades,SUM(net_pnl_usd) AS pnl,ROUND(AVG(net_pnl_usd),2) AS avg_pnl
FROM v_closed GROUP BY CASE WHEN quantity<=2 THEN '1-2' WHEN quantity<=5 THEN '3-5' ELSE '6+' END;

-- Q37 | Latest audit revision per trade (ROW_NUMBER with tie-break)
SELECT * FROM v_latest_revision ORDER BY trade_id;
 
-- Q38 | Revision reconciliation against canonical record
SELECT l.trade_id,l.status AS revision_status,t.status AS canonical_status,
l.net_pnl_usd AS revision_pnl,t.net_pnl_usd AS canonical_pnl
FROM v_latest_revision l JOIN trades t ON l.trade_id=t.trade_id
WHERE l.status<>t.status OR COALESCE(l.net_pnl_usd,-999999999)<>COALESCE(t.net_pnl_usd,-999999999);

-- Q39 | Fill-to-trade quantity and fee reconciliation (zero rows expected)
WITH a AS (SELECT trade_id,COUNT(*) AS fills,SUM(CASE WHEN side='BUY' THEN quantity ELSE -quantity END) AS net_qty,SUM(fee_usd) AS fees FROM fills GROUP BY trade_id)
SELECT t.trade_id,t.status,a.fills,a.net_qty,a.fees,t.fees_usd
FROM trades t LEFT JOIN a ON t.trade_id=a.trade_id
WHERE a.trade_id IS NULL OR a.fees<>t.fees_usd OR
(t.status='CLOSED' AND (a.fills<>2 OR a.net_qty<>0)) OR
(t.status='OPEN' AND (a.fills<>1 OR a.net_qty<>t.direction*t.quantity));

-- Q40 | Recompute realized PnL from signed tick movement (zero rows expected)
SELECT trade_id,gross_pnl_usd,net_pnl_usd,fees_usd,
direction*(exit_ticks-entry_ticks)*quantity*tick_value_usd AS calc_gross
FROM v_closed WHERE gross_pnl_usd<>direction*(exit_ticks-entry_ticks)*quantity*tick_value_usd
OR net_pnl_usd<>gross_pnl_usd-fees_usd;

-- Q41 | Trader realized return on fixed allocated capital
SELECT r.trader_id,r.capital_usd,COALESCE(SUM(t.net_pnl_usd),0) AS net_pnl,
ROUND(100.0*COALESCE(SUM(t.net_pnl_usd),0)/r.capital_usd,3) AS realized_return_pct
FROM traders r LEFT JOIN v_closed t ON r.trader_id=t.trader_id GROUP BY r.trader_id,r.capital_usd;

-- Q42 | Daily risk statistics inputs with zero-session returns included
WITH daily AS (SELECT r.trader_id,c.trade_day,1.0*COALESCE(d.daily_pnl,0)/r.capital_usd AS daily_return
FROM traders r CROSS JOIN calendar_days c
LEFT JOIN v_daily_trader d ON r.trader_id=d.trader_id AND c.trade_day=d.trade_day WHERE c.is_weekday=1)
SELECT trader_id,COUNT(*) AS sessions,AVG(daily_return) AS mean_daily_return,
AVG(daily_return*daily_return)-AVG(daily_return)*AVG(daily_return) AS population_variance,
AVG(CASE WHEN daily_return<0 THEN daily_return*daily_return ELSE 0 END) AS downside_second_moment
FROM daily GROUP BY trader_id;

-- Q43 | Liquidity proxy: structure traded volumes by month (not market liquidity)
SELECT SUBSTR(exit_day,1,7) AS month_key,market,structure_type,SUM(quantity) AS closed_structure_lots,COUNT(*) AS trades
FROM v_closed GROUP BY SUBSTR(exit_day,1,7),market,structure_type ORDER BY month_key,market,structure_type;

-- Q44 | Net trade PnL percentile buckets (NTILE)
WITH p AS (SELECT trader_id,trade_id,net_pnl_usd,NTILE(10) OVER(PARTITION BY trader_id ORDER BY net_pnl_usd,trade_id) AS decile FROM v_closed)
SELECT trader_id,decile,COUNT(*) AS trades,MIN(net_pnl_usd) AS min_pnl,MAX(net_pnl_usd) AS max_pnl,ROUND(AVG(net_pnl_usd),2) AS avg_pnl
FROM p GROUP BY trader_id,decile ORDER BY trader_id,decile;

-- Q45 | Top 3 profitable instruments within each market
WITH p AS (SELECT market,instrument_code,SUM(net_pnl_usd) AS pnl FROM v_closed GROUP BY market,instrument_code),
ranked AS (SELECT *,ROW_NUMBER() OVER(PARTITION BY market ORDER BY pnl DESC,instrument_code) AS rn FROM p)
SELECT market,instrument_code,pnl,rn FROM ranked WHERE rn<=3 ORDER BY market,rn;

-- Q46 | Trade-level expected PnL and fee attribution by structure
SELECT structure_type,COUNT(*) AS trades,ROUND(AVG(gross_pnl_usd),2) AS avg_gross,
ROUND(AVG(fees_usd),2) AS avg_fee,ROUND(AVG(net_pnl_usd),2) AS avg_net
FROM v_closed GROUP BY structure_type;
