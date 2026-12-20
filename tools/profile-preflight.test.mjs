import test from 'node:test';
import assert from 'node:assert/strict';
import {summarize} from './profile-preflight.mjs';
test('counts public fields and handle conflicts without returning identities',()=>{
const sample=['Kai','kai','KAI','a/b','',null,'ok'].map(name=>({fields:{username:{stringValue:name},email:{stringValue:name?'private@example.invalid':''}}}));
assert.deepEqual(summarize(sample),{profiles:7,emailFields:5,invalidHandles:3,duplicateHandles:1});
});
