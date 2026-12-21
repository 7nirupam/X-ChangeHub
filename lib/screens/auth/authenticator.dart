import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<String?> authenticatorCode(BuildContext context,{String? setupKey}) async{
 String code='';
 final form=GlobalKey<FormState>();
 return showDialog<String>(context:context,builder:(c)=>AlertDialog(
  title:Text(setupKey==null?'Authenticator code':'Set up two-step login'),
  scrollable:true,content:Form(key:form,child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
   if(setupKey!=null)...[
    const Text('Enter this setup key in your authenticator app as a time-based account. Keep the key private. Enter the generated code to finish.'),
    const SizedBox(height:12),SelectableText(setupKey),const SizedBox(height:12)
   ],
   TextFormField(autofocus:true,keyboardType:TextInputType.number,obscureText:true,
     inputFormatters:[FilteringTextInputFormatter.digitsOnly,LengthLimitingTextInputFormatter(6)],
     decoration:const InputDecoration(labelText:'Six-digit code'),
     validator:(s)=>s?.length==6?null:'Enter all six digits',onChanged:(s)=>code=s)
  ])),actions:[
    TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),
    FilledButton(onPressed:(){if(form.currentState!.validate())Navigator.pop(c,code);},child:const Text('Verify'))
  ]));
}

class AdminAuthenticator extends StatefulWidget{
 const AdminAuthenticator({super.key});
 @override
 State<AdminAuthenticator> createState()=>_AdminAuthenticatorState();
}
class _AdminAuthenticatorState extends State<AdminAuthenticator>{
 bool busy=false;
 String message='An authenticator code will be required each time you sign in. Keep a secure backup in case you lose your device.';
 Future<void> enroll() async {
  if(busy)return;
  setState(()=>busy=true);
  try{
   final auth=FirebaseAuth.instance;
   final user=auth.currentUser!;
   if((await user.multiFactor.getEnrolledFactors()).isNotEmpty){
    message='A second factor is already enrolled. Sign out and sign in again to verify it.';
    return;
   }
   final secret=await TotpMultiFactorGenerator.generateSecret(await user.multiFactor.getSession());
   if(!mounted||user.uid!=auth.currentUser?.uid)return;
   final code=await authenticatorCode(context,setupKey:secret.secretKey);
   if(code==null||user.uid!=auth.currentUser?.uid)return;
   final assertion=await TotpMultiFactorGenerator.getAssertionForEnrollment(secret,code);
   await user.multiFactor.enroll(assertion,displayName:'XchangeHub admin');
   message='Authenticator linked. Sign out and sign back in with your code.';
  }on FirebaseAuthException catch(e){
   message=e.code=='requires-recent-login'?'Sign in again before enrolling.':'Could not enroll. Check the code and Firebase TOTP settings.';
  }catch(_){message='Enrollment unavailable. Check Firebase authentication settings.';}
  finally{if(mounted)setState(()=>busy=false);}
 }
 @override
 Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Admin security')),body:ListView(padding:const EdgeInsets.all(20),children:[
 Text(message),const SizedBox(height:18),FilledButton(onPressed:busy?null:enroll,child:const Text('Set up authenticator')),
 if(busy)const LinearProgressIndicator()
 ]));
}
