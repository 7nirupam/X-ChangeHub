const assert = require('node:assert/strict');
module.exports = async ({db,staff,a,b,c,x}) => {
  const inbox = async (actor,cmd) => (await db.query(
    'select member_inbox($1,$2) as result',[actor,JSON.stringify(cmd)]
  )).rows[0].result;
  assert.ok((await inbox(c,{action:'thread',id:x})).missing);
  assert.equal((await inbox(b,{action:'thread',id:x})).messages[0].body,'Done');
  assert.ok((await staff({action:'reply',id:x,revision:0,reply:'stale',status:'Open'})).conflict);
  const post = {action:'network',topic:'Mentor Q&A'};
  assert.ok((await inbox(a,post)).denied);
  const [first] = await inbox(c,{...post,message:'Question'});
  assert.ok((await inbox(c,{...post,id:first.id,topic:'Careers'})).missing);
  const [reply] = await inbox(c,{...post,id:first.id,message:'Reply'});
  assert.ok((await inbox(c,{...post,id:reply.id,message:'nested'})).missing);
  assert.equal((await inbox(c,post))[0].replies,1);
  await inbox(c,{action:'support',message:'Need help'});
  const [ticket] = await inbox(c,{action:'mySupport'});
  const follow={action:'followUp',id:ticket.id,message:'Additional detail',revision:0};
  assert.ok((await inbox(c,follow)).reference);
  assert.ok((await inbox(c,follow)).conflict);
  assert.equal((await staff({action:'thread',id:ticket.id})).messages[0].staff,false);
  for(let i=0;i<9;i++) await inbox(c,{...post,message:'Post'});
  assert.ok((await inbox(c,{...post,message:'Extra'})).limited);
  if(!process.env.XCH_SCALE) return;
  await db.exec(`reset role;
    insert into auth.users(id,email) select md5(i::text)::uuid,'member'||i||'@example.invalid' from generate_series(1,10000) i;
    insert into profiles(id,display_name) select md5(i::text)::uuid,'Member '||i from generate_series(1,10000) i;
    insert into support_tickets(user_id,payload) select md5(i::text)::uuid,'{"message":"Example request"}' from generate_series(1,10000) i;
    insert into discussions(user_id,payload) select md5(i::text)::uuid,'{"topic":"Careers","body":"Example post"}' from generate_series(1,10000) i;
    analyze; set role service_role;`);
  const page=(section,offset=0,query='')=>staff({action:'dashboard',section,offset,query});
  const one=await page('users'), two=await page('users',25);
  assert.equal(one.members,10003);
  assert.equal(one.users.length,26);
  assert.equal(one.tickets.length,0);
  assert.equal(one.users[25].id,two.users[0].id);
  assert.equal((await page('users',0,'member9999@')).users.length,1);
  for(const [name,fn] of Object.entries({
    members:()=>page('users').then(x=>x.users),
    tickets:()=>page('tickets').then(x=>x.tickets),
    feed:()=>inbox(c,{action:'network',topic:'Careers'})
  })){
    const times=[];
    for(let i=0;i<100;i++){
      const start=performance.now();
      const result=await fn();
      times.push(performance.now()-start);
      assert.equal(result.length,26);
    }
    times.sort((a,b)=>a-b);
    console.log(name,'100 sequential reads, p50/p95 ms',times[49].toFixed(2),times[94].toFixed(2));
  }
};
