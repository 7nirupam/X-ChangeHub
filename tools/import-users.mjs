// One-time, insert-only migration. Default is a read-only preflight.
// Never log user records or authentication responses.
import {inventory} from './firebase-users.mjs';
import {execFileSync} from 'node:child_process';
import {randomBytes} from 'node:crypto';
import {isDeepStrictEqual as same} from 'node:util';
const ref='upctrgobbtdcuedvgauo',source='xchangehub-f61be';
const write=process.argv[2]==='--apply';
const check=(ok,msg)=>{if(!ok)throw Error(msg)};
async function main(){
const keys=JSON.parse(execFileSync('supabase',['projects','api-keys','--remote='+ref,'-o','json'],{stdio:['ignore','pipe','ignore']}));
const key=keys.find(k=>k.name==='service_role')?.api_key;
check(key,'Admin access unavailable');
async function call(path,body){
const r=await fetch('https://'+ref+'.supabase.co/'+path,{method:body?'POST':'GET',redirect:'error',
headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(30000)});
if(!r.ok){const e=await r.json().catch(()=>({}));throw Error(path.split('?')[0]+' '+r.status+' '+String(e.error_code||e.code||'').slice(0,45))}
const text=await r.text();return text?JSON.parse(text):null;
}
const src=await inventory(), r=src.report;
console.log(r);
check(r.accounts===43&&r.profiles===32&&!r.orphanProfiles&&!r.withoutEmail&&!r.disabled&&!r.uidConflicts&&r.unverified===r.accounts,'Source changed, review required');
const auth='auth/v1/admin/users';
const load=async()=>{const [a,p,m]=await Promise.all([call(auth+'?page=1&per_page=100'),call('rest/v1/profiles?select=*'),call('rest/v1/identity_map?select=*')]);return {a:a.users,p,m}};
let dest=await load();
const email=u=>u.email.trim().toLowerCase();
function validate(u,t){
check(t&&email(t)===email(u)&&t.app_metadata?.firebase_uid===u.localId&&t.app_metadata?.firebase_project===source&&!t.email_confirmed_at,'Destination identity conflict');
}
for(const t of dest.a){const u=src.users.find(u=>u.localId===t.app_metadata?.firebase_uid);check(u,'Unrelated account');validate(u,t)}
check(dest.p.every(p=>dest.a.some(t=>t.id===p.id))&&dest.m.every(m=>dest.a.some(t=>t.id===m.user_id&&t.app_metadata.firebase_uid===m.firebase_uid)),'Unexpected destination records');
console.log('Existing accounts / profiles / links',dest.a.length,dest.p.length,dest.m.length);
if(!write&&dest.a.length!==src.users.length)return;
const profiles=[],maps=[];
for(const u of src.users){
let t=dest.a.find(t=>t.app_metadata.firebase_uid===u.localId);
if(!t&&write){
t=await call(auth,{email:email(u),password:randomBytes(48).toString('base64url')+'!9Aa',email_confirm:false,app_metadata:{firebase_project:source,firebase_uid:u.localId}});
if((profiles.length+1)%10===0)console.log('Processed',profiles.length+1);
}
validate(u,t);
const rec=src.records.find(v=>v.firebase_uid===u.localId);
const doc=src.docs.find(d=>d.name.endsWith('/'+u.localId));
profiles.push({id:t.id,...(rec?.profile??{display_name:'Learner',bio:null,avatar_path:null,teaches:[],learns:[],discoverable:false}),created_at:new Date(Number(u.createdAt)).toISOString()});
maps.push({user_id:t.id,firebase_uid:u.localId,firebase_created_ms:Number(u.createdAt),firebase_profile:doc?.fields??null});
}
function missing(rows,desired,id){
return desired.filter(row=>{
const existing=rows.find(v=>v[id]===row[id]);if(!existing)return true;
for(const [k,v] of Object.entries(row))check(k==='created_at'?Date.parse(existing[k])===Date.parse(v):same(existing[k],v),'Mismatch in '+k);
return false;});
}
const p=missing(dest.p,profiles,'id'),m=missing(dest.m,maps,'user_id');
if(write&&p.length)await call('rest/v1/profiles',p);
if(write&&m.length)await call('rest/v1/identity_map',m);
dest=await load();
check([dest.a,dest.p,dest.m].every(rows=>rows.length===r.accounts),'Incomplete import');
for(const u of src.users)validate(u,dest.a.find(t=>t.app_metadata.firebase_uid===u.localId));
check(!missing(dest.p,profiles,'id').length&&!missing(dest.m,maps,'user_id').length,'Missing records');
console.log('Verified accounts, profiles and UID mappings:',dest.a.length,'Full snapshots:',dest.m.filter(m=>m.firebase_profile).length);
}
main().catch(e=>{console.error(e.message.slice(0,110));process.exitCode=1});
