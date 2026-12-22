process.env.NODE_ENV='test'
process.env.DEMO='1'
process.env.DB_FILE=':memory:'
const {test,before,after}=require('node:test')
const assert=require('node:assert/strict')
const server=require('./server')
let base
before(async()=>{await new Promise(r=>server.listen(0,'127.0.0.1',r));base='http://127.0.0.1:'+server.address().port+'/api/'})
after(()=>server.close())
const post=(name,body={},uid='learner',headers={})=>fetch(base+name,{method:'POST',body:JSON.stringify(body),headers:{Authorization:'Bearer '+uid,...headers}})
test('room membership',async()=>{
const body={kind:'exchange',id:'practice'}
for(const [u,s] of [['',401],['coach',403],['learner',200],['peer',200]])assert.equal((await post('video',body,u)).status,s)
})
test('capture signature, replay, entitlement isolation',async()=>{
const {randomUUID,createHmac}=require('node:crypto')
process.env.RAZORPAY_WEBHOOK_SECRET=randomUUID()
const {can}=require('./payments')
assert.equal(can('learner','premium'),false)
const {id,amount}=await (await post('checkout',{item:'premium'})).json()
const event={event:'payment.captured',payload:{payment:{entity:{order_id:id,id:'receipt',amount,status:'captured',currency:'INR'}}}}
assert.equal((await post('webhook',event)).status,401)
const send=()=>post('webhook',event,'',{'x-razorpay-signature':createHmac('sha256',process.env.RAZORPAY_WEBHOOK_SECRET).update(JSON.stringify(event)).digest('hex')})
assert.equal((await (await send()).json()).ok,true)
assert.equal((await (await send()).json()).duplicate,true)
assert(can('learner','premium'));assert(!can('peer','premium'));assert(!can('learner','ticket'))
})
test('profile, schema, check-in and paywall',async()=>{
const {modes,valid}=require('./llm')
assert(!valid({weeks:[]}))
assert.equal((await post('path',{},'peer')).status,403)
const body={goal:'DevOps',level:'guided',rank:modes,hours:4}
const result=await (await post('path',body)).json()
assert(valid(result.result))
assert.deepEqual(await (await post('path',body)).json(),result)
assert.notDeepEqual(await (await post('path',{...body,feedback:'More Linux'})).json(),result)
})
test('tickets, audience roles and mentor capacity',async()=>{
require('./seed')
for(const kind of ['workshop','mentor']){
const item='demo-'+kind,body={kind:kind==='mentor'?'mentor':'event',id:item}
assert.equal((await post('video',body)).status,403)
const {id}=await (await post('checkout',{item})).json()
assert.equal((await post('simulate',{id})).status,200)
assert.equal((await (await post('video',body)).json()).host,kind==='mentor')
assert.equal((await (await post('video',body,'coach')).json()).host,true)
if(kind==='mentor')assert.equal((await post('checkout',{item},'peer')).status,409)
}
})
test('admin and support boundaries',async()=>{
assert.equal((await post('admin')).status,403)
assert.equal((await post('support',{message:'Help'},'peer')).status,403)
assert.equal((await post('support',{message:'Help'})).status,200)
const result=await (await post('admin',{op:'save',id:'plan-year',title:'Annual',days:365,amount:99000},'admin')).json()
assert.equal(result.queue.length,1)
assert.equal((await post('admin',{op:'delete',id:'plan-year'},'admin')).status,200)
})
test('production refuses demo and invalid credentials',()=>{
const {spawnSync}=require('node:child_process')
const proc=spawnSync(process.execPath,['-e',"require('./db')"],{env:{...process.env,NODE_ENV:'production'},encoding:'utf8'})
assert.match(proc.stderr,/Demo disabled/)
})
test('expired free room, rate limit and paid upgrade',async()=>{
const {run}=require('./db')
run("UPDATE rooms SET start=0 WHERE id='exchange:practice'")
const body={id:'practice',kind:'exchange'}
assert.equal((await post('video',body,'peer')).status,410)
run("INSERT INTO entitlements VALUES('peer','premium',?)",Date.now()+100000)
assert.equal((await (await post('video',body,'peer')).json()).quality,'720p')
for(let i=0;i<12;i++)await post('video',body,'peer')
assert.equal((await post('video',body,'peer')).status,429)
})
test('shared 15 minutes, overlapping refresh, India midnight reset',()=>{
 const {lease,quota}=require('./study')
 const t=86400
 lease('daily','pair',t)
 lease('daily','pair',t+15)
 assert.equal(quota('daily',t+45).remaining,855)
 assert.throws(()=>lease('daily','group',t+16),{status:409})
 for(let i=45;i<900;i+=30)lease('daily','group',t+i)
 assert.throws(()=>lease('daily','pair',t+900),{status:410})
 assert.equal(quota('daily',172800-19800).remaining,900)
})
test('network requires an active plan',async()=>{
 const body={topic:'Projects',message:'Review my portfolio'}
 assert.equal((await post('network',body,'admin')).status,403)
 assert.equal((await (await post('network',body)).json())[0].body,body.message)
})
