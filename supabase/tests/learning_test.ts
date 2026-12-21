import {roomKey,handler} from '../functions/learning/index.ts'
Deno.test('only current peers in an accepted room can get matching channels',()=>{
 const f={requesterId:{stringValue:'a'},teacherId:{stringValue:'b'},status:{stringValue:'accepted'}}
 const key=(u:string)=>roomKey('exchange','id',f,u)
 if(!key('a')||key('a')!==key('b')||key('c'))throw Error('membership')
 const original=key('a')
 f.teacherId.stringValue='c'
 if(key('a')===original||key('b'))throw Error('stale membership')
 f.status.stringValue='pending'
 if(key('a'))throw Error('pending')
})
Deno.test('rejects anonymous sessions',async()=>{
 if((await handler(new Request('https://example.invalid',{method:'POST'}))).status!==401)throw Error('missing auth')
})
