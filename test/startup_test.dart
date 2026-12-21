import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/main.dart';

void main(){
  testWidgets('startup recovers after a synchronous configuration error',(tester)async{
    int tries=0,ready=0;
    await tester.pumpWidget(StartupGate(
      initialize:(){
        if(++tries==1)throw StateError('private debug details');
        return Future.value();
      },
      onReady:()=>ready++,
      child:const SizedBox(key:Key('ready')),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('private debug details'),findsNothing);
    expect(ready,0);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ready')),findsOneWidget);
    expect(ready,1);
  });
  testWidgets('hanging startup times out and late completion cannot start duplicate listeners',(tester)async{
    final pending=Completer<void>();
    int tries=0,ready=0;
    await tester.pumpWidget(StartupGate(
      initialize:()=>++tries==1? pending.future : Future.value(),
      onReady:()=>ready++,
      child:const SizedBox(key:Key('ready')),
    ));
    await tester.pump(const Duration(seconds:13));
    await tester.pumpAndSettle();
    expect(ready,0);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    pending.complete();
    await tester.pumpAndSettle();
    expect(ready,1);
    expect(find.byKey(const Key('ready')),findsOneWidget);
  });
}
