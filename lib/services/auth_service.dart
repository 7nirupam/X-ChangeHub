import 'dart:async';
import 'diagnostics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/user_model.dart';

class AuthService {
  static final RegExp _handlePattern = RegExp(r'^[a-zA-Z0-9_]{3,20}$');

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  AuthService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  // Get current user stream
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // Get current user
  User? get currentUser => _auth.currentUser;

  static bool validHandle(String handle) =>
      _handlePattern.hasMatch(handle);

  /// Fetches custom claims from current Firebase Auth user token
  Future<Map<String, dynamic>> getUserCustomClaims({bool forceRefresh = false}) async {
    final user = _auth.currentUser;
    if (user == null) return {};
    final idTokenResult = await user.getIdTokenResult(forceRefresh);
    return idTokenResult.claims ?? {};
  }

  /// Checks if the current user is an authorized reviewer (or admin)
  Future<bool> isReviewer({bool forceRefresh = false}) async {
    final claims = await getUserCustomClaims(forceRefresh: forceRefresh);
    return (claims['reviewer'] == true) || (claims['admin'] == true);
  }

  /// Checks if the current user is an authorized administrator
  Future<bool> isAdmin({bool forceRefresh = false}) async {
    final claims = await getUserCustomClaims(forceRefresh: forceRefresh);
    return claims['admin'] == true;
  }

  /// Checks if a username is available via the `/usernames` reservation registry
  /// (case-insensitive point lookup without querying `/users`).
  Future<bool> checkUsernameAvailability(String username) async {
    try {
      final trimmed = username.trim();
      if (!_handlePattern.hasMatch(trimmed)) return false;
      final normalized = trimmed.toLowerCase();
      final doc =
          await _firestore.collection('usernames').doc(normalized).get();
      return !doc.exists;
    } catch (e) {
      // In case of permission or connection issue, throw to let caller know
      rethrow;
    }
  }

  /// Sends email verification to the currently logged in user
  Future<void> sendEmailVerification() async {
    final user = _auth.currentUser;
    if (user != null && !user.emailVerified) {
      await user.sendEmailVerification();
    }
  }

  /// Checks if current user's email is verified after reloading user state
  Future<bool> isEmailVerified() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    await user.reload();
    return _auth.currentUser?.emailVerified ?? false;
  }

  /// Reloads the current user session
  Future<void> reloadUser() async {
    final user = _auth.currentUser;
    if (user != null) {
      await user.reload();
    }
  }

  Future<UserModel> finishProfile(User user, String name, String handle) async {
    final key = handle.trim().toLowerCase();
    if (!validHandle(key) || name.trim().isEmpty) {
      throw Exception('Enter a name and a valid username.');
    }
    final doc = _firestore.collection('users').doc(user.uid);
    final reservation = _firestore.collection('usernames').doc(key);
    final profile = UserModel(
      uid: user.uid,
      email: user.email ?? '',
      fullName: name.trim(),
      username: handle.trim(),
      createdAt: DateTime.now(),
      lastActive: DateTime.now(),
    );
    return _firestore.runTransaction((tx) async {
      final previous = (await tx.get(doc)).data();
      if (previous != null) {
        return UserModel.fromMap({
          ...previous,
          'uid': user.uid,
          'email': user.email ?? '',
        });
      }
      final owner = (await tx.get(reservation)).data();
      if (owner != null && owner['uid'] != user.uid) {
        throw Exception('Username taken. Sign in to choose another username.');
      }
      if (owner == null) tx.set(reservation, {'uid': user.uid});
      tx.set(doc, profile.toMap()..remove('email'));
      return profile;
    });
  }

  // Sign up with email and password
  Future<UserModel?> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    required String username,
  }) async {
    UserCredential? userCredential;
    try {
      final cleanUsername = username.trim();
      final cleanEmail = email.trim();
      final cleanFullName = fullName.trim();

      // Check if username is already taken
      final isAvailable = await checkUsernameAvailability(cleanUsername);
      if (!isAvailable) {
        throw Exception('Username is already taken');
      }

      // Create user with email and password
      userCredential = await _auth.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );

      // Create user profile
      final userModel = UserModel(
        uid: userCredential.user!.uid,
        email: cleanEmail,
        fullName: cleanFullName,
        username: cleanUsername,
        createdAt: DateTime.now(),
        lastActive: DateTime.now(),
      );

      // Atomically reserve lowercase handle + create profile (omit email per firestore.rules)
      final uid = userCredential.user!.uid;
      final normalizedHandle = cleanUsername.toLowerCase();
      final usernameRef =
          _firestore.collection('usernames').doc(normalizedHandle);
      final userRef = _firestore.collection('users').doc(uid);

      try {
        await _firestore.runTransaction((tx) async {
          final existingReservation = await tx.get(usernameRef);
          if (existingReservation.exists) {
            throw StateError('USERNAME_TAKEN');
          }
          tx.set(usernameRef, {'uid': uid});
          tx.set(userRef, userModel.toMap()..remove('email'));
        });
      } catch (firestoreError) {
        // Safe rollback: if reservation or profile creation fails, remove the auth user
        // to avoid orphaned auth credentials without a profile.
        try {
          await userCredential.user?.delete();
        } catch (_) {}
        if (firestoreError is StateError &&
            firestoreError.message == 'USERNAME_TAKEN') {
          throw Exception('Username is already taken. Please choose another.');
        }
        throw Exception('Failed to create user profile ($firestoreError). Please try again.');
      }

      return userModel;
    } on FirebaseAuthException catch (e) {
      throw Exception(_handleAuthError(e.code));
    } catch (e) {
      throw Exception(e.toString().replaceAll('Exception: ', ''));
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
        return 'This email is already registered. Please sign in instead.';
      case 'invalid-email':
        return 'Invalid email address format.';
      case 'operation-not-allowed':
        return 'Email/password accounts are not enabled.';
      case 'weak-password':
        return 'The password provided is too weak.';
      case 'user-disabled':
        return 'This account has been disabled. Please contact support.';
      case 'user-not-found':
        return 'No account found with this email.';
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password. Please check your credentials.';
      case 'too-many-requests':
        return 'Too many failed attempts. Please try again later.';
      case 'network-request-failed':
        return 'Network connection failed. Please check your internet connection.';
      case 'requires-recent-login':
        return 'This operation requires recent authentication. Please log in again.';
      case 'channel-error':
        return 'Please fill in all required fields.';
      default:
        return 'Authentication error: $code';
    }
  }
}
