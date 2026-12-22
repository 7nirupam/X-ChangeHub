import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';

/// One-use invitation. Pass this privately to the other participant.
class PeerInvite {
  PeerInvite._(this.ip,this.port,this.secret);
  final String ip,secret;
  final int port;
  String get code=>'$ip:$port/$secret';
  static bool privateIp(String ip){
    final parts=ip.split('.');
    if(parts.length!=4||parts.any((p)=>!RegExp(r'^(0|[1-9][0-9]{0,2})$').hasMatch(p)||int.parse(p)>255))return false;
    final a=int.parse(parts[0]),b=int.parse(parts[1]);
    return a==10 || (a==172&&b>=16&&b<=31) || (a==192&&b==168);
  }
  factory PeerInvite.create(String ip,int port){
    final random=Random.secure();
    const alphabet='ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    return PeerInvite.parse('$ip:$port/${List.generate(20,(_)=>alphabet[random.nextInt(alphabet.length)]).join()}');
  }
  factory PeerInvite.parse(String input){
    final match=RegExp(r'^([0-9.]+):([0-9]{4,5})/([A-HJ-NP-Z2-9]{20})$').firstMatch(input.trim().toUpperCase());
    if(match==null||!privateIp(match[1]!))throw const FormatException('Invalid invitation');
    final port=int.parse(match[2]!);
    if(port<1024||port>65535)throw const FormatException('Invalid port');
    return PeerInvite._(match[1]!,port,match[3]!);
  }
  String _sign(String type,String text)=>Hmac(sha256,ascii.encode(secret)).convert(utf8.encode('$type\n$text')).toString();
  String seal(String type,String sdp)=>jsonEncode([sdp,_sign(type,sdp)]);
  String open(String type,String packet){
    final raw=jsonDecode(packet);
    if(raw is! List || raw.length!=2||raw[0] is! String||raw[1] is! String)throw const FormatException();
    final actual=raw[1] as String,expected=_sign(type,raw[0]);
    if(actual.length!=expected.length)throw const FormatException();
    var difference=0;
    for(var i=0;i<actual.length;i++){difference|=actual.codeUnitAt(i)^expected.codeUnitAt(i);}
    if(difference!=0)throw const FormatException('Invalid invitation');
    return raw[0];
  }
}
