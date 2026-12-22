import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Commit the receipt, rating and earned points with the source transition.
/// A concurrent retry reads the closed source before writing any rewards.
Future<void> commitCompletion({
  required FirebaseFirestore store,
  required String collection,
  required String id,
  required String recipient,
  required double rating,
  required int xp,
  required Map<String, dynamic> changes,
  required Map<String, dynamic> portfolio,
  String? counterpart,
}) async {
  if (!rating.isFinite || rating < 1 || rating > 5)
    throw ArgumentError('Rating must be between 1 and 5');
  final source = store.collection(collection).doc(id);
  final target = store.collection('users').doc(recipient);
  final receipt = store.collection('portfolio').doc(portfolio['id']);
  await store.runTransaction((tx) async {
    final before = (await tx.get(source)).data();
    if (counterpart != null &&
        !shouldCompleteExchange(before, recipient, counterpart))
      return;
    if (before == null ||
        !['accepted', 'inProgress', 'underReview'].contains(before['status']))
      throw StateError('Already closed or unavailable');
    final user = (await tx.get(target)).data();
    if (user == null) throw StateError('Member missing');
    final int n = user['totalRatings'] ?? 0;
    final int total = (user['xpPoints'] ?? 0) + xp;
    final num average = user['averageRating'] ?? 0;
    tx.update(source, changes);
    tx.update(target, {
      'totalRatings': n + 1,
      'averageRating': (n * average + rating) / (n + 1),
      'xpPoints': total,
      'level': sqrt(total / 100).floor() + 1,
      (counterpart == null ? 'completedProjects' : 'completedExchanges'):
          FieldValue.increment(1),
    });
    if (counterpart != null)
      tx.update(store.collection('users').doc(counterpart), {
        'completedExchanges': FieldValue.increment(1),
      });
    tx.set(receipt, portfolio);
  });
}

bool shouldCompleteExchange(
  Map<String, dynamic>? before,
  String recipient,
  String counterpart,
) {
  final requester = before?['requesterId'];
  final teacher = before?['teacherId'];
  if (recipient == counterpart ||
      !((requester == counterpart && teacher == recipient) ||
          (teacher == counterpart && requester == recipient)))
    throw StateError('Exchange participants changed');
  if (before?['status'] == 'completed') return false;
  if (!['accepted', 'inProgress'].contains(before?['status']))
    throw StateError('Exchange is not active');
  return true;
}
