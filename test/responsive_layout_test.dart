import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xchangehub/config/theme.dart';
import 'package:xchangehub/core/design_system/auth_layout.dart';
import 'package:xchangehub/models/freelance_project_model.dart';
import 'package:xchangehub/models/skill_exchange_model.dart';
import 'package:xchangehub/models/user_model.dart';
import 'package:xchangehub/providers/auth_provider.dart';
import 'package:xchangehub/screens/auth/login_screen.dart';
import 'package:xchangehub/screens/exchange/find_matches_screen.dart';
import 'package:xchangehub/screens/freelance/marketplace_screen.dart';
import 'package:xchangehub/screens/home/home_screen.dart';
import 'package:xchangehub/screens/profile/profile_screen.dart';
import 'package:xchangehub/utils/responsive.dart';
import 'package:xchangehub/widgets/exchange_dialogs.dart';
import 'package:xchangehub/widgets/responsive_layout.dart';

import 'redesign_test.dart' show LocalAccount;

const _viewports = <(String, Size)>[
  ('320x720', Size(320, 720)),
  ('375x812', Size(375, 812)),
  ('430x932', Size(430, 932)),
  ('768x1024', Size(768, 1024)),
  ('1024x768', Size(1024, 768)),
  ('1366x768', Size(1366, 768)),
  ('1440x900', Size(1440, 900)),
  ('1920x1080', Size(1920, 1080)),
];

UserModel _richUser(String id) => UserModel(
  uid: id,
  email: 'alex.fernandez@example.org',
  username: 'alex_dev_mentor',
  fullName: 'Alexandria Fernandez-Patel',
  bio:
      'Full-stack mentor teaching Flutter, Dart, Firebase, and cloud systems.',
  createdAt: DateTime(2024),
  lastActive: DateTime(2026),
  skillsToTeach: ['Flutter', 'Dart', 'Firebase', 'WebRTC'],
  skillsToLearn: ['System Design', 'UI/UX Design', 'Python'],
  verifiedSkills: ['Flutter'],
  completedExchanges: 5,
  completedProjects: 2,
  badges: ['First Exchange', 'Top Mentor'],
  averageRating: 4.9,
  xpPoints: 420,
  level: 4,
);

SkillExchangeModel _sampleExchange() => SkillExchangeModel(
  id: 'ex-1',
  requesterId: 'learner-1',
  teacherId: 'teacher-1',
  requesterName: 'Priya Sharma',
  teacherName: 'Alexandria Fernandez-Patel',
  skillOffered: 'Product Design',
  skillRequested: 'Flutter Architecture & State Management',
  status: ExchangeStatus.pending,
  createdAt: DateTime(2026, 3, 1),
);

FreelanceProjectModel _sampleProject() => FreelanceProjectModel(
  id: 'proj-1',
  clientId: 'client-1',
  clientName: 'Asha',
  title: 'Build a Responsive Student Exchange Portal',
  description:
      'Create a multi-breakpoint dashboard and scheduling experience across web and mobile.',
  requiredSkills: ['Flutter', 'Responsive UI', 'Firebase'],
  difficulty: ProjectDifficulty.intermediate,
  budget: 350,
  estimatedDuration: 10,
  createdAt: DateTime(2026),
);

void expectNoOverflow(WidgetTester t) {
  final ex = t.takeException();
  if (ex != null) {
    fail(ex is FlutterError ? ex.toStringDeep() : ex.toString());
  }
}

void main() {
  group('Responsive breakpoint helpers', () {
    test('maps viewport widths to exact DeviceSize categories', () {
      expect(Responsive.deviceForWidth(320), DeviceSize.smallMobile);
      expect(Responsive.deviceForWidth(480), DeviceSize.smallMobile);
      expect(Responsive.deviceForWidth(481), DeviceSize.largeMobile);
      expect(Responsive.deviceForWidth(767), DeviceSize.largeMobile);
      expect(Responsive.deviceForWidth(768), DeviceSize.tablet);
      expect(Responsive.deviceForWidth(1023), DeviceSize.tablet);
      expect(Responsive.deviceForWidth(1024), DeviceSize.laptop);
      expect(Responsive.deviceForWidth(1439), DeviceSize.laptop);
      expect(Responsive.deviceForWidth(1440), DeviceSize.desktop);
      expect(Responsive.deviceForWidth(1920), DeviceSize.desktop);
    });

    test('computes grid columns and content width constraints', () {
      expect(Responsive.gridColumns(320), 1);
      expect(Responsive.gridColumns(768), 2);
      expect(Responsive.gridColumns(1024), 2);
      expect(Responsive.gridColumns(1440), 3);
      expect(Responsive.maxContentWidth(1920), 1280);
      expect(Responsive.maxContentWidth(1200), 1120);
      expect(Responsive.maxContentWidth(375), double.infinity);
    });
  });

  group('Multi-viewport layout verification', () {
    for (final (label, size) in _viewports) {
      testWidgets('HomeScreen guest navigation & tabs at $label', (t) async {
        SharedPreferences.setMockInitialValues({});
        await t.binding.setSurfaceSize(size);
        addTearDown(() => t.binding.setSurfaceSize(null));

        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const HomeScreen(guest: true),
          ),
        );
        await t.pumpAndSettle();

        expectNoOverflow(t);
        if (size.width < ResponsiveBreakpoints.tabletMin) {
          expect(find.byType(NavigationBar), findsOneWidget);
          expect(find.byType(NavigationRail), findsNothing);
        } else {
          expect(find.byType(NavigationRail), findsOneWidget);
          expect(find.byType(NavigationBar), findsNothing);
          final rail = t.widget<NavigationRail>(find.byType(NavigationRail));
          expect(
            rail.extended,
            size.width >= ResponsiveBreakpoints.desktopMin,
          );
        }

        for (final icon in [
          Icons.swap_horiz_rounded,
          Icons.auto_awesome_outlined,
          Icons.storefront_outlined,
          Icons.person_outline_rounded,
        ]) {
          await t.tap(find.byIcon(icon).last);
          await t.pumpAndSettle();
          expectNoOverflow(t);
        }
      });

      testWidgets('ProfileScreen & FindMatches & Marketplace at $label', (
        t,
      ) async {
        await t.binding.setSurfaceSize(size);
        addTearDown(() => t.binding.setSurfaceSize(null));

        final auth = LocalAccount()..currentUser = _richUser('user-1');

        await t.pumpWidget(
          ChangeNotifierProvider<AuthProvider>.value(
            value: auth,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const ProfileScreen(),
            ),
          ),
        );
        await t.pumpAndSettle();
        expectNoOverflow(t);
        expect(find.text('Alexandria Fernandez-Patel'), findsOneWidget);

        await t.pumpWidget(
          ChangeNotifierProvider<AuthProvider>.value(
            value: auth,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: FindMatchesScreen(
                initialSkill: 'Flutter',
                search: (_) async => [_richUser('mentor-1')],
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Find Matches'));
        await t.pumpAndSettle();
        expectNoOverflow(t);
        expect(find.text('XchangeHub Verified'), findsOneWidget);
        expect(find.text('Connect'), findsOneWidget);

        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: ResponsiveCardGrid(
                itemCount: 3,
                maxWidth: 1200,
                tabletColumns: 2,
                laptopColumns: 2,
                desktopColumns: 3,
                runSpacing: 0,
                itemBuilder: (_, _) => ProjectCard(_sampleProject()),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expectNoOverflow(t);
      });

      testWidgets('Auth & Exchange dialogs stay bounded at $label', (t) async {
        await t.binding.setSurfaceSize(size);
        addTearDown(() => t.binding.setSurfaceSize(null));

        final auth = LocalAccount();
        await t.pumpWidget(
          ChangeNotifierProvider<AuthProvider>.value(
            value: auth,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LoginScreen(),
            ),
          ),
        );
        await t.pumpAndSettle();
        expectNoOverflow(t);

        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(
              body: AuthLayout(
                child: Column(
                  children: [
                    Text('Sign in form'),
                  ],
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expectNoOverflow(t);

        for (final dialog in [
          RequestExchangeDialog(
            teacher: _richUser('teacher-1'),
            skillRequested: 'Flutter',
            mySkills: const ['Dart', 'UI/UX Design'],
            completedExchanges: 1,
          ),
          ScheduleExchangeDialog(exchange: _sampleExchange()),
          RateExchangeDialog(exchange: _sampleExchange(), isRequester: true),
        ]) {
          await t.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(body: Center(child: dialog)),
            ),
          );
          await t.pumpAndSettle();
          expectNoOverflow(t);
          final box = t.getSize(find.byType(ResponsiveDialog));
          expect(box.width, lessThanOrEqualTo(size.width));
          expect(box.height, lessThanOrEqualTo(size.height));
        }
      });
    }
  });
}
