import 'dart:math' as math;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import '../config/theme.dart';
import 'user_avatar_cache.dart';
import 'user_service.dart';

/// User-friendly error thrown by [ProfilePictureService].
class ProfilePictureException implements Exception {
  final String message;

  const ProfilePictureException(this.message);

  @override
  String toString() => message;
}

/// Handles picking, validating, cropping, compressing, and uploading a user's
/// profile picture to Firebase Storage (`profile_pictures/{uid}/profile.jpg`)
/// and updating their Firestore user document.
class ProfilePictureService {
  static const int maxFileSizeBytes = 5 * 1024 * 1024; // 5 MB
  static const int targetMaxDimension = 800;
  static const Set<String> supportedExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
    'heif',
  };

  final FirebaseAuth? _authOverride;
  final FirebaseStorage? _storageOverride;
  UserService? _userServiceOverride;
  final ImagePicker _picker;
  final ImageCropper _cropper;
  final Future<void> Function(String uid, String url)? _persistUrlOverride;
  final Future<String> Function(String uid, Uint8List jpegBytes)?
  _uploadBytesOverride;

  ProfilePictureService({
    FirebaseAuth? auth,
    FirebaseStorage? storage,
    UserService? userService,
    ImagePicker? picker,
    ImageCropper? cropper,
    Future<void> Function(String uid, String url)? persistUrl,
    Future<String> Function(String uid, Uint8List jpegBytes)? uploadBytes,
  }) : _authOverride = auth,
       _storageOverride = storage,
       _userServiceOverride = userService,
       _picker = picker ?? ImagePicker(),
       _cropper = cropper ?? ImageCropper(),
       _persistUrlOverride = persistUrl,
       _uploadBytesOverride = uploadBytes;

  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;
  FirebaseStorage get _storage => _storageOverride ?? FirebaseStorage.instance;
  UserService get _userService => _userServiceOverride ??= UserService();

  /// Picks an image from [source] (camera or gallery), validating format and
  /// translating permission denials into friendly errors.
  Future<XFile?> pickImage(ImageSource source) async {
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 92,
      );
      if (file == null) return null;

      _validateExtensionIfPresent(file.name.isNotEmpty ? file.name : file.path);
      return file;
    } on ProfilePictureException {
      rethrow;
    } on PlatformException catch (e) {
      throw ProfilePictureException(_mapPlatformError(e, source));
    } catch (_) {
      throw ProfilePictureException(
        source == ImageSource.camera
            ? 'Could not access the camera right now. Please try again.'
            : 'Could not open your photo library right now. Please try again.',
      );
    }
  }

  /// Opens the platform cropper (uCrop / TOCropViewController / Cropper.js).
  /// Returns `null` if the user cancels cropping, or falls back to original
  /// bytes if the platform cropper is unavailable on the current platform.
  Future<Uint8List?> cropImage(BuildContext context, XFile pickedFile) async {
    try {
      final CroppedFile? cropped = await _cropper.cropImage(
        sourcePath: pickedFile.path,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        maxWidth: 1024,
        maxHeight: 1024,
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 88,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Crop Profile Picture',
            toolbarColor: AppTheme.primaryColor,
            toolbarWidgetColor: Colors.white,
            activeControlsWidgetColor: AppTheme.primaryColor,
            lockAspectRatio: true,
            initAspectRatio: CropAspectRatioPreset.square,
            cropStyle: CropStyle.circle,
          ),
          IOSUiSettings(
            title: 'Crop Profile Picture',
            aspectRatioLockEnabled: true,
            resetAspectRatioEnabled: false,
            cropStyle: CropStyle.circle,
          ),
          WebUiSettings(
            context: context,
            presentStyle: WebPresentStyle.dialog,
            dragMode: WebDragMode.move,
            initialAspectRatio: 1.0,
          ),
        ],
      );
      if (cropped == null) return null;
      return await cropped.readAsBytes();
    } on UnimplementedError {
      return pickedFile.readAsBytes();
    } on MissingPluginException {
      return pickedFile.readAsBytes();
    } on PlatformException {
      return pickedFile.readAsBytes();
    } catch (_) {
      return pickedFile.readAsBytes();
    }
  }

  /// Validates that [rawBytes] decodes as a real image, normalizes orientation,
  /// resizes to max [targetMaxDimension]px, encodes to JPEG, and guarantees size
  /// is within [maxFileSizeBytes] (5 MB).
  static Uint8List validateAndCompressBytes(Uint8List rawBytes) {
    if (rawBytes.isEmpty) {
      throw const ProfilePictureException('Please choose a valid image file.');
    }

    img.Image? decoded;
    try {
      decoded = img.decodeImage(rawBytes);
    } catch (_) {
      decoded = null;
    }
    if (decoded == null) {
      throw const ProfilePictureException(
        'Invalid or unsupported image format. Please choose a JPG, PNG, or WebP photo.',
      );
    }

    final img.Image oriented = img.bakeOrientation(decoded);
    final int longest = math.max(oriented.width, oriented.height);
    final img.Image resized = longest > targetMaxDimension
        ? (oriented.width >= oriented.height
              ? img.copyResize(oriented, width: targetMaxDimension)
              : img.copyResize(oriented, height: targetMaxDimension))
        : oriented;

    for (final quality in const [85, 72, 60, 48]) {
      final Uint8List jpeg = Uint8List.fromList(
        img.encodeJpg(resized, quality: quality),
      );
      if (jpeg.length <= maxFileSizeBytes) {
        return jpeg;
      }
    }

    throw const ProfilePictureException(
      'Image exceeds the 5 MB limit after compression. Please select a smaller photo.',
    );
  }

  /// Uploads [imageBytes] to `profile_pictures/{uid}/profile.jpg`, retrieves the
  /// Firebase Storage download URL, updates Firestore, and returns the URL.
  Future<String> uploadProfilePicture(Uint8List imageBytes) async {
    final String? uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw const ProfilePictureException(
        'Your session expired. Please sign in again to upload a profile picture.',
      );
    }

    final Uint8List compressedJpeg = validateAndCompressBytes(imageBytes);

    late final String downloadUrl;
    try {
      if (_uploadBytesOverride != null) {
        downloadUrl = await _uploadBytesOverride(uid, compressedJpeg);
      } else {
        final Reference ref = _storage
            .ref()
            .child('profile_pictures')
            .child(uid)
            .child('profile.jpg');
        await ref.putData(
          compressedJpeg,
          SettableMetadata(
            contentType: 'image/jpeg',
            cacheControl: 'public, max-age=86400',
          ),
        );
        downloadUrl = await ref.getDownloadURL();
      }
    } on ProfilePictureException {
      rethrow;
    } on FirebaseException catch (e) {
      throw ProfilePictureException(_mapStorageError(e));
    } catch (_) {
      throw const ProfilePictureException(
        'Upload failed due to a network interruption. Please check your connection and try again.',
      );
    }

    try {
      if (_persistUrlOverride != null) {
        await _persistUrlOverride(uid, downloadUrl);
      } else {
        await _userService.updateProfileImageUrl(uid, downloadUrl);
      }
      UserAvatarCache.set(uid, downloadUrl);
      return downloadUrl;
    } on FirebaseException catch (e) {
      throw ProfilePictureException(_mapFirestoreError(e));
    } catch (_) {
      throw const ProfilePictureException(
        'Photo uploaded, but we could not update your profile right now. Please try again.',
      );
    }
  }

  void _validateExtensionIfPresent(String nameOrPath) {
    final clean = nameOrPath.split('?').first;
    final lower = clean.toLowerCase();
    // Skip extension check for Web blob/data URIs or extensionless picker paths.
    if (lower.startsWith('blob:') || lower.startsWith('data:')) return;
    final dotIndex = lower.lastIndexOf('.');
    final slashIndex = math.max(
      lower.lastIndexOf('/'),
      lower.lastIndexOf('\\'),
    );
    if (dotIndex <= slashIndex || dotIndex == lower.length - 1) return;
    final ext = lower.substring(dotIndex + 1);
    if (!supportedExtensions.contains(ext)) {
      throw const ProfilePictureException(
        'Unsupported image format. Please choose a JPG, PNG, or WebP photo.',
      );
    }
  }

  String _mapPlatformError(PlatformException error, ImageSource source) {
    final code = error.code.toLowerCase();
    if (code.contains('camera_access_denied') ||
        (source == ImageSource.camera && code.contains('permission'))) {
      return 'Camera permission was denied. Please enable camera access in your settings.';
    }
    if (code.contains('photo_access_denied') ||
        code.contains('read_external_storage') ||
        code.contains('permission')) {
      return 'Gallery permission was denied. Please allow photo access in your settings.';
    }
    if (code.contains('camera_unavailable')) {
      return 'Camera is not available on this device.';
    }
    return source == ImageSource.camera
        ? 'Unable to take a photo right now. Please try again.'
        : 'Unable to select an image right now. Please try again.';
  }

  String _mapStorageError(FirebaseException error) {
    switch (error.code) {
      case 'unauthenticated':
        return 'Your session expired. Please sign in again to upload a profile picture.';
      case 'unauthorized':
      case 'permission-denied':
        return 'You do not have permission to update this profile picture.';
      case 'canceled':
        return 'Upload was cancelled.';
      case 'retry-limit-exceeded':
      case 'unavailable':
      case 'network-request-failed':
        return 'Network interruption while uploading. Please check your connection and try again.';
      default:
        return 'Could not upload profile picture right now. Please try again.';
    }
  }

  String _mapFirestoreError(FirebaseException error) {
    switch (error.code) {
      case 'unauthenticated':
        return 'Your session expired. Please sign in again.';
      case 'permission-denied':
        return 'Permission denied while updating your profile.';
      case 'unavailable':
        return 'Connection lost while saving your profile. Please try again.';
      default:
        return 'Photo uploaded, but saving to your profile failed. Please try again.';
    }
  }
}
