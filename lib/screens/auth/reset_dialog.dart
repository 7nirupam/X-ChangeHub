import 'package:email_validator/email_validator.dart';
import 'package:flutter/material.dart';

class ResetDialog extends StatefulWidget {
  const ResetDialog({super.key, required this.email, required this.send});
  final String email;
  final Future<String?> Function(String) send;

  @override
  State<ResetDialog> createState() => _ResetDialogState();
}

class _ResetDialogState extends State<ResetDialog> {
  late String email = widget.email.trim();
  bool busy = false, sent = false;
  String? error;

  Future<void> submit() async {
    if (busy || sent) return;
    if (!EmailValidator.validate(email.trim())) {
      setState(() => error = 'Enter a valid email address.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    String? message;
    try {
      message = await widget.send(email.trim());
    } catch (_) {
      message = 'Could not send the link. Please try again.';
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      sent = message == null;
      error = message;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(sent ? 'Check your inbox' : 'Reset password'),
    content: sent
        ? Text('If an account exists for ${email.trim()}, follow the link in your email to choose a new password. Check your spam folder too.')
        : TextFormField(
            initialValue: email,
            autofocus: email.isEmpty,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            enabled: !busy,
            decoration: InputDecoration(labelText: 'Email address', errorText: error, errorMaxLines: 4),
            onChanged: (value) => email = value,
            onFieldSubmitted: (_) => submit(),
          ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(sent ? 'Back to sign in' : 'Cancel')),
      if (!sent) FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'Sending…' : 'Send reset link')),
    ],
  );
}
