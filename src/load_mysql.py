"""Load an EMPTY MySQL 8 database and export all analyses. Refuses existing tables/views."""
from database import mysql_connect,execute_scripts,load_data,exports
from generate import ROOT
from benchmark import benchmark
if __name__=='__main__':
    c=mysql_connect()
    try:
        cur=c.cursor();cur.execute('SHOW FULL TABLES');existing=cur.fetchall();cur.close()
        if existing:raise SystemExit('Database is not empty. Create a new dedicated quant_desk database.')
        execute_scripts(c,['00_schema.sql'])
        load_data(c,mysql=True)
        execute_scripts(c,['01_views.sql'])
        report=benchmark(c,mysql=True)
        (ROOT/'exports'/'mysql_benchmark.json').write_text(__import__('json').dumps(report,indent=2,default=str))
        print('Finished MySQL benchmark and loaded data; query results:',len(exports(c)))
    finally:c.close()
