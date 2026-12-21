const {db,run,one,all,check,limit}=require('./db')
const {can}=require('./payments')
db.exec(`
CREATE TABLE IF NOT EXISTS study_time(uid TEXT,day INTEGER,used INTEGER,untilTime INTEGER,room TEXT,PRIMARY KEY(uid,day));
CREATE TABLE IF NOT EXISTS discussions(id INTEGER PRIMARY KEY,uid TEXT,topic TEXT,body TEXT,created INTEGER);
`)
function quota(uid,now=Math.floor(Date.now()/1000)){
 const day=Math.floor((now+19800)/86400)
 const row=one('SELECT * FROM study_time WHERE uid=? AND day=?',uid,day)
 const balance=900-(row?.used||0)
 const reserved=Math.max(0,(row?.untilTime||0)-now)
 return {day,balance,reserved,room:row?.room,remaining:balance+reserved,reset:(day+1)*86400-19800}
}
// Charge only the newly granted interval. A token cannot be revoked on disconnect.
function lease(uid,room,now){
 const q=quota(uid,now)
 check(!q.reserved||q.room===room,409)
 const ttl=Math.min(q.remaining,q.reset-now,30)
 check(ttl>0,410)
 run('INSERT OR REPLACE INTO study_time VALUES(?,?,?,?,?)',uid,q.day,900-q.balance+ttl-q.reserved,now+ttl,room)
 return {ttl,remaining:q.remaining}
}
function network({uid,body:{topic,message}}){
 check(can(uid,'premium'),403)
 check(['Careers','Projects','Mentor Q&A'].includes(topic))
 if(message!==undefined){
 check(typeof message==='string'&&message.trim()&&message.length<=500)
 limit('network:'+uid,6)
 run('INSERT INTO discussions(uid,topic,body,created) VALUES(?,?,?,?)',uid,topic,message.trim(),Date.now())
 }
 return all('SELECT id,body,created,uid=? AS mine FROM discussions WHERE topic=? ORDER BY id DESC LIMIT 60',uid,topic)
}
module.exports={lease,quota,network}
