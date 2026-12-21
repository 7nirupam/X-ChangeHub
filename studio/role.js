const {run,check,mock}=require('./db')
const [uid,role]=process.argv.slice(2)
check(!mock&&uid&&uid.length<=128&&['admin','mentor','user'].includes(role))
run('INSERT INTO members VALUES(?,?) ON CONFLICT(uid) DO UPDATE SET role=excluded.role',uid,role)
