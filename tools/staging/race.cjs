const {Pool}=require('pg');
const assert=require('node:assert/strict');
const db=new Pool({host:__dirname,user:'postgres',database:'postgres',max:24,statement_timeout:5000});
async function check(){
 const {rows:[{local}]}=await db.query("select inet_server_addr() is null and current_setting('unix_socket_directories')=$1 as local",[__dirname]);
 assert.equal(local,true);
 // These synthetic fixture users are the only members affected by this test.
 await db.query("delete from subscriptions where user_id in(select md5(i::text)::uuid from generate_series(1,24)i)");
 await db.query('update ops_policy set daily_limit=1000');
 const call=async(i,cmd)=>(await db.query("select coach_session(md5($1)::uuid,$2) as r",[String(i),cmd])).rows[0].r;
 const runs=await Promise.all(Array.from({length:24},(_,i)=>call(i+1,{op:'begin',kind:'chat'})));
 assert.equal(runs.reduce((n,r)=>n+(r.budget||0),0),1000);
 assert.equal(runs.filter(r=>r.limited).length,21);
 await Promise.all(runs.map((r,i)=>r.lease?call(i+1,{op:'cancel',lease:r.lease,used:0}):null));
 assert.equal((await db.query('select charged from ops_usage')).rows[0].charged,'0');
 const same=await Promise.all(Array.from({length:24},()=>call(1,{op:'begin',kind:'chat'})));
 assert.equal(same.filter(r=>r.lease).length,1);
 await call(1,{op:'cancel',lease:same.find(r=>r.lease).lease,used:0});
 console.log('PASS simultaneous 24-account platform cap, single-account lease and refunds');
}
check().catch(e=>{console.error(e.message);process.exitCode=1;}).finally(()=>db.end());
