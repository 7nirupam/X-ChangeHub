const {test}=require("node:test");
const assert=require("node:assert/strict");
Object.assign(process.env,{NODE_ENV:"test",DEMO:"0",DB_FILE:":memory:"});
const server=require("./server");
const auth=require("firebase-admin/auth").getAuth();
test("Firebase boundary: single-use handoff, revocation and disabled mock checkout",async t=>{
 const user={uid:"fixture",tokensValidAfterTime:new Date(0).toISOString()};
 t.mock.method(auth,"verifyIdToken",async token=>{
 if(token!=="fixture")throw Error("invalid");
 return {uid:user.uid,auth_time:100};
 });
 t.mock.method(auth,"getUser",async()=>user);
 await new Promise(resolve=>server.listen(0,"127.0.0.1",resolve));
 t.after(()=>server.close());
 const base="http://127.0.0.1:"+server.address().port;
 const post=(route,token)=>fetch(base+"/api/"+route,{method:"POST",headers:{Authorization:"Bearer "+token},body:"{}"});
 assert.equal((await post("handoff","invalid")).status,401);
 const {ticket}=await (await post("handoff","fixture")).json();
 assert.ok(ticket);
 const {session}=await (await post("redeem",ticket)).json();
 assert.ok(session);
 assert.equal((await post("redeem",ticket)).status,401);
 assert.equal((await (await post("account",session)).json()).uid,user.uid);
 assert.equal((await post("simulate",session)).status,403);
 user.disabled=true;
 assert.equal((await post("account",session)).status,401);
 user.disabled=false;
 user.tokensValidAfterTime=new Date(101000).toISOString();
 assert.equal((await post("account",session)).status,401);
 const sdk=await fetch(base+"/studio/sdk.js");
 assert.equal(sdk.status,200);
 assert.match(sdk.headers.get("content-type"),/javascript/);
 await sdk.body.cancel();
});
test("paid rooms enforce the session window and exclude offline meetups",()=>{
 const {run}=require("./db");
 const {paidRoom}=require("./catalog");
 const now=Date.now();
 for(const [id,offset,venue] of [["later",3600000,""],["ended",-86400000,""],["offline",0,"Hall"],["open",0,""]]){
 run("INSERT INTO listings VALUES(?,?,?,?,?,?,?,?,?)",id,"workshop","Class","Lab","host",4,2000,venue,JSON.stringify([new Date(now+offset).toISOString()]));
 if(id==="open")assert.equal(paidRoom("host","event",id).host,true);
 else assert.throws(()=>paidRoom("host","event",id),{status:venue?403:410});
 }
});

test("roadmap generation guards against concurrent charges, bad data and revoked access",async t=>{
 const {run,one}=require("./db");const {path,modes,demo}=require("./llm");
 const uid="guard",body={goal:"Cloud",level:"guided",hours:5,rank:modes};
 run("INSERT INTO entitlements VALUES(?,?,?)",uid,"premium",Date.now()+30000);
 process.env.GEMINI_API_KEY="fixture";
 const reply=Promise.withResolvers();
 t.mock.method(globalThis,"fetch",async()=>reply.promise);
 const pending=path({uid,body});
 await assert.rejects(path({uid,body}),{status:429});
 run("UPDATE entitlements SET expires=0 WHERE uid=?",uid);
 reply.resolve(Response.json({candidates:[{content:{parts:[{text:JSON.stringify(demo(body,""))}]}}]}));
 await assert.rejects(pending,{status:403});
 assert.equal(one("SELECT 1 FROM paths WHERE uid=?",uid),undefined);
});
