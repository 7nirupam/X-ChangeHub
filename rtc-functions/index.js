"use strict";
const { onRequest } = require("firebase-functions/v2/https");
const { defineSecret } = require("firebase-functions/params");
const { initializeApp } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore } = require("firebase-admin/firestore");
const { handler, signer } = require("./handler");
initializeApp();
const certificate = defineSecret("AGORA_CERTIFICATE");
exports.exchangeVideo = onRequest({
  region: "asia-south1", minInstances: 0, maxInstances: 2, timeoutSeconds: 15,
  memory: "256MiB", secrets: [certificate], cors: false,
}, handler({
  db: getFirestore(),
  verify: token => getAuth().verifyIdToken(token, true),
  sign: () => signer("b4b9da6f598940fa8ccf8d757a3ca323",certificate.value()),
}));
const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const push = require("./push");
const run = {region:"asia-south1",maxInstances:2,timeoutSeconds:120};
exports.announce = onRequest({...run,timeoutSeconds:20}, async (req,res) => {
  if(req.method !== "POST") return res.sendStatus(405);
  const token = /^Bearer (\S+)$/.exec(req.get("authorization") || "")?.[1];
  try {
    const host = process.env.GCLOUD_PROJECT === "xchangehub-f61be"
      ? "upctrgobbtdcuedvgauo.supabase.co" : process.env.XCH_STAGE_HOST;
    if (!/^[a-z]{20}\.supabase\.co$/.test(host)) return res.sendStatus(503);
    const actor = await push.authorize(token,getAuth(),async bearer => {
      const r = await fetch("https://"+host+"/functions/v1/staff",{
        method:"POST",headers:{Authorization:"Bearer "+bearer,"Content-Type":"application/json"},
        body:JSON.stringify({action:"access"}),signal:AbortSignal.timeout(7000),redirect:"error"});
      return r.ok ? r.json() : null;
    });
    if (!actor) return res.sendStatus(403);
    const data = push.parse(req.body);
    if (!data) return res.sendStatus(400);
    const {emails,...content} = data;
    const targets = data.all ? [] : (await getAuth().getUsers(emails.map(email=>({email})))).users;
    if (targets.length !== emails.length || targets.some(u=>u.disabled)) return res.sendStatus(422);
    await push.queue(getFirestore(),actor+"_"+req.body.id,{...content,actor,users:targets.map(u=>u.uid)});
    return res.status(202).json({queued:true});
  } catch(e) { return res.sendStatus(e.code?.startsWith("auth/") ? 403 : 503); }
});
exports.exchangeAlert = onDocumentCreated({...run,retry:true,document:"skill_exchanges/{exchange}"}, async event => {
  const row = event.data.data();
  if (row.status !== "pending" || typeof row.teacherId !== "string" || !row.teacherId ||
      row.teacherId.length > 128 || row.teacherId === row.requesterId || event.params.exchange.length > 300) return;
  await push.queue(getFirestore(),"exchange_"+event.params.exchange,{
    all:false,users:[row.teacherId],title:"New exchange request",
    body:"Open XchangeHub to review your new skill exchange request."});
});
exports.sendPushPage = onDocumentCreated({...run,retry:true,document:"pushCampaigns/{campaign}/pages/{page}"},
  event => push.deliver(getFirestore(),event.data,getMessaging()));
