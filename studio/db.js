const {DatabaseSync}=require('node:sqlite')
const db=new DatabaseSync(process.env.DB_FILE||'studio.db')
const run=(sql,...args)=>db.prepare(sql).run(...args)
const one=(sql,...args)=>db.prepare(sql).get(...args)
const all=(sql,...args)=>db.prepare(sql).all(...args)
function atomic(fn){
 db.exec('BEGIN IMMEDIATE')
 try{const result=fn();db.exec('COMMIT');return result}
 catch(e){db.exec('ROLLBACK');throw e}
}
function check(ok,status=400){if(!ok)throw Object.assign(new Error('Request rejected'),{status})}
const env=process.env
const mock=['development','test'].includes(env.NODE_ENV)&&env.DEMO==='1'
if(env.DEMO==='1'&&!mock)throw Error('Demo disabled')
db.exec(`
CREATE TABLE IF NOT EXISTS rooms(id TEXT PRIMARY KEY,start INTEGER);
CREATE TABLE IF NOT EXISTS visits(id TEXT,uid TEXT,seen INTEGER,seconds INTEGER,PRIMARY KEY(id,uid));
CREATE TABLE IF NOT EXISTS members(uid TEXT PRIMARY KEY,role TEXT DEFAULT 'user');
`)
const limits=new Map()
function limit(key,max,ms=60000){
 const now=Date.now()
 let bucket=limits.get(key)
 if(!bucket||bucket.end<=now)limits.set(key,bucket={end:now+ms,count:0})
 check(++bucket.count<=max,429)
}
module.exports={db,run,one,all,atomic,check,env,mock,limit}
