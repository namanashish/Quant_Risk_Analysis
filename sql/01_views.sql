-- Shared analytical layer. Realized performance excludes open trades.
CREATE VIEW v_trade_fact AS
SELECT t.*, r.trader_name,r.desk,r.capital_usd,r.max_trade_lots,r.max_net_leg_lots,
       i.market,i.structure_type,i.instrument_code,i.tick_value_usd
FROM trades t JOIN traders r ON t.trader_id=r.trader_id
JOIN instruments i ON t.instrument_id=i.instrument_id;

CREATE VIEW v_closed AS
SELECT * FROM v_trade_fact WHERE status='CLOSED';

CREATE VIEW v_daily_trader AS
SELECT trader_id,exit_day AS trade_day, SUM(net_pnl_usd) AS daily_pnl,
       COUNT(*) AS trades, SUM(CASE WHEN net_pnl_usd>0 THEN 1 ELSE 0 END) AS wins
FROM v_closed GROUP BY trader_id,exit_day;

CREATE VIEW v_daily_desk AS
SELECT c.trade_day,COALESCE(SUM(t.net_pnl_usd),0) AS daily_pnl,
       COUNT(t.trade_id) AS trades
FROM calendar_days c LEFT JOIN v_closed t ON c.trade_day=t.exit_day
WHERE c.is_weekday=1 GROUP BY c.trade_day;

CREATE VIEW v_latest_revision AS
SELECT record_id,trade_id,updated_at,status,net_pnl_usd
FROM (SELECT r.*,ROW_NUMBER() OVER(PARTITION BY trade_id ORDER BY updated_at DESC,record_id DESC) AS rn
      FROM trade_revisions r) ranked WHERE rn=1;

CREATE VIEW v_open_structure_positions AS
SELECT t.trader_id,t.instrument_id,
       SUM(CASE WHEN f.side='BUY' THEN f.quantity ELSE -f.quantity END) AS net_lots
FROM fills f JOIN trades t ON f.trade_id=t.trade_id
GROUP BY t.trader_id,t.instrument_id
HAVING SUM(CASE WHEN f.side='BUY' THEN f.quantity ELSE -f.quantity END)<>0;

CREATE VIEW v_open_leg_exposure AS
SELECT p.trader_id,c.contract_id,c.market,c.contract_code,
       SUM(p.net_lots*l.leg_ratio) AS net_leg_lots
FROM v_open_structure_positions p
JOIN instrument_legs l ON p.instrument_id=l.instrument_id
JOIN contracts c ON l.contract_id=c.contract_id
GROUP BY p.trader_id,c.contract_id,c.market,c.contract_code;
