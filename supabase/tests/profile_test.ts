import {valid,handler} from '../functions/my-profile/index.ts'
Deno.test('only permits editable fields',()=>{
 for(const p of [{id:'fake'},{firebase_uid:'fake'},{premium:true},{teaches:[42]},{display_name:''},{role:'admin'},{discoverable:true}])if(valid(p))throw Error('bad field accepted')
 if(!valid({display_name:'Tester',teaches:['SQL'],learns:[],bio:null}))throw Error('profile rejected')
})
Deno.test('requires a verified identity',async()=>{
 for(const token of ['','Bearer fake.jwt.signature']){
 const r=await handler(new Request('https://example.invalid',{method:'POST',headers:{authorization:token},body:'{}'}))
 if(r.status!==401)throw Error('bad authentication')
 }
})
