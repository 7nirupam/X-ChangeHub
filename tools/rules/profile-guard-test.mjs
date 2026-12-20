import {initializeTestEnvironment,assertFails,assertSucceeds} from '@firebase/rules-unit-testing';
import {doc,getDoc,setDoc,updateDoc,setLogLevel} from 'firebase/firestore';
import {readFile} from 'node:fs/promises';
if(process.env.FIRESTORE_EMULATOR_HOST!=='127.0.0.1:18808')throw Error('Local emulator required');
setLogLevel('silent');
const env=await initializeTestEnvironment({projectId:'demo-xchangehub',firestore:{host:'127.0.0.1',port:18808,rules:await readFile(process.argv[2],'utf8')}});
try{
 await env.clearFirestore();
 await env.withSecurityRulesDisabled(async ctx=>setDoc(doc(ctx.firestore(),'privateContacts/u'),{email:'hidden@example.invalid'}));
 for(const client of [env.unauthenticatedContext(),env.authenticatedContext('u'),env.authenticatedContext('peer')]){
   const privateDoc=doc(client.firestore(),'privateContacts/u');
   await assertFails(getDoc(privateDoc));
   await assertFails(setDoc(privateDoc,{email:'changed@example.invalid'}));
 }
 const ref=doc(env.authenticatedContext('u').firestore(),'users/u');
 await assertFails(setDoc(ref,{email:'private@example.invalid'}));
 await assertSucceeds(setDoc(ref,{uid:'u',username:'Student'}));
 await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(),'users/u')));
 await assertFails(updateDoc(ref,{email:'private@example.invalid'}));
 await assertSucceeds(updateDoc(ref,{fullName:'Learner'}));
 await assertSucceeds(getDoc(doc(env.authenticatedContext('peer').firestore(),'users/u')));
 console.log('PASS anonymous profile access denied, email writes denied, authenticated profile access retained');
}finally{await env.cleanup();}
