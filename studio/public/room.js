class VideoRoom{
 tracks=[]
 async leave(){
 this.closed=true
 clearTimeout(this.timer)
 this.tracks.forEach(t=>t.close())
 this.client?.removeAllListeners()
 await this.client?.leave()
 }
 async join(kind,id){
 const issue=()=>api('video',{kind,id})
 const data=await issue()
 main.innerHTML='<section><h2>Video room · '+data.quality+'</h2><p id="state"></p><div id="grid"></div><div id="controls"></div></section>'
 const state=document.querySelector('#state'),grid=document.querySelector('#grid')
 function button(label,fn){const b=document.createElement('button');b.textContent=label;b.onclick=()=>attempt(()=>fn(b));document.querySelector('#controls').append(b)}
 button('Leave',home)
 if(data.mock){state.textContent='Demo room · media simulated';return}
 if(!window.AgoraRTC)await script('sdk.js')
 const client=this.client=AgoraRTC.createClient({mode:data.live?'live':'rtc',codec:'vp8'})
 if(data.live)await client.setClientRole(data.host?'host':'audience')
 function tile(uid){let el=document.getElementById('tile'+uid);if(!el){el=document.createElement('div');el.className='tile';el.id='tile'+uid;grid.append(el)}return el}
 client.on('connection-state-change',s=>state.textContent=s)
 client.on('user-published',(u,type)=>attempt(async()=>{await client.subscribe(u,type);if(type==='audio')u.audioTrack.play();else u.videoTrack.play(tile(u.uid))}))
 const remove=u=>document.getElementById('tile'+u.uid)?.remove()
 client.on('user-left',remove)
 client.on('user-unpublished',(u,t)=>{if(t==='video')remove(u)})
 await client.join(data.appId,data.channel,data.token,data.rtcUid)
 if(this.closed)return client.leave()
 const renew=async ttl=>{
 if(this.closed)return
 this.timer=setTimeout(async()=>{
 try{if(ttl<=1)throw Error('Session ended.');const next=await issue();await client.renewToken(next.token);renew(next.ttl)}
 catch(e){await this.leave();state.textContent=e.message}
 },Math.max(1,ttl-15)*1000)}
 renew(data.ttl)
 if(!data.host)return
 try{this.tracks=await AgoraRTC.createMicrophoneAndCameraTracks({},{encoderConfig:data.quality})}
 catch{throw Error('Allow camera and microphone access over HTTPS, then rejoin.')}
 if(this.closed)return this.leave()
 const [mic,cam]=this.tracks
 cam.play(tile('local'))
 await client.publish([mic,cam])
 for(const [name,t] of [['Mic',mic],['Camera',cam]])button(name+' off',async b=>{await t.setMuted(!t.muted);b.textContent=name+(t.muted?' on':' off')})
 let share
 const stop=async b=>{if(!share)return;const old=share;share=null;await client.unpublish(old);old.close();await client.publish(cam);cam.play(tile('local'));b.textContent='Share screen'}
 button('Share screen',async b=>{
 if(share)return stop(b)
 share=await AgoraRTC.createScreenVideoTrack({encoderConfig:data.quality},'disable')
 if(this.closed)return share.close()
 this.tracks.push(share)
 share.on('track-ended',()=>attempt(()=>stop(b)))
 await client.unpublish(cam)
 await client.publish(share)
 share.play(tile('local'));b.textContent='Stop sharing'
 })
 }
}
