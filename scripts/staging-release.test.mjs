import {test} from 'node:test';
import assert from 'node:assert/strict';
import {plan,release} from './staging-release.mjs';
const env={STAGE_SUPABASE_REF:'a'.repeat(20),STAGE_FIREBASE_PROJECT:'xchangehub-staging'};
test('release and rollback are staging only, a rollback never pushes schema changes',()=>{
 assert.throws(()=>plan({...env,STAGE_FIREBASE_PROJECT:'xchangehub-f61be'},'release'));
 assert.throws(()=>plan({...env,STAGE_SUPABASE_REF:'upctrgobbtdcuedvgauo'},'release'));
 assert.equal(plan(env,'check').length,1);
 assert.equal(plan(env,'rollback').filter(c=>c[0]==='db'&&!c.includes('--dry-run')).length,0);
 assert.ok(plan(env,'release').every(c=>c.includes('--remote='+env.STAGE_SUPABASE_REF)));
});
test('deployment stops on failed checks and does not hide partial rollout',async()=>{
 const log=[];
 await assert.rejects(release(env,'release',async c=>{log.push(c);throw Error('bad migration')},async()=>[]));
 assert.equal(log.length,1);
 await assert.rejects(release(env,'rollback',async()=>{},async()=>['learning']),/verification failed/);
});
