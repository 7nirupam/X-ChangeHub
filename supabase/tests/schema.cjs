// Isolated PGlite only. Never seed the hosted project.
const {PGlite}=require('@electric-sql/pglite');
const fs=require('node:fs'),assert=require('node:assert/strict');
(async()=>{
const db=new PGlite();
const exec=sql=>db.exec(sql);
const scalar=async sql=>Object.values((await db.query(sql)).rows[0])[0];
await exec(`create role anon;create role authenticated;create role service_role bypassrls;
 create schema auth;create table auth.users(id uuid primary key,email text);
 create function auth.uid() returns uuid language sql as $$select current_setting('test.uid')::uuid$$;
 grant usage on schema auth to authenticated;`);
for(const f of fs.readdirSync(__dirname+'/../migrations').sort())
 {
 const sql=fs.readFileSync(__dirname+'/../migrations/'+f,'utf8');
 // PGlite has no background scheduler. Execute the cleanup body directly.
 if(f==='20261217160100_clip_expiry.sql'){
   const job=sql.split('$job$');
   assert.equal(job.length,3);
   await exec(job[1]);
 }else await exec(sql);
 }
assert.equal(await scalar("select amount_paise from plans where id='premium' and days=30"),29900);
const [a,b,c,x,y]=[1,2,3,4,5].map(i=>'00000000-0000-4000-8000-00000000000'+i);
await exec(`insert into auth.users values ('${a}'),('${b}'),('${c}');
set role service_role;
insert into profiles(id,display_name) select unnest(array['${a}','${b}','${c}']::uuid[]),'Test';
insert into skill_exchanges(id,requester_id,teacher_id,skill,status)
 values ('${x}','${a}','${b}','SQL','accepted'),('${y}','${a}','${b}','Dart','pending');
insert into chats values ('${x}');
insert into chat_members values ('${x}','${a}');
insert into messages(chat_id,sender_id,body) values ('${x}','${a}','hello');
insert into subscriptions values ('${b}',now()+interval '1 day');`);
await require('./group_events.cjs')(db,a,b,c,x,y);
await require('./mission_progress.cjs')(db,b,c);
const grant=(user,id=x)=>scalar(`select reserve_video('${user}','exchange','${id}')`);
assert.equal((await grant(c)).status,403);
assert.equal((await grant(a,y)).status,403);
const first=await grant(a);
assert.equal(first.remaining,900);
assert.equal((await grant(a)).status,429);
assert.equal((await grant(b)).remaining,null);
await exec(`update study_time set used=900,last_request=0,reserved_until=0 where user_id='${a}'`);
assert.equal((await grant(a)).status,410);
await exec(`reset role;set role authenticated;set test.uid='${a}'`);
for(const [table,n] of Object.entries({profiles:1,subscriptions:0,messages:1,skill_exchanges:2,study_time:1}))
 assert.equal(await scalar('select count(*)::int from '+table),n);
for(const sql of ['update study_time set used=0','delete from subscriptions','select * from staff_roles','select * from listing_content','select * from payments'])
 await assert.rejects(exec(sql),/permission denied/);
await assert.rejects(grant(a),/permission denied/);
await exec(`set test.uid='${c}'`);
for(const t of ['messages','skill_exchanges','study_time'])assert.equal(await scalar('select count(*)::int from '+t),0);
await exec('reset role;set role anon');
await assert.rejects(exec('select * from profiles'),/permission denied/);
await db.close();console.log('PASS schema, isolation, quotas and permissions');
})().catch(e=>{console.error(e.message,e.detail,e.position);process.exitCode=1});
