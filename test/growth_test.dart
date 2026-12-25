import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xchangehub/screens/growth/dashboard.dart';
import 'package:xchangehub/screens/growth/learn.dart';
import 'package:xchangehub/screens/home/home_screen.dart';
import 'package:xchangehub/services/growth.dart';
import 'package:xchangehub/config/theme.dart';

void main() {
  test('India midnight and free allowance', () {
    expect(clockTime(900), '15:00');
    expect(
      indiaDay(DateTime.utc(2026, 12, 16, 18, 30)),
      indiaDay(DateTime.utc(2026, 12, 16, 18, 29)) + 1,
    );
  });
  testWidgets('test edition: free discovery, Premium activation and roadmap', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await t.binding.setSurfaceSize(const Size(360, 760));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const HomeScreen(guest: true),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String s) async {
      final f = find.text(s).first;
      await t.pumpAndSettle();
      if (find.text(s).evaluate().isEmpty)
        await t.scrollUntilVisible(
          find.text(s),
          220,
          scrollable: find.byType(Scrollable).first,
        );
      await Scrollable.ensureVisible(t.element(f), alignment: 0.5);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    expect(find.textContaining('15:00'), findsOneWidget);
    await tap('Mini Group Activities');
    await tap('Cloud study circle');
    await tap('Join circle');
    expect(find.textContaining('Joined'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await tap('Learn');
    await tap('Premium · ₹299');
    await tap('Simulate payment · ₹299');
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await tap('Build my roadmap');
    await t.enterText(find.byType(TextField).first, 'UX designer');
    await tap('Continue');
    await tap('Continue');
    await tap('Open my path');
    expect(find.text('Week 1'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await tap('Home');
    expect(find.textContaining('Unlimited study time'), findsOneWidget);
  }, skip: !preview);
  test(
    'test edition: persistence, mentor booking, network and paywall',
    () async {
      SharedPreferences.setMockInitialValues({});
      final h = Growth(true);
      await h.load();
      expect(h.remaining, 900);
      expect(h.catalog.length, 5);
      await expectLater(h.posts('Careers'), throwsA(isA<HubError>()));
      await h.simulate('slot0');
      expect(h.catalog.first['booked'], true);
      expect(h.premium, false);
      await h.simulate('premium');
      await h.posts('Careers', 'Test question');
      final copy = Growth(true);
      await copy.load();
      expect(copy.premium, true);
      expect(copy.catalog.first['booked'], true);
      expect((await copy.posts('Careers')).first['body'], 'Test question');
    },
    skip: !preview,
  );

  test(
    'web without STUDIO_ORIGIN skips /api/handoff and marks loaded cleanly',
    () async {
      final h = Growth(false, isWebOverride: true, studioOriginOverride: '');
      expect(h.isWebStudioUnconfigured, isTrue);

      await h.load();
      expect(h.loaded, isTrue);
      expect(h.error, isNull);
      expect(h.catalog, isEmpty);
      await expectLater(h.request('handoff'), throwsA(isA<HubError>()));

      final nativeHub = Growth(
        false,
        isWebOverride: false,
        studioOriginOverride: '',
      );
      expect(nativeHub.isWebStudioUnconfigured, isFalse);

      final configuredWebHub = Growth(
        false,
        isWebOverride: true,
        studioOriginOverride: 'https://studio.example.com',
      );
      expect(configuredWebHub.isWebStudioUnconfigured, isFalse);
    },
  );

  testWidgets(
    'Dashboard and Learn show graceful Web fallback without STUDIO_ORIGIN',
    (t) async {
      final h = Growth(true, isWebOverride: true, studioOriginOverride: '');
      await h.load();

      int selectedTab = 0;
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Dashboard(h, (i) => selectedTab = i),
        ),
      );
      await t.pumpAndSettle();

      final studyTile = find.ancestor(
        of: find.text('Study Rooms'),
        matching: find.byType(ListTile),
      );
      expect(find.text('Study Rooms'), findsOneWidget);
      expect(
        find.descendant(
          of: studyTile,
          matching: find.byIcon(Icons.videocam_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: studyTile,
          matching: find.byIcon(Icons.arrow_forward_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.text('Open Exchanges to start a WebRTC or Zoho room'),
        findsNothing,
      );
      expect(find.textContaining('Time unavailable'), findsNothing);
      expect(find.textContaining('tap to retry'), findsNothing);

      await t.tap(find.text('Study Rooms'));
      await t.pumpAndSettle();
      expect(selectedTab, 1);

      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Learn(h),
        ),
      );
      await t.pumpAndSettle();

      expect(find.text('Learn with XChangeHub'), findsOneWidget);
      expect(find.text('Available on Web'), findsOneWidget);
      expect(find.textContaining('Tap to retry'), findsNothing);
      expect(
        find.textContaining('Could not refresh learning services'),
        findsNothing,
      );
    },
  );
}
