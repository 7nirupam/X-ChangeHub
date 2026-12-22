const live = 'upctrgobbtdcuedvgauo';
const routes = new Map([['learning',401],['staff',401],['mobile-push',401],['my-profile',401],['razorpay-webhook',403]]);
export function checkTarget(mode,ref){
 if (mode==='production' && ref===live)return;
 if (mode==='staging' && /^[a-z]{20}$/.test(ref) && ref!==live)return;
 throw Error('Environment and project reference do not match');
}
export async function probe({mode='production',ref=live,request=fetch,pause=ms=>new Promise(r=>setTimeout(r,ms))}={}){
 checkTarget(mode,ref);
 const failures=[];
 for(const [name,status] of routes){
  let ok=false;
  for(let attempt=0;attempt<2;attempt++){
   if(attempt)await pause(5000);
   const start=performance.now();
   try{
    const r=await request('https://'+ref+'.supabase.co/functions/v1/'+name,{
     method:'POST',headers:{'Content-Type':'application/json'},body:'{}',redirect:'error',signal:AbortSignal.timeout(12000)
    });
    if(r.status===status && (await r.json()).error==='Request rejected'){
     ok=true;
     console.log(name+' matched HTTP '+status+' in '+Math.round(performance.now()-start)+' ms');
     break;
    }
   }catch{/* Never copy vendor response bodies, credentials or exception text into alerts. */}
  }
  if(!ok)failures.push(name);
 }
 return failures;
}
export async function notify(failures,env,request=fetch){
 if(!failures.length)return false;
 if(!failures.every(f=>routes.has(f))) throw Error('Unknown service');
 const text='XchangeHub · two consecutive availability failures for '+failures.join(', ')+'. Check function status and the Operations inbox.';
 const {XCH_TELEGRAM_TOKEN:token,XCH_TELEGRAM_CHAT:chat}=env;
 if(!token&&!chat)return false;
 if(!token||!chat)throw Error('Incomplete alert configuration');
 try{
  const result=await request('https://api.telegram.org/bot'+token+'/sendMessage',{
   method:'POST',redirect:'error',signal:AbortSignal.timeout(10000),
   headers:{'Content-Type':'application/json'},body:JSON.stringify({chat_id:chat,text})
  });
  if(result.ok&&(await result.json()).ok===true)return true;
 }catch{}
 throw Error('Could not deliver notification');
}
