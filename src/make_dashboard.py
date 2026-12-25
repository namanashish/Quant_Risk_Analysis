"""Produce a self-contained interactive HTML dashboard from the database (no network/CDN)."""
import json
from database import fetch
from generate import ROOT

def build_dashboard(conn):
    queries={
       'traders':'SELECT trader_id,trader_name,desk,capital_usd,max_trade_lots,max_net_leg_lots FROM traders ORDER BY trader_id',
       'instruments':'SELECT instrument_id,market,instrument_code,structure_type FROM instruments ORDER BY instrument_id',
       'contracts':'SELECT contract_id,market,contract_code FROM contracts ORDER BY contract_id',
       'legs':'SELECT instrument_id,contract_id,leg_ratio FROM instrument_legs',
       'trades':'SELECT trade_id,trader_id,instrument_id,entry_day,exit_day,net_pnl_usd,gross_pnl_usd,fees_usd,quantity,direction FROM trades ORDER BY exit_ts,trade_id',
       'days':'SELECT trade_day FROM calendar_days WHERE is_weekday=1 ORDER BY trade_day',
    }
    data={k:fetch(conn,q)[1] for k,q in queries.items()}
    # SQLite stores ISO dates; MySQL drivers return date objects; default=str handles both.
    template=(ROOT/'dashboard'/'template.html').read_text()
    serialized=json.dumps(data,separators=(',',':'),default=str).replace('</','<\\/')
    path=ROOT/'dashboard'/'dashboard.html'
    path.write_text(template.replace('__DATA__',serialized))
    return path
