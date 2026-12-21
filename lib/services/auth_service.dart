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

  // Sign up with email and password
  Future<UserModel?> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    required String username,
  }) async {
    try {
      // Create user with email and password
      final userCredential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      // Check if username is already taken
      final usernameQuery = await _firestore
          .collection('users')
          .where('username', isEqualTo: username)
          .limit(1)
          .get();

      if (usernameQuery.docs.isNotEmpty) {
        await userCredential.user!.delete();
        throw Exception('Username already taken');
      }

      // Create user profile
      final userModel = UserModel(
        uid: userCredential.user!.uid,
        email: userCredential.user!.email!,
        fullName: fullName,
        username: username,
        createdAt: DateTime.now(),
        lastActive: DateTime.now(),
      );

      // Save to Firestore
      await _firestore
          .collection('users')
          .doc(userCredential.user!.uid)
          .set(userModel.toMap()..remove('email'));

      return userModel;
    } on FirebaseAuthException catch (e) {
      throw Exception(_handleAuthError(e.code));
    } catch (e) {
      throw Exception(e.toString());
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
      case 'wrong-password':
        return 'Incorrect password';
      default:
        return 'Authentication error: $code';
    }
  }
}
