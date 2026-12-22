import {checkTarget,probe} from './availability.mjs';
import {spawnSync} from 'node:child_process';
import {pathToFileURL} from 'node:url';

const names=['staff','learning','my-profile','razorpay-webhook'];
export function plan(env,mode){
 const ref=env.STAGE_SUPABASE_REF;
 checkTarget('staging',ref);
 const project=env.STAGE_FIREBASE_PROJECT;
 if(!project||!/^xchangehub-stag[a-z0-9-]*[a-z0-9]$/.test(project)||project.length>30) throw Error('A dedicated staging Firebase project is required');
 if(!['check','release','rollback'].includes(mode))throw Error('Invalid operation');
 const remote='--remote='+ref;
 const commands=[['db','push',remote,'--dry-run','--skip-vault']];
 if(mode==='check')return commands;
 if(mode==='release'){
   commands.push(['secrets','set','XCH_FIREBASE_PROJECT='+project,remote,'--yes']);
   commands.push(['db','push',remote,'--skip-vault','--yes']);
 }
 commands.push(...names.map(n=>['functions','deploy',n,remote,'--use-api','--no-verify-jwt','--yes']));
 return commands;
}
export async function release(env,mode,execute,verify){
 const commands=plan(env,mode);
 for(const args of commands)await execute(args);
 if(mode!=='check'){
   const failed=await verify({mode:'staging',ref:env.STAGE_SUPABASE_REF});
   if(failed.length)throw Error('Staging verification failed for '+failed.join(', '));
 }
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href){
 const mode=process.argv[2]??'check';
 await release(process.env,mode,args=>{
   const r=spawnSync('supabase',args,{stdio:'inherit',shell:false});
   if(r.status!==0)throw Error('Release halted. Check the migration or function log.');
 },probe);
}
