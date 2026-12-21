"use strict";
const { createHash } = require("node:crypto");
const { FieldPath, FieldValue } = require("firebase-admin/firestore");

function parse(input) {
  if (!input || !/^[a-f0-9]{32}$/.test(input.id) || typeof input.id !== "string") return;
  const { title, body, all, emails } = input;
  if (typeof title !== "string" || !title.trim() || title.length > 70 ||
      typeof body !== "string" || !body.trim() || body.length > 300 ||
      typeof all !== "boolean" || !Array.isArray(emails) || emails.length > 25 ||
      all !== (emails.length === 0) ||
      emails.some(e => typeof e !== "string" || e.length > 254 || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(e))) return;
  return { title: title.trim(), body: body.trim(), all,
    emails: [...new Set(emails.map(e => e.toLowerCase()))] };
}

async function authorize(token, auth, staff) {
  if (!token) return;
  const user = await auth.verifyIdToken(token, true);
  if (!user.email_verified) return;
  const gate = await staff(token);
  if (gate?.access === "admin") return user.uid;
}

async function queue(db, id, content) {
  const ref = db.collection("pushCampaigns").doc(id);
  await db.runTransaction(async tx => {
    const old = await tx.get(ref);
    if (old.exists) return;
    tx.create(ref, { ...content, created: FieldValue.serverTimestamp(), accepted: 0, failed: 0, status: "queued" });
    tx.create(ref.collection("pages").doc("0"), { cursor: null });
  });
}

function deviceId(uid, token) {
  return createHash("sha256").update(uid + ":" + token).digest("hex");
}

async function dispatch(docs, campaign, event, messaging) {
  const rows = [];
  for (const doc of docs) {
    const {uid, token} = doc.data();
    if (doc.id !== deviceId(uid, token) || (!campaign.all && !campaign.users.includes(uid))) continue;
    rows.push({doc, message: {token, data: {uid, event, title: campaign.title, body: campaign.body},
      android: {priority: "high", ttl: 86400000}}});
  }
  if (!rows.length) return {accepted:0, failed:0};
  const result = await messaging.sendEach(rows.map(row => row.message));
  await Promise.all(result.responses.map((r,i) => {
    if (["messaging/registration-token-not-registered", "messaging/invalid-registration-token"].includes(r.error?.code))
      return rows[i].doc.ref.delete();
  }));
  return {accepted:result.successCount, failed:result.failureCount};
}

async function deliver(db, page, messaging) {
  const parent = page.ref.parent.parent;
  const campaign = (await parent.get()).data();
  if (!campaign || campaign.status === "complete") return;
  const lease = await db.runTransaction(async tx => {
    const state = (await tx.get(page.ref)).data();
    if (state.done) return false;
    if (state.until > Date.now()) throw Error("Page busy");
    tx.update(page.ref, {until: Date.now()+150000});
    return true;
  });
  if (!lease) return;
  let q = db.collection("pushDevices");
  if (!campaign.all) q = q.where("uid","in",campaign.users);
  q = q.orderBy(FieldPath.documentId()).limit(100);
  if (page.data().cursor) q = q.startAfter(page.data().cursor);
  const {docs} = await q.get();
  const counts = await dispatch(docs,campaign,parent.id,messaging);
  const batch = db.batch();
  batch.update(page.ref,{done:true,...counts});
  const more = docs.length === 100;
  batch.update(parent,{accepted:FieldValue.increment(counts.accepted),failed:FieldValue.increment(counts.failed),
    status:more ? "sending" : "complete"});
  if (more) batch.create(page.ref.parent.doc(String(Number(page.id)+1)),{cursor:docs.at(-1).id});
  await batch.commit();
}
module.exports = {parse,authorize,queue,deviceId,dispatch,deliver};
