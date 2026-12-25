// Headless JavaScript logic smoke test. Uses a tiny DOM stub, not a rendering engine.
const fs=require('fs'),vm=require('vm'),assert=require('assert'),path=require('path');
const html=fs.readFileSync(path.join(__dirname,'../dashboard/dashboard.html'),'utf8');
const data=html.match(/<script id="dataset" type="application\/json">([\s\S]*?)<\/script>/)[1],script=html.match(/<script>([\s\S]*?)<\/script>/)[1];
function stub(id){let value='',innerHTML='';return {id,events:{},get value(){return value},set value(v){value=String(v)},get innerHTML(){return innerHTML},set innerHTML(v){innerHTML=v;if(id==='from'||id==='to'){const a=v.match(/<option value="([^"]*)"/);if(a)value=a[1]}},textContent:'',addEventListener(event,cb){this.events[event]=cb},classList:{toggle(){}}}}
const els=Object.fromEntries(['dataset','from','to','desk','trader','market','structure','reset','count','kpis','content'].map(id=>[id,stub(id)]));els.dataset.textContent=data;
const tabs=['overview','traders','products','risk'].map(page=>({...stub(page),dataset:{page}}));
vm.runInNewContext(script,{document:{getElementById:id=>els[id],querySelectorAll:()=>tabs},console});
const total=JSON.parse(data).trades.filter(x=>x[4]).length;
assert(els.count.textContent.includes(total.toLocaleString('en-US')+' closed positions'));
assert(els.content.innerHTML.includes('Cumulative realized P&amp;L')||els.content.innerHTML.includes('Cumulative realized P&L'));
for(let t of tabs){t.events.click();assert(els.content.innerHTML.length>100)}
assert(els.content.innerHTML.includes('Open contract exposure'));
els.market.value='BZ';els.market.events.change();
const raw=JSON.parse(data);const bz=new Set(raw.instruments.filter(i=>i[1]==='BZ').map(i=>i[0]));
const expected=raw.trades.filter(x=>x[4]&&bz.has(x[2])).length;assert(els.count.textContent.includes(expected.toLocaleString('en-US')+' closed'));
els.trader.value='6';els.trader.events.change();assert(els.count.textContent.startsWith('0 closed'));
els.reset.events.click();assert(els.count.textContent.includes(total.toLocaleString('en-US')+' closed positions'));
console.log('Dashboard JS smoke test passed: all 4 tabs, market/trader filters, empty result, reset.');
