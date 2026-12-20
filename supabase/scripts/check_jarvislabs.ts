// Manual, billed smoke check. Uses only synthetic data and never touches the database.
import {generate} from "../functions/_shared/coach.ts";
if(!Deno.env.get("JARVISLABS_API_KEY")?.trim()) throw Error("Missing JARVISLABS_API_KEY");
const context={profile:{goal:"Junior DevOps engineer",rank:["Project"],hours:4},stage:0};
const lesson=await generate("lesson",context,"");
console.log("Lesson and quiz validated");
const session={...context,lesson};
await generate("chat",session,"How should I practise the first skill?");
console.log("Mentor reply validated");
await generate("review",session,"I have not started my assignment yet.");
console.log("Review structure validated");
