import 'dart:async';
import 'diagnostics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/user_model.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Get current user stream
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // Get current user
  User? get currentUser => _auth.currentUser;

  static bool validHandle(String handle) =>
      RegExp(r'^[a-zA-Z0-9_]{3,20}$').hasMatch(handle);
  Future<UserModel> finishProfile(User user, String name, String handle) async {
    final key = handle.trim().toLowerCase();
    if (!validHandle(key) || name.trim().isEmpty)
      throw Exception('Enter a name and a valid username.');
    final doc = _firestore.collection('users').doc(user.uid);
    final reservation = _firestore.collection('usernames').doc(key);
    final profile = UserModel(
      uid: user.uid,
      email: user.email ?? '',
      fullName: name.trim(),
      username: key,
      createdAt: DateTime.now(),
      lastActive: DateTime.now(),
    );
    return _firestore.runTransaction((tx) async {
      final previous = (await tx.get(doc)).data();
      if (previous != null)
        return UserModel.fromMap({
          ...previous,
          'uid': user.uid,
          'email': user.email,
        });
      final owner = (await tx.get(reservation)).data();
      if (owner != null && owner['uid'] != user.uid)
        throw Exception('Username taken. Sign in to choose another username.');
      if (owner == null) tx.set(reservation, {'uid': user.uid});
      tx.set(doc, profile.toMap()..remove('email'));
      return profile;
    });
  }

  Future<UserModel> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    required String username,
  }) async {
    final key = username.trim().toLowerCase();
    if (!validHandle(key))
      throw Exception('Use 3–20 letters, numbers or underscores.');
    if ((await _firestore
            .collection('usernames')
            .doc(key)
            .get(const GetOptions(source: Source.server)))
        .exists)
      throw Exception('Username already taken.');
    try {
      final result = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      try {
        return await finishProfile(result.user!, fullName, key);
      } catch (_) {
        await _auth.signOut();
        throw Exception(
          'Account created. Sign in to finish setting up your profile.',
        );
      }
    } on FirebaseAuthException catch (e) {
      throw Exception(_handleAuthError(e.code));
    }
  }

  // Sign in with email and password
  Future<UserModel?> signInWithEmail({
    Future<String?> Function()? askCode,
    Future<List<String>?> Function()? completeProfile,
    required String email,
    required String password,
  }) async {
    try {
      late final UserCredential userCredential;
      try {
        userCredential = await Diagnostics.timed(
          'password_login',
          () => _auth.signInWithEmailAndPassword(
            email: email,
            password: password,
          ),
        );
      } on FirebaseAuthMultiFactorException catch (e) {
        final hints = e.resolver.hints.where((h) => h.factorId == 'totp');
        if (askCode == null || hints.isEmpty)
          throw Exception('This account requires an authenticator.');
        final code = await askCode();
        if (code == null) throw Exception('Verification cancelled.');
        final assertion = await TotpMultiFactorGenerator.getAssertionForSignIn(
          hints.first.uid,
          code,
        );
        userCredential = await e.resolver.resolveSignIn(assertion);
      }
      final user = userCredential.user!;
      final ref = _firestore.collection('users').doc(user.uid);
      final data = (await ref.get()).data();
      if (data == null) {
        final fields = await completeProfile?.call();
        if (fields == null) {
          await _auth.signOut();
          throw Exception('Sign in again to finish your profile.');
        }
        return await finishProfile(user, fields.first, fields.last);
      }
      unawaited(
        ref
            .update({'lastActive': DateTime.now().toIso8601String()})
            .catchError((Object _) {}),
      );
      return UserModel.fromMap({
        ...data,
        'uid': user.uid,
        'email': user.email ?? '',
      });
    } on FirebaseAuthException catch (e) {
      throw Exception(_handleAuthError(e.code));
    } catch (e) {
      throw Exception(e.toString());
    }
  }

  // Sign out
  Future<void> signOut() async {
    await _auth.signOut();
  }

  // Reset password
  Future<void> resetPassword(String email) async {
    try {
      await _auth
          .sendPasswordResetEmail(email: email.trim())
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw Exception("Request timed out. Check your connection.");
    } on FirebaseAuthException catch (e) {
      if (e.code != "user-not-found") throw Exception(_handleAuthError(e.code));
    }
  }

  // Delete account
  Future<void> deleteAccount() async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid != null) {
        // Delete user data from Firestore
        final member = _firestore.collection('users').doc(uid);
        await _firestore.runTransaction((tx) async {
          final profile = (await tx.get(member)).data();
          final handle = profile?['username'];
          if (handle is String && handle.isNotEmpty && !handle.contains('/')) {
            final reservation = _firestore
                .collection('usernames')
                .doc(handle.toLowerCase());
            if ((await tx.get(reservation)).data()?['uid'] == uid)
              tx.delete(reservation);
          }
          tx.delete(member);
        });

        // Delete authentication account
        await _auth.currentUser?.delete();
      }
    } catch (e) {
      throw Exception(e.toString());
    }
  }

  // Handle authentication errors
  String _handleAuthError(String code) {
    switch (code) {
      case 'email-already-in-use':
        return 'This email is already registered';
      case 'invalid-email':
        return 'Invalid email address';
      case 'operation-not-allowed':
        return 'Operation not allowed';
      case 'weak-password':
        return 'Password is too weak';
      case 'user-disabled':
        return 'This account has been disabled';
      case 'user-not-found':
        return 'No account found with this email';
      case 'too-many-requests':
        return 'Too many attempts. Try again later.';
      case 'network-request-failed':
        return 'Check your internet connection.';
      case 'invalid-credential':
      case 'wrong-password':
        return 'Check your email and password.';
      default:
        return 'Authentication error: $code';
    }
  }
}
