import 'dart:convert';
import 'dart:math';
import 'package:firebase_auth/firebase_auth.dart';
import '../../services/growth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

Future<int> sendAnnouncement(Map<String, dynamic> input) async {
  final user = FirebaseAuth.instance.currentUser;
  if(user==null)return 403;
  final endpoint=learningEndpoint.replace(path:'/functions/v1/mobile-push');
  while(true){
    if(FirebaseAuth.instance.currentUser?.uid!=user.uid)return 403;
    final token=await user.getIdToken();
    final result=await http.post(endpoint, headers:{
      'Authorization':'Bearer $token','Content-Type':'application/json',
    },body:jsonEncode({...input,'action':'announce'})).timeout(const Duration(seconds:48));
    if(result.statusCode!=200)return result.statusCode;
    final data=jsonDecode(result.body);
    if(data['more']==true)continue;
    if(data['accepted'] is! int || data['failed'] is! int)return 503;
    if(data['accepted']==0)return 422;
    return data['failed']>0 ? 207 : 202;
  }
}

class Announcements extends StatefulWidget {
 final Future<int> Function(Map<String,dynamic>) send;
 const Announcements({super.key,this.send=sendAnnouncement});
 @override State<Announcements> createState()=>_Composer();
}
class _Composer extends State<Announcements>{
 final recipients=TextEditingController(),title=TextEditingController(),body=TextEditingController();
 bool all=false,busy=false;
 String feedback='',previous='',keyId='';
 @override void dispose(){recipients.dispose();title.dispose();body.dispose();super.dispose();}
 Future<void> submit() async {
 if(busy)return;
 final emails=all?<String>[]:recipients.text.trim().toLowerCase().split(RegExp(r'[,;\s]+')).where((e)=>e.isNotEmpty).toSet().toList();
 if(!all && (emails.isEmpty||emails.length>25||emails.any((e)=>!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)))){
 setState(()=>feedback='Enter 1 to 25 valid account emails.');return;
 }
 if(title.text.trim().isEmpty||body.text.trim().isEmpty||title.text.length>70||body.text.length>300){
 setState(()=>feedback='Enter a title and message within the limits.');return;}
 final payload=<String,dynamic>{'all':all,'emails':emails,'title':title.text.trim(),'body':body.text.trim()};
 final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
 title:Text(all?'Send to everyone?':'Send to ${emails.length} accounts?'),
 content:SingleChildScrollView(child:Text([if(!all)emails.join(', '),payload['title'],payload['body'],'Only devices with notifications enabled can receive this.'].join('\n\n'))),
 actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(all?'Send to everyone':'Send now'))]));
 if(ok!=true||!mounted)return;
 final draft=jsonEncode(payload);
 if(previous!=draft){
 final random=Random.secure();
 keyId=List.generate(16,(_)=>random.nextInt(256).toRadixString(16).padLeft(2,'0')).join();
 previous=draft;
 }
 setState((){busy=true;feedback='Queueing…';});
 int code=0;
 try {code=await widget.send({...payload,'id':keyId});}catch(_){}
 if(!mounted)return;
 setState((){
 busy=false;
 if(code==202){feedback='Queued for delivery.';previous='';title.clear();body.clear();recipients.clear();all=false;}
 else if(code==422){feedback='No eligible devices for one or more recipients. Check app updates, notification permission and verified email.';}
 else if(code==403){feedback='Verified admin access required.';}
 else{feedback='Could not confirm delivery. Retry the same message.';}
 });
 }
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Push notifications')),
 body:SafeArea(child:ListView(padding:const EdgeInsets.all(20),children:[
 SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Everyone'),subtitle:Text(all?'Devices registered with the latest app':'Selected accounts only'),value:all,onChanged:busy?null:(v)=>setState((){all=v;feedback='';})),
 if(!all)TextField(controller:recipients,enabled:!busy,maxLines:3,minLines:1,decoration:const InputDecoration(labelText:'Account emails',helperText:'Up to 25 verified emails, separated by commas')),
 const SizedBox(height:20),
 TextField(controller:title,enabled:!busy,maxLength:70,decoration:const InputDecoration(labelText:'Title')),
 TextField(controller:body,enabled:!busy,minLines:3,maxLines:6,maxLength:300,decoration:const InputDecoration(labelText:'Message')),
 const Text('Avoid sensitive information. Notifications can appear on a lock screen.'),
 const SizedBox(height:16),
 FilledButton.icon(onPressed:busy?null:submit,icon:const Icon(Icons.send_outlined),label:const Text('Review notification')),
 Semantics(liveRegion:true,child:Text(feedback))
 ])));
}
