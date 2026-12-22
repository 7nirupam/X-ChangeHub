import {initializeTestEnvironment,assertFails,assertSucceeds} from '@firebase/rules-unit-testing';
import {collection,deleteDoc,doc,getDoc,getDocs,runTransaction,setDoc,updateDoc,setLogLevel} from 'firebase/firestore';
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
 const otherDb=env.authenticatedContext('attacker',{email:'attacker@example.invalid'}).firestore();
 const anonDb=env.unauthenticatedContext().firestore();
 const profile=doc(db,'users/signup'),handle=doc(db,'usernames/student');
 const data={uid,username:'Student',xpPoints:0,level:1};
 const attempt=registry=>runTransaction(db,async tx=>{
   if(registry){
     assert.equal((await tx.get(handle)).exists(),false);
     tx.set(handle,{uid});
   } else assert.equal((await tx.get(profile)).exists(),false);
   tx.set(profile,data);
 });

 // Unauthenticated reads of /users and collection listing of /usernames must fail
 await assertFails(getDoc(doc(anonDb,'users/signup')));
 await assertFails(getDocs(collection(anonDb,'users')));
 await assertFails(getDocs(collection(anonDb,'usernames')));

 // Unreserved signup and email-in-profile must fail
 await assertFails(attempt(false));
 await assertFails(runTransaction(db,async tx=>{
   tx.set(handle,{uid});
   tx.set(profile,{...data,email:'leak@example.invalid'});
 }));

 // Atomic reservation + profile creation succeeds
 await assertSucceeds(attempt(true));
 await assertSucceeds(getDoc(handle));
 assert.deepEqual((await getDoc(profile)).data(),data);

 // Another user cannot hijack or reserve the same handle
 await assertFails(setDoc(doc(otherDb,'usernames/student'),{uid:'attacker'}));
 await assertFails(runTransaction(otherDb,async tx=>{
   tx.set(doc(otherDb,'usernames/student'),{uid:'attacker'});
   tx.set(doc(otherDb,'users/attacker'),{uid:'attacker',username:'STUDENT',xpPoints:0,level:1});
 }));

 if(i===0){
   // Point lookup works unauthenticated for valid handles without exposing /users
   const takenSnap=await assertSucceeds(getDoc(doc(anonDb,'usernames/student')));
   assert.equal(takenSnap.exists(),true);
   const freeSnap=await assertSucceeds(getDoc(doc(anonDb,'usernames/free_name')));
   assert.equal(freeSnap.exists(),false);

   // Non-owner cannot update or delete reservation; owner cannot change username
   await assertFails(updateDoc(handle,{uid:'signup'}));
   await assertFails(deleteDoc(doc(otherDb,'usernames/student')));
   await assertFails(updateDoc(profile,{username:'hacked'}));

   // Owner can release handle and delete profile cleanly, freeing the handle
   await assertSucceeds(runTransaction(db,async tx=>{
     tx.delete(handle);
     tx.delete(profile);
   }));
   const nextDb=env.authenticatedContext('next_user',{email:'next@example.invalid'}).firestore();
   await assertSucceeds(runTransaction(nextDb,async tx=>{
     tx.set(doc(nextDb,'usernames/student'),{uid:'next_user'});
     tx.set(doc(nextDb,'users/next_user'),{uid:'next_user',username:'student',xpPoints:0,level:1});
   }));
 }
 console.log('PASS registration with atomic username reservation',file);
 }finally{await env.cleanup();}
}
