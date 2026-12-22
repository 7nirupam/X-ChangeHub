import p from 'npm:pg@8';
const pool=new p.Pool({user:"postgres",database:"postgres",host:Deno.env.get("STAGE_SOCKET"),max:12});
export const cors={};
export const reply=(status:number,body:unknown={})=>Response.json(body,{status});
export async function identity(r:Request){
 const uid=r.headers.get("x-fixture");
 return uid&&/^[0-9]{1,5}$/.test(uid)?{uid,token:"",verified:false,email:"fixture@example.invalid"}:null;
}
export async function api(path:string,_method?:string,b:any={}){
 if(path.startsWith("/rest/v1/identity_map?"))return (await pool.query("select user_id from identity_map where firebase_uid=$1",[path.split("eq.")[1]])).rows;
 if(path==="/rest/v1/rpc/study_tools")return (await pool.query("select study_tools($1,$2) as data",[b.member_id,b.cmd])).rows[0].data;
 if(path==="/rest/v1/rpc/member_inbox")return (await pool.query("select member_inbox($1,$2) as data",[b.actor,b.cmd])).rows[0].data;
 throw Error("Unsupported fixture route");
}
