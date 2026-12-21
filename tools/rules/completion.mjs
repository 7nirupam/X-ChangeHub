// Run only against the local Firestore emulator loaded with firestore.rules.
import assert from 'node:assert/strict';
const project='demo-xchangehub';
const db='projects/'+project+'/databases/(default)/documents';
const root='http://127.0.0.1:18808/v1/'+db;
const encode=o=>Buffer.from(JSON.stringify(o)).toString('base64url');
function token(uid){
 const now=Math.floor(Date.now()/1000);
 return encode({alg:'none',typ:'JWT'})+'.'+encode({sub:uid,user_id:uid,iat:now,exp:now+3600,aud:project,iss:'https://securetoken.google.com/'+project,firebase:{sign_in_provider:'password'}})+'.';
}
const write=(path,data,merge=false)=>({
 update:{name:db+'/'+path,fields:Object.fromEntries(Object.entries(data).map(([k,v])=>[k,typeof v==='number'?{integerValue:String(v)}:{stringValue:v}]))},
 ...(merge?{updateMask:{fieldPaths:Object.keys(data)}}:{})
});
async function commit(uid,writes){
 const r=await fetch(root+':commit',{method:'POST',headers:{Authorization:'Bearer '+(uid?token(uid):'owner'),'Content-Type':'application/json'},body:JSON.stringify({writes})});
 return r.status;
}
for(const actor of ['a','b']){
 const peer=actor==='a'?'b':'a';
 const users=['a','b'].map(uid=>write('users/'+uid,{uid,xpPoints:0,completedExchanges:0,level:1,totalRatings:0,averageRating:0}));
 const path='skill_exchanges/check'+actor;
 assert.equal(await commit(null,[...users,write(path,{requesterId:'a',teacherId:'b',status:'accepted'})]),200);
 const batch=extra=>[
 write(path,{status:'completed',[actor==='a'?'requesterRating':'teacherRating']:5},true),
 write('users/'+peer,{...extra,completedExchanges:1,totalRatings:1,averageRating:5,xpPoints:actor==='a'?50:30,level:1},true),
 write('users/'+actor,{...extra,completedExchanges:1},true),
 write('portfolio/receipt'+actor,{userId:actor,type:'exchange'})];
 assert.equal(await commit(actor,batch({rewardSource:'check'+actor,rewardType:'skill_exchanges'})),403);
 assert.equal(await commit('stranger',batch({})),403);
 assert.equal(await commit(actor,batch({})),200);
}
console.log('PASS original denial, nonparticipant rejection, learner and teacher completion');
