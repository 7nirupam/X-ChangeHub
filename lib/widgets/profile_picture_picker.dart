import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../services/profile_picture_service.dart';
import 'responsive_layout.dart';

/// Opens the profile picture selection -> crop -> preview -> upload workflow
/// when a user taps their avatar.
Future<void> showProfilePicturePickerFlow(
  BuildContext context, {
  ProfilePictureService? service,
}) async {
  final AuthProvider authProvider = context.read<AuthProvider>();
  final ProfilePictureService pictureService =
      service ?? ProfilePictureService();

  if (authProvider.currentUser == null) {
    _showFeedback(
      context,
      'Your session expired. Please sign in again to upload a profile picture.',
      isError: true,
    );
    return;
  }

  final ImageSource? source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take Photo'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
          ],
        ),
      ),
    ),
  );

  if (source == null || !context.mounted) return;

  final XFile? picked;
  try {
    picked = await pictureService.pickImage(source);
  } on ProfilePictureException catch (e) {
    if (context.mounted) _showFeedback(context, e.message, isError: true);
    return;
  } catch (_) {
    if (context.mounted) {
      _showFeedback(
        context,
        'Could not select an image. Please try again.',
        isError: true,
      );
    }
    return;
  }

  if (picked == null || !context.mounted) return;

  final Uint8List? croppedBytes;
  try {
    croppedBytes = await pictureService.cropImage(context, picked);
  } on ProfilePictureException catch (e) {
    if (context.mounted) _showFeedback(context, e.message, isError: true);
    return;
  } catch (_) {
    if (context.mounted) {
      _showFeedback(
        context,
        'Could not prepare the selected image. Please try another photo.',
        isError: true,
      );
    }
    return;
  }

  if (croppedBytes == null || !context.mounted) return;

  final Uint8List preparedBytes;
  try {
    preparedBytes = ProfilePictureService.validateAndCompressBytes(
      croppedBytes,
    );
  } on ProfilePictureException catch (e) {
    if (context.mounted) _showFeedback(context, e.message, isError: true);
    return;
  }

  final String? uploadedUrl = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => ProfilePicturePreviewDialog(
      imageBytes: preparedBytes,
      onUpload: () => authProvider.uploadProfilePicture(
        preparedBytes,
        service: pictureService,
      ),
    ),
  );

  if (uploadedUrl != null && context.mounted) {
    _showFeedback(context, 'Profile picture updated successfully!');
  }
}

void _showFeedback(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppTheme.errorColor : AppTheme.successColor,
      ),
    );
}

/// Preview dialog letting the user inspect/reposition their cropped photo in a
/// circular frame and confirm or cancel before uploading.
class ProfilePicturePreviewDialog extends StatefulWidget {
  const ProfilePicturePreviewDialog({
    super.key,
    required this.imageBytes,
    required this.onUpload,
  });

  final Uint8List imageBytes;
  final Future<String> Function() onUpload;

  @override
  State<ProfilePicturePreviewDialog> createState() =>
      _ProfilePicturePreviewDialogState();
}

class _ProfilePicturePreviewDialogState
    extends State<ProfilePicturePreviewDialog> {
  bool _isUploading = false;
  String? _errorMessage;

  Future<void> _handleSave() async {
    if (_isUploading) return;
    setState(() {
      _isUploading = true;
      _errorMessage = null;
    });

    try {
      final String url = await widget.onUpload();
      if (!mounted) return;
      Navigator.pop(context, url);
    } on ProfilePictureException catch (e) {
      if (!mounted) return;
      setState(() {
        _isUploading = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isUploading = false;
        _errorMessage =
            'Could not upload profile picture. Please check your connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ResponsiveDialog(
      maxWidth: 420,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Preview Profile Picture',
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              'Pinch or drag to adjust preview before uploading',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Center(
              child: Container(
                width: 176,
                height: 176,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppTheme.primaryColor.withValues(alpha: 0.25),
                    width: 3,
                  ),
                ),
                child: ClipOval(
                  child: InteractiveViewer(
                    minScale: 1.0,
                    maxScale: 2.5,
                    child: Image.memory(
                      widget.imageBytes,
                      fit: BoxFit.cover,
                      width: 176,
                      height: 176,
                      errorBuilder: (_, _, _) => const Center(
                        child: Icon(Icons.broken_image_outlined, size: 48),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.errorColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(
                    color: AppTheme.errorColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            const SizedBox(height: 20),
            ResponsiveActionRow(
              minInlineWidth: 260,
              spacing: 12,
              children: [
                OutlinedButton(
                  onPressed: _isUploading ? null : () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: _isUploading ? null : _handleSave,
                  child: _isUploading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Colors.white,
                            ),
                          ),
                        )
                      : Text(_errorMessage != null ? 'Retry Upload' : 'Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
