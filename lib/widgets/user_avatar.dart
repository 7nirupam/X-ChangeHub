import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../services/user_avatar_cache.dart';

/// Circular user avatar preserving XchangeHub's exact CircleAvatar styling while
/// adding disk/memory caching, loading state, invalid-URL safety, and live
/// synchronization across screens via [AuthProvider] and [UserAvatarCache].
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.userId,
    this.radius = 20,
    this.backgroundColor,
    this.foregroundColor,
    this.nameTextStyle,
    this.fallbackChild,
    this.onTap,
    this.semanticLabel,
  });

  final String name;
  final String? imageUrl;
  final String? userId;
  final double radius;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final TextStyle? nameTextStyle;
  final Widget? fallbackChild;
  final VoidCallback? onTap;
  final String? semanticLabel;

  static bool isValidHttpUrl(String? url) {
    if (url == null) return false;
    final trimmed = url.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  String _initialLetter() {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.characters.first.toUpperCase();
  }

  String? _resolveImageUrl(BuildContext context) {
    AuthProvider? authProvider;
    try {
      authProvider = Provider.of<AuthProvider>(context);
    } catch (_) {
      authProvider = null;
    }

    if (userId != null &&
        userId!.isNotEmpty &&
        authProvider?.currentUser?.uid == userId) {
      final liveUrl = authProvider!.currentUser!.profileImageUrl;
      if (isValidHttpUrl(liveUrl)) return liveUrl!.trim();
    }

    final cachedUrl = UserAvatarCache.get(userId);
    if (isValidHttpUrl(cachedUrl)) return cachedUrl!.trim();

    if (isValidHttpUrl(imageUrl)) return imageUrl!.trim();
    return null;
  }

  Widget _buildFallback(BuildContext context) {
    if (fallbackChild != null) return fallbackChild!;
    return Text(
      _initialLetter(),
      style: nameTextStyle ?? TextStyle(fontSize: radius * 0.8),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: UserAvatarCache.revision,
      builder: (context, _, _) {
        final String? resolvedUrl = _resolveImageUrl(context);
        final Widget fallback = _buildFallback(context);

        Widget avatar = CircleAvatar(
          radius: radius,
          backgroundColor: backgroundColor,
          foregroundColor: foregroundColor,
          child: resolvedUrl == null
              ? fallback
              : ClipOval(
                  child: SizedBox(
                    width: radius * 2,
                    height: radius * 2,
                    child: CachedNetworkImage(
                      imageUrl: resolvedUrl,
                      fit: BoxFit.cover,
                      width: radius * 2,
                      height: radius * 2,
                      placeholder: (_, _) => Stack(
                        alignment: Alignment.center,
                        children: [
                          fallback,
                          SizedBox(
                            width: radius * 0.9,
                            height: radius * 0.9,
                            child: const CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          ),
                        ],
                      ),
                      errorWidget: (_, _, _) => Center(child: fallback),
                    ),
                  ),
                ),
        );

        if (onTap != null) {
          avatar = Semantics(
            button: true,
            label: semanticLabel ?? 'Change profile picture',
            child: Tooltip(
              message: semanticLabel ?? 'Change profile picture',
              child: Material(
                type: MaterialType.transparency,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(onTap: onTap, child: avatar),
              ),
            ),
          );
        }

        return avatar;
      },
    );
  }
}
