import {plan} from './private-profile-migration.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
test('atomic profile move only masks email and guards concurrent edits',()=>{
 const root='projects/xchangehub-f61be/databases/(default)/documents';
 const email={stringValue:'a@example.invalid'};
 const row={name:root+'/users/abc',fields:{email,fullName:{stringValue:'A'}},updateTime:'time'};
 const [copy,mask]=plan([row,{fields:{}}]);
 assert.deepEqual(copy,{update:{name:root+'/privateContacts/abc',fields:{email}},currentDocument:{exists:false}});
 assert.deepEqual(mask,{update:{name:row.name,fields:{}},updateMask:{fieldPaths:['email']},currentDocument:{updateTime:'time'}});
 assert.throws(()=>plan([{...row,name:root+'/other/abc'}]));
 assert.throws(()=>plan(Array(251).fill(row)));
});
