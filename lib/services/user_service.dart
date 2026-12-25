import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/user_model.dart';
import '../models/portfolio_item_model.dart';
import 'user_avatar_cache.dart';

class UserService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Get user by ID
  Future<UserModel?> getUserById(String uid) async {
    try {
      final doc = await _firestore.collection('users').doc(uid).get();
      if (doc.exists) {
        final user = UserModel.fromMap(doc.data()!);
        UserAvatarCache.set(user.uid, user.profileImageUrl);
        return user;
      }
      return null;
    } catch (e) {
      throw Exception('Failed to get user: $e');
    }
  }

  // Get current user data
  Future<UserModel?> getCurrentUser() async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) return null;
      final user = await getUserById(uid);
      return user?.copyWith(email: _auth.currentUser?.email ?? '');
    } catch (e) {
      throw Exception('Failed to get current user: $e');
    }
  }

  // Update user profile
  Future<void> updateUserProfile(UserModel user) async {
    try {
      await _firestore.collection('users').doc(user.uid).update(user.toMap()..remove('email'));
      UserAvatarCache.set(user.uid, user.profileImageUrl);
    } catch (e) {
      throw Exception('Failed to update profile: $e');
    }
  }

  /// Updates only the authenticated user's profile picture download URL.
  Future<void> updateProfileImageUrl(String uid, String profileImageUrl) async {
    await _firestore.collection('users').doc(uid).update({
      'profileImageUrl': profileImageUrl,
    });
    UserAvatarCache.set(uid, profileImageUrl);
  }

  // Update skills to teach
  Future<void> updateSkillsToTeach(List<String> skills) async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) throw Exception('Not authenticated');

      await _firestore.collection('users').doc(uid).update({
        'skillsToTeach': skills,
      });
    } catch (e) {
      throw Exception('Failed to update skills: $e');
    }
  }

  // Update skills to learn
  Future<void> updateSkillsToLearn(List<String> skills) async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) throw Exception('Not authenticated');

      await _firestore.collection('users').doc(uid).update({
        'skillsToLearn': skills,
      });
    } catch (e) {
      throw Exception('Failed to update skills: $e');
    }
  }

  // Search users by skills
  Future<List<UserModel>> searchUsersBySkill(String skill) async {
    try {
      final query = await _firestore
          .collection('users')
          .where('skillsToTeach', arrayContains: skill)
          .limit(50)
          .get();

      final users = query.docs
          .map((doc) => UserModel.fromMap(doc.data()))
          .toList();
      UserAvatarCache.setAll(
        users.map((u) => (uid: u.uid, profileImageUrl: u.profileImageUrl)),
      );
      return users;
    } catch (e) {
      throw Exception('Failed to search users: $e');
    }
  }

  // Get leaderboard (top users by XP)
  Future<List<UserModel>> getLeaderboard({int limit = 100}) async {
    try {
      final query = await _firestore
          .collection('users')
          .orderBy('xpPoints', descending: true)
          .limit(limit)
          .get();

      final users = query.docs
          .map((doc) => UserModel.fromMap(doc.data()))
          .toList();
      UserAvatarCache.setAll(
        users.map((u) => (uid: u.uid, profileImageUrl: u.profileImageUrl)),
      );
      return users;
    } catch (e) {
      throw Exception('Failed to get leaderboard: $e');
    }
  }

  // Get user's portfolio items
  Future<List<PortfolioItemModel>> getUserPortfolio(String uid) async {
    try {
      final query = await _firestore
          .collection('portfolio')
          .where('userId', isEqualTo: uid)
          .orderBy('completedAt', descending: true)
          .get();

      return query.docs.map((doc) => PortfolioItemModel.fromMap(doc.data())).toList();
    } catch (e) {
      throw Exception('Failed to get portfolio: $e');
    }
  }
}
