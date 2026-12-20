import {handler} from '../functions/staff/index.ts'
Deno.test('client cannot claim membership or verification',async()=>{
const r=await handler(new Request('https://example.invalid',{method:'POST',body:JSON.stringify({action:'grant',role:'admin',p_verified:true,email_verified:true})}))
if(r.status!==401)throw Error('authentication bypass')
})
