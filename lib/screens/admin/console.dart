import '../../core/design_system/scenes.dart';
import 'members.dart';
import '../growth/events.dart';
import 'announcements.dart';
import 'operations.dart';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../../services/growth.dart';
import '../home/home_screen.dart';

Future<Data> staffCall(String action, [Data input = const {}]) async {
  final auth = FirebaseAuth.instance;
  final user = auth.currentUser;
  if (user == null) throw StateError('Signed out');
  final token = await user.getIdToken();
  final response = await http
      .post(
        learningEndpoint.replace(path: '/functions/v1/staff'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({...input, 'action': action}),
      )
      .timeout(const Duration(seconds: 15));
  if (auth.currentUser?.uid != user.uid || response.statusCode != 200)
    throw StateError('Access unavailable');
  return jsonDecode(response.body);
}

Future<void> logout(BuildContext c) async {
  await FirebaseAuth.instance.signOut();
  if (c.mounted)
    Navigator.of(c).pushNamedAndRemoveUntil('/login', (_) => false);
}

class AccountGate extends StatefulWidget {
  const AccountGate({super.key});
  @override
  State<AccountGate> createState() => _Gate();
}

class _Gate extends State<AccountGate> {
  String? access;
  String note = '';
  bool busy = false;
  @override
  void initState() {
    super.initState();
    check();
  }

  Future<void> check({bool refresh = false}) async {
    try {
      if (refresh) {
        final u = FirebaseAuth.instance.currentUser!;
        await u.reload();
        await FirebaseAuth.instance.currentUser!.getIdToken(true);
      }
      final result = await staffCall('access');
      if (mounted)
        setState(() {
          access = result['access'];
          if (invitation != null && ['admin', 'member'].contains(access)) {
            final id = invitation;
            invitation = null;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) events(context, id: id);
            });
          }
          if (refresh && access == 'verify')
            note =
                'Verification is still pending. Open the link in your inbox first.';
        });
    } catch (_) {
      if (mounted) setState(() => access = 'offline');
    }
  }

  @override
  Widget build(BuildContext c) {
    if (access == 'admin') return const StaffConsole();
    if (access == 'member') return const HomeScreen();
    if (access == null)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final verify = access == 'verify';
    return Scaffold(
      appBar: AppBar(
        title: const Text('XchangeHub'),
        actions: [
          IconButton(
            onPressed: () => logout(c),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                verify
                    ? Icons.mark_email_unread_outlined
                    : Icons.cloud_off_outlined,
                size: 52,
              ),
              const SizedBox(height: 20),
              Text(
                verify
                    ? 'Verify your admin email'
                    : 'Unable to check your account',
                style: Theme.of(c).textTheme.titleLarge,
              ),
              if (verify) ...[
                const SizedBox(height: 12),
                Text(
                  'Open the verification link sent to ${FirebaseAuth.instance.currentUser?.email}, then return here.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          setState(() => busy = true);
                          try {
                            await FirebaseAuth.instance.currentUser!
                                .sendEmailVerification();
                            note = 'Check your inbox and spam folder.';
                          } catch (_) {
                            note =
                                'Could not send the link. Wait a minute and retry.';
                          }
                          if (mounted) setState(() => busy = false);
                        },
                  child: const Text('Send verification email'),
                ),
              ],
              if (note.isNotEmpty) Text(note),
              OutlinedButton(
                onPressed: () => check(refresh: true),
                child: Text(verify ? 'I verified my email' : 'Retry'),
              ),
              TextButton(
                onPressed: () => setState(() => access = 'member'),
                child: const Text('Continue as learner'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String dateLabel(dynamic value) => value == null
    ? ''
    : DateFormat('d MMM yyyy, h:mm a').format(DateTime.parse(value).toLocal());

class StaffConsole extends StatefulWidget {
  final Future<Data> Function(String, [Data]) request;
  const StaffConsole({super.key, this.request = staffCall});
  @override
  State<StaffConsole> createState() => _Console();
}

class _Console extends State<StaffConsole> {
  Data? data;
  int index = 0;
  bool premiumOnly = false;
  int directoryVersion = 0;
  bool busy = false;
  String query = '';
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load([String? action, Data args = const {}]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    bool saved = false;
    try {
      if (action != null) {
        await widget.request(action, args);
        saved = true;
      }
      final result = await widget.request('dashboard');
      if (mounted) setState(() => data = result);
    } catch (_) {
      if (mounted)
        setState(() {
          data = null;
          error = saved
              ? 'Saved. Refresh to load the latest data.'
              : 'Could not confirm the operation. Refresh and check your access.';
        });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> userDialog(Data u) async {
    final choice = await showDialog<int>(
      context: context,
      builder: (d) => SimpleDialog(
        title: Text(u['email']),
        children: [
          if (u['premium'])
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Premium until ${dateLabel(u['expires'])}'),
            ),
          for (final days in [7, 30, 90])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(d, days),
              child: Text(
                '${u['premium'] ? 'Extend' : 'Grant'} Premium · $days days',
              ),
            ),
          if (u['premium'])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(d, 0),
              child: const Text(
                'End Premium now',
                style: TextStyle(color: Colors.red),
              ),
            ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Confirm membership change'),
        content: Text(
          '${u["email"]}\n${choice == 0 ? "End access immediately" : "Add $choice days of Premium"}? No payment or refund will be issued.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (yes == true && mounted)
      await load(choice == 0 ? 'revoke' : 'grant', {
        'id': u['id'],
        'days': choice,
      });
  }

  Future<void> edit(Data item, {bool ticket = false}) async {
    final result = await Navigator.of(
      context,
    ).push<Data>(MaterialPageRoute(builder: (_) => StaffEditor(item, ticket)));
    if (result != null && mounted)
      await load(ticket ? 'reply' : 'save', result);
  }

  @override
  Widget build(BuildContext c) {
    final users = List<Data>.from(data?['users'] ?? []);
    final tickets = List<Data>.from(data?['tickets'] ?? []);
    final materials = List<Data>.from(data?['materials'] ?? []);
    final activity = List<Data>.from(data?['activity'] ?? []);
    final titles = ['Support', 'Members', 'Content', 'Activity'];
    final rows = [tickets, users, materials, activity][index]
        .where((r) => r.values.join(' ').toLowerCase().contains(query))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin panel'),
        actions: [
          IconButton(
            tooltip: 'Operations',
            onPressed: () => Navigator.push(
              c,
              MaterialPageRoute(builder: (_) => Operations(widget.request)),
            ),
            icon: const Icon(Icons.monitor_heart_outlined),
          ),
          IconButton(
            tooltip: 'Push notifications',
            onPressed: () => Navigator.push(
              c,
              MaterialPageRoute(builder: (_) => const Announcements()),
            ),
            icon: const Icon(Icons.notifications_outlined),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: busy ? null : () => load(),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => logout(c),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() {
          index = i;
          premiumOnly = false;
          query = '';
        }),
        destinations: [
          for (int i = 0; i < 4; i++)
            NavigationDestination(
              icon: Icon(
                [
                  Icons.support_agent,
                  Icons.people_outline,
                  Icons.library_books_outlined,
                  Icons.history,
                ][i],
              ),
              label: titles[i],
            ),
        ],
      ),
      floatingActionButton: index == 2 && data != null && !busy
          ? FloatingActionButton.extended(
              onPressed: () => edit({}),
              icon: const Icon(Icons.add),
              label: const Text('New content'),
            )
          : null,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: Column(
            children: [
              if (index == 2)
                ListTile(
                  leading: const Icon(Icons.live_tv_rounded),
                  title: const Text('Group events'),
                  subtitle: const Text(
                    'Schedule a meetup, conference or live stream',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => events(c, admin: true),
                ),
              if (busy) const LinearProgressIndicator(),
              if (error != null)
                Padding(padding: const EdgeInsets.all(18), child: Text(error!)),
              if (data != null) ...[
                if (MediaQuery.viewInsetsOf(context).bottom == 0 &&
                    MediaQuery.sizeOf(context).height > 490)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final item in [
                          (
                            'Members',
                            data!['members'] ?? users.length,
                            sky,
                            Icons.people_alt_rounded,
                          ),
                          (
                            'Premium',
                            data!['active'] ??
                                users.where((u) => u['premium'] == true).length,
                            sun,
                            Icons.workspace_premium,
                          ),
                          (
                            'Open tickets',
                            data!['open'] ??
                                tickets
                                    .where((t) => t['status'] == 'Open')
                                    .length,
                            mint,
                            Icons.forum_rounded,
                          ),
                        ])
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
                              child: Material(
                                color: item.$3,
                                borderRadius: BorderRadius.circular(18),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: () => setState(() {
                                    index = item.$1 == 'Open tickets' ? 0 : 1;
                                    premiumOnly = item.$1 == 'Premium';
                                    directoryVersion++;
                                    query = '';
                                  }),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 12,
                                    ),
                                    child: Column(
                                      children: [
                                        Icon(
                                          item.$4,
                                          color: midnight,
                                          size: 21,
                                        ),
                                        Text(
                                          '${item.$2}',
                                          style: const TextStyle(
                                            color: midnight,
                                            fontSize: 23,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        Text(
                                          item.$1,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: midnight,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                if (index == 1)
                  Expanded(
                    child: MemberDirectory(
                      key: ValueKey((directoryVersion, identityHashCode(data))),
                      initialPremium: premiumOnly,
                      request: widget.request,
                      open: busy ? null : userDialog,
                      format: dateLabel,
                    ),
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      key: ValueKey(index),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: 'Search ${titles[index].toLowerCase()}',
                      ),
                      onChanged: (v) =>
                          setState(() => query = v.toLowerCase().trim()),
                    ),
                  ),
                  Expanded(
                    child: rows.isEmpty
                        ? Center(
                            child: Text(
                              query.isEmpty
                                  ? 'No ${titles[index].toLowerCase()} yet'
                                  : 'No matches',
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
                            itemCount: rows.length,
                            itemBuilder: (_, i) {
                              final r = rows[i];
                              final title = switch (index) {
                                0 => r['name'],
                                1 => r['name'],
                                2 => r['title'],
                                _ => r['action'],
                              };
                              final subtitle = switch (index) {
                                0 =>
                                  '${r["status"]} · ${r["email"]}\n${r["message"]}',
                                1 =>
                                  '${r["email"]}\n${r["premium"] ? "Premium until ${dateLabel(r["expires"])}" : "Free"}',
                                2 =>
                                  '${r["kind"]} · ${r["published"] ? "Published" : "Draft"}',
                                _ =>
                                  '${dateLabel(r["created_at"])}\n${r["target"]}',
                              };
                              return Card(
                                child: ListTile(
                                  title: Text(title),
                                  subtitle: Text(
                                    subtitle,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: index == 3
                                      ? null
                                      : const Icon(Icons.chevron_right),
                                  onTap: busy || index == 3
                                      ? null
                                      : () => index == 1
                                            ? userDialog(r)
                                            : edit(r, ticket: index == 0),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class StaffEditor extends StatefulWidget {
  final Data item;
  final bool ticket;
  const StaffEditor(this.item, this.ticket, {super.key});
  @override
  State<StaffEditor> createState() => _Editor();
}

class _Editor extends State<StaffEditor> {
  final form = GlobalKey<FormState>();
  late final Data row = {...widget.item};
  late bool toggle = widget.ticket
      ? row['status'] == 'Resolved'
      : row['published'] == true;
  final kinds = [
    'Resource',
    'Career path',
    'Workshop',
    'Meetup',
    'Conference',
    'Live stream',
    'Mentorship',
    'Training',
    'Announcement',
  ];
  Widget field(String key, String label, int max, {int lines = 1}) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: TextFormField(
      initialValue: row[key],
      maxLength: max,
      minLines: lines,
      maxLines: lines == 1 ? 1 : null,
      decoration: InputDecoration(labelText: label),
      validator: (text) {
        final v = text?.trim() ?? '';
        if (key == 'url') {
          if (v.isEmpty) return null;
          final uri = Uri.tryParse(v);
          return uri != null &&
                  uri.scheme == 'https' &&
                  uri.host.isNotEmpty &&
                  uri.userInfo.isEmpty
              ? null
              : 'Use a valid HTTPS link';
        }
        return v.isEmpty ? 'Required' : null;
      },
      onSaved: (v) => row[key] = v?.trim(),
    ),
  );
  @override
  Widget build(BuildContext c) {
    final ticket = widget.ticket;
    if (!ticket &&
        row['id'] == null &&
        ['Meetup', 'Conference', 'Live stream'].contains(row['kind'])) {
      return ScheduleEvent(initialKind: row['kind'], fromEditor: true);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(ticket ? 'Reply to ticket' : 'Premium content'),
      ),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (ticket) ...[
              Text(row['email'], style: Theme.of(c).textTheme.titleMedium),
              const SizedBox(height: 10),
              SelectableText(row['message']),
              field('reply', 'Response visible to member', 3000, lines: 5),
            ] else ...[
              DropdownButtonFormField<String>(
                initialValue: row['kind'] ?? kinds.first,
                items: kinds
                    .where(
                      (k) =>
                          row['id'] == null ||
                          k == row['kind'] ||
                          !['Meetup', 'Conference', 'Live stream'].contains(k),
                    )
                    .map((k) => DropdownMenuItem(value: k, child: Text(k)))
                    .toList(),
                onChanged: (k) => setState(() => row['kind'] = k),
                onSaved: (k) => row['kind'] = k,
                decoration: const InputDecoration(labelText: 'Category'),
              ),
              field('title', 'Title', 120),
              field('details', 'Details and instructions', 4000, lines: 5),
              field('url', 'HTTPS link (optional)', 2048),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule),
                title: Text(
                  row['starts_at'] == null
                      ? 'Add date and time'
                      : dateLabel(row['starts_at']),
                ),
                trailing: row['starts_at'] == null
                    ? null
                    : IconButton(
                        onPressed: () =>
                            setState(() => row['starts_at'] = null),
                        icon: const Icon(Icons.clear),
                      ),
                onTap: () async {
                  final date = await showDatePicker(
                    context: c,
                    firstDate: DateTime.now().subtract(const Duration(days: 1)),
                    lastDate: DateTime.now().add(const Duration(days: 1825)),
                  );
                  if (date == null || !c.mounted) return;
                  final time = await showTimePicker(
                    context: c,
                    initialTime: TimeOfDay.now(),
                  );
                  if (time != null && mounted)
                    setState(
                      () => row['starts_at'] = DateTime(
                        date.year,
                        date.month,
                        date.day,
                        time.hour,
                        time.minute,
                      ).toUtc().toIso8601String(),
                    );
                },
              ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                ticket ? 'Mark resolved' : 'Publish to Premium members',
              ),
              value: toggle,
              onChanged: (v) => setState(() => toggle = v),
            ),
            FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                form.currentState!.save();
                Navigator.pop(c, <String, dynamic>{
                  if (row['id'] != null) 'id': row['id'],
                  if (ticket) ...{
                    'reply': row['reply'],
                    'status': toggle ? 'Resolved' : 'Open',
                  } else ...{
                    for (final k in [
                      'kind',
                      'title',
                      'details',
                      'url',
                      'starts_at',
                    ])
                      k: row[k],
                    'published': toggle,
                  },
                });
              },
              child: Text(
                ticket
                    ? 'Save response'
                    : toggle
                    ? 'Publish'
                    : 'Save draft',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
