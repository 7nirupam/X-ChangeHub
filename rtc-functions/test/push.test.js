const test = require("node:test");
const assert = require("node:assert/strict");
const {parse,authorize,dispatch,deviceId} = require("../push");
const draft = {id:"a".repeat(32),title:"New class",body:"Tomorrow",emails:["a@example.org"],all:false};
test("audience must be explicit, bounded and unambiguous",()=>{
  assert.ok(parse(draft));
  assert.ok(parse({...draft,all:true,emails:[]}));
  for(const patch of [{all:true},{emails:[]},{all:1},{emails:["no"]},{title:" "},{body:"a".repeat(301)},{emails:Array(26).fill("a@b.co")},{id:"../"}])
    assert.equal(parse({...draft,...patch}),undefined);
});
test("only verified staff with completed access checks can queue",async()=>{
  const auth={verifyIdToken:async(t,revoked)=>({email_verified:revoked&&t==="ok",uid:"staff"})};
  for(const access of ["mfa","member","suspended",undefined])
    assert.equal(await authorize("ok",auth,async()=>({access})),undefined);
  assert.equal(await authorize("bad",auth,async()=>({access:"admin"})),undefined);
  assert.equal(await authorize("ok",auth,async()=>({access:"admin"})),"staff");
});
test("targets, multiple devices, stale registration cleanup, broadcast",async()=>{
 const deleted=[];
 const docs=["a","a","b"].map((uid,i)=>{
 const token="test"+i;
 return {id:deviceId(uid,token),data:()=>({uid,token}),ref:{delete:async()=>deleted.push(i)}};
 });
 let sent;
 const mock={sendEach:async list=>{
 sent=list;
 return {responses:[{success:true},{error:{code:"messaging/registration-token-not-registered"}}],successCount:list.length-1,failureCount:1};
 }};
 await dispatch(docs,{...draft,users:["a"]},"id",mock);
 assert.deepEqual(sent.map(x=>x.data.uid),["a","a"]);
 assert.deepEqual(deleted,[1]);
 await dispatch(docs,{...draft,all:true},"id",mock);
 assert.equal(sent.length,3);
 assert.equal(sent[2].data.event,"id");
});
