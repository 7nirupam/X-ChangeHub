import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/profile_picture_service.dart';
import '../services/user_avatar_cache.dart';
import '../services/user_service.dart';

class AuthProvider with ChangeNotifier {
  final AuthService _authService = AuthService();
  final UserService _userService = UserService();

  UserModel? _currentUser;
  bool _isLoading = false;
  String? _error;

  UserModel? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isAuthenticated => _currentUser != null;
  bool get isEmailVerified => _authService.currentUser?.emailVerified ?? false;
  User? get firebaseUser => _authService.currentUser;

  AuthProvider() {
    _init();
  }

  void _init() {
    _authService.authStateChanges.listen((User? firebaseUser) async {
      if (firebaseUser != null) {
        if (_isLoading) return;
        await loadCurrentUser();
      } else {
        _currentUser = null;
        notifyListeners();
      }
    });
  }

  Future<void> loadCurrentUser() async {
    try {
      final member = await _userService.getCurrentUser();
      if (_isLoading || member?.uid != _authService.currentUser?.uid) return;
      _currentUser = member;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<bool> checkUsernameAvailable(String username) async {
    try {
      return await _authService.checkUsernameAvailability(username);
    } catch (e) {
      return true; // Let submit-time validation handle if offline
    }
  }

  Future<bool> sendEmailVerification() async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      await _authService.sendEmailVerification();

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> checkEmailVerified() async {
    try {
      final verified = await _authService.isEmailVerified();
      notifyListeners();
      return verified;
    } catch (e) {
      _error = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> signUp({
    required String email,
    required String password,
    required String fullName,
    required String username,
  }) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      _currentUser = await _authService.signUpWithEmail(
        email: email,
        password: password,
        fullName: fullName,
        username: username,
      );

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> signIn({
    Future<String?> Function()? askCode,
    Future<List<String>?> Function()? completeProfile,
    required String email,
    required String password,
  }) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      _currentUser = await _authService.signInWithEmail(
        askCode: askCode,
        completeProfile: completeProfile,
        email: email,
        password: password,
      );

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> signOut() async {
    try {
      await _authService.signOut();
      _currentUser = null;
      UserAvatarCache.clear();
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<bool> resetPassword(String email) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      await _authService.resetPassword(email);

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> updateProfile(UserModel user) async {
    try {
      await _userService.updateUserProfile(user);
      _currentUser = user;
      UserAvatarCache.set(user.uid, user.profileImageUrl);
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  /// Uploads processed profile picture bytes to Firebase Storage, persists the
  /// download URL in Firestore, and notifies listeners immediately.
  Future<String> uploadProfilePicture(
    Uint8List imageBytes, {
    ProfilePictureService? service,
  }) async {
    final ProfilePictureService uploader = service ?? ProfilePictureService();
    final String downloadUrl = await uploader.uploadProfilePicture(imageBytes);
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(profileImageUrl: downloadUrl);
      UserAvatarCache.set(_currentUser!.uid, downloadUrl);
      notifyListeners();
    }
    return downloadUrl;
  }

  Future<void> updateSkillsToTeach(List<String> skills) async {
    try {
      await _userService.updateSkillsToTeach(skills);
      if (_currentUser != null) {
        _currentUser = _currentUser!.copyWith(skillsToTeach: skills);
        notifyListeners();
      }
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<void> updateSkillsToLearn(List<String> skills) async {
    try {
      await _userService.updateSkillsToLearn(skills);
      if (_currentUser != null) {
        _currentUser = _currentUser!.copyWith(skillsToLearn: skills);
        notifyListeners();
      }
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}
