import {initializeTestEnvironment,assertFails,assertSucceeds} from '@firebase/rules-unit-testing';
import {doc,setDoc,updateDoc,writeBatch,setLogLevel} from 'firebase/firestore';
import {readFile} from 'node:fs/promises';
if(process.env.FIRESTORE_EMULATOR_HOST!=='127.0.0.1:18808')throw Error('Local emulator required');
setLogLevel('silent');
for(const file of process.argv.slice(2)){
 const env=await initializeTestEnvironment({projectId:'demo-xchangehub',firestore:{host:'127.0.0.1',port:18808,rules:await readFile(file,'utf8')}});
 try{
 await env.clearFirestore();
 await env.withSecurityRulesDisabled(async ctx=>setDoc(doc(ctx.firestore(),'usernames/shared'),{reserved:true,uid:''}));
 for(const uid of ['one','two']){
  const db=env.authenticatedContext(uid,{email:'owner@example.invalid'}).firestore();
  const profile=doc(db,'users/'+uid);
  await assertFails(setDoc(profile,{uid,username:'',email:'owner@example.invalid'}));
  await assertSucceeds(setDoc(profile,{uid,username:''}));
  await assertFails(updateDoc(profile,{username:'Fake'}));
  const claim=(username,id=uid)=>{
    const b=writeBatch(db);
    b.set(doc(db,'usernames/'+username.toLowerCase()),{uid});
    b.update(doc(db,'users/'+id),{username});
    return b.commit();
  };
  await assertFails(claim('SHared'));
  await assertFails(claim('ab'));
  if(uid==='one'){
    await assertSucceeds(claim('Fresh'));
    await assertFails(claim('Second'));
  }else{
    await assertFails(claim('FRESH'));
    await assertFails(claim('Other','one'));
    await assertSucceeds(claim('Other'));
  }
 }
 console.log('PASS username repair, conflict reservation, ownership and email privacy');
 }finally{await env.cleanup();}
}
