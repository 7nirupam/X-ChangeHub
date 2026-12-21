import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/screens/admin/announcements.dart';

void main(){
 testWidgets('selected by default, requires confirmation and reuses retry id',(t)async{
 final sent=<Map<String,dynamic>>[];
 await t.pumpWidget(MaterialApp(home:Announcements(send:(payload)async{sent.add(payload);return sent.length==1?503:202;})));
 Future<void> tap(String label)async{
 await t.ensureVisible(find.text(label));
 await t.tap(find.text(label));
 await t.pumpAndSettle();
 }
 await tap('Review notification');
 expect(find.textContaining('valid account'), findsOneWidget);
 final fields=find.byType(TextField);
 await t.enterText(fields.at(0),'a@b.co,A@b.co, c@d.co');
 await t.enterText(fields.at(1),'Test');
 await t.enterText(fields.at(2),'Message');
 await tap('Review notification');
 await tap('Cancel');
 expect(sent,isEmpty);
 for(int i=0;i<2;i++){await tap('Review notification');await tap('Send now');}
 expect(sent[0]['emails'],['a@b.co','c@d.co']);
 expect(sent[0]['id'],sent[1]['id']);
 expect(sent[0]['all'],false);
 await tap('Everyone');
 await t.enterText(fields.at(0),'All');
 await t.enterText(fields.at(1),'Test');
 await tap('Review notification');
 await tap('Send to everyone');
 expect(sent.last['all'],true);
 expect(sent.last['emails'],isEmpty);
 expect(find.text('Selected accounts only'), findsOneWidget);
 });
}
