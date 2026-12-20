import {firebaseProject} from "../functions/_shared/environment.ts";
import assert from "node:assert/strict";
Deno.test('staging requires a nonproduction Firebase audience',()=>{
 const live="https://upctrgobbtdcuedvgauo.supabase.co";
 const stage="https://other.supabase.co";
 assert.equal(firebaseProject(live,undefined),"xchangehub-f61be");
 assert.throws(()=>firebaseProject(live,"stage-test"));
 assert.throws(()=>firebaseProject(stage,"xchangehub-f61be"));
 assert.throws(()=>firebaseProject(stage,undefined));
 assert.equal(firebaseProject(stage,"stage-test"),"stage-test");
});
