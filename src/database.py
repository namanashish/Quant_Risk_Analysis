"""Shared CSV loader, SQL runner and analytics exports."""
import csv, re, sqlite3, os, math, json
from pathlib import Path
from generate import ROOT,TABLES
SQL=ROOT/'sql'

def statements(name):
    s=(SQL/name).read_text()
    s=re.sub(r'^\s*--.*$', '', s, flags=re.M)
    return [q.strip() for q in s.split(';') if q.strip()]

def queries():
    content=(SQL/'03_analytics.sql').read_text()
    blocks=re.split(r'^-- (Q\d+) \| (.+)$',content,flags=re.M)
    for i in range(1,len(blocks),3):
        yield blocks[i],blocks[i+1],blocks[i+2].strip().rstrip(';')

def rows_for(name):
    with (ROOT/'data'/f'{name}.csv').open(newline='',encoding='utf-8') as f:
        r=csv.reader(f); assert next(r)==TABLES[name]
        for row in r: yield tuple(None if x=='' else x for x in row)

def execute_scripts(conn,names):
    cur=conn.cursor()
    for name in names:
        for stmt in statements(name):cur.execute(stmt)
    cur.close();conn.commit()

def load_data(conn,mysql=False):
    cur=conn.cursor()
    try:
        for table,columns in TABLES.items():
            template='INSERT INTO '+table+' ('+','.join(columns)+') VALUES ('+','.join(['%s' if mysql else '?']*len(columns))+')'
            batch=[]
            for row in rows_for(table):
                batch.append(row)
                if len(batch)>=2000:cur.executemany(template,batch);batch=[]
            if batch:cur.executemany(template,batch)
        conn.commit()
    except Exception:
        conn.rollback();raise
    finally:cur.close()

def build_sqlite(path=ROOT/'data'/'demo.sqlite',indexes=True):
    path=Path(path)
    if path.exists():path.unlink()  # Only the explicitly selected generated demo file.
    conn=sqlite3.connect(path)
    conn.execute('PRAGMA foreign_keys=ON')
    execute_scripts(conn,['00_schema.sql'])
    load_data(conn)
    execute_scripts(conn,['01_views.sql']+(['02_indexes.sql'] if indexes else []))
    return conn

def fetch(conn,q,params=()):
    cur=conn.cursor()
    try:
        cur.execute(q,params)
        return [x[0] for x in cur.description],cur.fetchall()
    finally:cur.close()

def export_query(conn,q,path):
    cols,rows=fetch(conn,q)
    path.parent.mkdir(parents=True,exist_ok=True)
    with path.open('w',newline='',encoding='utf-8') as f:
        w=csv.writer(f);w.writerow(cols);w.writerows(rows)
    return len(rows)

def exports(conn):
    d=ROOT/'exports';d.mkdir(exist_ok=True)
    counts={}
    for qid,title,q in queries():
        counts[qid]=export_query(conn,q,d/'sql_results'/f'{qid}.csv')
    for name,q in {
        'fact_trades':'SELECT * FROM v_trade_fact',
        'dim_traders':'SELECT * FROM traders',
        'dim_instruments':'SELECT * FROM instruments',
        'dim_calendar':'SELECT * FROM calendar_days',
        'dim_contracts':'SELECT * FROM contracts',
        'bridge_instrument_legs':'SELECT * FROM instrument_legs',
        'open_leg_exposure':'SELECT * FROM v_open_leg_exposure',
        'fact_daily_desk':'SELECT * FROM v_daily_desk',
    }.items():export_query(conn,q,d/'power_bi'/f'{name}.csv')
    cols,rows=fetch(conn,dict((a,c) for a,b,c in queries())['Q42'])
    path=d/'power_bi'/'trader_risk_ratios.csv'
    with path.open('w',newline='',encoding='utf-8') as f:
        w=csv.writer(f);w.writerow(cols+['annualized_sharpe_zero_rf','annualized_sortino_zero_target'])
        for row in rows:
            trader,sessions,mean,var,down=row
            mean,var,down=map(float,(mean,var,down))
            ratio=lambda denom:round(mean*math.sqrt(252)/math.sqrt(denom),4) if denom>0 else None
            w.writerow(list(row)+[ratio(max(0,var)),ratio(down)])
    (d/'query_results_manifest.json').write_text(json.dumps(counts,indent=2))
    return counts

def mysql_connect():
    try:import mysql.connector
    except ImportError:raise SystemExit('Install dependency: python -m pip install -r requirements-mysql.txt')
    import getpass
    return mysql.connector.connect(host=os.getenv('MYSQL_HOST','127.0.0.1'),port=int(os.getenv('MYSQL_PORT','3306')),
      user=os.getenv('MYSQL_USER','root'),password=os.environ.get('MYSQL_PASSWORD') or getpass.getpass('MySQL password: '),
      database=os.getenv('MYSQL_DATABASE','quant_desk'))
