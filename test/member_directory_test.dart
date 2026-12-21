import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/screens/admin/console.dart';
import 'package:xchangehub/services/growth.dart';

void main() {
  testWidgets(
    'Premium opens a member beyond the first page and searches the server',
    (t) async {
      await t.binding.setSurfaceSize(const Size(320, 760));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final users = List.generate(
        31,
        (i) => <String, dynamic>{
          'id': '$i',
          'name': 'Student $i',
          'email': 's$i@example.invalid',
          'premium': i == 30,
          if (i == 30) 'expires': '2030-06-01T00:00:00Z',
        },
      );
      final calls = <Data>[];
      Future<Data> request(String action, [Data args = const {}]) async {
        calls.add(args);
        return {
          'members': 31,
          'active': 1,
          'open': 0,
          'users': users
              .where((u) => u['email'].contains(args['query'] ?? ''))
              .skip(args['offset'] ?? 0)
              .take(26)
              .toList(),
        };
      }

      await t.pumpWidget(MaterialApp(home: StaffConsole(request: request)));
      await t.pumpAndSettle();
      expect(find.text('31'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      await t.tap(find.text('Premium'));
      await t.pumpAndSettle();
      expect(calls.last['offset'], 25);
      expect(find.text('Student 30'), findsOneWidget);
      expect(find.text('Student 0'), findsNothing);
      await t.enterText(find.byType(TextField), 's30@');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      expect(calls.last['query'], 's30@');
      await t.tap(find.text('Student 30'));
      await t.pumpAndSettle();
      expect(find.text('Extend Premium · 30 days'), findsOneWidget);
    },
  );
}
