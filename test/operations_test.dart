import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/screens/admin/operations.dart';
import 'package:xchangehub/services/growth.dart';
void main(){
 testWidgets('empty telemetry is distinct from recorded failures',(t)async{
 await t.binding.setSurfaceSize(const Size(320,720));
 addTearDown(()=>t.binding.setSurfaceSize(null));
 Future<Data> read(String action,[Data args=const {}])async{
 expect(action,'operations');
 return {'at':'2026-12-19T00:00:00Z','bytes':100000,'connections':5,'services':<Data>[
 if(args['minutes']==1440){'service':'AI generation','requests':2,'errors':1,'limited':0,'rejected':0,'inputs':50,'outputs':34,'average':20,'peak':30,'latest':'2026-12-19T00:00:00Z'}
 ]};}
 await t.pumpWidget(MaterialApp(home:Operations(read)));
 await t.pumpAndSettle();
 expect(find.text('No traffic recorded'),findsOneWidget);
 await t.tap(find.text('24 hours'));
 await t.pumpAndSettle();
 expect(find.textContaining('50.0%'),findsOneWidget);
 expect(find.textContaining('50 in / 34 out'),findsOneWidget);
 });
}
