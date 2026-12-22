import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> openStudio(BuildContext context, [String kind = '', String id = '']) async {
  try {
    const origin = String.fromEnvironment('STUDIO_ORIGIN');
    if (kIsWeb && origin.trim().isEmpty) {
      throw StateError('Studio origin not configured');
    }
    final base = Uri.parse(origin);
    if (base.scheme != 'https' && !['localhost', '127.0.0.1'].contains(base.host)) {
      throw StateError('Missing secure studio origin');
    }
    final token = await FirebaseAuth.instance.currentUser!.getIdToken(true);
    final url = base.replace(path: '/studio/', queryParameters: {'kind': kind, 'id': id}, fragment: token);
    if (!await launchUrl(url, webOnlyWindowName: '_self', mode: LaunchMode.externalApplication)) {
      throw StateError('Browser unavailable');
    }
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unable to open Studio. Check your connection and sign in again.')));
  }
}
