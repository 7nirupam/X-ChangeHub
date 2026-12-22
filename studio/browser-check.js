const assert=require("node:assert/strict");
const {chromium}=require("playwright-core");
Object.assign(process.env,{NODE_ENV:"test",DEMO:"0",DB_FILE:":memory:"});
const server=require("./server");
async function check(){
 const browser=await chromium.launch({channel:"chrome",args:["--use-fake-device-for-media-stream","--use-fake-ui-for-media-stream"]});
 try{
 const page=await browser.newPage();
 const base="http://127.0.0.1:"+server.address().port;
 await page.goto(base+"/",{timeout:60000});
 await page.locator("flt-semantics-placeholder").first().evaluate(el=>el.click(),null,{timeout:45000});
 await page.getByText("Welcome Back!",{exact:false}).first().waitFor({timeout:30000});
 console.log("Flutter sign-in screen rendered");
 await page.goto(base+"/studio/");
 await page.getByText("Sign in with X-ChangeHub").waitFor();
 await page.addScriptTag({url:base+"/studio/sdk.js"});
 for(const encoderConfig of ["480p","720p"]){
 const kinds=await page.evaluate(async encoderConfig=>{
 const tracks=await AgoraRTC.createMicrophoneAndCameraTracks({},{encoderConfig});
 try{
 for(const track of tracks){
 await track.setMuted(true);
 await track.setMuted(false);
 }
 return tracks.map(track=>track.getMediaStreamTrack().kind);
 }finally{tracks.forEach(track=>track.close())}
 },encoderConfig);
 assert.deepEqual(kinds,["audio","video"]);
 console.log("Agora local fake devices and mute passed",encoderConfig);
 }
 }finally{await browser.close()}
}
server.listen(0,"127.0.0.1",()=>check().catch(e=>{console.error(e.message);process.exitCode=1}).finally(()=>server.close()));
