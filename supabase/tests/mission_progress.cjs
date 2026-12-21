const assert = require('node:assert/strict');

module.exports = async (db, member, other) => {
  const call = async (cmd, id = member) =>
    (await db.query('select coach_session($1,$2) as result', [id, cmd])).rows[0].result;
  await db.query('insert into career_paths(user_id,payload) values ($1,$2)',
    [member, {profile: {goal: 'DevOps', rank: ['Projects']}}]);
  const item = {question:'Choose', choices:['a','b','c','d'], answer:0, why:'Reason'};
  for (let stage = 0; stage < 5; stage++) {
    const begin = await call({op:'begin',kind:'lesson'});
    assert.ok(begin.lease, JSON.stringify(begin));
    await call({op:'save',kind:'lesson',lease:begin.lease,used:100,
      output:{title:'Lesson '+stage, quiz:[item,item,item]}});
    const resume = await call({op:'view'});
    assert.equal(resume.stage, stage);
    assert.equal(resume.lesson.title,'Lesson '+stage);
    assert.equal(resume.lesson.quiz[0].answer, undefined);
    const grade = {op:'grade',revision:resume.revision,answers:[0,1,0]};
    await call(grade);
    assert.equal((await call({op:'view'})).lesson.passed,true);
    assert.ok((await call(grade)).stale);
    const review = await call({op:'begin',kind:'review'});
    assert.ok(review.lease, JSON.stringify(review));
    const save = {op:'save',kind:'review',lease:review.lease,used:60,text:'Evidence',
      output:{pass:true,feedback:'Complete',next:'Next'}};
    await call(save);
    assert.ok((await call(save)).stale);
    const after = await call({op:'view'});
    assert.equal(after.stage,stage+1);
    assert.equal(after.progress.length,stage+1);
    assert.equal(after.lesson,null);
    assert.equal(after.sessionLeft,1000-(stage+1)*160);
    assert.equal(after.weekLeft,9000-(stage+1)*160);
    const free=await call({op:'view'},other); assert.equal(free.freeChat,true); assert.equal(free.lesson,undefined); assert.equal(free.progress,undefined);
  }
  console.log('PASS five missions, resume, grading, replay protection and token accounting');
};
