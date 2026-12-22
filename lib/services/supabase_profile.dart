import 'growth.dart' show hubHost;
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import '../models/user_model.dart';

/// The Edge Function verifies Firebase ID tokens and resolves identity_map.
/// A profile never supplies an account ID, role or entitlement.
class SupabaseProfile {
  static final endpoint = Uri.https(hubHost, '/functions/v1/my-profile');
  static Map<String, dynamic> fields(UserModel user) => {
    'display_name': user.fullName.trim().isEmpty ? 'Learner' : user.fullName,
    'bio': user.bio,
    'avatar_path': user.profileImageUrl,
    'teaches': user.skillsToTeach,
    'learns': user.skillsToLearn,
  };
  static UserModel merge(UserModel user, Map<String, dynamic> result) {
    if (result['uid'] != user.uid)
      throw const FormatException('Identity mismatch');
    final p = result['profile'] as Map<String, dynamic>;
    return UserModel.fromMap({
      ...user.toMap(),
      'fullName': p['display_name'] as String,
      'bio': p['bio'] as String?,
      'profileImageUrl': p['avatar_path'] as String?,
      'skillsToTeach': List<String>.from(p['teaches'] as List),
      'skillsToLearn': List<String>.from(p['learns'] as List),
    });
  }

  static Future<http.Response> request(
    User user,
    Map<String, dynamic> patch,
  ) async {
    final token = await user.getIdToken();
    if (token == null || user.uid != FirebaseAuth.instance.currentUser?.uid)
      throw StateError('Session expired');
    return http
        .post(
          endpoint,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(patch),
        )
        .timeout(const Duration(seconds: 10));
  }

  static Future<UserModel> resolve(UserModel user, {bool save = false}) async {
    final current = FirebaseAuth.instance.currentUser;
    if (current == null || current.uid != user.uid)
      throw StateError('Session expired');
    var response = await request(current, save ? fields(user) : {});
    if (!save && response.statusCode == 404)
      response = await request(current, fields(user));
    if (response.statusCode != 200)
      throw StateError('Profile service unavailable');
    return merge(user, jsonDecode(response.body));
  }
}
