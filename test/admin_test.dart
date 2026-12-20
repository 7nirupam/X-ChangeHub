import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/screens/admin/console.dart';
import 'package:xchangehub/services/growth.dart';

void main(){
 testWidgets('Admin can reply, confirm membership changes and publish a resource',(t)async{
 await t.binding.setSurfaceSize(const Size(360,780));
 addTearDown(()=>t.binding.setSurfaceSize(null));
 final writes=<Data>[];
 Future<Data> request(String action,[Data args=const {}])async{
 if(action!='dashboard'){writes.add({...args,'action':action});return {};}
 return {
 'tickets':[{'id':'ticket','email':'a@example.invalid','name':'Tester','message':'Help me','status':'Open'}],
 'users':[{'id':'user','name':'Tester','email':'a@example.invalid','premium':false}],
 'materials':[],'activity':[]};
 }
 await t.pumpWidget(MaterialApp(home:StaffConsole(request:request)));
 await t.pumpAndSettle();
 Future<void> tap(String label)async{
 final f=find.text(label).last;
 await t.ensureVisible(f);await t.pumpAndSettle();await t.tap(f);await t.pumpAndSettle();
 }
 await tap('Tester');
 await t.enterText(find.byType(TextFormField).first,'Welcome');
 await tap('Mark resolved');await tap('Save response');
 expect(writes.single['status'],'Resolved');
 await tap('Members');await tap('Tester');await tap('Grant Premium · 30 days');
 expect(writes.length,1);await tap('Confirm');expect(writes.last['days'],30);
 await tap('Content');await tap('New content');
 await t.enterText(find.byType(TextFormField).at(0),'Flutter');
 await t.enterText(find.byType(TextFormField).at(1),'A guide');
 await tap('Publish to Premium members');await tap('Publish');
 expect(writes.last['kind'],'Resource');expect(writes.last['published'],true);
 });
}
