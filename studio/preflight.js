"use strict";
const {existsSync,accessSync,constants,readFileSync}=require("node:fs");
const path=require("node:path");
function issues(e=process.env){
  const problems=[];
  const need=(ok,label)=>{if(!ok)problems.push(label)};
  need(e.NODE_ENV==="production"&&e.DEMO==="0","Set NODE_ENV=production and DEMO=0");
  let origin;
  try{origin=new URL(e.STUDIO_ORIGIN)}catch{}
  need(origin?.protocol==="https:"&&origin.origin===e.STUDIO_ORIGIN,"Set STUDIO_ORIGIN to the HTTPS origin without a trailing slash");
  need(e.DB_FILE&&path.isAbsolute(e.DB_FILE),"Set DB_FILE to a persistent absolute path");
  if(e.DB_FILE)try{accessSync(existsSync(e.DB_FILE)?e.DB_FILE:path.dirname(e.DB_FILE),constants.W_OK)}catch{problems.push("Make the SQLite volume writable by the service user")}
  try{
    const credentials=JSON.parse(readFileSync(e.GOOGLE_APPLICATION_CREDENTIALS,"utf8"));
    need(credentials.type==="service_account" && credentials.private_key && credentials.client_email,"Mount valid Firebase Admin credentials");
    need(e.FIREBASE_PROJECT_ID && credentials.project_id===e.FIREBASE_PROJECT_ID,"Firebase project must match the mounted credential");
  }catch{problems.push("Mount readable Firebase Admin credentials")}
  need(e.RAZORPAY_MODE==="live" || e.FIREBASE_PROJECT_ID!=="xchangehub-f61be","Use a staging Firebase project for test billing");
  need(e.RAZORPAY_MODE!=="live" || e.FIREBASE_PROJECT_ID==="xchangehub-f61be","Use the XchangeHub project for live billing");
  const minutes=Number(e.SESSION_WINDOW_MINUTES||120);
  need(Number.isInteger(minutes)&&minutes>=15&&minutes<=720,"Session window must be between 15 and 720 minutes");
  need(["test","live"].includes(e.RAZORPAY_MODE)&&e.RAZORPAY_KEY_ID?.startsWith("rzp_"+e.RAZORPAY_MODE+"_"),"Configure matching Razorpay mode and key ID");
  for(const name of ["RAZORPAY_KEY_SECRET","RAZORPAY_WEBHOOK_SECRET","GEMINI_MODEL","GEMINI_API_KEY","SMTP_URL","SMTP_FROM"])need(e[name]?.trim(),"Configure "+name);
  for(const name of ["AGORA_APP_ID","AGORA_CERTIFICATE"])need(/^[a-f0-9]{32}$/i.test(e[name]||""),"Configure "+name);
  need(e.SHARED_VIDEO_USAGE==="1","Enable SHARED_VIDEO_USAGE for cross-client usage");
  need(existsSync(path.resolve(__dirname,"../build/web/index.html")),"Build the Flutter web release");
  return problems;
}
if(require.main===module){
 const missing=issues();
 for(const problem of missing)console.error("Missing · "+problem);
 if(missing.length)process.exitCode=1;
 else console.log("Configuration present. Provider acceptance tests still required.");
}
module.exports={issues};
