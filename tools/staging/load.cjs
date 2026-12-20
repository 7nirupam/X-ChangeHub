const {Client}=require('pg'),fs=require('fs');
const config={host:__dirname,user:'postgres',database:'postgres',statement_timeout:4000};
async function run(){
 const db=new Client(config); await db.connect();
 await db.query(fs.readFileSync(__dirname+'/setup.sql','utf8'));await db.end();
 for(const n of [1,10,25,50,100]){
 const clients=await Promise.all(Array.from({length:n},async()=>{const c=new Client(config);await c.connect();await c.query("set role service_role");return c}));
 const start=performance.now(),times=[];let errors=0;
 await Promise.all(clients.map(async(c,i)=>{
 let j=i;
 while(performance.now()-start<10000){
 const m=j++%10;
 const sql=m<5?"select member_inbox(md5($1)::uuid,'{\"action\":\"network\",\"topic\":\"Careers\"}') as rows":m<8?"select member_inbox(md5($1)::uuid,'{\"action\":\"mySupport\"}') as rows":"select session_catalog(md5($1)::uuid) as rows";
 const t=performance.now();
 try{const r=await c.query(sql,[String(1+Math.floor(Math.random()*10000))]);if(r.rows[0].rows?.length!==(m<5?26:m<8?1:20))throw Error('shape');times.push(performance.now()-t)}catch(e){if(!errors++)console.log(e.message);break}
 }
 }));
 const elapsed=performance.now()-start;
 await Promise.all(clients.map(c=>c.end()));times.sort((a,b)=>a-b);
 const pct=p=>times[Math.floor(times.length*p)]?.toFixed(2);
 console.log(n,times.length,errors,Math.round(times.length*1000/elapsed),pct(.5),pct(.95),pct(.99));if(errors)break;
 }
}
run().catch(e=>{console.error(e.message);process.exit(1)});
