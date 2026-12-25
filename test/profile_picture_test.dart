import 'dart:async';
import 'dart:typed_data';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:xchangehub/config/theme.dart';
import 'package:xchangehub/models/skill_exchange_model.dart';
import 'package:xchangehub/models/user_model.dart';
import 'package:xchangehub/providers/auth_provider.dart';
import 'package:xchangehub/screens/exchange/exchanges_screen.dart';
import 'package:xchangehub/screens/profile/profile_screen.dart';
import 'package:xchangehub/services/profile_picture_service.dart';
import 'package:xchangehub/services/user_avatar_cache.dart';
import 'package:xchangehub/widgets/profile_picture_picker.dart';
import 'package:xchangehub/widgets/user_avatar.dart';

import 'redesign_test.dart' show LocalAccount;

class _FakeFirebaseUser extends Fake implements User {
  _FakeFirebaseUser(this._uid);
  final String _uid;

  @override
  String get uid => _uid;
}

class _FakeFirebaseAuth extends Fake implements FirebaseAuth {
  _FakeFirebaseAuth(this._user);
  final User? _user;

  @override
  User? get currentUser => _user;
}

class _FakeImagePicker extends Fake implements ImagePicker {
  _FakeImagePicker({this.fileToReturn, this.errorToThrow});

  final XFile? fileToReturn;
  final Object? errorToThrow;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    return fileToReturn;
  }
}

class _TestAuthProvider extends LocalAccount {
  _TestAuthProvider(UserModel user, {this.onUpload}) {
    currentUser = user;
  }

  final Future<String> Function(Uint8List bytes)? onUpload;

  @override
  Future<String> uploadProfilePicture(
    Uint8List imageBytes, {
    ProfilePictureService? service,
  }) async {
    final url = onUpload != null
        ? await onUpload!(imageBytes)
        : await service!.uploadProfilePicture(imageBytes);
    currentUser = currentUser?.copyWith(profileImageUrl: url);
    UserAvatarCache.set(currentUser?.uid, url);
    notifyListeners();
    return url;
  }
}

Uint8List _encodePng(int width, int height) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(88, 70, 202));
  return Uint8List.fromList(img.encodePng(image));
}

UserModel _testUser({String uid = 'u-1', String? profileImageUrl}) => UserModel(
  uid: uid,
  email: 'alex@example.org',
  username: 'alex_dev',
  fullName: 'Alex Mercer',
  profileImageUrl: profileImageUrl,
  createdAt: DateTime(2025),
  lastActive: DateTime(2026),
  skillsToTeach: ['Flutter'],
  skillsToLearn: ['Rust'],
);

void main() {
  setUp(() {
    UserAvatarCache.clear();
  });

  group('ProfilePictureService validation & compression', () {
    test('resizes oversized images <= 800px and encodes JPEG under 5 MB', () {
      final png = _encodePng(1600, 1200);
      final compressed = ProfilePictureService.validateAndCompressBytes(png);
      final decoded = img.decodeJpg(compressed);

      expect(decoded, isNotNull);
      expect(decoded!.width, lessThanOrEqualTo(800));
      expect(decoded.height, lessThanOrEqualTo(600));
      expect(
        compressed.length,
        lessThanOrEqualTo(ProfilePictureService.maxFileSizeBytes),
      );
    });

    test('rejects empty or corrupted bytes with friendly exception', () {
      expect(
        () => ProfilePictureService.validateAndCompressBytes(Uint8List(0)),
        throwsA(isA<ProfilePictureException>()),
      );
      expect(
        () => ProfilePictureService.validateAndCompressBytes(
          Uint8List.fromList([1, 2, 3, 4, 5]),
        ),
        throwsA(isA<ProfilePictureException>()),
      );
    });
  });

  group('ProfilePictureService upload & error mapping', () {
    test(
      'uploads compressed JPEG, persists URL, and supports replacement',
      () async {
        final auth = _FakeFirebaseAuth(_FakeFirebaseUser('user-123'));
        final persisted = <String>[];
        int uploadCount = 0;

        final service = ProfilePictureService(
          auth: auth,
          uploadBytes: (uid, bytes) async {
            expect(uid, 'user-123');
            expect(img.decodeJpg(bytes), isNotNull);
            uploadCount++;
            return 'https://firebasestorage.googleapis.com/v0/b/xchangehub-f61be/o/profile_pictures%2Fuser-123%2Fprofile.jpg?token=v$uploadCount';
          },
          persistUrl: (uid, url) async {
            expect(uid, 'user-123');
            persisted.add(url);
          },
        );

        final firstUrl = await service.uploadProfilePicture(
          _encodePng(400, 400),
        );
        final secondUrl = await service.uploadProfilePicture(
          _encodePng(500, 500),
        );

        expect(firstUrl, contains('token=v1'));
        expect(secondUrl, contains('token=v2'));
        expect(persisted, [firstUrl, secondUrl]);
        expect(UserAvatarCache.get('user-123'), secondUrl);
      },
    );

    test('throws user-friendly error when authentication expired', () async {
      final service = ProfilePictureService(
        auth: _FakeFirebaseAuth(null),
        uploadBytes: (_, _) async => 'unused',
        persistUrl: (_, _) async {},
      );

      await expectLater(
        () => service.uploadProfilePicture(_encodePng(100, 100)),
        throwsA(
          predicate<ProfilePictureException>(
            (e) => e.message.toLowerCase().contains('session expired'),
          ),
        ),
      );
    });

    test(
      'maps storage and firestore failures without leaking raw exceptions',
      () async {
        final auth = _FakeFirebaseAuth(_FakeFirebaseUser('user-123'));

        final storageErrorService = ProfilePictureService(
          auth: auth,
          uploadBytes: (_, _) async => throw FirebaseException(
            plugin: 'firebase_storage',
            code: 'permission-denied',
          ),
          persistUrl: (_, _) async {},
        );

        await expectLater(
          () => storageErrorService.uploadProfilePicture(_encodePng(100, 100)),
          throwsA(
            predicate<ProfilePictureException>(
              (e) =>
                  e.message.toLowerCase().contains('permission') &&
                  !e.message.contains('firebase_storage'),
            ),
          ),
        );

        final firestoreErrorService = ProfilePictureService(
          auth: auth,
          uploadBytes: (_, _) async => 'https://example.com/profile.jpg',
          persistUrl: (_, _) async => throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'unavailable',
          ),
        );

        await expectLater(
          () =>
              firestoreErrorService.uploadProfilePicture(_encodePng(100, 100)),
          throwsA(
            predicate<ProfilePictureException>(
              (e) =>
                  e.message.toLowerCase().contains('connection') &&
                  !e.message.contains('cloud_firestore'),
            ),
          ),
        );
      },
    );

    test(
      'handles camera and gallery permission denial and user cancellation',
      () async {
        final deniedPicker = ProfilePictureService(
          picker: _FakeImagePicker(
            errorToThrow: PlatformException(code: 'camera_access_denied'),
          ),
        );

        await expectLater(
          () => deniedPicker.pickImage(ImageSource.camera),
          throwsA(
            predicate<ProfilePictureException>(
              (e) => e.message.toLowerCase().contains('camera permission'),
            ),
          ),
        );

        final cancelledPicker = ProfilePictureService(
          picker: _FakeImagePicker(fileToReturn: null),
        );
        expect(await cancelledPicker.pickImage(ImageSource.gallery), isNull);
      },
    );
  });

  group('UserAvatar & Profile Picture UI flow', () {
    testWidgets(
      'renders default initial avatar cleanly for null or invalid URLs',
      (t) async {
        for (final badUrl in [
          null,
          '',
          'not-a-url',
          'ftp://invalid.host/a.jpg',
        ]) {
          await t.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: UserAvatar(
                  userId: 'u-1',
                  name: 'Alex Mercer',
                  imageUrl: badUrl,
                  radius: 24,
                ),
              ),
            ),
          );
          expect(find.text('A'), findsOneWidget);
          expect(find.byType(CachedNetworkImage), findsNothing);
        }
      },
    );

    testWidgets('ProfileScreen avatar tap opens Gallery and Camera chooser', (
      t,
    ) async {
      final auth = _TestAuthProvider(_testUser());

      await t.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ProfileScreen(),
          ),
        ),
      );
      await t.pumpAndSettle();

      await t.tap(find.byTooltip('Change profile picture'));
      await t.pumpAndSettle();

      expect(find.text('Choose from Gallery'), findsOneWidget);
      expect(find.text('Take Photo'), findsOneWidget);
    });

    testWidgets(
      'Preview dialog supports Cancel, Save loading, and retry on error',
      (t) async {
        final sampleBytes = _encodePng(200, 200);
        final completer = Completer<String>();
        int attempts = 0;

        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: ProfilePicturePreviewDialog(
                imageBytes: sampleBytes,
                onUpload: () {
                  attempts++;
                  if (attempts == 1) {
                    throw const ProfilePictureException(
                      'Network interruption.',
                    );
                  }
                  return completer.future;
                },
              ),
            ),
          ),
        );

        expect(find.text('Preview Profile Picture'), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);
        expect(find.text('Save'), findsOneWidget);

        // First attempt fails gracefully and allows retry
        await t.tap(find.text('Save'));
        await t.pumpAndSettle();
        expect(find.text('Network interruption.'), findsOneWidget);
        expect(find.text('Retry Upload'), findsOneWidget);

        // Retry shows loading spinner until upload completes
        await t.tap(find.text('Retry Upload'));
        await t.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        completer.complete('https://example.com/p.jpg');
        await t.pumpAndSettle();
        expect(find.text('Preview Profile Picture'), findsNothing);
      },
    );

    testWidgets(
      'Uploading profile picture updates ProfileScreen and ExchangeHeader together',
      (t) async {
        final auth = _TestAuthProvider(
          _testUser(uid: 'u-1', profileImageUrl: null),
          onUpload: (_) async => 'https://example.com/new-avatar.jpg',
        );

        final exchange = SkillExchangeModel(
          id: 'ex-1',
          requesterId: 'u-1',
          teacherId: 'u-2',
          requesterName: 'Alex Mercer',
          teacherName: 'Sam Lee',
          requesterImageUrl: null,
          teacherImageUrl: null,
          skillOffered: 'Design',
          skillRequested: 'Flutter',
          createdAt: DateTime(2026),
        );

        await t.pumpWidget(
          ChangeNotifierProvider<AuthProvider>.value(
            value: auth,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: Column(
                  children: [
                    const UserAvatar(
                      userId: 'u-1',
                      name: 'Alex Mercer',
                      imageUrl: null,
                      radius: 34,
                    ),
                    ExchangeHeader(
                      exchange,
                      viewer: 'u-2',
                      isActive: true,
                      isCompleted: false,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(find.byType(CachedNetworkImage), findsNothing);

        await auth.uploadProfilePicture(_encodePng(120, 120));
        await t.pump();

        expect(find.byType(CachedNetworkImage), findsNWidgets(2));
        expect(
          auth.currentUser?.profileImageUrl,
          'https://example.com/new-avatar.jpg',
        );
      },
    );
  });
}
