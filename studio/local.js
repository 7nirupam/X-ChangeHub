// Always start a fresh loopback-only instance, even if a production .env exists.
Object.assign(process.env,{NODE_ENV:"development",DEMO:"1",DB_FILE:":memory:",RAZORPAY_MODE:"test",SHARED_VIDEO_USAGE:"0"});
for(const k of Object.keys(process.env))if(/^(AGORA_|RAZORPAY_KEY|RAZORPAY_WEBHOOK|SMTP_|GEMINI_|GOOGLE_APPLICATION_CREDENTIALS)/.test(k))delete process.env[k];
require("./seed");
const server=require("./server");
server.listen(Number(process.env.LOCAL_STUDIO_PORT||8791),"127.0.0.1",()=>{
 console.log("Local Studio · demo data only · http://127.0.0.1:"+server.address().port+"/studio/");
});
