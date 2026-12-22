import 'dart:async';
import 'dart:ui';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_performance/firebase_performance.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Diagnostics {
 static const key='diagnostics.optin.v1';
 static bool get supported=>!kIsWeb && defaultTargetPlatform==TargetPlatform.android;
 static final active=ValueNotifier(false);
 static Future<void> configure(bool enabled) async{
  if(!supported)return;
  final prefs=await SharedPreferences.getInstance();
  active.value=false;
  await prefs.setBool(key,false);
  try{
    await FirebasePerformance.instance.setPerformanceCollectionEnabled(enabled);
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(enabled);
    if(!enabled)await FirebaseCrashlytics.instance.deleteUnsentReports();
    await prefs.setBool(key,enabled);
    active.value=enabled;
  }catch(_){
    try{await FirebasePerformance.instance.setPerformanceCollectionEnabled(false);}catch(_){}
    try{await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(false);}catch(_){}
    rethrow;
  }
 }
 static Future<void> install()async{
  if(!supported)return;
  try{
   if((await SharedPreferences.getInstance()).getBool(key)==true)await configure(true);
  }catch(_){}
  final previous=FlutterError.onError;
  FlutterError.onError=(details){
   previous?.call(details);
   unawaited(report(details.exception,details.stack??StackTrace.current,true));
  };
  final prior=PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError=(error,stack){
   unawaited(report(error,stack,true));
   return prior?.call(error,stack)??false;
  };
 }
 static Future<void> report(Object error,StackTrace stack,bool fatal)async{
  if(!active.value)return;
  try{
   await FirebaseCrashlytics.instance.recordError(error.runtimeType.toString(),stack,fatal:fatal,printDetails:false);
  }catch(_){}
 }
 static Future<T> timed<T>(String label,Future<T> Function() operation)async{
  if(!active.value)return operation();
  Trace? trace;
  try{
    trace=FirebasePerformance.instance.newTrace(label);
    await trace.start();
  }catch(_){trace=null;}
  try{return await operation();}catch(e,s){
    try{trace?.incrementMetric('failed',1);}catch(_){}
    unawaited(report(e,s,false));
    rethrow;
  }finally{
    try{await trace?.stop();}catch(_){}
  }
 }
}

class CallQuality{
 final timer=Stopwatch();
 int? joinMs;
 int samples=0,loss=0,delay=0,rejoins=0;
 void add(int? rx,int? tx,int? ms){
  if(rx==null||tx==null||ms==null||rx<0||tx<0||ms<0)return;
  samples++;
  loss+=(rx>tx?rx:tx).clamp(0,100);
  delay+=ms.clamp(0,60000);
 }
 Map<String,dynamic> get summary=>{
 'joined':joinMs!=null,'joinMs':(joinMs??0).clamp(0,60000),
 'seconds':timer.elapsed.inSeconds.clamp(0,86400),'rejoins':rejoins.clamp(0,100),
 'sampled':samples>0,'loss':samples==0?0:loss~/samples,'delay':samples==0?0:delay~/samples};
}
