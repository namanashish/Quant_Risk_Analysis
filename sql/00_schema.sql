-- MySQL 8.0+; portable types and keys also supported by the SQLite demo.
-- Run ONLY inside a new, empty project database.
CREATE TABLE traders (
  trader_id INTEGER PRIMARY KEY,
  trader_name VARCHAR(60) NOT NULL,
  desk VARCHAR(30) NOT NULL,
  capital_usd INTEGER NOT NULL CHECK (capital_usd > 0),
  max_trade_lots INTEGER NOT NULL CHECK (max_trade_lots > 0),
  max_net_leg_lots INTEGER NOT NULL CHECK (max_net_leg_lots > 0)
);
CREATE TABLE contracts (
  contract_id INTEGER PRIMARY KEY,
  market VARCHAR(2) NOT NULL,
  delivery_month VARCHAR(7) NOT NULL,
  contract_code VARCHAR(15) NOT NULL UNIQUE
);
CREATE TABLE instruments (
  instrument_id INTEGER PRIMARY KEY,
  market VARCHAR(2) NOT NULL,
  instrument_code VARCHAR(50) NOT NULL UNIQUE,
  structure_type VARCHAR(20) NOT NULL,
  tick_size DECIMAL(8,4) NOT NULL,
  tick_value_usd INTEGER NOT NULL
);
CREATE TABLE instrument_legs (
  instrument_id INTEGER NOT NULL,
  contract_id INTEGER NOT NULL,
  leg_ratio INTEGER NOT NULL CHECK (leg_ratio <> 0),
  PRIMARY KEY (instrument_id, contract_id),
  FOREIGN KEY (instrument_id) REFERENCES instruments(instrument_id),
  FOREIGN KEY (contract_id) REFERENCES contracts(contract_id)
);
CREATE TABLE calendar_days (
  trade_day DATE PRIMARY KEY,
  month_key VARCHAR(7) NOT NULL,
  is_weekday INTEGER NOT NULL
);
CREATE TABLE trades (
  trade_id INTEGER PRIMARY KEY,
  trader_id INTEGER NOT NULL,
  instrument_id INTEGER NOT NULL,
  entry_ts DATETIME NOT NULL,
  entry_day DATE NOT NULL,
  exit_ts DATETIME,
  exit_day DATE,
  direction INTEGER NOT NULL CHECK (direction IN (-1,1)),
  quantity INTEGER NOT NULL CHECK (quantity > 0),
  entry_ticks INTEGER NOT NULL,
  exit_ticks INTEGER,
  gross_pnl_usd INTEGER,
  fees_usd INTEGER NOT NULL,
  net_pnl_usd INTEGER,
  status VARCHAR(10) NOT NULL CHECK (status IN ('OPEN','CLOSED')),
  FOREIGN KEY (trader_id) REFERENCES traders(trader_id),
  FOREIGN KEY (instrument_id) REFERENCES instruments(instrument_id),
  FOREIGN KEY (entry_day) REFERENCES calendar_days(trade_day),
  FOREIGN KEY (exit_day) REFERENCES calendar_days(trade_day),
  CHECK ((status='OPEN' AND exit_ts IS NULL AND exit_day IS NULL AND exit_ticks IS NULL AND gross_pnl_usd IS NULL AND net_pnl_usd IS NULL)
      OR (status='CLOSED' AND exit_ts IS NOT NULL AND exit_day IS NOT NULL AND exit_ticks IS NOT NULL AND gross_pnl_usd IS NOT NULL AND net_pnl_usd IS NOT NULL))
);
CREATE TABLE fills (
  fill_id INTEGER PRIMARY KEY,
  trade_id INTEGER NOT NULL,
  fill_ts DATETIME NOT NULL,
  side VARCHAR(4) NOT NULL CHECK (side IN ('BUY','SELL')),
  quantity INTEGER NOT NULL CHECK (quantity > 0),
  price_ticks INTEGER NOT NULL,
  fee_usd INTEGER NOT NULL,
  FOREIGN KEY (trade_id) REFERENCES trades(trade_id)
);
CREATE TABLE trade_revisions (
  record_id INTEGER PRIMARY KEY,
  trade_id INTEGER NOT NULL,
  updated_at DATETIME NOT NULL,
  status VARCHAR(10) NOT NULL,
  net_pnl_usd INTEGER,
  FOREIGN KEY (trade_id) REFERENCES trades(trade_id)
);
