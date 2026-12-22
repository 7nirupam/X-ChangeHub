const {Client}=require('pg');
const assert=require('node:assert/strict');
(async()=>{
 const connection=new Client({host:__dirname,database:'postgres',user:'postgres'});
 await connection.connect();
 try{
 const check=await connection.query("select (select count(*) from profiles)::int as users,(select count(*) from identity_map)::int as links,has_function_privilege('authenticated','ops_control(text,text,boolean,jsonb)','execute') as unsafe");
 assert.deepEqual(check.rows[0],{users:10000,links:10000,unsafe:false});
 console.log('PASS cold restore, 10,000 profiles, identity links, restricted controls');
 }finally{await connection.end();}
})().catch(e=>{console.error(e.message);process.exitCode=1});
