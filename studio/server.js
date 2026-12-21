const {createServer}=require('node:http')
const {readFile}=require('node:fs/promises')
const path=require('node:path')
const {mock,env,run,one,check}=require('./db')
const token=require('./video')
if(!mock)require('firebase-admin/app').initializeApp()
const routes={video:({uid,body})=>token(uid,body,routes.paidRoom)}
// Keep the local SQLite demo isolated from hosted payments and user data.
if(mock){
 const {routes:payments}=require('./payments')
 const {catalog,paidRoom}=require('./catalog')
 Object.assign(routes,payments,require('./admin'),{
  catalog,paidRoom,path:require('./llm').path,network:require('./study').network
 })
}
async function api(req,name){
 const chunks=[]
 let length=0
 for await(const c of req){check((length+=c.length)<65536,413);chunks.push(c)}
 const raw=Buffer.concat(chunks)
 if(name==='webhook'&&routes.webhook)return routes.webhook(raw,req.headers['x-razorpay-signature'])
 const bearer=req.headers.authorization?.split(' ')[1]
 check(bearer,401)
 let uid,email
 if(mock){check(['learner','peer','coach','admin'].includes(bearer),401);uid=bearer}
 else{
 const user=await require('firebase-admin/auth').getAuth().verifyIdToken(bearer,true).catch(()=>null)
 check(user,401);uid=user.uid;email=user.email_verified?user.email:null
 }
 run('INSERT OR IGNORE INTO members(uid) VALUES(?)',uid)
 const role=one('SELECT role FROM members WHERE uid=?',uid).role
 check(Object.hasOwn(routes,name)&&name!=='paidRoom',404)
 let body
 try{body=JSON.parse(raw)}catch{check(false)}
 check(body&&typeof body==='object'&&!Array.isArray(body))
 return routes[name]({uid,email,role,body})
}
async function serve(req,res){
 res.setHeader('Referrer-Policy','no-referrer')
 res.setHeader('Cache-Control','no-store')
 res.setHeader('X-Content-Type-Options','nosniff')
 try{
 const url=new URL(req.url,'http://localhost').pathname
 if(url==='/studio/mode'){
 res.setHeader('Content-Type','application/json')
 return res.end(JSON.stringify({demo:mock}))
 }
 if(url==='/health'||url.startsWith('/api/')){
 res.setHeader('Content-Type','application/json')
 if(url==='/health')return res.end('{"ok":true}')
 check(req.method==='POST',405)
 return res.end(JSON.stringify(await api(req,url.slice(5))))
 }
 const root=path.resolve(__dirname,url.startsWith('/studio/')?'public':'../build/web')
 const file=path.resolve(root,'.'+url.replace(/^\/studio\//,'/')+(url.endsWith('/')?'index.html':''))
 check(file.startsWith(root+'/'),404)
 const data=await readFile(url==='/studio/sdk.js'&&!mock?require.resolve('agora-rtc-sdk-ng'):file).catch(()=>null)
 check(data,404)
 res.setHeader('Content-Type',({js:'text/javascript',html:'text/html',css:'text/css',json:'application/json',wasm:'application/wasm',png:'image/png',svg:'image/svg+xml',mjs:'text/javascript'})[file.split('.').pop()]||'application/octet-stream')
 res.end(data)
 }catch(e){res.writeHead(e.status||500);res.end(JSON.stringify({error:e.status||500}))}
}
const server=createServer(serve)
if(require.main===module)server.listen(Number(env.PORT||8080),mock?'127.0.0.1':'0.0.0.0')
module.exports=server
