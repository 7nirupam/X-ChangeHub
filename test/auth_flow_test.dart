// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xchangehub/config/theme.dart';
import 'package:xchangehub/models/user_model.dart';
import 'package:xchangehub/providers/auth_provider.dart';
import 'package:xchangehub/screens/auth/login_screen.dart';
import 'package:xchangehub/screens/auth/register_screen.dart';
import 'package:xchangehub/screens/splash_screen.dart';
import 'package:xchangehub/screens/xubi_tour.dart';
import 'package:xchangehub/services/auth_service.dart';

class _TestAuthProvider extends ChangeNotifier implements AuthProvider {
  _TestAuthProvider({
    UserModel? initialUser,
    bool emailVerified = false,
  })  : _currentUser = initialUser,
        _emailVerified = emailVerified;

  UserModel? _currentUser;
  bool _emailVerified;
  bool _isLoading = false;
  String? _error;
  String? lastResetEmail;
  int signInCalls = 0;
  int signUpCalls = 0;
  int signOutCalls = 0;

  @override
  UserModel? get currentUser => _currentUser;

  @override
  bool get isLoading => _isLoading;

  @override
  String? get error => _error;

  @override
  bool get isAuthenticated => _currentUser != null;

  @override
  bool get isEmailVerified => _emailVerified;

  @override
  User? get firebaseUser => null;

  @override
  Future<bool> checkUsernameAvailable(String username) async => true;

  @override
  Future<bool> signIn({
    Future<String?> Function()? askCode,
    Future<List<String>?> Function()? completeProfile,
    required String email,
    required String password,
  }) async {
    signInCalls++;
    _isLoading = true;
    notifyListeners();
    _currentUser = UserModel(
      uid: 'uid_login',
      email: email,
      fullName: 'Test Learner',
      username: 'test_learner',
      createdAt: DateTime(2026),
      lastActive: DateTime(2026),
      isVerified: _emailVerified,
    );
    _isLoading = false;
    notifyListeners();
    return true;
  }

  @override
  Future<bool> signUp({
    required String email,
    required String password,
    required String fullName,
    required String username,
  }) async {
    signUpCalls++;
    _currentUser = UserModel(
      uid: 'uid_register',
      email: email,
      fullName: fullName,
      username: username,
      createdAt: DateTime(2026),
      lastActive: DateTime(2026),
      isVerified: false,
    );
    _emailVerified = false;
    notifyListeners();
    return true;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    _currentUser = null;
    notifyListeners();
  }

  @override
  Future<bool> resetPassword(String email) async {
    lastResetEmail = email;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDocSnapshot extends Fake
    implements DocumentSnapshot<Map<String, dynamic>> {
  final Map<String, dynamic>? _data;
  _FakeDocSnapshot(this._data);
  @override
  bool get exists => _data != null;
  @override
  Map<String, dynamic>? data() => _data;
}

class _FakeDocRef extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  final Map<String, Map<String, dynamic>> _store;
  @override
  final String path;
  _FakeDocRef(this._store, this.path);

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async =>
      _FakeDocSnapshot(_store[path]);

  @override
  Future<void> update(Map<Object, Object?> data) async {
    final existing = _store[path] ?? {};
    data.forEach((k, v) => existing[k.toString()] = v);
    _store[path] = existing;
  }
}

class _FakeCollectionRef extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  final Map<String, Map<String, dynamic>> _store;
  final String _name;
  _FakeCollectionRef(this._store, this._name);

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _FakeDocRef(_store, '$_name/$path');
}

class _FakeFirestore extends Fake implements FirebaseFirestore {
  final Map<String, Map<String, dynamic>> store = {};
  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _FakeCollectionRef(store, collectionPath);
}

class _FakeUser extends Fake implements User {
  @override
  final String uid;
  @override
  final String? email;
  @override
  bool emailVerified;
  int verificationEmailsSent = 0;

  _FakeUser({
    required this.uid,
    required this.email,
    required this.emailVerified,
  });

  @override
  Future<void> sendEmailVerification([
    ActionCodeSettings? actionCodeSettings,
  ]) async {
    verificationEmailsSent++;
  }
}

class _FakeUserCredential extends Fake implements UserCredential {
  @override
  final User? user;
  _FakeUserCredential(this.user);
}

class _FakeFirebaseAuth extends Fake implements FirebaseAuth {
  _FakeUser? _currentUser;
  String? resetEmailSentTo;
  int signOutCount = 0;

  @override
  User? get currentUser => _currentUser;

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    return _FakeUserCredential(_currentUser);
  }

  @override
  Future<void> sendPasswordResetEmail({
    required String email,
    ActionCodeSettings? actionCodeSettings,
  }) async {
    resetEmailSentTo = email;
  }

  @override
  Future<void> signOut() async {
    signOutCount++;
    _currentUser = null;
  }
}

void main() {
  group('No mandatory email verification at login, register, or startup', () {
    testWidgets('Login with verified email navigates directly to /home', (
      t,
    ) async {
      final auth = _TestAuthProvider(emailVerified: true);

      await t.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const LoginScreen(),
            routes: {
              '/home': (_) => const Scaffold(body: Text('Authenticated Home')),
            },
          ),
        ),
      );

      await t.enterText(find.byType(TextFormField).first, 'verified@example.com');
      await t.enterText(find.byType(TextFormField).last, 'StrongPass1!');
      await t.ensureVisible(find.text('Sign In'));
      await t.tap(find.text('Sign In'));
      await t.pumpAndSettle();

      expect(auth.signInCalls, 1);
      expect(find.text('Authenticated Home'), findsOneWidget);
      expect(find.text('Verify Your Email'), findsNothing);
    });

    testWidgets(
      'Login with unverified email enters /home directly without verification prompt',
      (t) async {
        final auth = _TestAuthProvider(emailVerified: false);

        await t.pumpWidget(
          ChangeNotifierProvider<AuthProvider>.value(
            value: auth,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LoginScreen(),
              routes: {
                '/home': (_) =>
                    const Scaffold(body: Text('Authenticated Home')),
              },
            ),
          ),
        );

        await t.enterText(
          find.byType(TextFormField).first,
          'unverified@example.com',
        );
        await t.enterText(find.byType(TextFormField).last, 'StrongPass1!');
        await t.ensureVisible(find.text('Sign In'));
        await t.tap(find.text('Sign In'));
        await t.pumpAndSettle();

        expect(auth.signInCalls, 1);
        expect(find.text('Authenticated Home'), findsOneWidget);
        expect(
          find.text('Please verify your email to access all features.'),
          findsNothing,
        );
        expect(find.text('Verify Your Email'), findsNothing);
      },
    );

    testWidgets('New registration navigates directly to /home', (t) async {
      final auth = _TestAuthProvider(emailVerified: false);

      await t.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const RegisterScreen(),
            routes: {
              '/home': (_) => const Scaffold(body: Text('Authenticated Home')),
            },
          ),
        ),
      );

      final fields = find.byType(TextFormField);
      await t.enterText(fields.at(0), 'New Learner');
      await t.enterText(fields.at(1), 'new_learner');
      await t.enterText(fields.at(2), 'new@example.com');
      await t.enterText(fields.at(3), 'StrongPass1!');
      await t.enterText(fields.at(4), 'StrongPass1!');
      await t.pump(const Duration(milliseconds: 600));
      await t.pumpAndSettle();

      await t.ensureVisible(find.text('Create Account').last);
      await t.tap(find.text('Create Account').last);
      await t.pumpAndSettle();

      expect(auth.signUpCalls, 1);
      expect(find.text('Authenticated Home'), findsOneWidget);
      expect(find.text('Verify Your Email'), findsNothing);
    });

    testWidgets(
      'App restart (SplashScreen) restores unverified authenticated user directly to /home',
      (t) async {
        SharedPreferences.setMockInitialValues({XubiTour.keyName: true});
        final auth = _TestAuthProvider(
          emailVerified: false,
          initialUser: UserModel(
            uid: 'uid_restored',
            email: 'restored@example.com',
            fullName: 'Restored Learner',
            username: 'restored_user',
            createdAt: DateTime(2026),
            lastActive: DateTime(2026),
            isVerified: false,
          ),
        );

        await t.pumpWidget(
          ChangeNotifierProvider<AuthProvider>.value(
            value: auth,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const SplashScreen(),
              routes: {
                '/home': (_) =>
                    const Scaffold(body: Text('Authenticated Home')),
                '/login': (_) => const Scaffold(body: Text('Login Route')),
              },
            ),
          ),
        );

        await t.pump(const Duration(seconds: 3));
        await t.pumpAndSettle();

        expect(find.text('Authenticated Home'), findsOneWidget);
        expect(find.text('Verify Your Email'), findsNothing);
      },
    );

    testWidgets('Logout and login again succeeds without verification gate', (
      t,
    ) async {
      final auth = _TestAuthProvider(emailVerified: false);

      await t.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const LoginScreen(),
            routes: {
              '/login': (_) => const LoginScreen(),
              '/home': (ctx) => Scaffold(
                    body: ElevatedButton(
                      onPressed: () async {
                        await auth.signOut();
                        if (ctx.mounted) {
                          Navigator.pushReplacementNamed(ctx, '/login');
                        }
                      },
                      child: const Text('Log Out Now'),
                    ),
                  ),
            },
          ),
        ),
      );

      // First login
      await t.enterText(find.byType(TextFormField).first, 'user@example.com');
      await t.enterText(find.byType(TextFormField).last, 'StrongPass1!');
      await t.ensureVisible(find.text('Sign In'));
      await t.tap(find.text('Sign In'));
      await t.pumpAndSettle();
      expect(find.text('Log Out Now'), findsOneWidget);

      // Logout
      await t.tap(find.text('Log Out Now'));
      await t.pumpAndSettle();
      expect(auth.signOutCalls, 1);
      expect(auth.currentUser, isNull);
      expect(find.text('Sign In'), findsOneWidget);

      // Login again
      await t.enterText(find.byType(TextFormField).first, 'user@example.com');
      await t.enterText(find.byType(TextFormField).last, 'StrongPass1!');
      await t.ensureVisible(find.text('Sign In'));
      await t.tap(find.text('Sign In'));
      await t.pumpAndSettle();
      expect(auth.signInCalls, 2);
      expect(find.text('Log Out Now'), findsOneWidget);
    });
  });

  group('AuthService sign-in, password reset, and optional verification helper', () {
    test(
      'signInWithEmail works for both unverified and verified users and resetPassword still works',
      () async {
        final firestore = _FakeFirestore();
        firestore.store['users/u1'] = {
          'uid': 'u1',
          'fullName': 'Unverified User',
          'username': 'unverified_u1',
          'createdAt': DateTime(2026).toIso8601String(),
          'lastActive': DateTime(2026).toIso8601String(),
          'isVerified': false,
        };
        final auth = _FakeFirebaseAuth();
        auth._currentUser = _FakeUser(
          uid: 'u1',
          email: 'u1@example.com',
          emailVerified: false,
        );
        final service = AuthService(auth: auth, firestore: firestore);

        final unverifiedResult = await service.signInWithEmail(
          email: 'u1@example.com',
          password: 'Password1!',
        );
        expect(unverifiedResult?.uid, 'u1');
        expect(unverifiedResult?.email, 'u1@example.com');

        auth._currentUser!.emailVerified = true;
        final verifiedResult = await service.signInWithEmail(
          email: 'u1@example.com',
          password: 'Password1!',
        );
        expect(verifiedResult?.uid, 'u1');

        await service.resetPassword('u1@example.com');
        expect(auth.resetEmailSentTo, 'u1@example.com');

        // Optional helper preserved for future/admin use
        auth._currentUser!.emailVerified = false;
        await service.sendEmailVerification();
        expect(auth._currentUser!.verificationEmailsSent, 1);

        await service.signOut();
        expect(auth.signOutCount, 1);
      },
    );
  });
}
