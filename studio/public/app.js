const main=document.querySelector('main'),notice=document.querySelector('#notice')
const params=new URLSearchParams(location.search)
let auth=location.hash.slice(1)
history.replaceState(null,'','/studio/')
let room
async function api(name,body={}){
 const r=await fetch('/api/'+name,{method:'POST',headers:{Authorization:'Bearer '+auth,'Content-Type':'application/json'},body:JSON.stringify(body)})
 if(!r.ok)throw Error(({401:'Sign in again from X-ChangeHub.',403:'Access restricted.',409:'No seats available.',410:'Session ended.',429:'Please wait and retry.'})[r.status]||'Request failed. Check details and retry.')
 return r.json()
}
function script(src){return new Promise((resolve,reject)=>{const s=document.createElement('script');s.src=src;s.onload=resolve;s.onerror=()=>reject(Error('SDK unavailable'));document.head.append(s)})}
async function attempt(fn){notice.textContent='';try{await fn()}catch(e){notice.textContent=e.message}}
async function join(kind,id){room=new VideoRoom();try{await room.join(kind,id)}catch(e){await room.leave();throw e}}

document.querySelector('#home').onclick=()=>attempt(home)
window.addEventListener('pagehide',()=>room?.leave())
attempt(()=>params.get('kind')?join(params.get('kind'),params.get('id')):home())
function esc(v){return String(v).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;')}
function action(parent,label,fn){const b=document.createElement('button');b.textContent=label;b.onclick=()=>attempt(async()=>{b.disabled=true;try{await fn()}finally{b.disabled=false}});parent.append(b)}
function section(html){const el=document.createElement('section');el.innerHTML=html;main.append(el);return el}
async function home(){
 await room?.leave()
 main.innerHTML=''
 if(!auth){
 const {demo}=await (await fetch('/studio/mode')).json()
 if(demo){
  const entry=section('<h1>Local demo</h1>')
  action(entry,'Demo login · learner',()=>{auth='learner';return home()})
  return
 }
 section('<h1>Learn together</h1><a href="/">Sign in with X-ChangeHub</a>');return}
 const a=await api('account')
 const free=section('<small>FREE · ₹0</small><h1>Trade skills with peers</h1><a href="/#/matches">Find matches</a>')
 if(a.mock)action(free,'Practice exchange',()=>join('exchange','practice'))
 const premium=section('<small>PREMIUM</small><h2>Plan your next career move</h2><p>Personal learning paths, weekly check-ins and priority support. Events and mentoring sold separately.</p>')
 if(a.premium)action(premium,'Learning path',learning)
 if(a.premium)premium.append('Active through '+new Date(a.expires).toLocaleDateString())
 else for(const p of a.plans.filter(p=>p.days))action(premium,esc(p.title)+' ₹'+p.amount/100+' / '+p.days+' days · prepaid',()=>pay(p.id))
}
async function pay(item){
 const order=await api('checkout',{item})
 async function done(){
 notice.textContent='Confirming payment…'
 for(let i=0;i<12;i++){
 if((await api('account')).premium&&item==='premium'||item!=='premium'&&(await api('catalog')).some(l=>l.id===item&&l.booked)){notice.textContent='';return home()}
 await new Promise(r=>setTimeout(r,1500))
 }
 notice.textContent='Payment pending confirmation. Reopen Studio before paying again.'
 }
 if(order.mock){main.innerHTML='';action(section('<h2>Demo checkout · ₹'+order.amount/100+'</h2>'),'Simulate capture',async()=>{await api('simulate',{id:order.id});await done()});return}
 if(!window.Razorpay)await script('https://checkout.razorpay.com/v1/checkout.js')
 new Razorpay({key:order.key,amount:order.amount,currency:'INR',order_id:order.id,handler:()=>attempt(done)}).open()
}
