import assert from "node:assert/strict";
import {observe,service} from "../functions/_shared/operations.ts";
Deno.test("operations uses bounded labels and excludes prompts, credentials and response data",async()=>{
 assert.equal(service("mentor","chat"),"AI generation");
 assert.equal(service("mentor","view"),"Learning");
 assert.equal(service("secret","secret"),"Learning");
 const env=globalThis as any;
 const original=env.EdgeRuntime;
 const originalFetch=globalThis.fetch;
 let pending:Promise<unknown>|undefined;
 let metric:any;
 try{
 env.EdgeRuntime={waitUntil:(p:Promise<unknown>)=>pending=p};
 globalThis.fetch=async(_,options)=>{
 metric=JSON.parse(String(options?.body)).metric;
 return Response.json({});
 };
 const response=await observe("AI generation",performance.now(),async sample=>{
 sample.input=50;sample.output=34;
 return new Response("confidential",{status:200});
 });
 await pending;
 assert.equal(await response.text(),"confidential");
 assert.deepEqual(metric,{service:"AI generation",ms:metric.ms,status:200,input:50,output:34});
 globalThis.fetch=async()=>{throw Error("unreachable")};
 const ok=await observe("Learning",performance.now(),async()=>Response.json({ok:true}));
 await pending;
 assert.equal(ok.status,200);
 }finally{env.EdgeRuntime=original;globalThis.fetch=originalFetch}
});
Deno.test('a burst retains totals and isolates error responses',async()=>{
 const env=globalThis as any;
 const original=env.EdgeRuntime,old=globalThis.fetch;
 const pending:Promise<unknown>[]=[];
 const writes:any[]=[];
 try{
  env.EdgeRuntime={waitUntil:(p:Promise<unknown>)=>pending.push(p)};
  globalThis.fetch=async(_,opts)=>{writes.push(JSON.parse(String(opts?.body)).metric);return Response.json({});};
  await Promise.all(Array.from({length:205},(_,i)=>observe("Learning",performance.now(),async(s)=>{s.input=2;return new Response(null,{status:i===204?502:200});})));
  await Promise.all(pending);
  assert.equal(writes.reduce((sum,m)=>sum+(m.count??1),0),205);
  assert.equal(writes.reduce((sum,m)=>sum+m.input,0),410);
  assert.equal(writes.filter(m=>m.status===502).length,1);
  assert.ok(writes.every(m=>(m.count??1)<=100));
  assert.ok(writes.length<10);
 }finally{globalThis.fetch=old;env.EdgeRuntime=original;}
});
