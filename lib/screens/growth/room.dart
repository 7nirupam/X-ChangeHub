

import 'dart:async';


import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import '../../services/growth.dart';

void study(BuildContext c,String kind,String id)=>Navigator.push(c,MaterialPageRoute(builder:(_)=>StudyRoom(c.read<Growth>(),kind,id)));

class StudyRoom extends StatefulWidget{
 const StudyRoom(this.h,this.kind,this.id,{super.key,this.host=false});
 final Growth h;final String kind,id;final bool host;
 @override State<StudyRoom> createState()=>_StudyRoomState();
}
class _StudyRoomState extends State<StudyRoom> with WidgetsBindingObserver{
 bool get simulated=>widget.h.demo;
 final remote=<int>{};
 RtcEngine? engine;CameraController? camera;
 String? channel,error;
 Timer? renew,ticker;
 bool muted=false,video=true,connected=false,stopped=false;
 int elapsed=0,remaining=0;
 bool get unlimited=>widget.h.premium||['mentor','event'].contains(widget.kind);
 bool get audience=>widget.kind=='event'&&!widget.host;
 @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);start();}
 @override void didChangeAppLifecycleState(AppLifecycleState state){
 if(state==AppLifecycleState.paused&&connected)end('Room closed when the app went into the background.');
 }
 Future<void> start()async{
 try{
 final h=widget.h;
 if(!h.loaded||h.error!=null)await h.load();
 if(stopped)return;
 if(h.error!=null)throw HubError(h.error!);
 remaining=h.remaining;
 if(h.demo){
 if(!unlimited&&remaining<=0)throw HubError('Daily study time used. Resets at midnight IST.');
 if(!audience){
 final devices=await availableCameras();
 if(devices.isEmpty)throw HubError('Camera unavailable on this device.');
 if(stopped)return;
 final local=camera=CameraController(devices.firstWhere((v)=>v.lensDirection==CameraLensDirection.front,orElse:()=>devices.first),unlimited?ResolutionPreset.high:ResolutionPreset.medium,enableAudio:false);
 await local.initialize();
 }
 if(!stopped)begin();
 return;
 }
 if(!audience){
 final permissions=await [Permission.microphone,Permission.camera].request();
 if(permissions.values.any((p)=>!p.isGranted))throw HubError('Allow camera and microphone access to join.');
 }
 if(stopped)return;
 final rtc=engine=createAgoraRtcEngine();
 final grant=await issue();
 if(stopped)return;
 channel=grant['channel'];
 await rtc.initialize(RtcEngineContext(appId:grant['appId'],channelProfile:grant['live']?ChannelProfileType.channelProfileLiveBroadcasting:ChannelProfileType.channelProfileCommunication));
 rtc.registerEventHandler(RtcEngineEventHandler(
 onJoinChannelSuccess:(connection,elapsed){if(!stopped)begin();},
 onUserJoined:(_,uid,elapsed){if(!stopped)setState(()=>remote.add(uid));},
 onUserOffline:(_,uid,reason){if(!stopped)setState(()=>remote.remove(uid));},
 onError:(code,detail)=>end('Video connection failed. Please rejoin.'),
 ));
 await rtc.enableVideo();
 await rtc.setVideoEncoderConfiguration(VideoEncoderConfiguration(dimensions:grant['quality']=='720p'?const VideoDimensions(width:1280,height:720):const VideoDimensions(width:640,height:480)));
 if(!audience)await rtc.startPreview();
 if(stopped)return;
 await rtc.joinChannel(token:grant['token'],channelId:channel!,uid:grant['rtcUid'],options:ChannelMediaOptions(clientRoleType:audience?ClientRoleType.clientRoleAudience:ClientRoleType.clientRoleBroadcaster,publishCameraTrack:!audience,publishMicrophoneTrack:!audience));
 }catch(e){end(e is HubError?e.message:'Unable to start video. Check camera permissions and your connection.');}
 }
 Future<Data> issue()async{
 final Data d=await widget.h.request('video',{'id':widget.id,'kind':widget.kind});
 if(stopped)return d;
 remaining=d['remaining']??0;
 final int ttl=d['ttl'];
 renew=Timer(Duration(seconds:ttl>10?ttl-8:ttl),()async{
 if(stopped)return;
 try{
 if(d['remaining']!=null&&d['remaining']<=ttl)throw HubError('Daily study time used. Resets at midnight IST.');
 final next=await issue();
 if(!stopped)await engine?.renewToken(next['token']);
 }catch(e){end(e is HubError ? e.message : 'Call interrupted. Please rejoin.');}
 });
 return d;
 }
 void begin(){
 setState(()=>connected=true);
 ticker??=Timer.periodic(const Duration(seconds:1),(_){
 if(stopped)return;
 setState((){elapsed++;if(!unlimited)remaining--;});
 if(!unlimited&&widget.h.demo){
 widget.h.data['remaining']=remaining.clamp(0,900);
 widget.h.save();
 }
 if(!unlimited&&remaining<=0)end('Daily study time used. Resets at midnight IST.');
 });
 }
 void end(String reason){
 if(stopped)return;
 stop();
 if(mounted)setState(()=>error=reason);
 }
 void stop(){
 if(stopped)return;
 stopped=true;renew?.cancel();ticker?.cancel();
 camera?.dispose();
 final rtc=engine;
 if(rtc!=null){unawaited(closeRtc(rtc));}
 }
 Future<void> closeRtc(RtcEngine rtc)async{try{await rtc.leaveChannel();}finally{await rtc.release();}}
 @override void dispose(){WidgetsBinding.instance.removeObserver(this);stop();if(!simulated)widget.h.load();super.dispose();}
 Widget local(){
 if(!video)return const Center(child:Icon(Icons.videocam_off,color:Colors.white,size:40));
 if(camera!=null)return Center(child:CameraPreview(camera!));
 return AgoraVideoView(controller:VideoViewController(rtcEngine:engine!,canvas:const VideoCanvas(uid:0)));
 }
 @override Widget build(BuildContext c)=>Scaffold(backgroundColor:const Color(0xff161832),appBar:AppBar(backgroundColor:const Color(0xff161832),foregroundColor:Colors.white,title:const Text('Study room',style:TextStyle(color:Colors.white))),body:SafeArea(child:Column(children:[
 Padding(padding:const EdgeInsets.all(16),child:Text(widget.h.demo? 'TEST · ${audience?"Audience preview":"Local camera only"} · No call':'${audience?"Audience":"Study session"} · ${unlimited?"HD":"480p"}',style:const TextStyle(color:Colors.white70))),
 Expanded(child:error!=null?Center(child:Padding(padding:const EdgeInsets.all(24),child:Text(error!,style:const TextStyle(color:Colors.white)))):!connected?const Center(child:CircularProgressIndicator()):audience&&remote.isEmpty?const Center(child:Text('Waiting for the host',style:TextStyle(color:Colors.white))):GridView.count(crossAxisCount:remote.isEmpty||audience?1:2,childAspectRatio:0.8,children:[
 if(!audience)local(),for(final uid in remote)AgoraVideoView(controller:VideoViewController.remote(rtcEngine:engine!,canvas:VideoCanvas(uid:uid),connection:RtcConnection(channelId:channel)))])),
 if(error==null)Text(unlimited?'${clockTime(elapsed)} · Unlimited':'${clockTime(remaining)} remaining today',style:const TextStyle(color:Colors.white,fontSize:17)),
 Padding(padding:const EdgeInsets.all(16),child:Wrap(alignment:WrapAlignment.center,spacing:12,runSpacing:8,children:[
 if(connected&&!audience&&!stopped)...[
 if(!simulated)IconButton.filled(tooltip:muted?"Unmute":"Mute",style:IconButton.styleFrom(backgroundColor:const Color(0xffc6baff),foregroundColor:const Color(0xff191936)),onPressed:(){setState(()=>muted=!muted);engine?.muteLocalAudioStream(muted);},icon:Icon(muted?Icons.mic_off:Icons.mic)),
 IconButton.filled(tooltip:video?"Turn off video":"Turn on video",style:IconButton.styleFrom(backgroundColor:const Color(0xffa3eed7),foregroundColor:const Color(0xff191936)),onPressed:(){setState(()=>video=!video);engine?.muteLocalVideoStream(!video);if(camera!=null){video?camera!.resumePreview():camera!.pausePreview();}},icon:Icon(video?Icons.videocam:Icons.videocam_off))],
 FilledButton.icon(style:FilledButton.styleFrom(backgroundColor:Colors.red.shade700),onPressed:()=>Navigator.pop(c),icon:const Icon(Icons.call_end),label:const Text('Leave'))]))
 ])));
}
