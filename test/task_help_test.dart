import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/screens/growth/task_help.dart';
import 'package:xchangehub/services/growth.dart';
import 'package:xchangehub/services/session_checkout.dart';

class Tutor extends Growth {
  Tutor() : super(false);
  @override
  bool get demo => false;
  @override
  String get owner => 'student';
  final requests = <Data>[];
  @override
  Future<dynamic> request(
    String endpoint, [
    Data body = const {},
    String? bearer,
  ]) async {
    expect(endpoint, 'mentor');
    requests.add(body);
    return {
      'history': [
        {'ask': body['text'], 'answer': 'What happens with an empty list?'},
      ],
      'remaining': 0,
    };
  }
}

void main() {
  testWidgets(
    'Xubi coaches without grading or submitting, then stops at quota',
    (t) async {
      final h = Tutor();
      addTearDown(h.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TaskHelp(h, 'Write a Python function')),
        ),
      );
      await t.tap(find.text('Ask Xubi'));
      await t.pumpAndSettle();
      expect(h.requests, isEmpty);
      await t.enterText(find.byType(TextField), 'How do I start?');
      await t.tap(find.text('Test case'));
      await t.pumpAndSettle();
      final request = h.requests.single;
      expect(request['kind'], 'chat');
      expect(request['text'], contains('Write a Python function'));
      expect(request['text'], contains('How do I start?'));
      expect(find.text('What happens with an empty list?'), findsOneWidget);
      expect(find.text('Test case'), findsNothing);
      await t.tap(find.text('Back to task'));
      await t.pumpAndSettle();
      expect(find.text('Ask Xubi'), findsOneWidget);
    },
  );
  test('Only the 299 INR 30-day plan qualifies', () async {
    final h = Tutor()..data = {'testCheckout': true, 'adminSandbox': true};
    final plan = {'id': 'premium', 'amount': 29900, 'days': 30};
    expect(isPremiumPlan(plan), isTrue);
    for (final stale in [
      {'amount': 49900},
      {'days': 31},
      {'id': 'other'},
    ]) {
      expect(isPremiumPlan({...plan, ...stale}), isFalse);
    }
    expect(
      await SessionCheckout.start(h, plan, 49900),
      SessionCheckout.describe('unavailable'),
    );
    expect(h.requests, isEmpty);
    expect(SessionCheckout.describe('sandbox'), contains('unchanged'));
    h.dispose();
  });
}
