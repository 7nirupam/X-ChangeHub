import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'growth.dart';

const firebaseRtc = !kIsWeb && bool.fromEnvironment('HUB_FIREBASE_RTC');

Future<Data> exchangeGrant(String id) async {
  final user = FirebaseAuth.instance.currentUser;
  final token = await user?.getIdToken();
  if (user == null || token == null) throw HubError('Sign in again to join.');
  final endpoint = learningEndpoint;
  final response = await http.post(endpoint,
    headers: {'Authorization':'Bearer $token','Content-Type':'application/json'},
    body:jsonEncode({'id':id}),
  ).timeout(const Duration(seconds:15));
  if (FirebaseAuth.instance.currentUser?.uid != user.uid) throw HubError('Account changed. Please rejoin.');
  return parseGrant(response);
}

@visibleForTesting
Data parseGrant(http.Response response) {
  if(response.statusCode != 200) {
    throw HubError(const {
      401:'Sign in again to join.',
      403:'Only participants in active exchanges can join.',
      409:'Another study room is still active. Try again in a minute.',
      410:'Daily study time used. Resets at midnight IST.',
      429:'Please wait a few seconds before rejoining.',
    }[response.statusCode] ?? 'Video service unavailable. Try again later.');
  }
  final result=jsonDecode(response.body);
  if(result is! Data || result['rtcUid'] is! int || result['rtcUid']<=0 ||
    result['ttl'] is! int || result['ttl']<=0 || result['ttl']>120 ||
    result['live']!=false || result['mock']!=false ||
    ['channel','appId','token'].any((k)=>result[k] is! String || result[k].isEmpty) ||
    (result['remaining']!=null && result['remaining'] is! int)){
    throw HubError('Could not verify the room. Try again.');
  }
  return result;
}
