const {test}=require("node:test");
const assert=require("node:assert/strict");
Object.assign(process.env,{NODE_ENV:"test",DEMO:"1",DB_FILE:":memory:",RAZORPAY_MODE:"test"});
const {run,one}=require("./db");
const {routes,can,paymentMode}=require("./payments");
const {catalog,paidRoom}=require("./catalog");
const {mySupport}=require("./admin");
const checkout=(uid,item)=>routes.checkout({uid,body:{item}});
const capture=(uid,id)=>routes.simulate({uid,body:{id}});
const status=(uid,id)=>routes.paymentStatus({uid,body:{id}}).state;
function slot(id){
run("INSERT INTO listings VALUES(?,?,?,?,?,?,?,?,?)",id,"mentor","Mentoring","Review","teacher",1,1000,"",JSON.stringify([new Date(Date.now()+86400000).toISOString()]));
}
test("test mode cannot accept live configuration",()=>{
 process.env.RAZORPAY_MODE="live";
 try{assert.throws(paymentMode,{status:503})}finally{process.env.RAZORPAY_MODE="test"}
});
test("repeated checkout keeps the original reservation and remains private",async()=>{
 slot("s1");
 const p=await checkout("a","s1");
 assert.equal((await checkout("a","s1")).id,p.id);
 assert.equal(catalog({uid:"a"})[0].reserved,true);
 assert.equal(catalog({uid:"b"})[0].seats,0);
 await assert.rejects(checkout("b","s1"),{status:409});
 assert.throws(()=>status("b",p.id),{status:404});
 assert.equal(status("a",p.id),"pending");
 capture("a",p.id); assert.equal(status("a",p.id),"confirmed");
 assert.deepEqual(capture("a",p.id),{duplicate:true});
 assert.equal(routes.purchases({uid:"b"}).length,0);
});
test("late capture cannot displace a newer booking and creates only one review",async()=>{
 slot("s2");
 const old=await checkout("old","s2");
 run("UPDATE payments SET created=0 WHERE id=?",old.id);
 const next=await checkout("next","s2");
 assert.deepEqual(capture("old",old.id),{review:true});
 capture("old",old.id);
 capture("next",next.id);
 assert.equal(status("old",old.id),"review");assert(!can("old","s2"));
 assert.equal(mySupport({uid:"old"}).length,1);
 assert.equal(mySupport({uid:"next"}).length,0);
 assert.equal(one("SELECT count(*) n FROM bookings WHERE item='s2'").n,1);
 assert.equal(paidRoom("next","mentor","s2").host,false);
});
test("a previous subscription is not proof of confirmation for a renewal",async()=>{
 const first=await checkout("subscriber","premium");capture("subscriber",first.id);
 const before=one("SELECT expires FROM subscriptions WHERE uid='subscriber'").expires;
 const second=await checkout("subscriber","premium");
 assert.equal(status("subscriber",second.id),"pending");assert(can("subscriber","premium"));
 capture("subscriber",second.id); capture("subscriber",second.id);
 assert.equal(one("SELECT expires FROM subscriptions WHERE uid='subscriber'").expires,before+30*86400000);
});
test("deployment checks reject mixing test billing with the live Firebase project",()=>{
 const {issues}=require("./preflight");
 const errors=issues({FIREBASE_PROJECT_ID:"xchangehub-f61be",RAZORPAY_MODE:"test",STUDIO_ORIGIN:"http://localhost",DEMO:"1"});
 assert(errors.some(x=>x.includes("staging Firebase")));
 assert(errors.some(x=>x.includes("HTTPS")));
 assert(errors.some(x=>x.includes("DEMO=0")));
 assert(issues({FIREBASE_PROJECT_ID:"stage",RAZORPAY_MODE:"live"}).some(x=>x.includes("live billing")));
});
