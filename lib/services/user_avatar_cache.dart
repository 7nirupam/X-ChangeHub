import 'package:flutter/foundation.dart';

/// Session-level cache mapping user IDs to their latest profile image URLs.
/// Keeps denormalized cards (Exchanges, Batches, Learning Requests, etc.)
/// synchronized immediately without triggering redundant Firestore reads.
class UserAvatarCache {
  UserAvatarCache._();

  static final Map<String, String?> _urls = {};
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static String? get(String? userId) {
    if (userId == null || userId.isEmpty) return null;
    return _urls[userId];
  }

  static void set(String? userId, String? url) {
    if (userId == null || userId.isEmpty) return;
    final trimmed = url?.trim();
    final normalized = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    if (_urls.containsKey(userId) && _urls[userId] == normalized) return;
    _urls[userId] = normalized;
    revision.value++;
  }

  static void setAll(
    Iterable<({String uid, String? profileImageUrl})> entries,
  ) {
    bool changed = false;
    for (final entry in entries) {
      if (entry.uid.isEmpty) continue;
      final trimmed = entry.profileImageUrl?.trim();
      final normalized = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
      if (!_urls.containsKey(entry.uid) || _urls[entry.uid] != normalized) {
        _urls[entry.uid] = normalized;
        changed = true;
      }
    }
    if (changed) {
      revision.value++;
    }
  }

  static void clear() {
    if (_urls.isEmpty) return;
    _urls.clear();
    revision.value++;
  }
}
