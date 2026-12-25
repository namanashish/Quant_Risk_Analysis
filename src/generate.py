"""Deterministic, fictional transaction simulation. Not a backtest or exchange feed."""
from pathlib import Path
import argparse, csv, json, random
from datetime import date, datetime, timedelta

ROOT = Path(__file__).resolve().parents[1]
TABLES = {
 'traders':'trader_id trader_name desk capital_usd max_trade_lots max_net_leg_lots',
 'contracts':'contract_id market delivery_month contract_code',
 'instruments':'instrument_id market instrument_code structure_type tick_size tick_value_usd',
 'instrument_legs':'instrument_id contract_id leg_ratio',
 'calendar_days':'trade_day month_key is_weekday',
 'trades':'trade_id trader_id instrument_id entry_ts entry_day exit_ts exit_day direction quantity entry_ticks exit_ticks gross_pnl_usd fees_usd net_pnl_usd status',
 'fills':'fill_id trade_id fill_ts side quantity price_ticks fee_usd',
 'trade_revisions':'record_id trade_id updated_at status net_pnl_usd',
}
TABLES = {k:v.split() for k,v in TABLES.items()}

def generate(out=ROOT/'data', n=50000, seed=42):
    out=Path(out);out.mkdir(parents=True,exist_ok=True)
    rng=random.Random(seed)
    start=date(2025,1,1); days=[start+timedelta(days=i) for i in range(365)]
    weekdays=[d for d in days if d.weekday()<5]
    desks=['Directional','Relative Value','Curve']
    traders=[(i,f'Trader {i:02d}',desks[(i-1)%3],rng.randrange(100,301,25)*1000,rng.randint(6,12),rng.randint(14,25)) for i in range(1,25)]
    contracts=[]; instruments=[]; legs=[]; structures={}
    # Fixed forward contracts beyond the simulation year, avoiding expiry/roll ambiguity.
    for market in ('CL','BZ'):
        ids=[]
        for month in range(1,5):
            cid=len(contracts)+1;ids.append(cid)
            contracts.append((cid,market,f'2026-{month:02d}',f'{market}-{2026}-{month:02d}'))
        for kind, sequences in (
            ('Outright',[(i,[1]) for i in range(4)]),
            ('Spread',[(i,[1,-1]) for i in range(3)]),
            ('Fly',[(i,[1,-2,1]) for i in range(2)]),
            ('Defly',[(0,[1,-3,3,-1])])
        ):
            for offset,ratios in sequences:
                iid=len(instruments)+1
                code=f'{market}-{kind}-'+''.join(str(x) for x in range(offset+1,offset+len(ratios)+1))
                instruments.append((iid,market,code,kind,'0.01',10))
                structures[iid]=(market,kind,[(ids[offset+j],r) for j,r in enumerate(ratios)])
                legs.extend((iid,cid,r) for cid,r in structures[iid][2])
    # Shared correlated synthetic daily curves, in ticks; intraday fills add random local variation.
    curve={}; base={'CL':7200,'BZ':7550}
    for d in weekdays:
        common=rng.gauss(0,60)
        for market in base:
            base[market]+=round(common+rng.gauss(0,18))
            base[market]=max(4500,min(11000,base[market]))
            slope=rng.gauss(-19,15); bend=rng.gauss(0,6); skew=rng.gauss(0,2)
            for cid,m,_,_ in contracts:
                if m==market:
                    x=(cid-1)%4
                    curve[d,cid]=round(base[market]+slope*x+bend*x*x/2+skew*x*x*x/6)
    files={k:open(out/f'{k}.csv','w',newline='',encoding='utf-8') for k in TABLES}
    w={k:csv.writer(f) for k,f in files.items()}
    for k,fields in TABLES.items():w[k].writerow(fields)
    for k,rows in [('traders',traders),('contracts',contracts),('instruments',instruments),('instrument_legs',legs),('calendar_days',[(d.isoformat(),d.isoformat()[:7],int(d.weekday()<5)) for d in days])]:
        w[k].writerows(rows)
    fill_id=record_id=closed=0; total_pnl=0
    # A small number of deliberately open end-of-year positions exercise exposure analytics.
    open_n=max(1,n//100)
    for tid in range(1,n+1):
        is_open=tid>n-open_n
        day=rng.choice(weekdays[-5:] if is_open else weekdays)
        trader=rng.choice(traders)
        candidates=[x for x in instruments if (trader[0]%6!=0 or x[1]=='CL')]
        weights=[({'Directional':{'Outright':8,'Spread':2,'Fly':1,'Defly':1},
                  'Relative Value':{'Outright':1,'Spread':8,'Fly':4,'Defly':2},
                  'Curve':{'Outright':1,'Spread':3,'Fly':8,'Defly':5}}[trader[2]][x[3]]) for x in candidates]
        inst=rng.choices(candidates,weights=weights,k=1)[0]
        iid,market,kind,_,_=inst[0],inst[1],inst[3],inst[4],inst[5]
        ratios=structures[iid][2]
        quantity=rng.choices([1,2,3,4,5,6,8,10,15],[30,24,18,10,8,5,3,1,1],k=1)[0]
        direction=rng.choice([-1,1])
        noise={'Outright':12,'Spread':4,'Fly':3,'Defly':2}[kind]
        entry=sum(curve[day,c]*r for c,r in ratios)+round(rng.gauss(0,noise))
        gross_ticks=round(rng.gauss((trader[0]%7-2)*0.85,{'Outright':27,'Spread':11,'Fly':8,'Defly':6}[kind]))
        # Synthetic stress regime; not inferred from historical prices.
        if day.month in (3,9):gross_ticks-=rng.randint(0,5)
        start_ts=datetime.combine(day,datetime.min.time())+timedelta(minutes=rng.randint(8*60,15*60),seconds=rng.randrange(60))
        end_ts=start_ts+timedelta(minutes=rng.randint(1,75),seconds=rng.randrange(60)) if not is_open else None
        exit_ticks=entry+direction*gross_ticks if not is_open else None
        fee_per_fill=2*quantity*sum(abs(r) for _,r in ratios)
        fees=fee_per_fill*(1 if is_open else 2)
        gross=gross_ticks*quantity*10 if not is_open else None
        pnl=gross-fees if gross is not None else None
        status='OPEN' if is_open else 'CLOSED'
        ts=lambda d: d.isoformat(sep=' ') if d else None
        w['trades'].writerow((tid,trader[0],iid,ts(start_ts),day,ts(end_ts),day if end_ts else None,direction,quantity,entry,exit_ticks,gross,fees,pnl,status))
        fill_id+=1; w['fills'].writerow((fill_id,tid,ts(start_ts),'BUY' if direction==1 else 'SELL',quantity,entry,fee_per_fill))
        if not is_open:
            fill_id+=1;w['fills'].writerow((fill_id,tid,ts(end_ts),'SELL' if direction==1 else 'BUY',quantity,exit_ticks,fee_per_fill))
            closed+=1;total_pnl+=pnl
        # Sample revision history: stale values and timestamp ties require deterministic dedupe.
        if tid%20==0:
            record_id+=1;w['trade_revisions'].writerow((record_id,tid,ts(start_ts),'OPEN',None))
            if not is_open:
                updated=ts(end_ts+timedelta(seconds=4))
                record_id+=1;w['trade_revisions'].writerow((record_id,tid,updated,'CLOSED',pnl+10))
                record_id+=1;w['trade_revisions'].writerow((record_id,tid,updated,'CLOSED',pnl))
    for f in files.values():f.close()
    meta={'seed':seed,'simulated':True,'period':'2025-01-01 to 2025-12-31','trade_records':n,'closed_trades':closed,'open_trades':open_n,'fills':fill_id,'revision_records':record_id,'traders':len(traders),'instruments':len(instruments),'markets':2,'structures':4,'realized_net_pnl_usd':total_pnl}
    (out/'manifest.json').write_text(json.dumps(meta,indent=2))
    return meta
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--rows',type=int,default=50000);p.add_argument('--seed',type=int,default=42);a=p.parse_args()
    if a.rows<100:p.error('use at least 100 rows')
    print(json.dumps(generate(n=a.rows,seed=a.seed),indent=2))
