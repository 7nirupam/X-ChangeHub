import {test} from 'node:test';
import assert from 'node:assert/strict';
import {probe,notify,checkTarget} from './availability.mjs';
test('two failures are required, unexpected responses are rejected',async()=>{
 let calls=0;
 const failed=await probe({pause:async()=>{},request:async(url,o)=>{
  calls++;
  assert.equal(o.body,'{}');
  if(calls===1)throw Error('timeout');
  if(url.endsWith('staff'))return Response.json({error:'gateway'},{status:401});
  return Response.json({error:'Request rejected'},{status:url.endsWith('webhook')?403:401});
 }});
 assert.equal(calls,7);assert.deepEqual(failed,['staff']);
});
test('no outgoing messages by default and destination errors are redacted',async()=>{
 const env={XCH_TELEGRAM_TOKEN:'test',XCH_TELEGRAM_CHAT:'123'};
 const crash=async()=>{throw Error('sensitive');};
 assert.equal(await notify(['learning'],{},crash),false);
 assert.equal(await notify([],env,crash),false);
 await assert.rejects(notify(['staff'],env,crash),/Could not deliver notification/);
 assert.equal(await notify(['learning'],env,async(_,options)=>{
  assert.equal(options.redirect,'error');
  assert.equal(JSON.parse(options.body).chat_id,'123');
  return Response.json({ok:true});
 }),true);
});
test('staging cannot select live project or arbitrary URLs',()=>{
 assert.throws(()=>checkTarget('staging','upctrgobbtdcuedvgauo'));
 assert.throws(()=>checkTarget('staging','https://example.invalid'));
 checkTarget('staging','aaaaaaaaaaaaaaaaaaaa');
});
