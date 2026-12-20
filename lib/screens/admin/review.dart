import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/growth.dart';
import 'console.dart';

class ReviewDesk extends StatefulWidget{
 const ReviewDesk({super.key});
 @override State<ReviewDesk> createState()=>_Desk();
}
class _Desk extends State<ReviewDesk>{
 static const audio=MethodChannel('xchangehub/evidence');
 Data? data;
 bool busy=false;
 String? error;
 @override void initState(){super.initState();load();}
 @override void dispose(){audio.invokeMethod<void>('stop').catchError((_){});super.dispose();}
 Future<void> load([String? op,Data args=const {}])async{
 if(busy)return;
 setState((){busy=true;error=null;});
 try{
 if(op!=null)await staffCall(op,args);
 final res=await staffCall('cases');
 if(mounted)setState(()=>data=res);
 }catch(_){if(mounted)setState(()=>error='Action not confirmed. Refresh to check.');}
 finally{if(mounted)setState(()=>busy=false);}
 }
 Future<void> decide(Data r)async{
 String reason='';
 int? days;
 final result=await showDialog<Data>(context:context,builder:(d)=>StatefulBuilder(builder:(d,update)=>AlertDialog(
 scrollable:true,title:const Text('Review report'),content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
 Text('${r["name"]} · Joined ${dateLabel(r["joined"])}'),
 Text('${r["prior"]} earlier reports · ${r["confirmed"]} confirmed violations'),
 const Divider(),Text(r['reason']),SelectableText(r['details']),
 if(r['hasClip'])TextButton.icon(icon:const Icon(Icons.play_arrow),label:const Text('Play peer audio'),onPressed:()async{
 try{final clip=await staffCall('clip',{'id':r['id']});
 if(d.mounted)await audio.invokeMethod('play',base64Decode(clip['audio']));}
 catch(_){if(d.mounted)ScaffoldMessenger.of(d).showSnackBar(const SnackBar(content:Text('Audio unavailable')));}
 })else const Text('No audio available'),
 const Text('Reports are allegations. Check context before deciding.'),
 DropdownButtonFormField<int>(isExpanded:true,decoration:const InputDecoration(labelText:'Decision'),items:[for(final n in [0,1,5,7])DropdownMenuItem(value:n,child:Text(n==0?'Dismiss':'Suspend for $n day${n==1?"":"s"}'))],onChanged:(n)=>update(()=>days=n)),
 TextField(maxLength:600,maxLines:3,decoration:const InputDecoration(labelText:'Decision rationale'),onChanged:(v)=>update(()=>reason=v.trim()))
 ]),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('Cancel')),
 FilledButton(onPressed:days==null||reason.length<3?null:()=>Navigator.pop(d,<String,dynamic>{'id':r['id'],'decision':reason,'days':days}),child:const Text('Confirm decision'))])));
 await audio.invokeMethod<void>('stop').catchError((_) {});
 if(result!=null&&mounted)await load('decide',result);
 }
 @override Widget build(BuildContext c){
 final cases=List<Data>.from(data?['cases']??[]);
 final items=List<Data>.from(data?['challenges']??[]);
 return DefaultTabController(length:2,child:Scaffold(appBar:AppBar(title:const Text('Community tools'),actions:[IconButton(onPressed:busy?null:()=>load(),icon:const Icon(Icons.refresh))],bottom:const TabBar(tabs:[Tab(text:'Reports'),Tab(text:'Challenges')])),
 body:Column(children:[
 if(busy)const LinearProgressIndicator(),
 if(error!=null)Text(error!),
 Expanded(child:TabBarView(children:[
 ListView(padding:const EdgeInsets.all(14),children:[
 if(cases.isEmpty&&!busy)const Text('No reports yet.'),
 for(final r in cases)Card(child:ExpansionTile(title:Text('${r["name"]} · ${r["reason"]}'),subtitle:Text('${dateLabel(r["created"])}\n${r["days"]==null?"Awaiting review":r["days"]==0?"Dismissed":"Suspended · ${r["days"]} days"}'),childrenPadding:const EdgeInsets.all(14),children:[
 Text(r['details']),Text('${r["prior"]} prior reports · ${r["confirmed"]} confirmed'),
 for(final old in cases.where((v)=>v['subject']==r['subject']&&v['created'].compareTo(r['created'])<0))
 Text('${dateLabel(old["created"])} · ${old["reason"]} · ${old["days"]==null?"Pending":old["days"]==0?"Dismissed":"Confirmed"}'),
 if(r['days']==null)FilledButton(onPressed:busy?null:()=>decide(r),child:const Text('Review evidence'))else Text(r['decision'])
 ]))]),
 ListView(padding:const EdgeInsets.all(14),children:[
 FilledButton.icon(onPressed:busy?null:()async{
 final draft=await Navigator.push<Data>(c,MaterialPageRoute(builder:(_)=>const ChallengeEditor()));
 if(draft!=null&&mounted)await load('challenge',draft);
 },icon:const Icon(Icons.add),label:const Text('Create challenge')),
 for(final item in items)Card(child:SwitchListTile(title:Text(item['title']),subtitle:Text('${item["topic"]} · ${item["published"]?"Published":"Draft"}'),value:item['published'],onChanged:busy?null:(v)=>load('publishChallenge',{'id':item['id'],'published':v})))
 ])
 ]))])));
 }
}

class ChallengeEditor extends StatefulWidget{
 const ChallengeEditor({super.key});
 @override State<ChallengeEditor> createState()=>_ChallengeEditor();
}
class _ChallengeEditor extends State<ChallengeEditor>{
 final form=GlobalKey<FormState>();
 final Data row={};
 int solution=0;
 Widget field(String name,String label,int max)=>TextFormField(maxLength:max,minLines:1,maxLines:null,decoration:InputDecoration(labelText:label),validator:(v)=>v==null||v.trim().isEmpty?'Required':null,onSaved:(v)=>row[name]=v!.trim());
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('New challenge')),body:Form(key:form,child:SingleChildScrollView(padding:const EdgeInsets.all(16),child:Column(children:[
 field('topic','Topic, such as AWS or DevOps',60),field('title','Challenge title',120),field('prompt','Scenario and question',1500),
 for(int i=0;i<4;i++)field('c$i','Option ${i+1}',250),
 DropdownButtonFormField<int>(initialValue:0,decoration:const InputDecoration(labelText:'Correct option'),items:[for(int i=0;i<4;i++)DropdownMenuItem(value:i,child:Text('Option ${i+1}'))],onChanged:(i)=>solution=i!),
 field('explanation','Explain the solution',1500),
 FilledButton(onPressed:(){
 if(!form.currentState!.validate())return;
 form.currentState!.save();
 final options=[for(int i=0;i<4;i++)row['c$i']];
 if(options.toSet().length!=4){ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content:Text('Enter four different options.')));return;}
 Navigator.pop(c,<String,dynamic>{'title':row['title'],'topic':row['topic'],'prompt':row['prompt'],'explanation':row['explanation'],'choices':options,'solution':solution});
 },child:const Text('Save draft'))
 ]))));
}
