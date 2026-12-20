const test = require("node:test");
const assert = require("node:assert/strict");
const {randomBytes}=require("node:crypto");
const {handler,signer}=require("../handler");
const {allocate,exchangeRoom,reserve}=require("../access");
const cert=randomBytes(16).toString("hex");
const sign=signer(randomBytes(16).toString("hex"),cert);
function fixture(){
  const docs=new Map([["skill_exchanges/x",{requesterId:"a",teacherId:"b",status:"accepted"}]]);
  const db={collection:name=>({doc:id=>name+"/"+id}),runTransaction:async fn=>fn({
    get:async ref=>({data:()=>docs.get(ref)}),
    set:(ref,value)=>docs.set(ref,{...docs.get(ref),...value})
  })};
  const app=handler({db,verify:async uid=>{if(uid==="revoked")throw Error();return {uid}},sign:()=>sign});
  const post=async(uid,body={id:"x"},method="POST")=>{
    const res={set(){},status(n){this.code=n;return this},json(data){return [this.code,data]}};
    return app({method,body,get:()=>uid?"Bearer "+uid:null},res);
  };
  return {post,docs,db};
}
test("RTC tokens for two authenticated peers share a channel, never a UID or token",async()=>{
  const {post}=fixture();
  const [a,b]=await Promise.all([post("a"),post("b")]);
  for(const [status,d] of [a,b]){
    assert.equal(status,200);assert.match(d.token,/^007/);assert.equal(d.remaining,900);
    assert.ok(!JSON.stringify(d).includes(cert));assert.equal(d.quality,"480p");
  }
  assert.equal(a[1].channel,b[1].channel);assert.notEqual(a[1].rtcUid,b[1].rtcUid);assert.notEqual(a[1].token,b[1].token);
  assert.equal((await post("a"))[0],429);
});
test("only active exchange participants can join or renew",async()=>{
  const {post,docs}=fixture();
  for (const [uid,status] of [["",401],["revoked",401],["other",403]]) assert.equal((await post(uid))[0],status);
  for (const body of [{id:"x",premium:true},{id:"x",uid:"a"},{id:"../x"},{}])assert.equal((await post("a",body))[0],400);
  assert.equal((await post("a",{},"GET"))[0],405);
  const e=docs.get("skill_exchanges/x");
  const old=exchangeRoom("a","x",e);
  e.teacherId="c";assert.notEqual(old,exchangeRoom("a","x",e));
  for (const s of ["pending","rejected","cancelled","completed"]){e.status=s;assert.equal((await post("a"))[0],403)}
  assert.equal(docs.size,1);e.status="inProgress";assert.equal((await post("a"))[0],200);
});
test("overlap, daily limit, IST rollover and server premium expiry",()=>{
  const start=86400-19800;
  let row=allocate(null,start,"x").update;
  assert.throws(()=>allocate(row,start+5,"y"),{status:409});
  row=allocate(row,start+52,"x").update;assert.equal(row.used,112);
  for(let t=112;t<900;t+=60)row=allocate(row,start+t,"x").update;
  assert.equal(row.used,900);assert.throws(()=>allocate(row,start+900,"x"),{status:410});
  assert.equal(allocate(row,start+86400,"x").grant.remaining,900);
  assert.equal(allocate(null,start-5,"x").grant.ttl,5);
  row.premiumUntil=(start+999)*1000;
  assert.equal(allocate(row,start+900,"x").grant.remaining,null);
  assert.throws(()=>allocate(row,start+1000,"x"),{status:410});
});
test("batch membership and exchange access share the same allowance",async()=>{
  const {db,docs}=fixture();
  docs.set("batches/b",{status:"ongoing",tutorId:"t",enrolledStudentIds:["a"]});
  await assert.rejects(reserve(db,"b","batch","b",sign),{status:403});
  await reserve(db,"a","batch","b",sign);
  await assert.rejects(reserve(db,"a","exchange","x",sign),{status:429});
});
test("the exported Firebase endpoint rejects anonymous requests before touching storage", async () => {
  const {createServer}=require("node:http");
  const {exchangeVideo}=require("../index");
  const server=createServer((req,res)=>{
    req.get=name=>req.headers[name.toLowerCase()];
    res.set=(key,v)=>res.setHeader(key,v);
    res.status=code=>{res.statusCode=code;return res};
    res.json=data=>res.end(JSON.stringify(data));
    exchangeVideo(req,res);
  });
  await new Promise(resolve=>server.listen(0,"127.0.0.1",resolve));
  try {
    const response=await fetch("http://127.0.0.1:"+server.address().port,{method:"POST"});
    assert.equal(response.status,401);
    assert.equal(response.headers.get("cache-control"),"no-store");
    assert.deepEqual(await response.json(),{error:"Video unavailable"});
  } finally {server.close();}
});
