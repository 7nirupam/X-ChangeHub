import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/screens/growth/learn.dart';
import 'package:xchangehub/services/growth.dart';

class FixtureGrowth extends Growth {
  FixtureGrowth() : super(false) {
    loaded = true;
  }
  @override
  String get owner => 'fixture';
  @override
  bool get demo => false;
  @override
  Future<dynamic> request(
    String endpoint, [
    Data body = const {},
    String? bearer,
  ]) async {
    if (endpoint == 'purchases')
      return [
        {
          'created': 1700000000000,
          'amount': 49900,
          'title': 'Monthly access',
          'state': 'review',
          'id': 'order_fixture',
        },
      ];
    if (endpoint == 'mySupport')
      return [
        {
          'created': 1700000000000,
          'reference': 32,
          'message': 'Check my booking',
        },
      ];
    throw StateError('Unexpected request');
  }
}

void main() {
  test('expired or incomplete membership cannot grant access', () {
    final h = FixtureGrowth();
    h.data = {'premium': true};
    expect(h.premium, isFalse);
    h.data['expires'] = DateTime.now().millisecondsSinceEpoch - 1;
    expect(h.premium, isFalse);
    h.data['expires'] = DateTime.now().millisecondsSinceEpoch + 60000;
    expect(h.premium, isTrue);
    h.dispose();
  });
  testWidgets(
    'Payment review and personal support activity on a narrow phone',
    (t) async {
      final h = FixtureGrowth();
      addTearDown(h.dispose);
      await t.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(MaterialApp(home: Learn(h)));
      for (final title in ['Payment history', 'Support requests']) {
        final button = find.text(title);
        if (button.evaluate().isEmpty)
          await t.scrollUntilVisible(
            button,
            -100,
            scrollable: find.byType(Scrollable).first,
          );
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        await t.tap(button);
        await t.pumpAndSettle();
        if (title == 'Payment history') {
          expect(find.textContaining('Do not pay again'), findsOneWidget);
          expect(find.text('order_fixture'), findsOneWidget);
        } else {
          expect(find.text('Check my booking'), findsOneWidget);
          expect(find.text('Request #32'), findsOneWidget);
        }
        await t.pageBack();
        await t.pumpAndSettle();
      }
    },
  );
}
