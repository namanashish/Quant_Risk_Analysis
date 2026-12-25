"""Compare identical date+trader lookup before/after index; median wall time, repeated queries."""
from database import execute_scripts,fetch
import statistics,time,sqlite3,platform
def benchmark(conn,mysql=False):
    marker='%s' if mysql else '?'
    query=f"SELECT COUNT(*),SUM(net_pnl_usd) FROM trades WHERE trader_id={marker} AND exit_day BETWEEN {marker} AND {marker} AND status='CLOSED'"
    args=(7,'2025-04-01','2025-06-30')
    prefix='EXPLAIN ' if mysql else 'EXPLAIN QUERY PLAN '
    def sample():
        for _ in range(4):fetch(conn,query,args)
        vals=[]
        for _ in range(31):
            t=time.perf_counter_ns();fetch(conn,query,args);vals.append((time.perf_counter_ns()-t)/1e6)
        return statistics.median(vals),vals
    cols,baseline_plan=fetch(conn,prefix+query,args)
    initial=fetch(conn,query,args)[1]
    b,raw_before=sample()
    execute_scripts(conn,['02_indexes.sql'])
    cols,after_plan=fetch(conn,prefix+query,args)
    a,raw_after=sample()
    assert initial==fetch(conn,query,args)[1]
    return {'engine':'MySQL' if mysql else f'SQLite {sqlite3.sqlite_version}',
      'environment':platform.platform(),'query':query,'parameters':args,'result':initial,'repetitions':31,
      'baseline_ms':round(b,5),'indexed_ms':round(a,5),'reduction_pct':round(100*(b-a)/b,2),
      'plan_columns':cols,'baseline_plan':baseline_plan,'indexed_plan':after_plan,
      'baseline_samples_ms':raw_before,'indexed_samples_ms':raw_after,
      'note':'Single selective lookup, warm cache; not average project-wide improvement. MySQL FK indexes may already exist. Rerun locally.'}
