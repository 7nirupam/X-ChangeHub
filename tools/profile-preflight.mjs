// Authenticated read-only inventory. No profile values are written to disk or logged.
import {readFileSync} from 'node:fs';
import {homedir} from 'node:os';
import {pathToFileURL} from 'node:url';

export function summarize(rows){
  const handles=new Set(),duplicates=new Set();
  let emailFields=0,invalidHandles=0;
  for(const {fields} of rows){
    if(fields?.email?.stringValue?.trim()) emailFields++;
    const name=fields?.username?.stringValue;
    if(!name?.trim() || name.includes('/') || name!==name.trim() || ['.','..'].includes(name)){
      invalidHandles++;
      continue;
    }
    const id=name.toLowerCase();
    if(handles.has(id)) duplicates.add(id);
    handles.add(id);
  }
  return {profiles:rows.length,emailFields,invalidHandles,duplicateHandles:duplicates.size};
}
async function audit(){
 const token=JSON.parse(readFileSync(homedir()+'/.config/configstore/firebase-tools.json')).tokens.access_token;
 const url=new URL('https://firestore.googleapis.com/v1/projects/xchangehub-f61be/databases/(default)/documents/users?pageSize=250&mask.fieldPaths=email&mask.fieldPaths=username');
 const rows=[],seen=new Set();
 do {
  const response=await fetch(url,{headers:{Authorization:'Bearer '+token},redirect:'error',signal:AbortSignal.timeout(15000)});
  if(!response.ok)throw Error('Inventory unavailable, HTTP '+response.status);
  const data=await response.json();
  rows.push(...(data.documents??[]));
  if(!data.nextPageToken)break;
  if(seen.has(data.nextPageToken))throw Error('Repeated page');
  seen.add(data.nextPageToken);
  url.searchParams.set('pageToken',data.nextPageToken);
 }while(true);
 console.log(summarize(rows));
}
if(process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) await audit();
