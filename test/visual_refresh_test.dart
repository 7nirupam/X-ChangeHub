import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/config/theme.dart';
import 'package:xchangehub/models/freelance_project_model.dart';
import 'package:xchangehub/models/skill_exchange_model.dart';
import 'package:xchangehub/screens/exchange/exchanges_screen.dart';
import 'package:xchangehub/screens/freelance/marketplace_screen.dart';
import 'package:xchangehub/screens/portfolio/leaderboard_screen.dart';
import 'redesign_test.dart' show member;

FreelanceProjectModel project(ProjectDifficulty difficulty) =>
    FreelanceProjectModel(
      id: 'demo',
      clientId: 'client',
      clientName: 'Asha',
      title: 'Design a campus event app',
      description:
          'Create a mobile event calendar and a simple registration flow.',
      requiredSkills: ['Flutter', 'Figma'],
      difficulty: difficulty,
      budget: 250,
      estimatedDuration: 7,
      createdAt: DateTime(2026),
    );
Widget exchange(String viewer) => ExchangeHeader(
  SkillExchangeModel(
    id: 'sample',
    requesterId: 'lea',
    teacherId: 'sam',
    requesterName: 'Lea',
    teacherName: 'Sam',
    skillRequested: 'Python',
    skillOffered: 'Product design',
    createdAt: DateTime(2026),
  ),
  viewer: viewer,
  isActive: true,
  isCompleted: false,
);

void main() {
  testWidgets('Both exchange roles see their partner and can open details', (
    t,
  ) async {
    for (final id in ['lea', 'sam']) {
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: exchange(id)),
        ),
      );
      expect(find.text(id == 'lea' ? 'Sam' : 'Lea'), findsOneWidget);
      await t.tap(find.byTooltip('Exchange details'));
      await t.pumpAndSettle();
      expect(find.byType(ExchangeInfo), findsOneWidget);
      Navigator.pop(t.element(find.byType(ExchangeInfo)));
      await t.pumpAndSettle();
    }
  });
  testWidgets('Narrow phone project and leaderboard layout', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [ProjectCard(project(ProjectDifficulty.intermediate))],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('View Details'), findsOneWidget);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: LeaderboardScreen(
          load: () async => [
            for (final n in ['A', 'B', 'C', 'D']) member(n),
          ],
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('#1'), findsWidgets);
  });
}
