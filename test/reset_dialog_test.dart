import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/screens/auth/reset_dialog.dart';

void main() {
  testWidgets('validates, trims, suppresses duplicates and retries', (t) async {
    final pending = Completer<String?>();
    final emails = <String>[];
    await t.pumpWidget(MaterialApp(home: Scaffold(body:ResetDialog(email:'bad', send:(email) async {
      emails.add(email);
      if (emails.length == 1) return pending.future;
      return null;
    }))));
    Future<void> send() async {
      await t.tap(find.text('Send reset link'));
      await t.pump();
    }
    await send();
    expect(emails,isEmpty);
    expect(find.text('Enter a valid email address.'),findsOneWidget);
    await t.enterText(find.byType(TextFormField),' test@example.org ');
    await send();
    await t.tap(find.text('Sending…'));
    expect(emails,['test@example.org']);
    pending.complete('Retry later');
    await t.pumpAndSettle();
    expect(find.text('Retry later'),findsOneWidget);
    await send();
    await t.pumpAndSettle();
    expect(find.text('Check your inbox'),findsOneWidget);
    expect(emails.length,2);
  });
}
