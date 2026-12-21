"use strict";
const {reserve,deny} = require("./access");
const {RtcTokenBuilder,RtcRole} = require("agora-token");
function signer(appId,certificate) {
  if (![appId,certificate].every(v=>typeof v==="string" && /^[a-f0-9]{32}$/i.test(v))) deny(503);
  return grant=>{
    const token=RtcTokenBuilder.buildTokenWithUid(appId,certificate,grant.channel,
      grant.rtcUid,RtcRole.PUBLISHER,grant.ttl,grant.ttl);
    if (!token) deny(503);
    return {...grant,appId,token};
  };
}
function handler({verify,db,sign}) {
  return async (req,res)=>{
    res.set("Cache-Control","no-store");
    try {
      if(req.method!=="POST") deny(405);
      const bearer=/^Bearer ([^\s]+)$/.exec(req.get("authorization")||"");
      if(!bearer) deny(401);
      const identity=await verify(bearer[1]).catch(()=>null);
      if(!identity?.uid) deny(401);
      const body=req.body;
      if(!body || Object.keys(body).length!==1 || !Object.hasOwn(body,"id")) deny(400);
      const result=await reserve(db,identity.uid,"exchange",body.id,sign());
      return res.status(200).json(result);
    } catch(e) {
      const status=[400,401,403,405,409,410,429].includes(e?.status)?e.status:503;
      return res.status(status).json({error:"Video unavailable"});
    }
  };
}
module.exports={handler,signer};
