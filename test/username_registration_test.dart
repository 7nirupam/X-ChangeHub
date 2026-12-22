// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/services/auth_service.dart';

class _InMemoryStore {
  final Map<String, Map<String, dynamic>> collections = {};
  bool failNextTransaction = false;

  Map<String, dynamic>? read(String path) =>
      collections[path] == null ? null : Map<String, dynamic>.from(collections[path]!);

  void write(String path, Map<String, dynamic> data) {
    collections[path] = Map<String, dynamic>.from(data);
  }

  void delete(String path) {
    collections.remove(path);
  }
}

class _FakeSnapshot<T extends Object?> extends Fake
    implements DocumentSnapshot<T> {
  final T? _data;

  _FakeSnapshot(this._data);

  @override
  bool get exists => _data != null;

  @override
  T? data() {
    if (_data is Map<String, dynamic>) {
      return Map<String, dynamic>.from(_data as Map<String, dynamic>) as T;
    }
    return _data;
  }
}

class _FakeDocRef extends Fake implements DocumentReference<Map<String, dynamic>> {
  final _InMemoryStore _store;
  @override
  final String path;

  _FakeDocRef(this._store, this.path);

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    return _FakeSnapshot<Map<String, dynamic>>(_store.read(path));
  }
}

class _FakeCollectionRef extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  final _InMemoryStore _store;
  final String _name;

  _FakeCollectionRef(this._store, this._name);

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) {
    if (_name == 'users' && path == null) {
      throw StateError('Unexpected query');
    }
    return _FakeDocRef(_store, '$_name/$path');
  }

  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) {
    throw StateError('Must not query $_name collection directly');
  }
}

class _FakeTransaction extends Fake implements Transaction {
  final _InMemoryStore _store;
  final List<void Function()> _pendingOps = [];

  _FakeTransaction(this._store);

  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
      DocumentReference<T> documentReference) async {
    return _FakeSnapshot<T>(_store.read(documentReference.path) as T?);
  }

  @override
  Transaction set<T>(
    DocumentReference<T> documentReference,
    T data, [
    SetOptions? options,
  ]) {
    final map = Map<String, dynamic>.from(data as Map);
    _pendingOps.add(() => _store.write(documentReference.path, map));
    return this;
  }

  @override
  Transaction delete(DocumentReference<Object?> documentReference) {
    _pendingOps.add(() => _store.delete(documentReference.path));
    return this;
  }

  void commit() {
    for (final op in _pendingOps) {
      op();
    }
  }
}

class _FakeFirestore extends Fake implements FirebaseFirestore {
  final _InMemoryStore store;

  _FakeFirestore(this.store);

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    return _FakeCollectionRef(store, collectionPath);
  }

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    if (store.failNextTransaction) {
      store.failNextTransaction = false;
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Simulated failure',
      );
    }
    final tx = _FakeTransaction(store);
    final result = await transactionHandler(tx);
    tx.commit();
    return result;
  }
}

class _FakeUser extends Fake implements User {
  @override
  final String uid;
  @override
  final String? email;
  bool deleted = false;
  int verificationEmailsSent = 0;

  _FakeUser(this.uid, this.email);

  @override
  Future<void> sendEmailVerification([ActionCodeSettings? actionCodeSettings]) async {
    verificationEmailsSent++;
  }

  @override
  Future<void> delete() async {
    deleted = true;
  }
}

class _FakeUserCredential extends Fake implements UserCredential {
  @override
  final User? user;

  _FakeUserCredential(this.user);
}

class _FakeFirebaseAuth extends Fake implements FirebaseAuth {
  final List<_FakeUser> createdUsers = [];
  _FakeUser? _activeUser;
  void Function()? onCreateAuthUserHook;

  @override
  User? get currentUser => _activeUser;

  void setCurrentUser(_FakeUser? user) {
    _activeUser = user;
  }

  @override
  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final user = _FakeUser('uid_${createdUsers.length + 1}', email);
    createdUsers.add(user);
    _activeUser = user;
    onCreateAuthUserHook?.call();
    return _FakeUserCredential(user);
  }
}

void main() {
  group('AuthService Atomic Username Registration & Release', () {
    late _InMemoryStore store;
    late _FakeFirestore firestore;
    late _FakeFirebaseAuth auth;
    late AuthService authService;

    setUp(() {
      store = _InMemoryStore();
      firestore = _FakeFirestore(store);
      auth = _FakeFirebaseAuth();
      authService = AuthService(auth: auth, firestore: firestore);
    });

    test('checks /usernames/{lower} without querying /users and rejects invalid handles', () async {
      expect(await authService.checkUsernameAvailability(''), isFalse);
      expect(await authService.checkUsernameAvailability('ab'), isFalse);
      expect(await authService.checkUsernameAvailability('bad/handle'), isFalse);
      expect(await authService.checkUsernameAvailability('Alice_01'), isTrue);

      store.write('usernames/alice_01', {'uid': 'existing_uid'});
      expect(await authService.checkUsernameAvailability('Alice_01'), isFalse);
      expect(await authService.checkUsernameAvailability('ALICE_01'), isFalse);
    });

    test('reserves lowercase handle and omits email on atomic signup', () async {
      final user = await authService.signUpWithEmail(
        email: 'alice@example.com',
        password: 'Password1!',
        fullName: 'Alice Smith',
        username: 'Alice_Smith',
      );

      expect(user, isNotNull);
      expect(user!.uid, 'uid_1');
      expect(auth.createdUsers.single.verificationEmailsSent, 1);

      expect(store.read('usernames/alice_smith'), {'uid': 'uid_1'});
      final savedProfile = store.read('users/uid_1');
      expect(savedProfile, isNotNull);
      expect(savedProfile!.containsKey('email'), isFalse);
      expect(savedProfile['username'], 'Alice_Smith');
    });

    test('prevents duplicate registration before creating Auth account', () async {
      store.write('usernames/alice_smith', {'uid': 'uid_owner'});

      await expectLater(
        authService.signUpWithEmail(
          email: 'bob@example.com',
          password: 'Password1!',
          fullName: 'Bob Jones',
          username: 'ALICE_SMITH',
        ),
        throwsA(isA<Exception>()),
      );

      expect(auth.createdUsers, isEmpty);
      expect(store.read('usernames/alice_smith'), {'uid': 'uid_owner'});
    });

    test('rolls back Auth user when race condition claims username mid-signup', () async {
      auth.onCreateAuthUserHook = () {
        // Simulate another account reserving the same handle concurrently
        store.write('usernames/alice_race', {'uid': 'winner_uid'});
      };

      await expectLater(
        authService.signUpWithEmail(
          email: 'racer@example.com',
          password: 'Password1!',
          fullName: 'Racer One',
          username: 'Alice_Race',
        ),
        throwsA(
          predicate((e) => e.toString().contains('Username is already taken')),
        ),
      );

      expect(auth.createdUsers.single.deleted, isTrue);
      expect(store.read('usernames/alice_race'), {'uid': 'winner_uid'});
      expect(store.read('users/uid_1'), isNull);
    });

    test('rolls back Auth user when Firestore transaction fails', () async {
      store.failNextTransaction = true;

      await expectLater(
        authService.signUpWithEmail(
          email: 'fail@example.com',
          password: 'Password1!',
          fullName: 'Fail Case',
          username: 'Fail_Case',
        ),
        throwsA(isA<Exception>()),
      );

      expect(auth.createdUsers.single.deleted, isTrue);
      expect(store.read('usernames/fail_case'), isNull);
    });

    test('deleteAccount releases username reservation and allows re-registration', () async {
      await authService.signUpWithEmail(
        email: 'alice@example.com',
        password: 'Password1!',
        fullName: 'Alice Smith',
        username: 'Reuse_Me',
      );
      expect(await authService.checkUsernameAvailability('Reuse_Me'), isFalse);

      await authService.deleteAccount();

      expect(auth.createdUsers.first.deleted, isTrue);
      expect(store.read('users/uid_1'), isNull);
      expect(store.read('usernames/reuse_me'), isNull);
      expect(await authService.checkUsernameAvailability('Reuse_Me'), isTrue);

      final secondUser = await authService.signUpWithEmail(
        email: 'newalice@example.com',
        password: 'Password1!',
        fullName: 'New Alice',
        username: 'reuse_me',
      );
      expect(secondUser!.uid, 'uid_2');
      expect(store.read('usernames/reuse_me'), {'uid': 'uid_2'});
    });
  });
}
