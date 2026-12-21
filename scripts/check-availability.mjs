import {probe,notify} from './availability.mjs';
const failures=await probe();
if(failures.length){
 console.error('Unavailable after retry: '+failures.join(', '));
 process.exitCode=1;
 await notify(failures,process.env);
}
