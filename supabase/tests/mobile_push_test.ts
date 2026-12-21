import {handler,parseDraft,send} from "../functions/mobile-push/index.ts";
import assert from "node:assert/strict";
Deno.test('push rejects unauthorized, ambiguous and large audiences',async()=>{
 const draft={all:true,title:"Hello",body:"Workshop",id:"a".repeat(32),emails:[]};
 assert.equal((await handler(new Request("https://example.invalid",{method:"POST",body:JSON.stringify(draft)}))).status,401);
 assert.equal(parseDraft(draft)?.audience,"all");
 const emails=["Test@example.org","test@example.org"];
 assert.equal(parseDraft({...draft,emails}),undefined);
 assert.equal(parseDraft({...draft,all:false}),undefined);
 assert.equal(parseDraft({...draft,body:"x".repeat(301)}),undefined);
 assert.deepEqual(parseDraft({...draft,all:false,emails})?.emails,['test@example.org']);
});
Deno.test('FCM response classification and account-specific payload',async()=>{
 const saved=globalThis.fetch;
 try{
 for(const [code,expected] of [[200,'accepted'],[404,'expired'],[400,'failed'],[429,'retry'],[503,'retry']] as const){
 globalThis.fetch=async (_url,init)=>{
 const payload=JSON.parse(String(init?.body));
 assert.equal(payload.message.data.uid,'u');
 assert.equal(payload.validate_only,true);
 return Response.json(code===200?{name:'test'}:{error:{details:code===404?[{errorCode:'UNREGISTERED'}]:[]}}, {status:code});
 };
 assert.equal(await send({uid:'u',token:'mock',id:1},{event:'test'},'mock',true),expected);
 }
 }finally{globalThis.fetch=saved;}
});
