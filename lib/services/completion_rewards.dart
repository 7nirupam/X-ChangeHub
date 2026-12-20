import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Commit the receipt, rating and earned points with the source transition.
/// The rules compare the before/after state so a repeated completion cannot pay twice.
Future<void> commitCompletion({
 required FirebaseFirestore store,required String collection,required String id,
 required String recipient,required double rating,required int xp,
 required Map<String,dynamic> changes,required Map<String,dynamic> portfolio,
 String? counterpart,
}) async{
 if(!rating.isFinite||rating<1||rating>5)throw ArgumentError('Rating must be between 1 and 5');
 final source=store.collection(collection).doc(id);
 final target=store.collection('users').doc(recipient);
 final receipt=store.collection('portfolio').doc(portfolio['id']);
 await store.runTransaction((tx)async{
  final before=(await tx.get(source)).data();
  if(before==null||!['accepted','inProgress','underReview'].contains(before['status']))throw StateError('Already closed or unavailable');
  final user=(await tx.get(target)).data();
  if(user==null)throw StateError('Member missing');
  final int n=user['totalRatings']??0;
  final int total=(user['xpPoints']??0)+xp;
  final num average=user['averageRating']??0;
  tx.update(source,changes);
  tx.update(target,{
    'rewardSource':id,'rewardType':collection,
    'totalRatings':n+1,'averageRating':(n*average+rating)/(n+1),
    'xpPoints':total,'level':sqrt(total/100).floor()+1,
    (counterpart==null?'completedProjects':'completedExchanges'):FieldValue.increment(1)
  });
  if(counterpart!=null)tx.update(store.collection('users').doc(counterpart),{
    'rewardSource':id,'rewardType':collection,'completedExchanges':FieldValue.increment(1)
  });
  tx.set(receipt,portfolio);
 });
}
