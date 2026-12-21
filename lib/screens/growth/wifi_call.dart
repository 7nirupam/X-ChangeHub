import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../services/growth.dart';
import '../../services/peer_invite.dart';
import '../../core/design_system/hub.dart';

void openWifiCall(BuildContext context,Growth hub){
 Navigator.push(context,MaterialPageRoute(builder:(_)=>_WifiCall(hub)));
}

class _WifiCall extends StatefulWidget{
 const _WifiCall(this.hub);
 final Growth hub;
 @override State<_WifiCall> createState()=>_CallState();
}

class _CallState extends State<_WifiCall> with WidgetsBindingObserver{
 final local=RTCVideoRenderer(),remote=RTCVideoRenderer();
 final input=TextEditingController();
 ServerSocket? server;
 Socket? socket;
 RTCPeerConnection? pc;
 MediaStream? media;
 Timer? deadline,clock,grace;
 PeerInvite? invite;
 bool active=false,done=false,connected=false,muted=false,video=true,front=true,frame=false,audio=false;
 String label='Choose how to connect';
 int elapsed=0;
 @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);}
 @override void didChangeAppLifecycleState(AppLifecycleState state){
   if(state==AppLifecycleState.paused && media!=null)finish('Call closed in the background.');
 }
 void status(String text){if(mounted&&!done)setState(()=>label=text);}
 Future<void> start(bool host)async{
  if(active)return;
  final hub=widget.hub;
  if(!hub.loaded||(!hub.premium&&hub.remaining<=0)){status('No time left today. The free allowance resets at midnight IST.');return;}
  PeerInvite? target;
  if(!host){
    try{target=PeerInvite.parse(input.text);}catch(_){status('Paste the complete invitation from the other phone.');return;}
  }
  active=true;
  status('Starting camera and microphone…');
  try{
   final grants=await [Permission.camera,Permission.microphone].request();
   if(done)return;
   if(grants.values.any((v)=>!v.isGranted)){finish('Allow camera and microphone access, then try again.');return;}
   await Future.wait([local.initialize(),remote.initialize()]);
   if(done)return;
   final stream=await navigator.mediaDevices.getUserMedia({'audio':true,'video':{'facingMode':'user','width':hub.premium?1280:640,'height':hub.premium?720:480,'frameRate':24}});
   if(done){await stream.dispose();return;}
   media=stream;
   local.srcObject=stream;
   remote.onFirstFrameRendered=(){if(mounted&&!done)setState(()=>frame=true);};
   if(host){
     final interfaces=await NetworkInterface.list(type:InternetAddressType.IPv4);
     final addresses=[for(final device in interfaces) if(device.name.startsWith('wlan')||device.name.startsWith('eth')||device.name.startsWith('en')) for(final address in device.addresses)if(PeerInvite.privateIp(address.address))address];
     if(addresses.isEmpty){finish('Connect to a private Wi-Fi network and try again.');return;}
     final listener=await ServerSocket.bind(addresses.first,0);
     if(done){await listener.close();return;}
     server=listener;
     invite=PeerInvite.create(listener.address.address,listener.port);
     status('Waiting for your peer');
     deadline=Timer(const Duration(minutes:3),()=>finish('Invitation expired. Start a new call.'));
     listener.listen((client){
       if(done||socket!=null){client.destroy();return;}
       socket=client;
       communicate(client,invite!,true);
     },onError:(_)=>finish('Connection interrupted. Start a new call.'));
   }else{
     status('Connecting to the other phone…');
     final client=await Socket.connect(InternetAddress(target!.ip),target.port,timeout:const Duration(seconds:10));
     if(done){client.destroy();return;}
     socket=client;
     await communicate(client,target,false);
   }
  }catch(_){finish('Could not start the call. Check permissions, Wi-Fi and the invitation.');}
 }
 Future<String> description(RTCPeerConnection peer,bool host)async{
   final complete=Completer<void>();
   peer.onIceGatheringState=(state){
    if(state==RTCIceGatheringState.RTCIceGatheringStateComplete&&!complete.isCompleted)complete.complete();
   };
   await peer.setLocalDescription(host?await peer.createAnswer():await peer.createOffer());
   await complete.future.timeout(const Duration(seconds:5),onTimeout:(){});
   final value=await peer.getLocalDescription();
   if(value?.sdp?.contains('a=candidate:')!=true)throw const FormatException();
   return value!.sdp!;
 }
 Future<void> communicate(Socket s,PeerInvite key,bool host)async{
  final incoming=Completer<String>();
  final buffer=<int>[];
  s.listen((part){
   if(incoming.isCompleted)return;
   if(buffer.length+part.length>65536){incoming.completeError(const FormatException());return;}
   buffer.addAll(part);
   if(buffer.contains(10))incoming.complete(utf8.decode(buffer,allowMalformed:true).trim());
  },onDone:(){if(!incoming.isCompleted)incoming.complete('');if(s==socket&&(!host||pc!=null))finish('Your peer left the call.');},
  onError:(_){if(!incoming.isCompleted)incoming.complete('');if(s==socket)finish('Connection interrupted.');});
  try{
    final packet=incoming.future.timeout(const Duration(seconds:18));
    // Observe a failed read even if camera setup is still finishing.
    unawaited(packet.then<void>((_) {},onError:(_){ }));
    String? offer;
    if(host){
      offer=key.open('offer',await packet);
      if(done)return;
      await server?.close();server=null;
      invite=null;
    }
    if(done)return;
    deadline?.cancel();
    deadline=Timer(const Duration(seconds:30),()=>finish('Unable to connect. Check that the Wi-Fi allows devices to communicate.'));
    status('Connecting media…');
    final peer=await createPeerConnection({'iceServers':[],'sdpSemantics':'unified-plan'});
    if(done){await peer.close();await peer.dispose();return;}
    pc=peer;
    peer.onTrack=(event){
      if(!done&&event.streams.isNotEmpty && event.track.kind=='video')remote.srcObject=event.streams.first;
    };
    peer.onConnectionState=(state){
      if(done)return;
      switch(state){
       case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
        grace?.cancel();deadline?.cancel();connected=true;status('Connected');
        clock??=Timer.periodic(const Duration(seconds:1),(_)=>tick());
        break;
       case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
        status('Reconnecting…');grace?.cancel();grace=Timer(const Duration(seconds:10),()=>finish('Connection lost.'));break;
       case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
       case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
        finish('Call ended.');break;
       default:break;
      }
    };
    for(final track in media!.getTracks()){await peer.addTrack(track,media!);}
    if(host)await peer.setRemoteDescription(RTCSessionDescription(offer,'offer'));
    final localSdp=await description(peer,host);
    s.writeln(key.seal(host?'answer':'offer',localSdp));
    await s.flush();
    if(!host)await peer.setRemoteDescription(RTCSessionDescription(key.open('answer',await packet),'answer'));
  }catch(_){
   if(host&&invite!=null&&!done){socket=null;s.destroy();return;}
   finish('Connection failed. Check the invitation and use the same Wi-Fi.');
  }
 }
 Future<void> tick()async{
  if(done)return;
  final hub=widget.hub;
  elapsed++;
  if(!hub.premium){
    final today=indiaDay(DateTime.now());
    if(hub.data['day']!=today){hub.data['day']=today;hub.data['remaining']=900;}
    hub.data['remaining']=(hub.remaining-1).clamp(0,900);
    unawaited(hub.save());
    if(hub.remaining==0){finish('Daily study time used.');return;}
  }
  if(elapsed%2==0 && (!audio||!frame)){
    try{
      final stats=await pc?.getStats();
      for(final report in stats??<StatsReport>[]){
       if(report.type!='inbound-rtp')continue;
       final v=report.values;
       if((v['kind']??v['mediaType'])=='audio' && (int.tryParse('${v['packetsReceived']}')??0)>0)audio=true;
       if((int.tryParse('${v['framesDecoded']}')??0)>0)frame=true;
      }
    }catch(_){}
  }
  if(mounted&&!done)setState((){});
 }
 void finish(String reason){
  if(done)return;
  done=true;deadline?.cancel();clock?.cancel();grace?.cancel();
  server?.close();socket?.destroy();
  if(mounted)setState(()=>label=reason);
  unawaited(release());
 }
 Future<void> release()async{
  for(final track in media?.getTracks()??<MediaStreamTrack>[]){try{await track.stop();}catch(_){}}
  try{await media?.dispose();}catch(_){}
  try{await pc?.close();await pc?.dispose();}catch(_){}
  await Future.wait([local.dispose(),remote.dispose()]);
 }
 @override void dispose(){
  WidgetsBinding.instance.removeObserver(this);
  if(!done){done=true;deadline?.cancel();clock?.cancel();grace?.cancel();server?.close();socket?.destroy();unawaited(release());}
  input.dispose();super.dispose();
 }
 @override Widget build(BuildContext context){
  final text=Theme.of(context).textTheme;
  return Scaffold(appBar:AppBar(title:const Text('Wi-Fi video call')),body:SafeArea(child:Padding(padding:const EdgeInsets.all(16),child:!active||done?ListView(children:[
    const Align(alignment:Alignment.centerLeft,child:Pill('Two phones · Same Wi-Fi',icon:Icons.wifi)),
    const SizedBox(height:18),
    Text(done?label:'Study face to face',style:text.headlineSmall),
    const SizedBox(height:12),
    if(!active)...[
      const Text('Use the same private Wi-Fi network. One person creates an invitation. The other pastes it below. Your camera and microphone start when you tap a call button.'),
      const SizedBox(height:20),
      FilledButton.icon(onPressed:()=>start(true),icon:const Icon(Icons.video_call),label:const Text('Create invitation')),
      const SizedBox(height:28),
      TextField(controller:input,autocorrect:false,enableSuggestions:false,decoration:const InputDecoration(labelText:'Invitation from your peer',prefixIcon:Icon(Icons.link))),
      const SizedBox(height:12),
      OutlinedButton(onPressed:()=>start(false),child:const Text('Join call')),
      if(label!='Choose how to connect')Text(label),
    ]else FilledButton(onPressed:()=>Navigator.pop(context),child:const Text('Back to app'))
  ]):Column(children:[
    Text(connected?'$label · ${clockTime(elapsed)}':label,style:text.titleMedium),
    if(connected)Text('${frame?"Video received":"Waiting for video"} · ${audio?"Audio received":"Waiting for audio"}',style:text.bodySmall),
    const SizedBox(height:12),
    if(invite!=null)Flexible(child:SingleChildScrollView(child:Panel(child:Column(children:[
      const Text('Share privately. Valid for 3 minutes.'),
      SelectableText(invite!.code,style:text.titleMedium),
      TextButton.icon(onPressed:()async{await Clipboard.setData(ClipboardData(text:invite!.code));if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Invitation copied')));},icon:const Icon(Icons.copy),label:const Text('Copy invitation'))
    ])))),
    Expanded(flex:2,child:ClipRRect(borderRadius:BorderRadius.circular(22),child:ColoredBox(color:const Color(0xff161832),child:Stack(fit:StackFit.expand,children:[
      if(connected)RTCVideoView(remote,objectFit:RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
      if(media!=null)Align(alignment:Alignment.topRight,child:SizedBox(width:connected?102:double.infinity,height:connected?140:double.infinity,child:video?RTCVideoView(local,mirror:front,objectFit:RTCVideoViewObjectFit.RTCVideoViewObjectFitCover):const ColoredBox(color:Colors.black54,child:Icon(Icons.videocam_off,color:Colors.white)))),
    ])))),
    const SizedBox(height:12),
    Wrap(spacing:8,children:[
      if(media!=null)...[
       IconButton.filledTonal(tooltip:muted?'Unmute':'Mute',icon:Icon(muted?Icons.mic_off:Icons.mic),onPressed:(){setState(()=>muted=!muted);for(final track in media!.getAudioTracks()){track.enabled=!muted;}}),
       IconButton.filledTonal(tooltip:video?'Stop camera':'Start camera',icon:Icon(video?Icons.videocam:Icons.videocam_off),onPressed:(){setState(()=>video=!video);for(final track in media!.getVideoTracks()){track.enabled=video;}}),
       IconButton.filledTonal(tooltip:'Switch camera',icon:const Icon(Icons.cameraswitch),onPressed:()async{try{await Helper.switchCamera(media!.getVideoTracks().first);if(mounted)setState(()=>front=!front);}catch(_){status('Camera unavailable');}}),
      ],
      IconButton.filled(tooltip:'Leave',style:IconButton.styleFrom(backgroundColor:Colors.red.shade700),onPressed:()=>Navigator.pop(context),icon:const Icon(Icons.call_end)),
    ])
  ]))));
 }
}
