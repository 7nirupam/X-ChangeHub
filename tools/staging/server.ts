import {handler} from './learning/index.ts';
// Exercise background metrics with real SQL while keeping staging loopback-only.
const writes=new Set<Promise<unknown>>();
Object.assign(globalThis,{EdgeRuntime:{waitUntil(p:Promise<unknown>){
 writes.add(p);
 p.finally(()=>writes.delete(p));
}}});
Deno.serve({hostname:'127.0.0.1',port:18942,onListen(){Deno.writeTextFileSync('ready','ok')}},async req=>{
 if(new URL(req.url).pathname==='/drain'){
   await Promise.all(writes);
   return Response.json({pending:writes.size});
 }
 return handler(req);
})
