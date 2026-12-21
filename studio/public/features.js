async function learning(){
 const {profile,result}=await api('path')
 main.innerHTML=''
 const modes=profile?.rank||['Theory','Practical','Real-world projects','Peer discussion']
 const el=section(`<small>CAREER GUIDANCE</small><h2>Build your four-week plan</h2>
 <label>Target role<input maxlength="90" value="${esc(profile?.goal||'')}" placeholder="Cloud engineer"></label>
 <label>What can you build?<select><option value="beginner">New to this</option><option value="guided">A project with guidance</option><option value="independent">A project independently</option></select></label>
 <label>Weekly hours<input type="number" min="1" max="60" value="${profile?.hours||5}"></label>
 <p>Rank activities from first to fourth</p>${modes.map((m,i)=>`<label>${i+1}<select>${modes.map(v=>`<option ${v===m?'selected':''}>${esc(v)}</option>`).join('')}</select></label>`).join('')}
 ${result?'<label>Weekly check-in<textarea maxlength="300" placeholder="What worked? What felt difficult?"></textarea></label>':''}`)
 const [level,...rank]=el.querySelectorAll('select')
 if(profile)level.value=profile.level
 for(const s of rank){let old=s.value;s.onchange=()=>{rank.find(o=>o!==s&&o.value===s.value).value=old;old=s.value;for(const other of rank)other.dataset.previous=other.value}}
 rank.forEach(s=>{s.dataset.previous=s.value;s.onchange=()=>{const other=rank.find(o=>o!==s&&o.value===s.value);if(other)other.value=s.dataset.previous;rank.forEach(o=>o.dataset.previous=o.value)}})
 action(el,result?'Adapt plan':'Generate plan',async()=>{
 const [goal,hours]=el.querySelectorAll('input')
 await api('path',{goal:goal.value,hours:Number(hours.value),level:level.value,rank:rank.map(s=>s.value),feedback:el.querySelector('textarea')?.value||''})
 await learning()
 })
 if(!result)return
 section('<h2>Skill gaps</h2>'+result.gaps.map(esc).join(' · '))
 result.weeks.forEach((w,i)=>section('<small>WEEK '+(i+1)+'</small>'+['read','practice','project','peer'].map(k=>'<p><b>'+k+'</b> '+esc(w[k])+'</p>').join('')+'<a href="/#/matches">Find a peer</a>'))
}
async function listings(){
 const rows=await api('catalog')
 for(const [title,filter] of [['My registrations',l=>l.kind!=='mentor'&&(l.booked||l.hosting)],['My sessions',l=>l.kind==='mentor'&&(l.booked||l.hosting)],['Events & mentor slots',l=>!l.booked&&!l.hosting]]){
 const group=rows.filter(filter)
 if(!group.length)continue
 const container=section('<h2>'+title+'</h2>')
 for(const l of group){
 const el=document.createElement('details')
 el.innerHTML='<summary>'+esc(l.kind)+' · '+esc(l.title)+' · ₹'+l.amount/100+'</summary><p>'+esc(l.details)+'</p>'+l.dates.map(d=>new Date(d).toLocaleString()).join('<br>')+'<p>'+esc(l.venue||'Online')+' · '+l.seats+' seats left</p>'
 container.append(el)
 if(l.booked||l.hosting){if(!l.venue)action(el,'Join room',()=>join(l.kind==='mentor'?'mentor':'event',l.id))}
 else if(l.seats&&Date.parse(l.dates[0])>Date.now())action(el,'Register & pay',()=>pay(l.id))
 }
 }
}
function support(){
 main.innerHTML=''
 const e=section('<h2>Priority support</h2><textarea maxlength="1000" placeholder="How can we help?"></textarea>')
 action(e,'Send request',async()=>{await api('support',{message:e.querySelector('textarea').value});e.textContent='Request received.'})
}
function legal(){
 const el=section('<small>POLICIES · DRAFT</small>')
 for(const [name,body] of Object.entries({
 Terms:'Peer exchange is free. Premium runs for the prepaid period. Tickets cover only the selected event or session. Respect other members and obtain permission before recording.',
 Privacy:'We store profile responses, check-ins, booking and payment references, support messages and room usage. Guidance inputs go to Gemini. Agora handles media and Razorpay processes checkout. Avoid sensitive information.',
 Refund:'For duplicate charges or cancelled events, contact the organiser with your order reference. Refunds require manual review and are returned through the payment provider.'
 }))action(el,name,()=>{main.innerHTML='';section('<small>DRAFT</small><h1>'+name+'</h1><p>'+body+'</p>')})
}
async function manage(){
 const {metrics,queue,hosts}=await api('admin')
 const {plans}=await api('account')
 const rows=await api('catalog')
 main.innerHTML=''
 section('<h2>Studio activity</h2>'+Object.entries(metrics).map(([k,v])=>k+' '+esc(v)).join(' · '))
 section('<h2>Priority queue</h2>'+queue.map(q=>'<p>'+esc(q.uid)+' · '+esc(q.message)+'</p>').join(''))
 const el=section('<h2>Plans, events and mentor profiles</h2><p>Prices in paise. Use plan- IDs for plans. Each mentor slot has a profile in Details. Use a unique ID for each new listing.</p>')
 const fields={id:'ID',title:'Title',amount:'Price',days:'Plan days',kind:'Type',host:'Host',capacity:'Seats',details:'Details',venue:'Venue (blank for online)',dates:'Start times (ISO with timezone, one per line)'}
 const inputs={}
 for(const [k,label] of Object.entries(fields)){
 const row=document.createElement('label');row.textContent=label
 const options=k==='kind'?['workshop','training','meetup','mentor']:k==='host'?hosts.map(h=>h.uid):null
 const input=inputs[k]=document.createElement(options?'select':['dates','details'].includes(k)?'textarea':'input')
 if(options)for(const o of options)input.add(new Option(o,o))
 row.append(input);el.append(row)
 }
 action(el,'Save',async()=>{
 const data={op:'save'}
 for(const [k,input] of Object.entries(inputs))data[k]=['days','capacity','amount'].includes(k)?Number(input.value):k==='dates'?input.value.trim().split('\n'):input.value.trim()
 await api('admin',data);await manage()
 })
 for(const row of [...plans,...rows].filter(r=>r.id!=='free')){
 const e=section(esc(row.title))
 action(e,'Edit',()=>{for(const [k,i] of Object.entries(inputs))i.value=k==='dates'?row.dates?.join('\n')||'':row[k]??'';inputs.id.focus()})
 action(e,'Delete',async()=>{if(confirm('Delete '+row.title+'?')){await api('admin',{op:'delete',id:row.id});await manage()}})
 }
}
async function discussions(topic="Careers",message) {
  const rows=await api("network",{topic,message});
  main.innerHTML="";
  const box=section('<small>PROFESSIONAL NETWORK</small><h2>'+esc(topic)+'</h2>');
  for(const name of ["Careers","Projects","Mentor Q&A"]) {
    action(box,name,()=>discussions(name));
  }
  const input=document.createElement("textarea");
  input.placeholder="Share a question or milestone";
  input.maxLength=500;
  box.append(input);
  action(box,"Post message",async()=>{
    if(!input.value.trim())throw Error("Enter a message first.");
    await discussions(topic,input.value.trim());
  });
  if(!rows.length)section("<p>Start the conversation in this topic.</p>");
  for(const row of rows) section("<small>"+(row.mine?"You":"Community member")+" · "+new Date(row.created).toLocaleString()+"</small><p>"+esc(row.body)+"</p>");
}

async function resources(){
 const {profile}=await api("path");
 const goal=profile?.goal||"your target role";
 const links=[
  [/cloud|devops|aws/i,"Cloud & DevOps","https://skillbuilder.aws/"],
  [/web|front/i,"Web development","https://developer.mozilla.org/en-US/docs/Learn_web_development"],
  [/design|ux/i,"Design","https://www.figma.com/resource-library/"],
  [/data|python/i,"Data & Python","https://www.kaggle.com/learn"],
  [/.*/,"Computer science","https://cs50.harvard.edu/x/"]
 ];
 const first=links.findIndex(([pattern])=>pattern.test(goal));
 links.unshift(...links.splice(first,1));
 main.innerHTML="";
 const box=section("<small>LEARNING RESOURCES</small><h2>Prepare for "+esc(goal)+"</h2><p>Choose one skill gap, complete a tutorial and share your project for peer feedback.</p>");
 for(const [,title,url] of links){
   const link=document.createElement("a");
   link.href=url; link.textContent=title; link.target="_blank";link.rel="noopener noreferrer";
   const line=document.createElement("p");line.append(link);box.append(line);
 }
 action(box,"Ask for feedback",()=>discussions("Projects"));
}
