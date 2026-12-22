import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/services/peer_invite.dart';
void main(){
 test('An invitation binds messages to their purpose and a single room',(){
 final key=PeerInvite.create('192.168.1.10',45678);
 final guest=PeerInvite.parse(key.code.toLowerCase());
 final packet=guest.seal('offer','description');
 expect(key.open('offer',packet),'description');
 expect(()=>key.open('answer',packet),throwsFormatException);
 expect(()=>key.open('offer',packet.replaceAll('description','changed')),throwsFormatException);
 expect(()=>PeerInvite.create(key.ip,key.port).open('offer',packet),throwsFormatException);
 });
 test('Reject nonlocal endpoints, malformed invites and privileged ports',(){
 final code=PeerInvite.create('10.0.2.16',41234).code;
 for(final address in ['127.0.0.1','169.254.169.254','example.com','192.168.1.270','172.32.1.2','8.8.8.8']){
 expect(()=>PeerInvite.parse(code.replaceFirst('10.0.2.16',address)),throwsFormatException);
 }
 expect(()=>PeerInvite.parse(code.replaceFirst('41234','80')),throwsFormatException);
 });
}
