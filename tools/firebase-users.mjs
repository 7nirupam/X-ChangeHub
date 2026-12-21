// Read-only. No credentials, password hashes or profile values in console output.
import {readFileSync} from 'node:fs';
import {homedir} from 'node:os';
import {pathToFileURL} from 'node:url';
const project='xchangehub-f61be';
const root='projects/'+project+'/databases/(default)/documents/users/';
const value=f=>f?.stringValue??null;
const skills=f=>(f?.arrayValue?.values??[]).map(value).filter(Boolean);
export function prepare(users,docs){
 const accounts=new Map(), emails=new Set(), matched=new Set(), records=[];
 const report={accounts:users.length,profiles:docs.length,missingProfiles:0,orphanProfiles:0,disabled:0,unverified:0,withoutEmail:0,uidConflicts:0};
 for(const user of users){
   const email=user.email?.trim().toLowerCase();
   if(!user.localId||accounts.has(user.localId)||email&&emails.has(email)) throw Error('Duplicate account identifier');
   accounts.set(user.localId,user);
   if(email) emails.add(email); else report.withoutEmail++;
   if(user.disabled)report.disabled++;
   if(!user.emailVerified)report.unverified++;
 }
 for(const doc of docs){
   if(!doc.name.startsWith(root)||doc.name.slice(root.length).includes('/')) throw Error('Unexpected document source');
   const uid=doc.name.slice(root.length), f=doc.fields??{};
   if(!accounts.has(uid)){report.orphanProfiles++;continue}
   if(matched.has(uid))throw Error('Duplicate user document');
   if(f.uid&&value(f.uid)!==uid){report.uidConflicts++;continue}
   matched.add(uid);
   // Only the Firebase Auth record establishes identity. Never infer privileges from Firestore.
   records.push({firebase_uid:uid,profile:{display_name:value(f.fullName)||value(f.username)||'Learner',
    bio:value(f.bio),avatar_path:value(f.profileImageUrl),teaches:skills(f.skillsToTeach),
    learns:skills(f.skillsToLearn),discoverable:false},
    legacy:Object.fromEntries(['username','xpPoints','level','badges','averageRating','totalRatings',
     'completedExchanges','completedProjects','createdAt','lastActive','isVerified'].filter(k=>f[k]).map(k=>[k,f[k]]))});
 }
 report.missingProfiles=accounts.size-matched.size;
 return {report,records};
}
async function pages(url,key,access){
 const result=[], seen=new Set();
 while(true){
 const res=await fetch(url,{headers:{Authorization:'Bearer '+access},signal:AbortSignal.timeout(30000)});
 const data=await res.json();
 if(!res.ok)throw Error(url.hostname+' '+res.status+' '+(data.error?.status??'access failed'));
 result.push(...(data[key]??[]));
 if(!data.nextPageToken)return result;
 if(seen.has(data.nextPageToken))throw Error('Repeated page token');
 seen.add(data.nextPageToken);
 url.searchParams.set('pageToken',data.nextPageToken);
 }
}
export async function inventory(){
 const access=JSON.parse(readFileSync(homedir()+'/.config/configstore/firebase-tools.json')).tokens.access_token;
 const [users,docs]=await Promise.all([
 pages(new URL('https://identitytoolkit.googleapis.com/v1/projects/'+project+'/accounts:batchGet?maxResults=500&fields=nextPageToken,users(localId,email,emailVerified,disabled,createdAt)'), 'users',access),
 pages(new URL('https://firestore.googleapis.com/v1/'+root.slice(0,-1)+'?pageSize=200'),'documents',access)]);
 return prepare(users,docs);
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href)
 inventory().then(({report})=>console.log(report)).catch(e=>{console.error(e.message);process.exitCode=1});
