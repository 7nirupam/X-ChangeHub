"use strict";
const { createHash } = require("node:crypto");
const digest = value => createHash("sha256").update(value).digest("hex");
function deny(status) {
  throw Object.assign(new Error("Video access denied"), { status });
}
function exchangeRoom(uid, id, data) {
  const a = data?.requesterId, b = data?.teacherId;
  if (!["accepted", "inProgress"].includes(data?.status) ||
      typeof a !== "string" || typeof b !== "string" || !a || !b ||
      a === b || (uid !== a && uid !== b)) deny(403);
  // A participant change must never admit a third user to the old channel.
  return "exchange:" + digest(JSON.stringify([id, a, b]));
}
function balance(row, now) {
  const day = Math.floor((now + 19800) / 86400);
  const current = row?.day === day;
  const used = current ? row.used : 0;
  const reserved = current ? Math.max(0, row.until - now) : 0;
  return { day, used, reserved, remaining: 900 - used + reserved,
    reset: (day + 1) * 86400 - 19800 };
}
function allocate(row, now, room) {
  const q = balance(row, now);
  if (row?.last > now - 3) deny(429);
  if (q.reserved && row.room !== room) deny(409);
  const premium = row?.premiumUntil > now * 1000;
  const ttl = premium ? Math.min(120, Math.ceil(row.premiumUntil / 1000) - now)
    : Math.min(60, q.remaining, q.reset - now);
  if (ttl <= 0) deny(410);
  return {
    grant: {ttl, remaining: premium ? null : q.remaining, quality: premium ? "720p" : "480p"},
    update: premium ? {last:now} : {day:q.day, room, last:now, until:now+ttl, used:q.used+ttl-q.reserved},
  };
}
function usage(db,uid) {
  return db.collection("rtc_usage").doc(digest(uid));
}
// Sign before committing so signer errors never consume the allowance.
async function reserve(db,uid,kind,id,sign) {
  if (typeof id !== "string" || !/^[\w-]{1,100}$/.test(id) ||
      !["exchange","batch"].includes(kind)) deny(400);
  const source = db.collection(kind === "exchange" ? "skill_exchanges" : "batches").doc(id);
  const ref = usage(db,uid);
  return db.runTransaction(async tx => {
    const now = Math.floor(Date.now()/1000);
    const data = (await tx.get(source)).data();
    let room;
    if (kind === "exchange") room = exchangeRoom(uid,id,data);
    else {
      if (!["open","ongoing","closed"].includes(data?.status) ||
          !(uid === data.tutorId || (Array.isArray(data.enrolledStudentIds) && data.enrolledStudentIds.includes(uid)))) deny(403);
      room = "batch:"+id+":"+Math.floor(now/86400);
    }
    const row = (await tx.get(ref)).data();
    const {grant,update} = allocate(row,now,room);
    const result = sign({ ...grant, channel:digest(room).slice(0,40),
      rtcUid:parseInt(digest(uid).slice(0,8),16)||1, live:false,host:true,mock:false });
    tx.set(ref,update,{merge:true});
    return result;
  });
}
module.exports = {reserve,usage,balance,allocate,exchangeRoom,deny};
