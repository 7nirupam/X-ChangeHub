const assert = require("node:assert/strict");
const {initializeApp,deleteApp}=require("firebase-admin/app");
const {getFirestore}=require("firebase-admin/firestore");
const {queue,deliver,deviceId}=require("../push");
if(process.env.FIRESTORE_EMULATOR_HOST!=="127.0.0.1:18808") throw Error("Emulator only");
const app=initializeApp({projectId:"demo-xchangehub"});
const db=getFirestore(app);
(async()=>{
 const batch=db.batch();
 for(let i=0;i<105;i++){
   const uid="test"+i,token="mock"+i;
   batch.set(db.collection("pushDevices").doc(deviceId(uid,token)),{uid,token});
 }
 await batch.commit();
 for (const all of [true,false]){
 const campaign={title:"Hi",body:"Test",all,users:all?[]:["test4","test12"]};
 const id=all?"all":"some";
 await Promise.all([queue(db,id,campaign),queue(db,id,campaign)]);
 let count=0;
 const mock={sendEach:async rows=>{
   count+=rows.length;
   return {successCount:rows.length,failureCount:0,responses:rows.map(()=>({success:true}))};
 }};
 const parent=db.collection("pushCampaigns").doc(id);
 for(let i=0;i<3;i++){
   const page=await parent.collection("pages").doc(String(i)).get();
   if(!page.exists)break;
   await deliver(db,page,mock);
   await deliver(db,page,mock);
 }
 const result=(await parent.get()).data();
 assert.equal(result.status,"complete");
 assert.equal(count,all?105:2);
 assert.equal(result.accepted,count);
 }
 console.log("PASS multiple pages, replay, broadcast and selected devices");
})().catch(err=>{console.error(err);process.exitCode=1}).finally(()=>deleteApp(app));
