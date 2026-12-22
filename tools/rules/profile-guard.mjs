// Produce a reviewable patch against a fresh export without overwriting live rules.
import {readFile,writeFile} from 'node:fs/promises';
const [input,output]=process.argv.slice(2);
const current=(await readFile(input,'utf8')).replaceAll('\r\n','\n');
const changes=[
 ['allow read: if true; // Public profiles (needed for username check during signup)','allow read: if isAuthenticated();'],
 ['allow create: if isOwner(userId);', "allow create: if isOwner(userId) && !('email' in request.resource.data);"],
 ['allow update: if (isOwner(userId) && userProtectedFieldsUnchanged()) || isStatRewardUpdate();',
 "allow update: if !request.resource.data.diff(resource.data).affectedKeys().hasAny(['email']) && ((isOwner(userId) && userProtectedFieldsUnchanged()) || isStatRewardUpdate());"]
];
const start=current.indexOf('match /users/{userId} {');
const end=current.indexOf('\n    }',start);
if(start<0||end<=start)throw Error('Unexpected profile rule structure');
let block=current.slice(start,end);
for(const [before,after] of changes){
 if(block.split(before).length!==2)throw Error('Profile rules changed. Review the new export.');
 block=block.replace(before,after);
}
await writeFile(output,current.slice(0,start)+block+current.slice(end),{flag:'wx',mode:0o600});
