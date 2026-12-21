const assert=require('node:assert/strict');
const {Client}=require('pg');
const origin='http://127.0.0.1:18942';
async function call(path,id,body,expected=200,auth={}){
 const r=await fetch(origin+path,{method:'POST',headers:{'content-type':'application/json','x-fixture':id,...auth},body:JSON.stringify(body),signal:AbortSignal.timeout(5000)});
 assert.equal(r.status,expected,body.action+' for fixture '+id+': '+r.status);
 return r.json();
}
async function check(){
 const client=new Client({host:__dirname,user:'postgres',database:'postgres'});
 await client.connect();
 try{
  assert.equal((await client.query("select inet_server_addr() is null and current_setting('unix_socket_directories')=$1 as local",[__dirname])).rows[0].local,true);
  await client.query("insert into staff_roles(user_id,role) values(md5('1')::uuid,'admin');delete from subscriptions where user_id=md5('2')::uuid");
  const user=(await client.query("select md5('2')::uuid as id")).rows[0].id;
  const admin=(body,status=200)=>call('/staff','1',body,status);
  const policy={action:'policy',target:'ai',enabled:false,revision:1};
  await call('/staff','2',{...policy,role:'admin',p_verified:true},403);
  await call('/staff','1',policy,403,{'x-no-mfa':'1'});
  assert.equal((await call('/staff','1',{action:'access'},200,{'x-no-mfa':'1'})).access,'mfa');
  assert.equal((await call('/staff','1',{action:'access'},200,{'x-unverified':'1'})).access,'verify');
  assert.equal((await admin({action:'operations'})).policy.ai,true);
  assert.equal((await admin(policy)).policy.ai,false);
  assert.ok((await admin(policy)).conflict);
  const ask={action:'mentor',kind:'chat',text:'practice',provider:'jarvislabs',consent:true};
  await call('/','2',ask,503);
  await admin({...policy,revision:2,enabled:true});
  const result=await call('/','2',ask);
  assert.equal(result.freeChat,true);
  assert.equal(result.remaining,960);
  const reset={action:'resetTokens',id:user,scope:'both'};
  await call('/staff','2',reset,403);
  assert.equal((await admin(reset)).reset,'both');
  assert.equal((await call('/','2',{...ask,kind:'view'})).remaining,1000);
  const quality={action:'callQuality',joined:true,sampled:true,joinMs:920,seconds:300,loss:1,delay:37,rejoins:0};
  await call('/','2',quality);
  await call('/','2',quality,429);
  const snapshot=await admin({action:'operations'});
  assert.equal(snapshot.calls.attempts,1);
  assert.equal(snapshot.usage.free_tokens,40);
  assert.equal(snapshot.usage.inputs,75);
  assert.equal(snapshot.usage.resets,1);
  await client.query("insert into subscriptions values(md5('2')::uuid,now()+interval '30 days')");
  console.log('PASS loopback staff authorization, simulated MFA, policy pause, mocked AI usage, reset, RTC report and admin snapshot');
 }finally{await client.end();}
}
check().catch(e=>{console.error(e.message);process.exitCode=1;});
