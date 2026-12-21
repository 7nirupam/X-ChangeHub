// One authenticated test account. No writes, retries, logging of identity or response bodies.
import fs from 'node:fs';
const token=fs.readFileSync(0,'utf8').trim();
if(!/^[\w-]+\.[\w-]+\.[\w-]+$/.test(token))throw Error('Supply a Firebase ID token on stdin');
const url='https://upctrgobbtdcuedvgauo.supabase.co/functions/v1/learning';
for(const workers of [1,2,5]){
 const timings=[];
 let stopped=false;
 const start=performance.now();
 for(let wave=0;wave<(workers===1?10:workers===2?10:14);wave++){
   await Promise.all(Array.from({length:workers},async()=>{
     const t=performance.now();
     const r=await fetch(url,{method:'POST',redirect:'error',signal:AbortSignal.timeout(8000),headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:'{"action":"account"}'});
     if(!r.ok)throw Error('Stopped at HTTP '+r.status);
     const data=await r.json();
     if(!Array.isArray(data.catalog)||typeof data.premium!=='boolean')throw Error('Invalid result');
     const ms=performance.now()-t;
     timings.push(ms);
     if(ms>4000)stopped=true;
   }));
   if(stopped)break;
 }
 const duration=performance.now()-start;
 timings.sort((a,b)=>a-b);
 const percentile=p=>Math.round(timings[Math.ceil(p*timings.length)-1]);
 console.log({workers,requests:timings.length,rps:+(1000*timings.length/duration).toFixed(2),p50:percentile(.5),p95:percentile(.95),max:percentile(1),stopped});
 if(stopped)break;
}
