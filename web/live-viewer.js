// Receive-only. The app supplies a short-lived, event-scoped audience grant.
(() => {
  let sdk;
  function load() {
    if (window.AgoraRTC) return Promise.resolve(window.AgoraRTC);
    return sdk ??= new Promise((resolve, reject) => {
      const s = document.createElement('script');
      s.crossOrigin = 'anonymous';
      s.integrity = 'sha384-qKbHNYhP12HKDP+GUAj4aBx6fspVqtEZ11pqxsO/3RERcARuvD4Sg3hPxxu6HhVS';
      s.src = 'https://cdn.jsdelivr.net/npm/agora-rtc-sdk-ng@4.24.10/AgoraRTC_N-production.full.js';
      s.onload = () => resolve(window.AgoraRTC);
      s.onerror = () => {sdk = null; reject(Error('Video unavailable'));};
      document.head.append(s);
    });
  }
  window.xchViewer = (root) => {
    const el = (name, parent, css, text='') => {
      const n = document.createElement(name);
      n.style.cssText=css; n.textContent=text; parent.append(n); return n;
    };
    root.style.cssText='position:relative;display:block;width:100%;height:100%;background:black;color:white;font:15px system-ui';
    const grid=el('div',root,'position:absolute;inset:0;display:grid;gap:2px;grid-auto-rows:minmax(0,1fr);overflow:auto');
    const status=el('div',root,'position:absolute;top:45%;width:100%;text-align:center;pointer-events:none','Connecting…');
    const bar=el('div',root,'position:absolute;bottom:10px;right:12px;display:flex;gap:8px');
    const button=(label)=>el('button',bar,'padding:12px 15px;border:1px solid #ffffff66;border-radius:24px;background:#181930dd;color:white;font:600 14px system-ui;cursor:pointer',label);
    const sound=button('Enable sound'),full=button('Fullscreen');
    const tiles=new Map();
    let client,closed=false,audio=false;
    const layout=()=>{
      grid.style.gridTemplateColumns='repeat('+Math.min(Math.max(1,tiles.size),Math.max(1,Math.ceil(Math.sqrt(tiles.size*root.clientWidth/Math.max(1,root.clientHeight)*0.5625))))+',minmax(0,1fr))';
      if(tiles.size<=1)grid.style.gridTemplateColumns='1fr';
      grid.style.gridAutoRows=tiles.size>4?'minmax(160px,1fr)':'minmax(0,1fr)';
      status.textContent=tiles.size?'':'Waiting for a presenter';
    };
    const observer=new ResizeObserver(layout);observer.observe(root);
    const toggle=()=>{full.textContent=document.fullscreenElement===root?'Exit fullscreen':'Fullscreen';};
    document.addEventListener('fullscreenchange',toggle);
    full.onclick=async()=>{
      try{
        if(document.fullscreenElement===root)await document.exitFullscreen();
        else if(root.requestFullscreen)await root.requestFullscreen();
        else if(root.querySelector('video')?.webkitEnterFullscreen)root.querySelector('video').webkitEnterFullscreen();
        else throw Error();
      }catch{status.textContent='Fullscreen unavailable. Expand the browser window.';}
    };
    sound.onclick=()=>{
      audio=!audio;
      for(const u of client?.remoteUsers??[])if(u.audioTrack)audio?u.audioTrack.play():u.audioTrack.stop();
      sound.textContent=audio?'Mute':'Enable sound';
    };
    const remove=(u,type)=>{
      if(type==='audio')return;
      tiles.get(u.uid)?.remove();tiles.delete(u.uid);layout();
    };
    return {
      async join(raw){
        const g=JSON.parse(raw);
        if(g.host!==false||!g.live)throw Error('Viewer access required');
        const rtc=await load();
        if(closed)return;
        client=rtc.createClient({mode:'live',codec:'vp8'});
        client.on('user-unpublished',remove);
        client.on('user-left',u=>remove(u));
        client.on('user-published',async(u,type)=>{
          if(closed||!['video','audio'].includes(type))return;
          try{
            await client.subscribe(u,type);
            if(closed)return;
            if(type==='audio'){if(audio)u.audioTrack?.play();return;}
            if(!u.videoTrack)return;
            remove(u);
            const tile=el('div',grid,'min-height:0;min-width:0;overflow:hidden');
            tiles.set(u.uid,tile);layout();
            u.videoTrack.play(tile,{fit:'contain'});
          }catch{if(!closed)status.textContent='Stream interrupted. Leave and rejoin.';}
        });
        await client.setClientRole('audience');
        if(closed)return;
        await client.join(g.appId,g.channel,g.token,g.rtcUid);
        if(closed)await client.leave();else layout();
      },
      async renew(token){if(!closed)await client.renewToken(token);},
      close(){
        closed=true;observer.disconnect();document.removeEventListener('fullscreenchange',toggle);
        if(document.fullscreenElement===root)document.exitFullscreen().catch(()=>{});
        client?.leave().catch(()=>{});root.replaceChildren();tiles.clear();
      }
    };
  };
})();
