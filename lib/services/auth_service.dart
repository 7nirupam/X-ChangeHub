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

      // Immediately send email verification
      try {
        await userCredential.user!.sendEmailVerification();
      } catch (verificationError) {
        // If email verification delivery fails, continue with profile creation
        // but log/warn so user can click resend on the verification screen
      }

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
    required String email,
    required String password,
  }) async {
    try {
      late final UserCredential userCredential;
      try{
      userCredential = await Diagnostics.timed('password_login',()=>_auth.signInWithEmailAndPassword(email:email,password:password));

      } on FirebaseAuthMultiFactorException catch(e) {
        final hints=e.resolver.hints.where((h)=>h.factorId=='totp');
        if(askCode==null||hints.isEmpty)throw Exception('This account requires an authenticator.');
        final code=await askCode();
        if(code==null)throw Exception('Verification cancelled.');
        final assertion=await TotpMultiFactorGenerator.getAssertionForSignIn(hints.first.uid,code);
        userCredential=await e.resolver.resolveSignIn(assertion);
      }
      // Update last active
      await _firestore
          .collection('users')
          .doc(userCredential.user!.uid)
          .update({'lastActive': DateTime.now().toIso8601String()});

      // Get user data
      final userData = await _firestore
          .collection('users')
          .doc(userCredential.user!.uid)
          .get();

      return UserModel.fromMap({...userData.data()!, 'email':userCredential.user!.email??''});
    } on FirebaseAuthException catch (e) {
      throw Exception(_handleAuthError(e.code));
    } catch (e) {
      throw Exception(e.toString());
    }
  }

  // Sign out
  Future<void> signOut() async {
    try {
      // Update last active before signing out
      if (_auth.currentUser != null) {
        await _firestore
            .collection('users')
            .doc(_auth.currentUser!.uid)
            .update({'lastActive': DateTime.now().toIso8601String()});
      }
      
      await _auth.signOut();
    } catch (e) {
      throw Exception(e.toString());
    }
  }

  // Reset password
  Future<void> resetPassword(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      throw Exception(_handleAuthError(e.code));
    }
  }

  // Delete account
  Future<void> deleteAccount() async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid != null) {
        // Delete user data from Firestore
        final member=_firestore.collection('users').doc(uid);
        await _firestore.runTransaction((tx)async{
          final profile=(await tx.get(member)).data();
          final handle=profile?['username'];
          if(handle is String && handle.isNotEmpty && !handle.contains('/')){
            final reservation=_firestore.collection('usernames').doc(handle.toLowerCase());
            if((await tx.get(reservation)).data()?['uid']==uid)tx.delete(reservation);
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
