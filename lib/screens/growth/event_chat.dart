import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/growth.dart';

class EventChat extends StatefulWidget {
  const EventChat(this.hub, this.id, {super.key, this.onAccess});
  final Growth hub;
  final ValueChanged<Data>? onAccess;
  final String id;
  @override
  State<EventChat> createState() => _Chat();
}

class _Chat extends State<EventChat> {
  final draft = TextEditingController();
  final messages = <Data>[];
  Timer? timer;
  bool moderator = false;
  bool busy = false, sending = false, queued = false;
  String? error;
  @override
  void initState() {
    super.initState();
    sync();
    timer = Timer.periodic(const Duration(seconds: 5), (_) => sync());
  }

  @override
  void dispose() {
    timer?.cancel();
    draft.dispose();
    super.dispose();
  }

  Future<void> sync({bool send = false}) async {
    final text = draft.text.trim();
    if (send && text.isEmpty) return;
    if (busy) {
      if (send && !sending) {
        queued = true;
        setState(() => sending = true);
      }
      return;
    }
    busy = true;
    if (send) setState(() => sending = true);
    try {
      final result = await widget.hub.request('groupEvent', {
        'id': widget.id,
        'op': send ? 'comment' : 'feed',
        'after': 0,
        if (send) 'body': text,
      });
      if (!mounted) return;
      widget.onAccess?.call(result);
      setState(() {
        moderator = result['moderator'] == true;
        messages.clear();
        if (send) draft.clear();
        if (send || error == 'Reconnecting…') error = null;
        messages.insertAll(0, List<Data>.from(result['items']).reversed);
        if (messages.length > 100) messages.length = 100;
      });
    } catch (_) {
      if (mounted)
        setState(
          () => error = send
              ? 'Could not post. Wait a few seconds and retry.'
              : 'Reconnecting…',
        );
    } finally {
      busy = false;
      if (mounted && send) setState(() => sending = false);
      if (mounted && queued) {
        queued = false;
        unawaited(sync(send: true));
      }
    }
  }

  @override
  Widget build(BuildContext c) => Material(
    color: Theme.of(c).colorScheme.surface,
    child: Column(
      children: [
        Text(error ?? 'Live comments', style: Theme.of(c).textTheme.titleSmall),
        Expanded(
          child: ListView.builder(
            reverse: true,
            itemCount: messages.length,
            itemBuilder: (_, i) {
              final m = messages[i];
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 3,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text:
                                  '${m["mine"]
                                      ? "You"
                                      : m["presenter"]
                                      ? "Presenter"
                                      : "Guest ${m["alias"]}"}  ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            TextSpan(text: m['body']),
                          ],
                        ),
                      ),
                    ),
                    if (moderator)
                      IconButton(
                        tooltip: 'Remove comment',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          try {
                            await widget.hub.request('groupEvent', {
                              'op': 'hide',
                              'id': widget.id,
                              'comment': m['id'],
                            });
                            if (mounted) sync();
                          } catch (_) {
                            if (mounted)
                              setState(
                                () => error = 'Could not remove comment.',
                              );
                          }
                        },
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: draft,
                enabled: !sending,
                maxLength: 360,
                decoration: const InputDecoration(
                  hintText: 'Add a comment',
                  counterText: '',
                ),
              ),
            ),
            IconButton(
              tooltip: 'Post comment',
              onPressed: sending ? null : () => sync(send: true),
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ],
    ),
  );
}
