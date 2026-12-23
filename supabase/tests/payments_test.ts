import assert from "node:assert/strict";
import {createHmac} from "node:crypto";

Deno.test("checkout checks signatures, ownership and capture before recovery", async () => {
 const env={XCH_FIREBASE_PROJECT:"demo-xchangehub",RAZORPAY_MODE:"test",RAZORPAY_KEY_ID:"rzp_test_fixture",RAZORPAY_KEY_SECRET:"fixture",RAZORPAY_WEBHOOK_SECRET:"webhook",SUPABASE_URL:"https://local.invalid",SUPABASE_SERVICE_ROLE_KEY:"stub"};
 const old=globalThis.fetch, previous=new Map<string,string|undefined>();
 for(const [k,v] of Object.entries(env)){previous.set(k,Deno.env.get(k));Deno.env.set(k,v);}
 const id=crypto.randomUUID();
 const user=crypto.randomUUID();
 let finishes=0;
 const tx={id:"pay_A",status:"captured",order_id:"order_A",currency:"INR",amount:29900,amount_refunded:0,captured:true};
 try{
 globalThis.fetch=(input,init)=>{
 const path=String(input), data=JSON.parse(String(init?.body??"{}"));
 const respond=(body:unknown)=>Promise.resolve(Response.json(body));
 if(path.endsWith("/start_purchase")){assert.equal(data.actor,user);assert.equal(data.allow_test,true);return respond({state:"create",id,amount:29900});}
 if(path.endsWith("/orders"))return respond({...data,id:"order_A"});
 if(path.includes("/payments?id=")){
 if(!path.includes("user_id=eq."+user))return respond([]);
 return respond([{id,provider_order:"order_A",state:"pending",user_id:user,amount_paise:29900}]);
 }
 if(path.endsWith("/payments/pay_A"))return respond(tx);
 if(path.endsWith("/orders/order_A/payments"))return respond({items:[tx]});
 if(path.endsWith("/finish_purchase")){assert.equal(data.capture,"pay_A");finishes++;return respond({state:"captured"});}
 throw Error("Unexpected endpoint");
 };
 const {purchase}=await import("../functions/_shared/payments.ts");
 for(const quoted of [0,1,49900]){
  const stale=await purchase(user,{action:"checkout",product:"premium",plan:true,quoted});
  assert.equal((await stale.json()).state,"unavailable");
 }
 const order=await (await purchase(user,{action:"checkout",product:"premium",plan:true,quoted:29900})).json();
 assert.equal(order.order,"order_A");
 const verify={id,action:"verifyPayment",payment:tx.id,signature:"0".repeat(64)};
 assert.equal((await purchase(user,verify)).status,400);
 assert.equal((await purchase(crypto.randomUUID(),verify)).status,404);
 verify.signature=createHmac("sha256","fixture").update("order_A|pay_A").digest("hex");
 for(const change of [{amount:1},{currency:"USD"},{amount_refunded:1},{captured:false},{order_id:"order_B"}]){
 const backup={...tx};
 Object.assign(tx,change);
 assert.equal((await (await purchase(user,verify)).json()).state,"pending");
 Object.assign(tx,backup);
 }
 assert.equal(finishes,0);
 assert.equal((await (await purchase(user,verify)).json()).state,"captured");
 assert.equal((await (await purchase(user,{id,action:"syncPayment"})).json()).state,"captured");
 assert.equal(finishes,2);
 }finally{
 globalThis.fetch=old;
 for(const [k,v] of previous){if(v===undefined)Deno.env.delete(k);else Deno.env.set(k,v);}
 }
});
