
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const premiumPaise = 29900;
bool isPremiumPlan(Map<String,dynamic> p) => p['id']=='premium' && p['amount']==premiumPaise && p['days']==30;
const testRelease = bool.fromEnvironment("HUB_TEST_RELEASE");
const preview = kDebugMode && bool.fromEnvironment('HUB_PREVIEW');
const useSupabaseHub = !kIsWeb && String.fromEnvironment('STUDIO_ORIGIN') == '';
const hubHost = String.fromEnvironment('XCH_SUPABASE_HOST',defaultValue:'upctrgobbtdcuedvgauo.supabase.co');
final learningEndpoint = Uri.https(hubHost,'/functions/v1/learning');
const modes = ['Theory','Practical','Real-world projects','Peer discussion'];
typedef Data = Map<String,dynamic>;
String clockTime(int seconds)=>'${(seconds~/60).toString().padLeft(2,'0')}:${(seconds%60).toString().padLeft(2,'0')}';
int indiaDay(DateTime instant)=>(instant.millisecondsSinceEpoch+19800000)~/86400000;
class MissingEventProfile implements Exception {}
class HubError implements Exception{
 final String message;
 HubError(this.message);
 @override String toString()=>message;
}

Data mobileRequest(String endpoint,Data body)=>{...body,'action':endpoint,if(endpoint=='mentor')'provider':'jarvislabs'};

class Growth extends ChangeNotifier{
 static const String configuredStudioOrigin = String.fromEnvironment('STUDIO_ORIGIN');
 Growth(
  this.guest, {
  @visibleForTesting bool? isWebOverride,
  @visibleForTesting String? studioOriginOverride,
 }) : _isWebPlatform = isWebOverride ?? kIsWeb,
      _studioOrigin = studioOriginOverride ?? configuredStudioOrigin;
 final bool guest;
 final bool _isWebPlatform;
 final String _studioOrigin;
 bool get _useSupabase => !_isWebPlatform && _studioOrigin.trim().isEmpty;
 bool get isWebStudioUnconfigured => !demo && _isWebPlatform && _studioOrigin.trim().isEmpty;
 bool get demo=>preview;
 Data data={};
 List<Data> catalog=[];
 List<Data> plans=[];
 String? error;
 bool loaded=false;
 String? get owner => guest ? null : FirebaseAuth.instance.currentUser?.uid;
 String? session;
 late SharedPreferences prefs;
 late String key;
 bool closed=false;
 @override void dispose(){closed=true;super.dispose();}
 void changed(){if(!closed)notifyListeners();}
 bool get premium=>data['premium']==true && (demo || (data['expires'] is int && data['expires'] > DateTime.now().millisecondsSinceEpoch));
 int get remaining=>data['remaining']??900;
 Data? get path=>data['path'];
 Future<void> save()async{
  changed();
  if(demo)await prefs.setString(key,jsonEncode(data));
 }
 Future<dynamic> request(String endpoint,[Data body=const {},String? bearer])async{
  if(isWebStudioUnconfigured && endpoint!='groupEvent')throw HubError('Learning hub extras require STUDIO_ORIGIN on web.');
  final viaHub=_useSupabase||endpoint=='groupEvent';
  final base=Uri.parse(_studioOrigin.isEmpty&&_isWebPlatform?Uri.base.origin:_studioOrigin);
  if(!viaHub && base.scheme!='https'&&!['localhost','127.0.0.1'].contains(base.host))throw HubError('Learning services need a secure server connection.');
  if(endpoint=='checkout' && !(_useSupabase && testRelease && !guest && !demo &&
      data['testCheckout']==true && data['adminSandbox']==true && body['plan']==true &&
      body['product']=='premium' && body['quoted']==premiumPaise && plans.any(isPremiumPlan))) {
    throw HubError('Purchases are closed during the free pilot.');
  }
  final identity=owner;
  final access=viaHub?await FirebaseAuth.instance.currentUser?.getIdToken():bearer??session;
  if(viaHub && (access==null||identity!=owner))throw HubError('Please sign in again.');
  final r=await http.post(viaHub?learningEndpoint:base.replace(path:'/api/$endpoint'),headers:{'Authorization':'Bearer $access','Content-Type':'application/json'},body:jsonEncode(viaHub?mobileRequest(endpoint,body):body)).timeout(const Duration(seconds:50));
  if(endpoint=='groupEvent' && ['list','manage'].contains(body['op']) && r.statusCode==409) throw MissingEventProfile();
  if(endpoint=='groupEvent' && r.statusCode!=200)throw HubError(const {400:'Check the event details and local start time.',401:'Your session expired. Sign in again.',403:'Check your verified email and event permissions.',404:'Event ended or no longer published.',409:'Event or profile changed. Refresh and retry.',423:'Account access is suspended.',429:'Wait a moment and retry.'}[r.statusCode]??'Event service unavailable. Tap to retry.');
  if(r.statusCode!=200)throw HubError(const {401:'Sign in again to continue.',403:'Access restricted. Check your plan and verified email.',409:'Seat unavailable or another room is still active.',410:'Daily study time used. Resets at midnight IST.',429:'Please wait a moment and retry.'}[r.statusCode]??'Service unavailable. Please retry.');
  if(identity!=owner)throw HubError('Account changed.');
  return jsonDecode(r.body);
 }
 Future<void> load()async{
  error=null;
  if(isWebStudioUnconfigured){
   data={};
   plans=[];
   catalog=[];
   loaded=true;
   changed();
   return;
  }
  try{
   if(demo){
    key='hub_test_2_${guest?"guest":FirebaseAuth.instance.currentUser?.uid}';
    prefs=await SharedPreferences.getInstance();
    data=jsonDecode(prefs.getString(key)??'{}');
    final day=indiaDay(DateTime.now());
    if(data['day']!=day){data['day']=day;data['remaining']=900;}
    plans=[{'title':'Premium','id':'premium','amount':premiumPaise,'days':30}];
    catalog=[];
    for(final row in [
     ['mentor','Asha Rao','Cloud architect · Review your portfolio and practise a technical interview.',59900,''],
     ['mentor','Dev Shah','Product designer · Bring a case study for a 45-minute critique.',39900,''],
     ['workshop','Publish your portfolio','Build a public project page with a live instructor.',19900,''],
     ['training','From code to cloud','Two practical labs on pipelines and monitoring.',39900,''],
     ['meetup','Pune builders','Share your project and meet other learners.',9900,'Pune · Demo Hall']
    ]){
     final i=catalog.length;
     catalog.add({'kind':row[0],'title':row[1],'details':row[2],'amount':row[3],'venue':row[4],'id':'slot$i','seats':i<2?1:12,'booked':data['slot$i']==true,'dates':List.generate(i==3?2:1,(j)=>DateTime.fromMillisecondsSinceEpoch((day+2+i+j)*86400000+43200000,isUtc:true).toIso8601String())});
    }
    await save();
   }else{
    if(_useSupabase){
     final Data account=await request('account');
     if(account['uid']!=owner)throw HubError('Sign in again.');
     data=account;
     plans=List<Data>.from(account['plans']??[]);
     catalog=List<Data>.from(account['catalog']??[]);
    }else{
    final token=await FirebaseAuth.instance.currentUser!.getIdToken();
    final ticket=await request('handoff',{},token);
    session=(await request('redeem',{},ticket['ticket']))['session'];
    data=await request('account');
    plans=List<Data>.from(data['plans']);
    catalog=List<Data>.from(await request('catalog'));
    if(premium){final plan=await request('path');if(plan['result']!=null)data['path']=plan;}
    }
   }
  }catch(e){error=e is HubError?e.message:'Could not refresh learning services.';}
  loaded=true;changed();
 }
 Future<void> simulate(String id)async{
  if(!demo)throw StateError('Preview only');
  data[id]=true;
  await save();await load();
 }
 Future<void> createPlan(Data profile,String feedback)async{
  if(!premium)throw HubError('Premium required');
  if(!demo){data['path']=await request('path',{...profile,'feedback':feedback});}
  else{
   final g=profile['goal'],h=profile['hours'],first=profile['rank'][0];
   final topics=profile['level']=='beginner'?['core vocabulary','tools','a guided project','portfolio presentation']:['role requirements','a prototype','testing and feedback','interview practice'];
   data['path']={'profile':profile,'result':{'gaps':['Applied $g skills','Evidence of impact','Peer feedback'],'weeks':topics.map((t)=><String,dynamic>{
    'read':'Compare two $g job descriptions. Identify the skills related to $t.',
    'practice':'Start with $first. Use ${(h*30).round()} minutes for $t${feedback.isEmpty?'':'. Focus on your check-in: $feedback'}.',
    'project':'Create a $g portfolio example demonstrating $t. Document one decision and its outcome.',
    'peer':'Ask a peer to review your work on $t. Record one improvement.'
   }).toList()}};
  }
  await save();
 }
 Future<List<Data>> posts(String topic,[String? message,String? parent,int offset=0])async{
  if(!premium)throw HubError('Premium required');
  if(!demo)return List<Data>.from(await request('network',{'topic':topic,'offset':offset,if(parent!=null)'parent':parent,if(message!=null)'message':message}));
  final entries=List<Data>.from(data[topic]??[{'body':const {'Careers':'What helped you prepare for your first interview?','Projects':'Share one project you want feedback on.','Mentor Q&A':'Which skill would you like to discuss with a mentor?'}[topic],'mine':0}]);
  if(message!=null){entries.insert(0,{'body':message,'mine':1});data[topic]=entries;await save();}
  return entries;
 }
}
