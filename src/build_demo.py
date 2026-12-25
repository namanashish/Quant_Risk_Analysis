"""One-command offline SQLite demo (same analytics SQL), exports and dashboard."""
import argparse,json
from generate import generate,ROOT
from database import build_sqlite,exports
from benchmark import benchmark
from make_dashboard import build_dashboard
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--rows',type=int,default=50000);p.add_argument('--seed',type=int,default=42)
    a=p.parse_args()
    if a.rows<100:p.error('use at least 100 records')
    print('Generating synthetic trades...',flush=True)
    print(generate(n=a.rows,seed=a.seed),flush=True)
    print('Loading offline demo...',flush=True)
    c=build_sqlite(indexes=False)
    try:
        report=benchmark(c)
        (ROOT/'exports'/'sqlite_benchmark.json').write_text(json.dumps(report,indent=2,default=str))
        print('SQLite benchmark:',report['baseline_ms'],report['indexed_ms'],report['reduction_pct'],flush=True)
        print('Executing analytics and exporting results...',flush=True)
        counts=exports(c); build_dashboard(c)
        print(f'Executed {len(counts)} queries; dashboard/dashboard.html is ready.')
    finally:c.close()
