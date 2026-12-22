import test from 'node:test';
import assert from 'node:assert/strict';
import {prepare} from './firebase-users.mjs';
const user={localId:'u',email:'u@example.invalid',disabled:true};
const doc={name:'projects/xchangehub-f61be/databases/(default)/documents/users/u',fields:{
 fullName:{stringValue:'Test'},skillsToTeach:{arrayValue:{values:[{stringValue:'Dart'}]}},
 xpPoints:{integerValue:'200'},admin:{booleanValue:true},premium:{booleanValue:true}}};
test('preserves profile data without promoting privileges',()=>{
 const {records:[r],report}=prepare([user],[doc]);
 assert.equal(report.disabled,1);
 assert.equal(r.profile.discoverable,false);
 assert.deepEqual(r.profile.teaches,['Dart']);
 assert.deepEqual(Object.keys(r.legacy),['xpPoints']);
});
test('quarantines conflicts and orphans',()=>{
 assert.equal(prepare([],[doc]).report.orphanProfiles,1);
 assert.equal(prepare([user],[{...doc,fields:{uid:{stringValue:'other'}}}]).records.length,0);
 assert.equal(prepare([user],[]).report.missingProfiles,1);
});
test('rejects duplicate emails and unexpected projects',()=>{
 assert.throws(()=>prepare([user,{localId:'b',email:'U@example.invalid'}],[]));
 assert.throws(()=>prepare([user],[{...doc,name:'other/users/u'}]));
});
