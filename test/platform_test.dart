import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/screens/admin/platform_panel.dart';
import 'package:xchangehub/services/diagnostics.dart';
import 'package:xchangehub/services/growth.dart';
void main(){
 test('call reporting ignores missing data, bounds metrics and excludes personal data',(){
 final q=CallQuality();
 expect(q.summary['sampled'],false);
 q.add(null,2,100);q.add(1,5,200);q.add(9,2,100);
 expect(q.summary,{'sampled':true,'loss':7,'delay':150,'joined':false,'joinMs':0,'seconds':0,'rejoins':0});
 });
 test('diagnostics disabled preserves results, failures and avoids duplicate requests',()async{
 var calls=0;
 expect(await Diagnostics.timed('test',()async=>++calls),1);
 await expectLater(Diagnostics.timed<void>('test',()async{calls++;throw StateError('sample');}),throwsStateError);
 expect(calls,2);
 });
 test('cost uses both tiers and prompt inputs',(){
 expect(inferenceCost({'inputs':1000000,'paid_tokens':750000,'free_tokens':250000}),closeTo(0.54,0.000001));
 expect(inferenceCost({}),0);
 });
 testWidgets('admin must confirm policy changes and uses server revision',(t)async{
 await t.binding.setSurfaceSize(const Size(350,750));
 addTearDown(()=>t.binding.setSurfaceSize(null));
 final writes=<Data>[];
 final Data d={'usage':<String,dynamic>{},'week':[],'incidents':[],'calls':<String,dynamic>{},'policy':<String,dynamic>{'ai':true,'checkout':true,'daily_limit':0,'revision':5}};
 Future<Data> send(String op,[Data args=const {}])async{writes.add({'action':op,...args});return {};}
 await t.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(child:PlatformPanel(d,send,(){})))));
 Future<void> tap(String label)async{
 final finder=find.text(label).last;
 await t.ensureVisible(finder);await t.pumpAndSettle();await t.tap(finder);await t.pumpAndSettle();
 }
 await tap('Emergency controls');await tap('AI generation');await tap('Cancel');expect(writes,isEmpty);
 await tap('Edit daily cap');await t.enterText(find.byType(TextFormField),'-1');await tap('Confirm');expect(writes,isEmpty);
 await t.enterText(find.byType(TextFormField),'24000');await tap('Confirm');
 expect(writes.single,{'action':'policy','target':'dailyLimit','limit':24000,'revision':5});
 });
}
