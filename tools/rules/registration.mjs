import {initializeTestEnvironment,assertFails,assertSucceeds} from '@firebase/rules-unit-testing';
import {doc,getDoc,runTransaction,setLogLevel} from 'firebase/firestore';
import {readFile} from 'node:fs/promises';
import assert from 'node:assert/strict';
if(process.env.FIRESTORE_EMULATOR_HOST!=='127.0.0.1:18808')throw Error('Local emulator required');
setLogLevel('silent');
for(const [i,file] of process.argv.slice(2).entries()){
 const env=await initializeTestEnvironment({projectId:'demo-xchangehub',firestore:{host:'127.0.0.1',port:18808,rules:await readFile(file,'utf8')}});
 try {
 await env.clearFirestore();
 const uid='signup';
 const db=env.authenticatedContext(uid,{email:'signup@example.invalid'}).firestore();
 const profile=doc(db,'users/signup'),handle=doc(db,'usernames/student');
 const data={uid,username:'Student',xpPoints:0,level:1};
 const attempt=registry=>runTransaction(db,async tx=>{
   if(registry){
     assert.equal((await tx.get(handle)).exists(),false);
     tx.set(handle,{uid});
   } else assert.equal((await tx.get(profile)).exists(),false);
   tx.set(profile,data);
 });
 if(i===0){
   await assertFails(attempt(true));await assertFails(getDoc(handle));
   await assertSucceeds(attempt(false));
 }else{
   await assertFails(attempt(false));
   await assertSucceeds(attempt(true));
 }
 assert.deepEqual((await getDoc(profile)).data(),data);
 console.log('PASS registration without public email',i?'registry':'legacy');
 }finally{await env.cleanup();}
}
