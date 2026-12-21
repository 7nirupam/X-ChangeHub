import assert from 'node:assert/strict';
import {mentor,valid,generate,quiz} from '../functions/_shared/coach.ts';
const question={question:'Pick one',choices:['a','b','c','d'],answer:1,why:'Reason'};
const lesson={path:['audit','lab','project','interview','apply'],title:'AWS',lesson:'Read',challenge:'Deploy',rubric:'Explain',quiz:[question,question,question]};
Deno.test('mentor blocks invalid grading and missing consent',async()=>{
 assert.equal((await mentor('u',{kind:'grade',answers:[4,1,1],revision:1})).status,400);
 assert.equal((await mentor('u',{kind:'chat',text:'help'})).status,400);
 assert.ok(!valid('lesson',{...lesson,quiz:[question]}));
 assert.ok(!valid('review',{pass:'yes',next:'next',feedback:'ok'}));
});
Deno.test('server filters model output, forwards preferences and enforces membership',async()=>{
 const fetch=globalThis.fetch;
 const old=Deno.env.get('JARVISLABS_API_KEY');
 Deno.env.set('JARVISLABS_API_KEY','fixture');
 let calls=0;
 try{
 globalThis.fetch=async (url,opts)=>{
 const body=JSON.parse(String(opts?.body));
 if(String(url).includes('coach_session')){
  assert.equal(body.actor,'u');
  if(body.cmd.op==='begin')return Response.json({lease:'test',budget:245,profile:{goal:'AWS',rank:['Project']},stage:0});
  if(body.cmd.op==='save'){
   assert.equal(body.cmd.used,138);assert.equal(body.cmd.output.passed,undefined);
   assert.equal(body.cmd.output.quiz[0].extra,undefined);
   return Response.json({stage:0});
  }
  return Response.json({denied:true});
 }
 if(String(url).includes('learning_day'))return Response.json({date:'2026-12-19',done:[]});
 assert.ok(String(url).startsWith('https://models.jarvislabs.net/v1/chat/completions'));
 assert.equal(body.max_tokens,245);calls++;assert.ok(body.messages[1].content.includes('Project'));
 return Response.json({usage:{completion_tokens:138},choices:[{finish_reason:"stop",message:{content:JSON.stringify({...lesson,passed:true,quiz:lesson.quiz.map(q=>({...q,extra:true}))})}}]});
 };
 assert.equal((await mentor('u',{kind:'view',provider:'jarvislabs'})).status,403);
 assert.equal((await mentor('u',{kind:'lesson',provider:'jarvislabs',consent:true})).status,200);
 assert.equal(calls,1);
 assert.equal((await quiz('u',{date:'2000-01-01',choice:0})).status,400);
 }finally{globalThis.fetch=fetch;if(old===undefined)Deno.env.delete('JARVISLABS_API_KEY');else Deno.env.set('JARVISLABS_API_KEY',old);}
});
