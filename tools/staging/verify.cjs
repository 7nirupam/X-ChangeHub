const {Client}=require('pg');
const assert=require('node:assert/strict');
async function main(){
 const client=new Client({host:__dirname,user:'postgres',database:'postgres'});
 await client.connect();
 try{
  const stats=await fetch('http://127.0.0.1:18942/drain',{signal:AbortSignal.timeout(15000)});
  assert.equal((await stats.json()).pending,0);
  const {rows:[row]}=await client.query("select sum(requests)::int as n,sum(errors)::int as errors from ops_minute where service='Support'");
  const expected=Number(require('node:fs').readFileSync('expected','utf8'));
  assert.equal(row.n,expected);
  assert.equal(row.errors,0);
  console.log('PASS HTTP and recorded request counts agree',expected);
 }finally{await client.end();}
}
main().catch(e=>{console.error(e.message);process.exitCode=1;});
