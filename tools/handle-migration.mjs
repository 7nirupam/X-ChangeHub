// Single atomic migration for the small pilot. Does not touch Auth or log personal data.
import {readFileSync} from 'node:fs';
import {homedir} from 'node:os';
import {pathToFileURL} from 'node:url';
import assert from 'node:assert/strict';
const root='projects/xchangehub-f61be/databases/(default)/documents';
export function plan(rows,registry){
 const groups=new Map(),writes=[];
 for(const row of rows){
  const handle=(row.fields?.username?.stringValue??'').toLowerCase();
  assert(!handle||/^[a-z0-9_]{3,64}$/.test(handle));
  assert(row.updateTime&&row.name.startsWith(root+'/users/'));
  if(!groups.has(handle))groups.set(handle,[]);
  groups.get(handle).push(row);
 }
 for(const [handle,members] of groups){
  if(!handle)continue;
  const name=root+'/usernames/'+handle;
  const existing=registry.find(r=>r.name===name);
  const conflict=members.length>1;
  const uid=conflict?'':members[0].name.split('/').at(-1);
  if(existing){
   assert(existing.fields.uid?.stringValue===uid&&!conflict,'Unexpected existing reservation');
   continue;
  }
  const fields={uid:{stringValue:uid}};
  if(conflict)fields.reserved={booleanValue:true};
  writes.push({update:{name,fields},currentDocument:{exists:false}});
  for(const row of members){
   const username=conflict?{stringValue:''}:row.fields.username;
   writes.push({update:{name:row.name,fields:{username}},updateMask:{fieldPaths:['username']},currentDocument:{updateTime:row.updateTime}});
  }
 }
 assert(writes.length<=500);
 return writes;
}
async function run(){
 const token=JSON.parse(readFileSync(homedir()+'/.config/configstore/firebase-tools.json')).tokens.access_token;
 async function call(path,body){
  const r=await fetch('https://firestore.googleapis.com/v1/'+root+path,{method:body?'POST':'GET',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:body?JSON.stringify(body):undefined,redirect:'error',signal:AbortSignal.timeout(30000)});
  if(!r.ok) throw Error('Firestore HTTP '+r.status);
  const data=await r.json();
  if(data.nextPageToken)throw Error('Inventory exceeds single batch limit');
  return data;
 }
 async function inventory(){
  const rows=(await call('/users?pageSize=250&mask.fieldPaths=username')).documents??[];
  const registry=(await call('/usernames?pageSize=250')).documents??[];
  const writes=plan(rows,registry);
  const reserved=writes.filter(w=>w.update.fields.reserved).length;
  const blank=rows.filter(r=>!r.fields?.username?.stringValue).length;
  console.log({profiles:rows.length,registry:registry.length,writes:writes.length,reserved,blank});
  return {writes,blank,registry};
 }
 const {writes,blank}=await inventory();
 if(!writes.length||process.argv[2]!=='--apply')return;
 assert.equal(Number(process.argv[3]),writes.length);
 assert.equal(writes.filter(w=>w.update.fields.reserved).length,1);
 assert.equal(blank+writes.filter(w=>w.update.fields.username?.stringValue==='').length,3);
 await call(':commit',{writes});
 const after=await inventory();
 assert.equal(after.writes.length,0);
 assert.equal(after.blank,3);
 assert(after.registry.some(r=>r.fields.reserved?.booleanValue&&r.fields.uid.stringValue===''));
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href)await run();
