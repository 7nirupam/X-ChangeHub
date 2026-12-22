const http=require('http');
const agent=new http.Agent({keepAlive:true});
async function request(i){
 const feed=i%2===0;
 return new Promise((resolve,reject)=>{
 const r=http.request({host:'127.0.0.1',port:18942,method:'POST',agent,headers:{'x-fixture':String(1+i%10000),'content-type':'application/json'}},res=>{
 let raw='';res.on('data',b=>raw+=b);res.on('end',()=>{try{
 if(res.statusCode!==200||JSON.parse(raw).length!==(feed?26:1))throw Error('HTTP '+res.statusCode);
 resolve()}catch(e){reject(e)}});
 });r.on('error',reject);r.setTimeout(5000,()=>r.destroy(new Error('timeout')));
 r.end(JSON.stringify(feed?{action:'network',topic:'Careers'}:{action:'mySupport'}));
 });
}
(async()=>{
await request(0);await request(1);
for(const n of [1,10,25,50,100,200]){
const times=[];let errors=0,i=0;const start=performance.now();
await Promise.all(Array.from({length:n},async()=>{
while(performance.now()-start<10000&&!errors){
 const t=performance.now();try{await request(i++);times.push(performance.now()-t)}catch(e){if(!errors++)console.log(e.message)}
}
}));
const elapsed=performance.now()-start; times.sort((a,b)=>a-b);
const pct=p=>times[Math.floor(times.length*p)]?.toFixed(2);
console.log(n,times.length,errors,Math.round(times.length*1000/elapsed),pct(.5),pct(.95),pct(.99));
if(errors||+pct(.95)>1000)break;
}
agent.destroy();
})()
