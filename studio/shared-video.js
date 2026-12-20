const {mock, env, one, check} = require("./db");
const {reserve,usage,balance} = require("../rtc-functions/access");
const enabled=!mock && env.SHARED_VIDEO_USAGE==="1";
const store=()=>require("firebase-admin/firestore").getFirestore();
async function accountVideo(uid){
  const db=store();
  const ref=usage(db,uid);
  const premiumUntil=one("SELECT expires FROM entitlements WHERE uid=? AND feature='premium'",uid)?.expires || 0;
  const row=(await ref.get()).data();
  if ((row?.premiumUntil||0)!==premiumUntil) await ref.set({premiumUntil},{merge:true});
  return balance(row,Math.floor(Date.now()/1000)).remaining;
}
async function sharedVideo(uid,kind,id){
  const {RtcTokenBuilder,RtcRole}=require("agora-token");
  check(env.AGORA_APP_ID && env.AGORA_CERTIFICATE,503);
  return reserve(store(),uid,kind,id,grant=>{
    const token=RtcTokenBuilder.buildTokenWithUid(env.AGORA_APP_ID,env.AGORA_CERTIFICATE,grant.channel,grant.rtcUid,RtcRole.PUBLISHER,grant.ttl,grant.ttl);
    check(token,503);
    return {...grant,token,appId:env.AGORA_APP_ID};
  });
}
module.exports={enabled,accountVideo,sharedVideo};
