import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xchangehub/screens/growth/call_tools.dart';
import 'package:xchangehub/screens/growth/challenges.dart';
import 'package:xchangehub/services/growth.dart';

class TestHub extends Growth{
 TestHub():super(false);
 bool solved=false;
 @override Future<dynamic> request(String endpoint,[Data body=const {},String? bearer])async{
 if(endpoint=='attempt'){
 solved=body['choice']==1;
 return {'correct':solved,'explanation':'Keep earlier versions','points':25};
 }
 return {'points':solved?25:0,'items':[{'id':'x','title':'Storage','topic':'AWS','prompt':'Recover objects','choices':['Logging','Versioning','Metrics','Hosting'],'won':solved}]};
 }
}
void main(){
 test('audio is copied, capped at three seconds, expires during silence and clears',(){
 final ring=RecentAudio();
 for(int i=0;i<400;i++){
 final data=Uint8List(320)..fillRange(0,320,i%255);
 ring.add(i*10,data);data.fillRange(0,data.length,0);
 }
 final clip=ring.snapshot(3990);
 expect(clip.length,96000);expect(clip.first,100);
 expect(ring.snapshot(6990),isEmpty);
 ring.add(7000,Uint8List(320));ring.clear();expect(ring.snapshot(7001),isEmpty);
 });
 testWidgets('notes save for this account and exchange only',(t)async{
 SharedPreferences.setMockInitialValues({});
 await t.pumpWidget(const MaterialApp(home:Scaffold(body:SizedBox(width:320,height:145,child:PrivateNotes('a:1',false)))));
 await t.pumpAndSettle();
 await t.enterText(find.byType(TextField),'Sample notes');
 await t.tap(find.text('Save'));await t.pumpAndSettle();
 final prefs=await SharedPreferences.getInstance();
 expect(prefs.getString('a:1'),'Sample notes');expect(prefs.getString('b:1'),isNull);
 });
 testWidgets('challenge retry and first win',(t)async{
 await t.pumpWidget(MaterialApp(home:Challenges(TestHub())));
 await t.pumpAndSettle();
 for(final s in ['Storage','Logging','Check answer','Versioning','Check answer']){
 await t.tap(find.text(s).last);await t.pumpAndSettle();
 }
 expect(find.text('Correct! +25 points'),findsOneWidget);
 expect(find.text('Keep earlier versions'),findsOneWidget);
 });
}
