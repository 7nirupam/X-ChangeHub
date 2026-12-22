// Single atomic migration for the small pilot. Does not touch Auth or log personal data.
import {readFileSync} from 'node:fs';
import {homedir} from 'node:os';
import {pathToFileURL} from 'node:url';
import assert from 'node:assert/strict';
const root='projects/xchangehub-f61be/databases/(default)/documents';
export function plan(rows) {
 const writes=[];
 for(const row of rows){
  const email=row.fields?.email;
  if(!email) continue;
  const uid=row.name.split('/').at(-1);
  assert(/^[a-zA-Z0-9_-]{1,128}$/.test(uid)&&row.name===root+'/users/'+uid&&row.updateTime);
  assert(typeof email.stringValue==='string');
  writes.push({update:{name:root+'/privateContacts/'+uid,fields:{email}},currentDocument:{exists:false}},
   {update:{name:row.name,fields:{}},updateMask:{fieldPaths:['email']},currentDocument:{updateTime:row.updateTime}});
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
 const rows=(await call('/users?pageSize=250&mask.fieldPaths=email')).documents??[];
 const writes=plan(rows);
 console.log({profiles:rows.length,toProtect:writes.length/2});
 if(!writes.length||process.argv[2]!=='--apply')return;
 assert.equal(Number(process.argv[3]),writes.length/2);
 const result=await call(':commit',{writes});
 assert.equal(result.writeResults.length,writes.length);
 const contacts=(await call('/privateContacts?pageSize=250&mask.fieldPaths=email')).documents??[];
 const ok=writes.filter((_,i)=>i%2===0).every(w=>contacts.some(c=>c.name===w.update.name&&c.fields.email.stringValue===w.update.fields.email.stringValue));
 if(!ok)throw Error('Contact verification failed');
 console.log('PASS private copy matches all moved fields');
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href)await run();
