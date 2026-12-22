import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/services/exchange_video.dart';
import 'package:xchangehub/services/growth.dart';

void main(){
 test('Native room accepts a real grant shape and rejects simulation',(){
 final grant={'rtcUid':123,'ttl':60,'live':false,'mock':false,'appId':'app','channel':'channel','token':'test','remaining':900};
 Data parse()=>parseGrant(http.Response(jsonEncode(grant),200));
 expect(parse()['remaining'],900);
 grant['mock']=true;
 expect(parse,throwsA(isA<HubError>()));
 });
 test('Access errors never display provider response data',(){
 for(final code in [401,403,409,410,429,503]){
 expect(()=>parseGrant(http.Response('private',code)),throwsA(isA<HubError>().having((e)=>e.message,'message',isNot(contains('private')))));
 }
 });
}
