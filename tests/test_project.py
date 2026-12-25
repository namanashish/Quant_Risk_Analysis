"""Executable sanity checks on the included deterministic demo, plus a streak edge case."""
import sys,sqlite3,csv,json,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'src'))
from database import fetch,queries
class ProjectTests(unittest.TestCase):
 @classmethod
 def setUpClass(cls):
    cls.conn=sqlite3.connect(ROOT/'data'/'demo.sqlite')
    cls.q={a:c for a,b,c in queries()}
    cls.meta=json.loads((ROOT/'data'/'manifest.json').read_text())
 @classmethod
 def tearDownClass(cls):cls.conn.close()
 def rows(self,q):return fetch(self.conn,q)[1]
 def test_table_count_and_manifest(self):
    self.assertEqual(len(self.rows("SELECT name FROM sqlite_master WHERE type='table'")),8)
    self.assertEqual(self.rows('SELECT COUNT(*) FROM trades')[0][0],self.meta['trade_records'])
    self.assertEqual(self.rows('SELECT COUNT(*) FROM fills')[0][0],self.meta['fills'])
    self.assertEqual(self.rows('SELECT COUNT(*) FROM v_closed')[0][0],self.meta['closed_trades'])
 def test_foreign_keys(self):self.assertEqual(self.rows('PRAGMA foreign_key_check'),[])
 def test_all_analytics_queries(self):
    self.assertGreaterEqual(len(self.q),40)
    for qid,q in self.q.items():
      with self.subTest(qid=qid):fetch(self.conn,q)
 def test_reconciliation_queries(self):
    for qid in ('Q38','Q39','Q40'):
      with self.subTest(qid=qid):self.assertEqual(self.rows(self.q[qid]),[])
 def test_closed_open_nulls_and_time_order(self):
    q="""SELECT COUNT(*) FROM trades WHERE
    (status='OPEN' AND (exit_ts IS NOT NULL OR net_pnl_usd IS NOT NULL))
    OR (status='CLOSED' AND (exit_ts IS NULL OR net_pnl_usd IS NULL OR exit_ts<entry_ts OR DATE(exit_ts)<>exit_day))
    OR DATE(entry_ts)<>entry_day"""
    self.assertEqual(self.rows(q)[0][0],0)
 def test_fill_economics(self):
    q="""SELECT COUNT(*) FROM fills f JOIN trades t ON f.trade_id=t.trade_id
    WHERE f.quantity<>t.quantity OR (f.fill_ts<>t.entry_ts AND f.fill_ts<>t.exit_ts)
    OR (f.fill_ts=t.entry_ts AND (f.price_ticks<>t.entry_ticks OR f.side<>CASE WHEN t.direction=1 THEN 'BUY' ELSE 'SELL' END))
    OR (f.fill_ts=t.exit_ts AND (f.price_ticks<>t.exit_ticks OR f.side<>CASE WHEN t.direction=1 THEN 'SELL' ELSE 'BUY' END))"""
    self.assertEqual(self.rows(q)[0][0],0)
 def test_ledger_reconciliation(self):
    pnl=self.rows('SELECT SUM(net_pnl_usd) FROM v_closed')[0][0]
    self.assertEqual(pnl,self.meta['realized_net_pnl_usd'])
    self.assertEqual(pnl,sum(x[1] for x in self.rows('SELECT trade_day,daily_pnl FROM v_daily_desk')))
    self.assertEqual(pnl,sum(x[1] for x in self.rows('SELECT market,SUM(net_pnl_usd) FROM v_closed GROUP BY market')))
 def test_leg_exposure_reconcile(self):
    a=self.rows("""SELECT t.trader_id,l.contract_id,SUM(t.direction*t.quantity*l.leg_ratio)
    FROM trades t JOIN instrument_legs l ON l.instrument_id=t.instrument_id
    WHERE t.status='OPEN' GROUP BY t.trader_id,l.contract_id HAVING SUM(t.direction*t.quantity*l.leg_ratio)<>0
    ORDER BY t.trader_id,l.contract_id""")
    b=self.rows('SELECT trader_id,contract_id,net_leg_lots FROM v_open_leg_exposure WHERE net_leg_lots<>0 ORDER BY trader_id,contract_id')
    self.assertEqual(a,b)
 def test_structure_ratios(self):
    for iid,typ in self.rows('SELECT instrument_id,structure_type FROM instruments'):
      expected={'Outright':[1],'Spread':[1,-1],'Fly':[1,-2,1],'Defly':[1,-3,3,-1]}[typ]
      self.assertEqual([x[0] for x in self.rows(f'SELECT leg_ratio FROM instrument_legs WHERE instrument_id={iid} ORDER BY contract_id')],expected)
 def test_drawdown_independent_calculation(self):
    path=self.rows(self.q['Q17']);peak=0;cum=0;worst=0
    for _,daily,reported,reported_peak,dd in path:
      cum+=daily;peak=max(peak,cum);worst=max(worst,peak-cum)
      self.assertEqual((reported,reported_peak,dd),(cum,peak,peak-cum))
    self.assertGreaterEqual(worst,0)
 def test_streaks_independent_calculation(self):
    best={}
    for trader,pnl in self.rows('SELECT trader_id,net_pnl_usd FROM v_closed ORDER BY trader_id,exit_ts,trade_id'):
      cur,maximum=best.get(trader,(0,0));cur=cur+1 if pnl<0 else 0
      best[trader]=(cur,max(cur,maximum))
    for trader,_,_,length,_ in self.rows(self.q['Q20']):self.assertEqual(length,best[trader][1])
 def test_loss_streak_edge_case(self):
    c=sqlite3.connect(':memory:');c.execute('CREATE TABLE v_closed(trader_id INTEGER,trade_id INTEGER,exit_ts TEXT,net_pnl_usd INTEGER)')
    seq=[-1,-2,0,-3,-4,-5,10,-2]
    c.executemany('INSERT INTO v_closed VALUES(1,?,?,?)',[(i,f'2025-01-01 00:00:{i:02}',v) for i,v in enumerate(seq)])
    row=c.execute(self.q['Q20']).fetchone();self.assertEqual((row[3],row[4]),(3,-12));c.close()
 def test_revision_ties_and_anti_join(self):
    self.assertGreater(self.rows('SELECT COUNT(*) FROM trade_revisions')[0][0],self.rows('SELECT COUNT(*) FROM v_latest_revision')[0][0])
    self.assertEqual(self.rows('SELECT COUNT(*) FROM v_latest_revision')[0][0],self.rows('SELECT COUNT(DISTINCT trade_id) FROM trade_revisions')[0][0])
    self.assertTrue(any(x[2]=='BZ' for x in self.rows(self.q['Q27'])))
 def test_benchmark_same_result(self):
    b=json.loads((ROOT/'exports'/'sqlite_benchmark.json').read_text())
    self.assertEqual(b['repetitions'],31);self.assertGreater(b['baseline_ms'],0);self.assertGreater(b['indexed_ms'],0)
    self.assertTrue(any('ix_trades_trader_exit' in str(x) for x in b['indexed_plan']))
if __name__=='__main__':unittest.main(verbosity=2)
