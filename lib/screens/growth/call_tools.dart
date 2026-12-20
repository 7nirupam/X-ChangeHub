import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/growth.dart';

/// 16 kHz mono signed PCM16. Expire by time as well as bytes during silence.
class RecentAudio {
 final _frames=Queue<(int,Uint8List)>();
 int _bytes=0;
 void _drop(){final f=_frames.removeFirst().$2;_bytes-=f.length;f.fillRange(0,f.length,0);}
 void clear(){while(_frames.isNotEmpty){_drop();}}
 void expire(int ms){while(_frames.isNotEmpty&&(_frames.first.$1<=ms-3000||_bytes>96000)){_drop();}}
 void add(int ms,Uint8List frame){
 if(frame.isEmpty||frame.length>96000||frame.length.isOdd)return;
 _frames.add((ms,Uint8List.fromList(frame)));_bytes+=frame.length;expire(ms);
 }
 Uint8List snapshot(int ms){expire(ms);final b=BytesBuilder();for(final f in _frames){b.add(f.$2);}return b.takeBytes();}
}

Future<bool?> askAudio(BuildContext c)=>showDialog<bool>(context:c,builder:(d)=>AlertDialog(
 scrollable:true,title:const Text('Optional safety audio'),
 content:const Text('If you both agree, each phone keeps the other person’s latest 3 seconds of audio in memory. Older audio is discarded. No video is recorded.\n\nOnly a report can send a clip to a reviewer. Clips are removed on review or expire after 7 days. You can call and report without recording.'),
 actions:[
 TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('Join without recording')),
 FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('Allow 3-second buffer')),
 ]));

class PrivateNotes extends StatefulWidget{
 final String storageKey;
 final bool audio;
 const PrivateNotes(this.storageKey,this.audio,{super.key});
 @override State<PrivateNotes> createState()=>_Notes();
}
class _Notes extends State<PrivateNotes>{
 final controller=TextEditingController();
 SharedPreferences? prefs;
 String? saved;
 @override void initState(){super.initState();open();}
 Future<void> open()async{
 final p=await SharedPreferences.getInstance();
 if(!mounted)return;
 prefs=p;
 controller.text=p.getString(widget.storageKey)??'';
 setState((){});
 }
 @override void dispose(){controller.dispose();super.dispose();}
 @override Widget build(BuildContext c)=>Container(
 margin:const EdgeInsets.fromLTRB(12,8,12,4),padding:const EdgeInsets.fromLTRB(14,4,14,10),
 decoration:BoxDecoration(color:const Color(0xff272945),borderRadius:BorderRadius.circular(18)),
 child:Column(children:[
 Row(children:[
 const Icon(Icons.edit_note,color:Colors.white70),
 const SizedBox(width:6),const Expanded(child:Text('My notes',style:TextStyle(color:Colors.white,fontWeight:FontWeight.bold))),
 TextButton(onPressed:prefs==null?null:()async{
 final ok=await prefs!.setString(widget.storageKey,controller.text);
 if(mounted)setState(()=>saved=ok?'Saved':'Retry');
 },child:Text(saved??'Save',style:const TextStyle(color:Color(0xffb5f5df))))
 ]),
 Expanded(child:TextField(controller:controller,enabled:prefs!=null,maxLength:5000,expands:true,maxLines:null,textAlignVertical:TextAlignVertical.top,
 onChanged:(_){if(saved!=null)setState(()=>saved=null);},
 style:const TextStyle(color:Colors.white,fontSize:14),
 decoration:const InputDecoration(isCollapsed:true,filled:false,border:InputBorder.none,enabledBorder:InputBorder.none,focusedBorder:InputBorder.none,counterText:'',hintText:'Key ideas, questions or next steps…',hintStyle:TextStyle(color:Colors.white60)))),
 Align(alignment:Alignment.centerLeft,child:Text(widget.audio?'On this device · 3s safety buffer on':'Only on this device · No recording',style:const TextStyle(color:Colors.white70,fontSize:11))),
 ]));
}

Future<bool?> showReport(BuildContext c,Growth h,Data meta,Uint8List clip)async{
 String reason='Abusive language',text='',error='';
 bool attach=false,busy=false;
 try{
 return await showDialog<bool>(barrierDismissible:false,context:c,builder:(d)=>StatefulBuilder(builder:(d,update)=>PopScope(canPop:!busy,child:AlertDialog(
 scrollable:true,title:const Text('Report peer'),
 content:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
 const Text('The peer is muted for you. Sending ends the call and requests admin review.'),
 DropdownButtonFormField<String>(initialValue:reason,isExpanded:true,items:[for(final s in ['Abusive language','Fraud or scam','Harassment','Other'])DropdownMenuItem(value:s,child:Text(s))],onChanged:busy?null:(v)=>reason=v!),
 const SizedBox(height:12),
 TextField(enabled:!busy,maxLength:1200,maxLines:3,decoration:const InputDecoration(hintText:'What happened? Any language is welcome.'),onChanged:(v)=>text=v),
 if(clip.isNotEmpty)CheckboxListTile(contentPadding:EdgeInsets.zero,value:attach,onChanged:busy?null:(v)=>update(()=>attach=v!),title:const Text('Attach up to 3 seconds of peer audio'))
 else const Text('No audio attached.'),
 if(error.isNotEmpty)Text(error,style:TextStyle(color:Theme.of(c).colorScheme.error))
 ]),
 actions:[
 TextButton(onPressed:busy?null:()=>Navigator.pop(d,false),child:const Text('Cancel')),
 FilledButton(onPressed:busy?null:()async{
 update((){busy=true;error='';});
 try{
 final result=await h.request('report',{...meta,'reason':reason,'details':text.trim(),if(attach)'audio':base64Encode(clip)});
 if(!d.mounted)return;
 if(result['reference']!=null){Navigator.pop(d,true);return;}
 update((){busy=false;attach=false;error='Audio unavailable. Send without audio.';});
 }catch(_){if(d.mounted)update((){busy=false;error='Report not confirmed. Please retry.';});}
 },child:Text(busy?'Sending…':'Report & leave'))
 ]))));
 }finally{clip.fillRange(0,clip.length,0);}
}
