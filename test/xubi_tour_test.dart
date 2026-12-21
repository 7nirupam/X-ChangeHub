import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xchangehub/screens/xubi_tour.dart';

void main() {
  testWidgets('First launch, navigation, skip, replay and finish', (t) async {
    SharedPreferences.setMockInitialValues({});
    expect(await XubiTour.shouldShow(), isTrue);
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () => XubiTour.open(ctx),
              child: const Text('Replay'),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String s) async {
      await t.tap(find.text(s));
      await t.pumpAndSettle();
    }

    await tap('Replay');
    await tap('Next');
    await t.tap(find.byTooltip('Previous'));
    await t.pumpAndSettle();
    expect(find.text('Hi, I’m Xubi!'), findsOneWidget);
    await t.drag(find.byType(PageView), const Offset(-280, 0));
    await t.pumpAndSettle();
    expect(find.text('Trade your skills'), findsOneWidget);
    await tap('Skip');
    expect(await XubiTour.shouldShow(), isFalse);
    SharedPreferences.setMockInitialValues({});
    await tap('Replay');
    for (int i = 0; i < 6; i++) {
      await tap('Next');
    }
    await tap('Get started');
    expect(await XubiTour.shouldShow(), isFalse);
    expect(find.text('Replay'), findsOneWidget);
  });
}
