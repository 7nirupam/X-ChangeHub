import 'viewer_stub.dart' if (dart.library.js_interop) 'viewer_web.dart';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:firebase_core/firebase_core.dart' show Firebase;
import '../../core/design_system/scenes.dart';
import '../../providers/auth_provider.dart';
import '../../services/supabase_profile.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';
import '../../services/growth.dart';
import 'room.dart';

String eventLink(String id) =>
    Uri.https('app.xchangehub.in', '/', {'event': id}).toString();
String? eventParam(Uri uri) {
  final id = uri.queryParameters['event'];
  return id != null &&
          RegExp(r'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$').hasMatch(id)
      ? id
      : null;
}

String? invitation = kIsWeb ? eventParam(Uri.base) : null;
Future<Data> eventCall(
  BuildContext c,
  String op, [
  Data args = const {},
]) async => await c.read<Growth>().request('groupEvent', {'op': op, ...args});
void notice(BuildContext c, String text) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(text)));
void events(BuildContext c, {bool admin = false, String? id}) => Navigator.push(
  c,
  MaterialPageRoute(
    builder: (_) => Events(admin: admin, id: id),
  ),
);

class Events extends StatefulWidget {
  const Events({super.key, this.admin = false, this.id});
  final bool admin;
  final String? id;
  @override
  State<Events> createState() => _EventsState();
}

class _EventsState extends State<Events> {
  List<Data>? rows;
  bool presenter = false;
  bool verifying = false;
  Future<void> verify(bool send) async {
    if (verifying) return;
    setState(() => verifying = true);
    try {
      final auth = FirebaseAuth.instance;
      await auth.currentUser!.reload();
      final user = auth.currentUser!;
      await user.getIdToken(true);
      if (!user.emailVerified && send) await user.sendEmailVerification();
      if (!mounted) return;
      if (user.emailVerified) {
        await load();
      } else {
        notice(
          context,
          send
              ? 'Check your inbox, then tap Refresh access.'
              : 'Open the verification link first.',
        );
      }
    } catch (_) {
      if (mounted)
        notice(context, 'Could not verify your account. Try again shortly.');
    } finally {
      if (mounted) setState(() => verifying = false);
    }
  }

  List<Data> get hosted => (rows ?? <Data>[])
      .where(
        (e) => e['host'] == true && (e['state'] ?? 'published') == 'published',
      )
      .toList();
  Future<void> pickStream() async {
    await load();
    if (!mounted) return;
    if (error != null) {
      notice(context, error!);
      return;
    }
    if (kIsWeb) {
      notice(context, 'Open the Android app to stream.');
      return;
    }
    final available = hosted.where((e) => e['live'] == true).toList();
    if (available.length == 1) {
      await join(available.first);
      return;
    }
    if (available.isEmpty) {
      notice(
        context,
        hosted.isEmpty
            ? 'No scheduled broadcasts. An admin must publish a virtual or hybrid event first.'
            : 'Streaming opens at ${DateFormat.yMMMd().add_jm().format(DateTime.parse(hosted.first["starts"]).toLocal())} local time.',
      );
      return;
    }
    final selected = await showModalBottomSheet<Data>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final e in available)
              ListTile(
                leading: const Icon(Icons.live_tv),
                title: Text(e['title']),
                onTap: () => Navigator.pop(c, e),
              ),
          ],
        ),
      ),
    );
    if (mounted && selected != null) await join(selected);
  }

  String? error;
  bool busy = false;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (ModalRoute.of(context)?.isCurrent == true) load();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    if (busy) return;
    busy = true;
    try {
      final filter = <String, dynamic>{if (widget.id != null) 'id': widget.id};
      Data data;
      try {
        data = await eventCall(
          context,
          widget.admin ? 'manage' : 'list',
          filter,
        );
      } on MissingEventProfile {
        if (!mounted) return;
        final member = context.read<AuthProvider>().currentUser;
        if (member == null) rethrow;
        await SupabaseProfile.resolve(member);
        if (!mounted) return;
        data = await eventCall(
          context,
          widget.admin ? 'manage' : 'list',
          filter,
        );
      }
      if (mounted)
        setState(() {
          rows = List<Data>.from(data['items']);
          presenter = data['presenter'] == true;
          error = null;
        });
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is HubError
              ? e.message
              : 'Could not load events. Tap to retry.',
        );
    } finally {
      busy = false;
    }
  }

  Future<void> respond(Data e, String mode) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await eventCall(context, mode == 'retry' ? 'retry' : 'rsvp', {
        'id': e['id'],
        'mode': mode,
      });
      if (mounted)
        notice(
          context,
          mode == 'retry'
              ? 'Notification job resumed'
              : 'RSVP confirmed · $mode',
        );
    } catch (_) {
      if (mounted)
        notice(context, 'Could not confirm. Check your access and try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted) await load();
  }

  Future<void> join(Data e) async {
    if (kIsWeb) {
      final hub = context.read<Growth>();
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => browserViewer(hub, e['id'], e['title']),
        ),
      );
      if (mounted) load();
      return;
    }
    bool wide = false;
    int height = 1080;
    if (e['host'] == true) {
      final selected = await showModalBottomSheet<int>(
        isScrollControlled: true,
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(
                title: Text('Stream quality'),
                subtitle: Text(
                  'Choose a maximum. Your camera, connection and encoder determine actual quality.',
                ),
              ),
              StatefulBuilder(
                builder: (_, update) => Center(
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('9:16 portrait')),
                      ButtonSegment(value: true, label: Text('16:9 wide')),
                    ],
                    selected: {wide},
                    onSelectionChanged: (v) => update(() => wide = v.first),
                  ),
                ),
              ),
              for (final q in [720, 1080, 1440, 2160])
                ListTile(
                  title: Text(
                    {
                      720: '720p · Lower bandwidth',
                      1080: '1080p · Recommended',
                      1440: '1440p · QHD',
                      2160: '2160p · 4K',
                    }[q]!,
                  ),
                  onTap: () => Navigator.pop(c, q),
                ),
            ],
          ),
        ),
      );
      if (selected == null || !mounted) return;
      height = selected;
    }
    if (!mounted) return;
    final h = context.read<Growth>();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StudyRoom(
          h,
          'stage',
          e['id'],
          host: e['host'] == true,
          height: height,
          initialWide: wide,
        ),
      ),
    );
    if (mounted) load();
  }

  Future<void> change(Data e, String op) async {
    final message = {
      'unpublish':
          'Hide this event and stop stream access? RSVPs will be kept.',
      'republish': 'Restore this event and its RSVPs?',
      'cancel': 'Cancel this event permanently and close access?',
      'delete': 'Permanently delete this event, roles, comments and RSVPs?',
    }[op]!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(e['title']),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Go back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text('Confirm $op'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await eventCall(context, op, {'id': e['id']});
      if (mounted) await load();
    } catch (_) {
      if (mounted)
        notice(context, 'Could not update event. Refresh and retry.');
    }
  }

  Widget card(Data e) {
    final start = DateTime.parse(e['starts']).toLocal(),
        end = DateTime.parse(e['ends']).toLocal();
    final host = e['host'] == true,
        live = e['live'] == true,
        mode = e['mode'],
        attending = e['attending'];
    final url = eventLink(e['id']);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${e["kind"]}  ·  ${e["audience"]}  ·  $mode',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: live
                        ? const Color(0xffb8efdb)
                        : const Color(0xffd6caff),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 14,
                    ),
                    child: Column(
                      children: [
                        Text(
                          DateFormat.MMM().format(start).toUpperCase(),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xff171832),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          DateFormat.d().format(start),
                          style: const TextStyle(
                            fontSize: 24,
                            height: 1.1,
                            color: Color(0xff171832),
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    e['title'],
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${DateFormat.MMMEd().add_jm().format(start)} – ${DateFormat.jm().format(end)} ${start.timeZoneName}',
            ),
            if (mode != 'Virtual') Text(e['venue']),
            const Divider(),
            Text(e['details']),
            if (widget.admin)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text((e['state'] ?? 'published').toString().toUpperCase()),
                  if (mode != 'In person' && e['state'] != 'cancelled')
                    TextButton.icon(
                      icon: const Icon(Icons.groups),
                      label: const Text('Manage speakers'),
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => EventPeople(e)),
                        );
                        if (mounted) load();
                      },
                    ),
                  PopupMenuButton<String>(
                    tooltip: 'Manage event',
                    onSelected: (op) => change(e, op),
                    itemBuilder: (_) => [
                      if (e['state'] != 'cancelled') ...[
                        if (e['state'] == 'draft')
                          const PopupMenuItem(
                            value: 'republish',
                            child: Text('Republish'),
                          )
                        else
                          const PopupMenuItem(
                            value: 'unpublish',
                            child: Text('Unpublish'),
                          ),
                        const PopupMenuItem(
                          value: 'cancel',
                          child: Text('Cancel event'),
                        ),
                      ],
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete event'),
                      ),
                    ],
                  ),
                ],
              ),
            if ((e['state'] ?? 'published') == 'published') ...[
              if (attending != null)
                Text(
                  '✓ Going · $attending',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              if (!host)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final m in ['Virtual', 'In person'])
                      if ((mode == 'Hybrid' || mode == m) && attending != m)
                        OutlinedButton(
                          onPressed: busy ? null : () => respond(e, m),
                          child: Text(
                            '${attending == null ? "RSVP" : "Switch"} · $m',
                          ),
                        ),
                  ],
                ),
              if (host)
                Text(
                  live
                      ? 'You’re presenting · Use Start streaming below.'
                      : 'Presenter · Streaming opens at the scheduled start.',
                ),
              if (!host && attending == 'Virtual')
                if (!live)
                  const Text('Your stream opens at the start time.')
                else
                  FilledButton.icon(
                    onPressed: () => join(e),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Join stream'),
                  ),
              Wrap(
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        await Share.share('${e["title"]} · RSVP now\n$url');
                      } catch (_) {
                        await Clipboard.setData(ClipboardData(text: url));
                        if (mounted) notice(context, 'Link copied');
                      }
                    },
                    icon: const Icon(Icons.ios_share),
                    label: const Text('Share'),
                  ),
                  TextButton(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: url));
                      if (mounted) notice(context, 'Link copied');
                    },
                    child: const Text('Copy link'),
                  ),
                  if (widget.admin && e['pending'] == true)
                    TextButton(
                      onPressed: busy ? null : () => respond(e, 'retry'),
                      child: const Text('Retry pending notification'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(
      title: const Text('Group events'),
      actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))],
    ),
    bottomNavigationBar: presenter || hosted.isNotEmpty
        ? SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              child: FilledButton.icon(
                onPressed: pickStream,
                icon: const Icon(Icons.sensors),
                label: const Text('Start streaming'),
              ),
            ),
          )
        : null,
    body: RefreshIndicator(
      onRefresh: load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.id == null) ...[
            FeaturePanel(
              Scene.group,
              widget.admin ? 'Plan an event' : 'Meet your community',
              widget.admin
                  ? 'Choose who can attend and invite a presenter.'
                  : 'RSVP for a meetup or join a live session and ask questions in the chat.',
            ),
            const SizedBox(height: 14),
          ],
          if (widget.admin)
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Schedule event'),
              onPressed: () async {
                if (await Navigator.push<bool>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ScheduleEvent(),
                          ),
                        ) ==
                        true &&
                    mounted) {
                  notice(context, 'Published to Group events');
                  load();
                }
              },
            ),
          if (Firebase.apps.isNotEmpty &&
              FirebaseAuth.instance.currentUser?.emailVerified == false)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    const Text(
                      'Invited to present? Verify your account email to unlock speaker access.',
                    ),
                    Wrap(
                      children: [
                        TextButton(
                          onPressed: verifying ? null : () => verify(true),
                          child: const Text('Send verification email'),
                        ),
                        TextButton(
                          onPressed: verifying ? null : () => verify(false),
                          child: const Text('Refresh access'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          if (error != null)
            TextButton(onPressed: load, child: Text(error!))
          else if (rows == null)
            const Center(child: CircularProgressIndicator())
          else if (rows!.isEmpty)
            Text(
              widget.id == null
                  ? 'No upcoming events yet.'
                  : 'Event ended or unavailable for your membership.',
            )
          else
            ...rows!.map(card),
        ],
      ),
    ),
  );
}

class ScheduleEvent extends StatefulWidget {
  const ScheduleEvent({
    super.key,
    this.initialKind = 'Meetup',
    this.fromEditor = false,
  });
  final String initialKind;
  final bool fromEditor;
  @override
  State<ScheduleEvent> createState() => _Schedule();
}

class _Schedule extends State<ScheduleEvent> {
  final id = const Uuid().v4();
  final title = TextEditingController(),
      details = TextEditingController(),
      venue = TextEditingController(),
      presenter = TextEditingController();
  String mode = 'Virtual', audience = 'Premium';
  late String kind = widget.initialKind;
  int minutes = 60;
  bool busy = false;
  DateTime? start;
  bool immediate = false;
  @override
  void dispose() {
    for (final t in [title, details, venue, presenter]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> publish() async {
    if (title.text.trim().isEmpty) {
      notice(context, 'Enter an event name.');
      return;
    }
    if (details.text.trim().isEmpty) {
      notice(context, 'Add a description under About this event.');
      return;
    }
    if (mode != 'Virtual' && venue.text.trim().isEmpty) {
      notice(context, 'Enter a venue for $mode attendance.');
      return;
    }
    if (!immediate && start == null) {
      notice(context, 'Choose a date and time or select Start now.');
      return;
    }
    if (!immediate && !start!.isAfter(DateTime.now())) {
      notice(
        context,
        'That time has passed. Choose a later time or Start now.',
      );
      return;
    }
    if (mode != 'In person' &&
        presenter.text.trim().isNotEmpty &&
        !RegExp(
          r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
        ).hasMatch(presenter.text.trim())) {
      notice(context, 'Check the presenter email.');
      return;
    }
    if (await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: Text(
                  immediate
                      ? 'Start now for $audience?'
                      : 'Publish to $audience?',
                ),
                content: Text(
                  audience == 'All'
                      ? 'All members can RSVP. Notify all registered devices now?'
                      : 'Only Premium members and presenters can access this event.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Publish'),
                  ),
                ],
              ),
            ) !=
            true ||
        !mounted)
      return;
    final when = immediate ? DateTime.now() : start!;
    if (!immediate && !when.isAfter(DateTime.now())) {
      notice(
        context,
        'That time has passed. Select Start now or a later time.',
      );
      return;
    }
    setState(() => busy = true);
    try {
      await eventCall(context, 'publish', {
        'immediate': immediate,
        'minutes': minutes,
        'id': id,
        'title': title.text.trim(),
        'details': details.text.trim(),
        'venue': mode == 'Virtual' ? '' : venue.text.trim(),
        'mode': mode,
        'audience': audience,
        'kind': kind,
        'starts': when.toUtc().toIso8601String(),
        'ends': when.add(Duration(minutes: minutes)).toUtc().toIso8601String(),
        'presenter': mode == 'In person' ? '' : presenter.text.trim(),
      });
      if (!mounted) return;
      if (widget.fromEditor) {
        notice(context, 'Published to Group events');
        Navigator.pop(context);
      } else {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        notice(
          context,
          e is HubError
              ? e.message
              : 'Could not confirm publication. Retry here to avoid duplicates.',
        );
      }
    }
  }

  Widget choices(
    String label,
    List<String> options,
    String selected,
    ValueChanged<String> change,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label),
      Wrap(
        spacing: 6,
        children: [
          for (final v in options)
            ChoiceChip(
              label: Text(v),
              selected: v == selected,
              onSelected: (_) => setState(() => change(v)),
            ),
        ],
      ),
    ],
  );
  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: const Text('Schedule event')),
    body: AbsorbPointer(
      absorbing: busy,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          TextField(
            controller: title,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Event name'),
          ),
          TextField(
            controller: details,
            maxLength: 1200,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'About this event'),
          ),
          choices('Event type', ['Meetup', 'Conference', 'Live stream'], kind, (
            v,
          ) {
            kind = v;
            if (v == 'Live stream') mode = 'Virtual';
          }),
          choices(
            'Publish to',
            ['Premium', 'All'],
            audience,
            (v) => audience = v,
          ),
          if (kind != 'Live stream')
            choices(
              'Attendance',
              ['Virtual', 'Hybrid', 'In person'],
              mode,
              (v) => mode = v,
            ),
          if (mode != 'Virtual')
            TextField(
              controller: venue,
              maxLength: 240,
              decoration: const InputDecoration(labelText: 'Venue'),
            ),
          if (mode != 'In person')
            TextField(
              controller: presenter,
              maxLength: 254,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Additional presenter email (optional)',
                helperText: 'The member must verify this address.',
              ),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Start now'),
            subtitle: const Text('Use server time when you publish.'),
            value: immediate,
            onChanged: (v) => setState(() => immediate = v),
          ),
          if (!immediate)
            ListTile(
              subtitle: Text('Local time · ${DateTime.now().timeZoneName}'),
              leading: const Icon(Icons.calendar_month),
              title: Text(
                start == null
                    ? 'Choose date and time'
                    : DateFormat.yMMMd().add_jm().format(start!),
              ),
              onTap: () async {
                final now = DateTime.now();
                final suggested = start?.isAfter(now) == true
                    ? start!
                    : now.add(const Duration(minutes: 15));
                final date = await showDatePicker(
                  initialDate: suggested,
                  context: c,
                  firstDate: now,
                  lastDate: now.add(const Duration(days: 730)),
                );
                if (!c.mounted || date == null) return;
                final time = await showTimePicker(
                  context: c,
                  initialTime: TimeOfDay.fromDateTime(suggested),
                );
                if (mounted && time != null)
                  setState(
                    () => start = DateTime(
                      date.year,
                      date.month,
                      date.day,
                      time.hour,
                      time.minute,
                    ),
                  );
              },
            ),
          choices(
            'Duration (minutes)',
            ['30', '60', '90', '120', '180', '240'],
            minutes.toString(),
            (v) => minutes = int.parse(v),
          ),
          FilledButton(
            onPressed: busy ? null : publish,
            child: Text(busy ? 'Publishing…' : 'Review event'),
          ),
        ],
      ),
    ),
  );
}

class EventPeople extends StatefulWidget {
  final Data event;
  const EventPeople(this.event, {super.key});
  @override
  State<EventPeople> createState() => _People();
}

class _People extends State<EventPeople> {
  final query = TextEditingController();
  List<Data> rows = [];
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    read();
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<void> read([Data? member, String? role]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    final id = widget.event['id'];
    try {
      if (member != null) {
        final r = await eventCall(context, 'role', {
          'id': id,
          'member': member['id'],
          'role': role,
        });
        if (!mounted) return;
        notice(
          context,
          r['invited'] == false
              ? 'Role saved. Push invitation unconfirmed.'
              : 'Role updated. Reopen the stream if access changed.',
        );
      }
      final d = await eventCall(context, 'directory', {
        'id': id,
        'q': query.text.trim(),
      });
      if (mounted) setState(() => rows = List<Data>.from(d['items']));
    } catch (_) {
      if (mounted)
        setState(() => error = 'Could not confirm changes. Refresh to check.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: const Text('Manage speakers')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(widget.event['title'], style: Theme.of(c).textTheme.titleLarge),
          const Text(
            'Assign speakers or comment moderators for this event. A verified email is required. Moderators also need a virtual RSVP.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: query,
            onSubmitted: (_) => read(),
            decoration: InputDecoration(
              labelText: 'Search by name or email',
              suffixIcon: IconButton(
                onPressed: busy ? null : () => read(),
                icon: const Icon(Icons.search),
              ),
            ),
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Text(error!)
          else if (rows.isEmpty && !busy)
            const Text('No matching members.'),
          for (final m in rows)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(m['name']),
              subtitle: Text(
                "${m['email']}\n${m['role']} · ${m['rsvp'] ?? 'No RSVP'}",
              ),
              isThreeLine: true,
              trailing: PopupMenuButton<String>(
                enabled: !busy,
                tooltip: 'Change event role',
                onSelected: (r) => read(m, r),
                itemBuilder: (_) => [
                  if (m['role'] != 'speaker')
                    PopupMenuItem(
                      value: 'speaker',
                      child: Text(
                        m['role'] == 'muted'
                            ? 'Allow microphone'
                            : 'Invite as speaker',
                      ),
                    ),
                  if (m['role'] == 'speaker')
                    const PopupMenuItem(
                      value: 'muted',
                      child: Text('Mute microphone'),
                    ),
                  const PopupMenuItem(
                    value: 'moderator',
                    child: Text('Make moderator'),
                  ),
                  const PopupMenuItem(
                    value: 'audience',
                    child: Text('Audience only'),
                  ),
                  const PopupMenuItem(
                    value: 'removed',
                    child: Text('Remove from event'),
                  ),
                ],
              ),
            ),
          if (rows.length == 50)
            const Text('Showing 50 matches. Refine your search.'),
        ],
      ),
    ),
  );
}
