import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'package:flutter/material.dart';
import '../../services/growth.dart';
import 'event_chat.dart';

@JS('xchViewer')
external _Player _connect(JSObject root);
extension type _Player(JSObject _) implements JSObject {
  external JSPromise<JSAny?> join(JSString data);
  external JSPromise<JSAny?> renew(JSString token);
  external void close();
}
Widget browserViewer(Growth hub, String id, String title) =>
    _Viewer(hub, id, title);

class _Viewer extends StatefulWidget {
  const _Viewer(this.hub, this.id, this.title);
  final Growth hub;
  final String id, title;
  @override
  State<_Viewer> createState() => _State();
}

class _State extends State<_Viewer> {
  Timer? timer;
  _Player? player;
  String? error;
  bool ready = false;
  Future<void> access({bool first = false}) async {
    try {
      final Data g = await widget.hub.request('groupEvent', {
        'id': widget.id,
        'op': 'grant',
      });
      if (!mounted) return;
      if (g['host'] != false || g['live'] != true)
        throw HubError('Access changed. Reopen this event.');
      final deadline = DateTime.now().add(Duration(seconds: g['ttl']));
      await (first
              ? player!.join(jsonEncode(g).toJS)
              : player!.renew((g['token'] as String).toJS))
          .toDart
          .timeout(const Duration(seconds: 18));
      if (!mounted) return;
      if (!ready) setState(() => ready = true);
      final left = deadline.difference(DateTime.now());
      if (left.inSeconds < 2) throw HubError('Stream ended.');
      timer = Timer(
        left.inSeconds > 10 ? left - const Duration(seconds: 8) : left,
        () => access(),
      );
    } catch (e) {
      if (!mounted) return;
      player?.close();
      player = null;
      setState(
        () => error = e is HubError
            ? e.message
            : 'Could not connect to live video. Leave and rejoin.',
      );
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    player?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      title: Text(widget.title),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Leave'),
        ),
      ],
    ),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (c, b) {
          final wide = b.maxWidth >= 850 || b.maxWidth > b.maxHeight * 1.45;
          return Flex(
            direction: wide ? Axis.horizontal : Axis.vertical,
            children: [
              Expanded(
                flex: wide ? 7 : 5,
                child: error == null
                    ? HtmlElementView.fromTagName(
                        tagName: 'div',
                        onElementCreated: (root) {
                          player = _connect(root as JSObject);
                          access(first: true);
                        },
                      )
                    : Center(
                        child: Text(
                          error!,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
              ),
              Expanded(
                flex: wide ? 3 : 4,
                child: ready && error == null
                    ? EventChat(widget.hub, widget.id)
                    : const SizedBox.shrink(),
              ),
            ],
          );
        },
      ),
    ),
  );
}
