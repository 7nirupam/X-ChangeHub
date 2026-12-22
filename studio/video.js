const {RtcRole,RtcTokenBuilder}=require('agora-token')
const {createHash}=require('node:crypto')
const {run,one,check,env,mock,limit}=require('./db')
async function members(kind,id){
 check(['exchange','batch'].includes(kind))
 if(mock)return id==='practice'?['learner','peer']:[]
 const data=(await require('firebase-admin/firestore').getFirestore().collection(kind==='exchange'?'skill_exchanges':'batches').doc(id).get()).data()
 if(!data)return []
 if(kind==='exchange')return ['accepted','inProgress'].includes(data.status)?[data.teacherId,data.requesterId]:[]
 return ['open','ongoing','closed'].includes(data.status)?[data.tutorId,...data.enrolledStudentIds]:[]
}
async function token(uid,{kind,id},paidRoom){
 limit('video:'+uid,12)
 check(typeof id==='string'&&/^[\w-]{1,100}$/.test(id))
 const paid=['event','mentor'].includes(kind)
 const info=paid?paidRoom(uid,kind,id):null
 if(!paid)check((await members(kind,id)).includes(uid),403)
 const live=kind==='event',host=!live||info.host
 const now=Math.floor(Date.now()/1000)
 const room=kind+':'+id+(kind==='batch'?':'+Math.floor(now/86400):'')
 run('INSERT OR IGNORE INTO rooms VALUES(?,?)',room,now)
 const premium=mock && require('./payments').can(uid,'premium')
 const remaining=paid||premium?300:one('SELECT start FROM rooms WHERE id=?',room).start+60*Number(env.FREE_MINUTES||60)-now
 check(remaining>0,410)
 if(!live)check(one('SELECT count(*) n FROM visits WHERE id=? AND seen>? AND uid<>?',room,now-65,uid).n<Number(env.ROOM_CAP||6),409)
 const channel=createHash('sha256').update(room).digest('hex').slice(0,40)
 const rtcUid=createHash('sha256').update(uid).digest().readUInt32BE()||1
 const ttl=Math.min(remaining,60)
 const value=mock?'demo':RtcTokenBuilder.buildTokenWithUid(env.AGORA_APP_ID,env.AGORA_CERTIFICATE,channel,rtcUid,host?RtcRole.PUBLISHER:RtcRole.SUBSCRIBER,ttl,ttl)
 check(value,503)
 run('INSERT INTO visits VALUES(?,?,?,0) ON CONFLICT(id,uid) DO UPDATE SET seconds=seconds+CASE WHEN excluded.seen-seen<=65 THEN excluded.seen-seen ELSE 0 END,seen=excluded.seen',room,uid,now)
 return {channel,rtcUid,ttl,host,live,appId:env.AGORA_APP_ID,token:value,quality:paid||premium?'720p':'480p',mock}
}
module.exports=token
