import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xchangehub/config/theme.dart';
import 'package:xchangehub/models/user_model.dart';
import 'package:xchangehub/models/skill_exchange_model.dart';
import 'package:xchangehub/providers/auth_provider.dart';
import 'package:xchangehub/screens/auth/login_screen.dart';
import 'package:xchangehub/screens/profile/profile_screen.dart';
import 'package:xchangehub/screens/portfolio/leaderboard_screen.dart';
import 'package:xchangehub/screens/exchange/exchanges_screen.dart';
import 'package:xchangehub/screens/exchange/find_matches_screen.dart';
import 'package:xchangehub/screens/home/home_screen.dart';
import 'package:xchangehub/services/growth.dart';

UserModel member(String id) => UserModel(
  uid: id,
  email: 'member@example.org',
  username: 'learner',
  fullName: 'Test Member $id',
  createdAt: DateTime(2020),
  lastActive: DateTime(2026),
  skillsToTeach: ['Flutter'],
  skillsToLearn: ['Python'],
  xpPoints: 45,
);

class LocalAccount extends ChangeNotifier implements AuthProvider {
  @override
  UserModel? currentUser;
  @override
  bool get isLoading => false;
  @override
  @override
  bool get isEmailVerified => true;
  @override
  Future<bool> signIn({
    Future<String?> Function()? askCode,
    Future<List<String>?> Function()? completeProfile,
    required String email,
    required String password,
  }) async {
    currentUser = member('a');
    return true;
  }

  @override
  Future<bool> resetPassword(String email) async => email == 'test@example.org';
  @override
  Future<void> signOut() async {
    currentUser = null;
  }

  @override
  Future<void> updateProfile(UserModel user) async {
    currentUser = user;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Login connects forgot password to Firebase provider', (t) async {
    final a = LocalAccount();
    await t.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: a,
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await t.enterText(find.byType(TextFormField).first, 'test@example.org');
    await t.ensureVisible(find.text('Forgot Password?'));
    await t.pumpAndSettle();
    await t.tap(find.text('Forgot Password?'));
    await t.pumpAndSettle();
    await t.tap(find.text('Send Reset Link'));
    await t.pumpAndSettle();
    expect(find.text('Check Your Email'), findsOneWidget);
  });

  testWidgets('Local account signs in, edits profile and signs out', (t) async {
    final auth = LocalAccount();
    await t.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const LoginScreen(),
          routes: {
            '/home': (_) => const ProfileScreen(),
            '/login': (_) => const LoginScreen(),
          },
        ),
      ),
    );
    Future<void> press(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await t.enterText(find.byType(TextFormField).first, 'member@example.org');
    await t.enterText(find.byType(TextFormField).last, 'tester123');
    await press(find.text('Sign In'));
    expect(find.text('Test Member a'), findsOneWidget);
    await press(find.byIcon(Icons.edit));
    await t.enterText(find.byType(TextFormField).first, 'New Name');
    await t.pump();
    await press(find.text('Save Changes'));
    expect(auth.currentUser!.fullName, 'New Name');
    await press(find.byIcon(Icons.logout));
    await press(find.text('Logout').last);
    expect(auth.currentUser, isNull);
    expect(find.text('Sign In'), findsOneWidget);
  });
  testWidgets('Search, request callback and exchange details', (t) async {
    String? skill;
    bool sent = false;
    Future<void> show(Widget w) => t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(body: w),
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        home: FindMatchesScreen(
          search: (s) async {
            skill = s;
            return [member('b')];
          },
          onRequest: (u) => sent = u.uid == 'b',
        ),
      ),
    );
    await t.tap(find.byType(DropdownButton<String>));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Flutter').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Flutter').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Find Matches'));
    await t.pumpAndSettle();
    expect(skill, 'Flutter');
    await t.tap(find.text('Connect'));
    expect(sent, isTrue);
    for (final status in ExchangeStatus.values) {
      await show(
        ExchangeInfo(
          SkillExchangeModel(
            id: '1',
            requesterId: 'a',
            teacherId: 'b',
            requesterName: 'Alice',
            teacherName: 'Sam',
            skillOffered: 'Python',
            skillRequested: 'Flutter',
            status: status,
            createdAt: DateTime(2025),
          ),
        ),
      );
      expect(
        find.text(
          status == ExchangeStatus.inProgress ? 'In progress' : status.name,
        ),
        findsOneWidget,
      );
      expect(find.text('Sam'), findsOneWidget);
    }
  });
  testWidgets('Ranking respects service order and XP', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: LeaderboardScreen(load: () async => [member('b'), member('a')]),
      ),
    );
    await t.pumpAndSettle();
    expect(
      t.getTopLeft(find.text('Test Member b')).dy,
      lessThan(t.getTopLeft(find.text('Test Member a')).dy),
    );
    expect(find.textContaining('#2'), findsOneWidget);
    expect(find.textContaining('45 XP'), findsNWidgets(2));
  });
  for (final width in [320.0, 800.0, 1280.0]) {
    testWidgets('Dark preview navigation at $width', (t) async {
      SharedPreferences.setMockInitialValues({});
      await t.binding.setSurfaceSize(Size(width, 850));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          builder: (c, w) => MediaQuery(
            data: MediaQuery.of(c).copyWith(
              disableAnimations: true,
              textScaler: TextScaler.linear(width == 320 ? 1.3 : 1),
            ),
            child: w!,
          ),
          home: const HomeScreen(guest: true),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.byType(width < 600 ? NavigationBar : NavigationRail),
        findsOneWidget,
      );
      for (final icon in [
        Icons.swap_horiz_rounded,
        Icons.auto_awesome_outlined,
        Icons.storefront_outlined,
        Icons.person_outline_rounded,
      ]) {
        await t.tap(find.byIcon(icon).last);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }
    }, skip: !preview);
  }
}
