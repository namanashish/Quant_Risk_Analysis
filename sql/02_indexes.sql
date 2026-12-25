CREATE INDEX ix_trades_trader_exit ON trades(trader_id,exit_day,status);
CREATE INDEX ix_trades_instrument_exit ON trades(instrument_id,exit_day,status);
CREATE INDEX ix_trades_exit ON trades(exit_day,status);
CREATE INDEX ix_fills_trade ON fills(trade_id);
CREATE INDEX ix_revisions_latest ON trade_revisions(trade_id,updated_at,record_id);
