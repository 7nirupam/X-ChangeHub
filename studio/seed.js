const {mock,run,check}=require('./db')
const {demo,modes}=require('./llm')
check(mock,403)
for(const [uid,role] of Object.entries({learner:'user',peer:'user',admin:'admin',coach:'mentor'}))run('INSERT OR IGNORE INTO members VALUES(?,?)',uid,role)
const profile={goal:'Cloud engineer',level:'guided',rank:modes,hours:6}
run('INSERT OR IGNORE INTO paths VALUES(?,?,?,?)','coach',JSON.stringify(profile),JSON.stringify(demo(profile,'')),'')
run('INSERT OR IGNORE INTO entitlements VALUES(?,?,?)','coach','premium',Date.now()+2592000000)
for(const [kind,title,details,amount,venue] of [
['workshop','Cloud portfolio lab','Publish a project with a peer reviewer.',19900,''],
['training','DevOps foundations','Two labs on pipelines and observability.',39900,''],
['meetup','Pune builders','Bring a project to share.',9900,'Pune · Demo Hall'],
['mentor','Asha Rao · Cloud engineering','Platform engineer and mentor. 45-minute portfolio review.',59900,'']]){
const dates=Array.from({length:kind==='training'?2:1},(_,i)=>new Date(Date.now()+86400000*(i+2)).toISOString())
run('INSERT OR IGNORE INTO listings VALUES(?,?,?,?,?,?,?,?,?)','demo-'+kind,kind,title,details,'coach',kind==='mentor'?1:20,amount,venue,JSON.stringify(dates))
}
