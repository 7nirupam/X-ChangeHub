import assert from "node:assert/strict";
import {quality} from "../functions/learning/index.ts";
Deno.test("client call metrics have fixed bounds, omit identifiers and media",()=>{
 const stats={joined:true,sampled:true,joinMs:870,seconds:350,rejoins:1,loss:2,delay:34};
 assert.deepEqual(quality({...stats,email:"private",audio:"private",room:"private"}),stats);
 for(const change of [{joined:1},{loss:101},{delay:-1},{seconds:9999999},{rejoins:2.2},{joinMs:NaN}]) assert.equal(quality({...stats,...change}),null);
});
