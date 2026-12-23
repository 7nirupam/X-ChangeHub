import 'challenges.dart';
import 'task_help.dart';
import '../../services/studio.dart';
import '../../utils/responsive.dart';
import '../../widgets/responsive_layout.dart';
import 'studio_art.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'coach.dart' show CareerCoach, DailyQuiz;
import '../ticket_thread.dart';
import '../../core/design_system/hub.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/growth.dart';
import '../../services/session_checkout.dart';
import '../batch/browse_batches_screen.dart';
import '../home/explore_screen.dart';
import '../learning_request/browse_requests_screen.dart';
import 'dashboard.dart';
import 'room.dart';

String price(Data item) =>
    '₹${NumberFormat('#,##0.##', 'en_IN').format(item['amount'] / 100)}';
Future<void> buy(BuildContext c, Growth h, Data product) async {
  final plan = product['days'] != null;
  if (!h.demo &&
      plan &&
      (!isPremiumPlan(product) ||
          !SessionCheckout.canCharge(h.data, plan: true))) {
    message(c, 'Premium purchases are closed during the free pilot.');
    return;
  }
  final confirmed = await showModalBottomSheet<bool>(
    context: c,
    showDragHandle: true,
    builder: (d) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading(product['title']),
            Text(
              plan
                  ? 'Prepaid access for ${product["days"]} days. No automatic renewal.'
                  : 'One booking · ${product["details"]}',
            ),
            const SizedBox(height: 14),
            if (plan) ...[
              const Wrap(
                spacing: 8,
                children: [
                  Chip(label: Text('UPI')),
                  Chip(label: Text('Cards')),
                  Chip(label: Text('Net banking')),
                ],
              ),
              const Text('Available methods depend on Razorpay Checkout.'),
            ],
            Text(
              h.demo
                  ? 'Test payment only. No money will be charged.'
                  : plan
                  ? 'Admin test only. No real charge or membership change.'
                  : 'Review the booking before continuing.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: Text(
                '${h.demo ? "Simulate payment" : "Continue"} · ${price(product)}',
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (confirmed != true || !c.mounted) return;
  if (!h.demo) {
    if (!plan) {
      await openStudio(c, 'checkout', product['id']);
      return;
    }
    final result = await SessionCheckout.start(h, product, premiumPaise);
    if (c.mounted) message(c, result);
    return;
  }
  await h.simulate(product['id']);
  if (c.mounted)
    message(c, plan ? 'Test Premium activated' : 'Test booking confirmed');
}

class Learn extends StatelessWidget {
  const Learn(this.h, {super.key});
  final Growth h;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Learning hub'),
      actions: [IconButton(onPressed: h.load, icon: const Icon(Icons.refresh))],
    ),
    body: ListenableBuilder(
      listenable: h,
      builder: (c, _) {
        if (!h.loaded) return const Center(child: CircularProgressIndicator());
        if (h.isWebStudioUnconfigured) {
          return ResponsiveContainer(
            maxWidth: 1120,
            padding: EdgeInsets.zero,
            child: ListView(
              padding: Responsive.pagePadding(c).copyWith(top: 14, bottom: 32),
              children: [
              StudioHero(
                'WEB LEARNING HUB',
                'Learn with XChangeHub',
                'Start live WebRTC or Zoho Meeting skill exchanges, join group batches, or browse peer learning requests.',
                action: 'Find a partner',
                tap: () => peers(c, h),
              ),
              heading('Available on Web'),
              StudioGrid([
                (
                  'Mini Group Activities',
                  Icons.groups_rounded,
                  mint,
                  () => push(
                    c,
                    h.guest
                        ? GuestPeers(h, circles: true)
                        : const BrowseBatchesScreen(),
                  ),
                ),
                (
                  'Learning Board',
                  Icons.forum_rounded,
                  sky,
                  () => push(
                    c,
                    h.guest
                        ? GuestPeers(h)
                        : const BrowseLearningRequestsScreen(),
                  ),
                ),
                if (!h.guest)
                  (
                    'Explore skills',
                    Icons.explore_rounded,
                    peach,
                    () => push(c, const ExploreScreen()),
                  ),
              ]),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xffe6e7f3)),
                ),
                child: const Text(
                  'Career Studio add-ons (AI Coach, workshops, and studio bookings) are disabled on this web build because STUDIO_ORIGIN is not configured. Core Firebase exchanges, WebRTC rooms, and Zoho Meetings remain active.',
                  style: TextStyle(fontSize: 13, height: 1.4),
                ),
              ),
            ],
            ),
          );
        }
        if (h.error != null)
          return Center(
            child: TextButton(
              onPressed: h.load,
              child: Text('${h.error}\nTap to retry'),
            ),
          );
        final profile = h.path?['profile'];
        final booked = h.catalog.where(
          (l) => l['booked'] == true || l['hosting'] == true,
        );
        return RefreshIndicator(
          onRefresh: h.load,
          child: ResponsiveContainer(
            maxWidth: 1120,
            padding: EdgeInsets.zero,
            child: ListView(
              padding: Responsive.pagePadding(c).copyWith(top: 14, bottom: 32),
              children: [
              previewNote(h),
              StudioHero(
                h.premium ? 'CAREER STUDIO' : 'DAILY PRACTICE',
                profile?['goal'] ??
                    (h.premium ? 'Pick your goal' : 'Ready to learn?'),
                h.premium
                    ? (profile == null
                          ? 'Build a path from your first skill to your first interview.'
                          : 'Five missions · ${profile["hours"] ?? "–"} hours a week')
                    : 'Find a partner or try a short challenge.',
                action: h.premium
                    ? (profile == null ? 'Build my roadmap' : 'View roadmap')
                    : 'Find a partner',
                tap: () => h.premium
                    ? push(c, profile == null ? Onboard(h) : CareerCoach(h))
                    : peers(c, h),
              ),
              const SizedBox(height: 12),
              if (h.data['daily'] is Data) ...[
                Wrap(
                  spacing: 8,
                  children: [
                    Chip(
                      avatar: const Icon(
                        Icons.local_fire_department_rounded,
                        color: Colors.deepOrange,
                      ),
                      label: Text('${h.data["daily"]["streak"]} day streak'),
                    ),
                    Chip(
                      avatar: const Icon(
                        Icons.stars_rounded,
                        color: Colors.amber,
                      ),
                      label: Text('${h.data["daily"]["points"]} points'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              if (!h.premium && (h.demo || !h.guest)) ...[
                if (!h.demo)
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.workspace_premium_rounded),
                    title: Text('Premium · ₹299 for 30 days'),
                    subtitle: Text(
                      'Guided missions, AI mentoring and unlimited study time. No auto-renewal.',
                    ),
                  ),
                if (!h.demo &&
                    (!SessionCheckout.canCharge(h.data, plan: true) ||
                        !h.plans.any(isPremiumPlan)))
                  const Text('Purchases are closed during the free pilot.')
                else
                  for (final plan in h.plans.where(isPremiumPlan).take(1))
                    FilledButton(
                      onPressed: () => buy(c, h, plan),
                      child: Text('${plan["title"]} · ${price(plan)}'),
                    ),
              ],
              StudioGrid([
                if (!h.demo && useSupabaseHub)
                  (
                    'Skill challenges',
                    Icons.extension_rounded,
                    mint,
                    () => push(c, Challenges(h)),
                  ),
                if (h.data['daily'] is Data)
                  (
                    'Daily quiz',
                    Icons.bolt_rounded,
                    sun,
                    () => push(c, DailyQuiz(h)),
                  ),
                (
                  'Mentor chat',
                  Icons.forum_rounded,
                  mint,
                  () => push(
                    c,
                    h.premium && profile == null
                        ? Onboard(h)
                        : CareerCoach(h, startChat: true),
                  ),
                ),
                if (h.premium) ...[
                  (
                    'Weekly plan',
                    Icons.calendar_month_rounded,
                    sky,
                    () => push(c, profile == null ? Onboard(h) : Roadmap(h)),
                  ),
                  (
                    'Professional network',
                    Icons.hub_rounded,
                    peach,
                    () => push(c, Community(h)),
                  ),
                  (
                    'Learning resources',
                    Icons.auto_stories_rounded,
                    lilac,
                    () => push(c, Resources(h)),
                  ),
                  (
                    'Priority support',
                    Icons.support_agent_rounded,
                    mint,
                    () => support(c, h),
                  ),
                ],
              ]),
              if (h.premium && h.data['expires'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'Premium until ${DateFormat.yMMMd().format(DateTime.fromMillisecondsSinceEpoch(h.data["expires"]))}',
                  ),
                ),
              if (!h.demo && !h.guest)
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.inbox_outlined),
                      label: const Text('Support requests'),
                      onPressed: () => push(c, SupportInbox(h)),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.receipt_long_outlined),
                      label: const Text('Payment history'),
                      onPressed: () => push(c, SupportInbox(h, payments: true)),
                    ),
                  ],
                ),
              if (booked.isNotEmpty) ...[
                heading('My bookings'),
                for (final l in booked) listing(c, l),
              ],
              if (h.catalog.any(
                (e) => e['kind'] == 'mentor' && !booked.contains(e),
              ))
                heading('Professional mentorship'),

              const SizedBox(height: 10),
              for (final l in h.catalog.where(
                (l) => l['kind'] == 'mentor' && !booked.contains(l),
              ))
                listing(c, l),
              if (h.catalog.any(
                (e) => e['kind'] != 'mentor' && !booked.contains(e),
              ))
                heading('Workshops & training'),

              const SizedBox(height: 10),
              for (final l in h.catalog.where(
                (l) => l['kind'] != 'mentor' && !booked.contains(l),
              ))
                listing(c, l),
              if (h.catalog.isEmpty)
                const Text('No sessions currently scheduled.'),
            ],
          ),
          ),
        );
      },
    ),
  );
  Widget listing(BuildContext c, Data l) {
    final mentor = l['kind'] == 'mentor',
        joined = l['booked'] == true || l['hosting'] == true;
    final dates = (l['dates'] as List).map((d) => DateTime.parse(d).toLocal());
    final online = l['venue'] == '';
    return tile(
      mentor ? Icons.person_outline : Icons.event_outlined,
      l['title'],
      '${l["kind"]} · ${DateFormat.MMMd().add_jm().format(dates.first)}\n${joined ? "Registered" : price(l)} · ${online ? "Online" : l["venue"]}',
      () async {
        final go = await showDialog<bool>(
          context: c,
          builder: (d) => AlertDialog(
            title: Text(l['title']),
            content: SingleChildScrollView(
              child: Text(
                [
                  l['details'],
                  '',
                  ...dates.map((t) => DateFormat.yMMMd().add_jm().format(t)),
                  online ? 'Online study room' : l['venue'],
                  if (!joined) '${l["seats"]} seats left',
                ].join('\n'),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d),
                child: const Text('Close'),
              ),
              if (joined
                  ? online
                  : l['seats'] > 0 && dates.first.isAfter(DateTime.now()))
                FilledButton(
                  onPressed: () => Navigator.pop(d, true),
                  child: Text(joined ? 'Join room' : 'Book · ${price(l)}'),
                ),
            ],
          ),
        );
        if (go == true && c.mounted) {
          if (!joined) {
            await buy(c, h, l);
          } else {
            push(
              c,
              StudyRoom(
                h,
                mentor ? 'mentor' : 'event',
                l['id'],
                host: l['hosting'] == true,
              ),
            );
          }
        }
      },
      color: mentor ? violet : teal,
    );
  }
}

Future<String?> prompt(
  BuildContext c,
  String title,
  String hint, {
  int max = 300,
}) async {
  String value = '';
  return showDialog<String>(
    context: c,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(
        autofocus: true,
        maxLength: max,
        maxLines: 3,
        decoration: InputDecoration(hintText: hint),
        onChanged: (v) => value = v.trim(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (value.isNotEmpty) Navigator.pop(d, value);
          },
          child: const Text('Submit'),
        ),
      ],
    ),
  );
}

Future<void> support(BuildContext c, Growth h) async {
  final text = await prompt(
    c,
    'Priority support',
    'How can we help?',
    max: 1000,
  );
  if (text == null) return;
  try {
    if (h.demo) {
      h.data['support'] = [...?h.data['support'], text];
      await h.save();
    } else {
      await h.request('support', {'message': text});
    }
    if (c.mounted)
      message(
        c,
        h.demo ? 'Test request saved on this phone' : 'Request submitted',
      );
  } catch (e) {
    if (c.mounted) message(c, e.toString());
  }
}

class Onboard extends StatefulWidget {
  const Onboard(this.h, {super.key});
  final Growth h;
  @override
  State<Onboard> createState() => _OnboardState();
}

class _OnboardState extends State<Onboard> {
  final goal = TextEditingController();
  String level = 'beginner';
  int hours = 5;
  List<String> rank = [...modes];
  bool busy = false;
  @override
  void initState() {
    super.initState();
    final p = widget.h.path?['profile'];
    if (p != null) {
      goal.text = p['goal'] ?? '';
      level = p['level'] ?? level;
      hours = (p['hours'] as num?)?.toInt().clamp(1, 60) ?? hours;
      if (p['rank'] is List && (p['rank'] as List).isNotEmpty)
        rank = List<String>.from(p['rank']);
    }
  }

  @override
  void dispose() {
    goal.dispose();
    super.dispose();
  }

  int step = 0;
  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: const Text('Build your journey')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          previewNote(widget.h),
          Row(
            children: [
              for (int i = 0; i < 3; i++)
                Expanded(
                  child: Container(
                    height: 8,
                    margin: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: i <= step ? violet : const Color(0xffdedeea),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          StudioHero(
            'SETUP   0${step + 1} / 03',
            [
              'Where are you headed?',
              'Choose a starting point',
              'Make it your own',
            ][step],
            [
              'Name a role you want to try.',
              'Set a pace you can keep.',
              'Put your favourite way to learn first.',
            ][step],
            tint: [sky, mint, peach][step],
          ),
          const SizedBox(height: 18),
          if (step == 0) ...[
            TextField(
              controller: goal,
              maxLength: 90,
              decoration: const InputDecoration(
                labelText: 'Target role',
                hintText: 'Cloud engineer',
              ),
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final title in [
                  'DevOps engineer',
                  'Product designer',
                  'Data analyst',
                ])
                  ActionChip(
                    label: Text(title),
                    onPressed: () => goal.text = title,
                  ),
              ],
            ),
          ] else if (step == 1) ...[
            for (final e in {
              'beginner': 'I’m starting from scratch',
              'guided': 'I can build with guidance',
              'independent': 'I can build independently',
            }.entries)
              Card(
                child: ListTile(
                  title: Text(e.value),
                  leading: Icon(
                    level == e.key ? Icons.check_circle : Icons.circle_outlined,
                    color: violet,
                  ),
                  onTap: () => setState(() => level = e.key),
                ),
              ),
            heading('$hours hours per week'),
            Slider(
              value: hours.toDouble(),
              min: 1,
              max: 60,
              divisions: 59,
              onChanged: (v) => setState(() => hours = v.round()),
            ),
          ] else ...[
            for (int i = 0; i < 4; i++)
              ListTile(
                leading: CircleAvatar(child: Text('${i + 1}')),
                title: Text(rank[i]),
                trailing: IconButton(
                  tooltip: 'Move up',
                  onPressed: i == 0
                      ? null
                      : () => setState(
                          () => rank.insert(i - 1, rank.removeAt(i)),
                        ),
                  icon: const Icon(Icons.arrow_upward),
                ),
              ),
            if (widget.h.path != null)
              const Text(
                'Changing your goal starts a new journey. Updating the plan replaces any unfinished lesson.',
              ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    if (goal.text.trim().isEmpty) {
                      message(c, 'Enter a target role');
                      return;
                    }
                    if (step < 2) {
                      FocusScope.of(c).unfocus();
                      setState(() => step++);
                      return;
                    }
                    setState(() => busy = true);
                    try {
                      final old = widget.h.path?['profile'];
                      if (old == null ||
                          old['goal'] != goal.text.trim() ||
                          old['level'] != level ||
                          old['hours'] != hours ||
                          old['rank'].toString() != rank.toString()) {
                        await widget.h.createPlan({
                          'goal': goal.text.trim(),
                          'rank': [...rank],
                          'hours': hours,
                          'level': level,
                        }, '');
                      }
                      if (c.mounted)
                        Navigator.pushReplacement(
                          c,
                          MaterialPageRoute(
                            builder: (_) => widget.h.demo
                                ? Roadmap(widget.h)
                                : CareerCoach(widget.h),
                          ),
                        );
                    } catch (e) {
                      if (c.mounted) {
                        setState(() => busy = false);
                        message(c, e.toString());
                      }
                    }
                  },
            child: Text(
              busy
                  ? 'Preparing…'
                  : step < 2
                  ? 'Continue'
                  : 'Open my path',
            ),
          ),
          if (step > 0)
            TextButton(
              onPressed: busy ? null : () => setState(() => step--),
              child: const Text('Back'),
            ),
        ],
      ),
    ),
  );
}

class Roadmap extends StatefulWidget {
  const Roadmap(this.h, {super.key});
  final Growth h;
  @override
  State<Roadmap> createState() => _RoadmapState();
}

class _RoadmapState extends State<Roadmap> {
  int week = 0;
  final done = <String>{};
  late final String key;
  SharedPreferences? prefs;
  @override
  void initState() {
    super.initState();
    key =
        'practice.v1.${sha256.convert(utf8.encode(jsonEncode([widget.h.owner, widget.h.path?['profile']?['goal']])))}';
    SharedPreferences.getInstance().then((db) {
      if (!mounted) return;
      setState(() {
        prefs = db;
        done.addAll(db.getStringList(key) ?? []);
        week = (db.getInt('$key.week') ?? 0).clamp(0, 3);
      });
    });
  }

  @override
  Widget build(BuildContext c) {
    final h = widget.h,
        p = h.path!,
        profile = p['profile'],
        result = p['result'];
    final tasks = result['weeks'][week];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Weekly practice'),
        actions: [
          IconButton(
            tooltip: 'Edit plan',
            onPressed: () => Navigator.pushReplacement(
              c,
              MaterialPageRoute(builder: (_) => Onboard(h)),
            ),
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          StudioHero(
            'WEEK ${week + 1}   /   PRACTICE',
            profile['goal'],
            '${done.length} of 16 activities · On this device',
            tint: mint,
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: done.length / 16,
            minHeight: 10,
            borderRadius: BorderRadius.circular(8),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 6,
            children: [
              for (int i = 0; i < 4; i++)
                ChoiceChip(
                  showCheckmark: false,
                  label: Text('Week ${i + 1}'),
                  selected: i == week,
                  onSelected: prefs == null
                      ? null
                      : (_) {
                          setState(() => week = i);
                          prefs!.setInt('$key.week', i);
                        },
                ),
            ],
          ),
          const SizedBox(height: 12),
          for (final e in const {
            'read': 'Explore',
            'practice': 'Practice',
            'project': 'Build',
            'peer': 'Get feedback',
          }.entries)
            Card(
              color: done.contains('$week.${e.key}')
                  ? mint
                  : Theme.of(c).colorScheme.surfaceContainer,
              child: CheckboxListTile(
                secondary: Icon(
                  const {
                    'read': Icons.explore,
                    'practice': Icons.bolt,
                    'project': Icons.construction,
                    'peer': Icons.people,
                  }[e.key],
                  color: done.contains('$week.${e.key}') ? midnight : null,
                ),
                activeColor: midnight,
                checkColor: Colors.white,
                value: done.contains('$week.${e.key}'),
                title: Text(
                  e.value,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: done.contains('$week.${e.key}') ? midnight : null,
                  ),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tasks[e.key],
                      style: TextStyle(
                        color: done.contains('$week.${e.key}')
                            ? midnight
                            : null,
                      ),
                    ),
                    TaskHelp(h, tasks[e.key]),
                  ],
                ),
                onChanged: prefs == null
                    ? null
                    : (value) {
                        final id = '$week.${e.key}';
                        setState(() {
                          if (value == true) {
                            done.add(id);
                          } else {
                            done.remove(id);
                          }
                        });
                        prefs!.setStringList(key, done.toList());
                      },
              ),
            ),
          FilledButton.icon(
            icon: const Icon(Icons.route),
            onPressed: () => push(c, CareerCoach(h)),
            label: const Text('Continue my missions'),
          ),
          TextButton(
            onPressed: () => peers(c, h),
            child: const Text('Find a practice partner'),
          ),
          TextButton(
            onPressed: () => push(c, Resources(h)),
            child: const Text('Learning resources'),
          ),
          TextButton(
            onPressed: () async {
              final id = '$key.note.$week';
              final controller = TextEditingController(
                text: prefs?.getString(id),
              );
              final note = await showDialog<String>(
                context: c,
                builder: (d) => AlertDialog(
                  title: const Text('Weekly check-in'),
                  content: TextField(
                    controller: controller,
                    maxLength: 500,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      hintText: 'What worked? What needs practice?',
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(d),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(d, controller.text),
                      child: const Text('Save on device'),
                    ),
                  ],
                ),
              );
              if (note != null) await prefs?.setString(id, note);
            },
            child: const Text('Weekly check-in'),
          ),
        ],
      ),
    );
  }
}

class Resources extends StatelessWidget {
  const Resources(this.h, {super.key});
  final Growth h;
  @override
  Widget build(BuildContext c) {
    final goal = h.path?['profile']['goal'] ?? 'your target role';
    final links = {
      'Cloud & DevOps': 'https://skillbuilder.aws/',
      'Web development':
          'https://developer.mozilla.org/en-US/docs/Learn_web_development',
      'Design': 'https://www.figma.com/resource-library/',
      'Computer science': 'https://cs50.harvard.edu/x/',
      'Data & Python': 'https://www.kaggle.com/learn',
    };
    final sorted = links.entries.toList();
    final match =
        RegExp('cloud|devops|aws', caseSensitive: false).hasMatch(goal)
        ? 0
        : RegExp('web|front', caseSensitive: false).hasMatch(goal)
        ? 1
        : RegExp('design|ux', caseSensitive: false).hasMatch(goal)
        ? 2
        : RegExp('data|python', caseSensitive: false).hasMatch(goal)
        ? 4
        : 3;
    sorted.insert(0, sorted.removeAt(match));
    return Scaffold(
      appBar: AppBar(title: const Text('Learning resources')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          heading('Prepare for $goal'),
          const Text(
            'Compare three job descriptions. List the requirements they share, choose a gap and build one example that demonstrates it.',
          ),
          heading('Suggested reading'),
          for (final e in sorted)
            tile(Icons.open_in_new, e.key, Uri.parse(e.value).host, () async {
              if (!await launchUrl(Uri.parse(e.value)) && c.mounted)
                message(c, 'Browser unavailable');
            }),
        ],
      ),
    );
  }
}

class SupportInbox extends StatefulWidget {
  const SupportInbox(this.h, {super.key, this.payments = false});
  final bool payments;
  final Growth h;
  @override
  State<SupportInbox> createState() => _Inbox();
}

class _Inbox extends State<SupportInbox> {
  int offset = 0;
  late final owner = widget.h.owner;
  late Future<dynamic> records = fetch();
  Future<dynamic> fetch() => widget.payments
      ? widget.h.request('purchases')
      : widget.h.request('mySupport', {'offset': offset});
  void load(int next) => setState(() {
    offset = next;
    records = fetch();
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.payments ? 'Payment history' : 'Support requests'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: () => load(0),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<dynamic>(
      future: records,
      builder: (c, s) {
        if (s.connectionState != ConnectionState.done)
          return const Center(child: CircularProgressIndicator());
        if (s.hasError || widget.h.owner != owner)
          return Center(
            child: TextButton(
              onPressed: () => load(0),
              child: const Text('Retry loading history'),
            ),
          );
        final rows = List<Data>.from(s.data);
        if (widget.payments) {
          if (rows.isEmpty) return const Center(child: Text('No payments yet'));
          return ListView.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) {
              final p = rows[i];
              return Card(
                child: ListTile(
                  title: Text('${p["title"]} · ${price(p)}'),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${p["state"]} · ${DateFormat.yMMMd().format(DateTime.fromMillisecondsSinceEpoch(p["created"]))}',
                      ),
                      if (p['sandbox'] == true) const Text('Test payment'),
                      if (['review', 'pending', 'waiting'].contains(p['state']))
                        const Text(
                          'Do not pay again. Contact support with this reference.',
                        ),
                      SelectableText(p['id']),
                    ],
                  ),
                ),
              );
            },
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (offset > 0)
              TextButton(
                onPressed: () => load(offset - 25),
                child: const Text('Newer requests'),
              ),
            if (rows.isEmpty) const Text('No requests yet'),
            for (final row in rows.take(25))
              Card(
                child: ListTile(
                  title: Text(
                    row['message'],
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Request #${row["reference"]}'),
                      Text(
                        '${row["status"] ?? "Open"} · ${DateFormat.yMMMd().format(DateTime.fromMillisecondsSinceEpoch(row["created"]))}',
                      ),
                    ],
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    if (row['id'] == null) {
                      message(
                        c,
                        'Update the learning service to view conversations.',
                      );
                      return;
                    }
                    await Navigator.push(
                      c,
                      MaterialPageRoute(builder: (_) => _Ticket(widget.h, row)),
                    );
                    if (mounted) load(offset);
                  },
                ),
              ),
            if (rows.length > 25)
              TextButton(
                onPressed: () => load(offset + 25),
                child: const Text('Older requests'),
              ),
          ],
        );
      },
    ),
  );
}

class _Ticket extends StatefulWidget {
  const _Ticket(this.h, this.row);
  final Growth h;
  final Data row;
  @override
  State<_Ticket> createState() => _TicketState();
}

class _TicketState extends State<_Ticket> {
  bool busy = false;
  final draft = TextEditingController();
  @override
  void dispose() {
    draft.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (busy || draft.text.trim().isEmpty) return;
    setState(() => busy = true);
    try {
      await widget.h.request('followUp', {
        'id': widget.row['id'],
        'revision': widget.row['revision'],
        'message': draft.text.trim(),
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        message(
          context,
          e is HubError ? e.message : 'Check the conversation before retrying.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Request #${widget.row["reference"]}')),
    body: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        SelectableText(widget.row['message']),
        TicketThread(
          fetch: (offset) => widget.h.request('thread', {
            'id': widget.row['id'],
            'offset': offset,
          }),
        ),
        if (widget.h.premium) ...[
          TextField(
            controller: draft,
            maxLength: 1200,
            minLines: 2,
            maxLines: 6,
            enabled: !busy,
            decoration: const InputDecoration(labelText: 'Follow up'),
          ),
          FilledButton(
            onPressed: busy ? null : send,
            child: Text(
              widget.row['status'] == 'Resolved'
                  ? 'Reopen and send'
                  : 'Send follow-up',
            ),
          ),
        ],
      ],
    ),
  );
}

class Community extends StatefulWidget {
  const Community(this.h, {super.key, this.parent, this.topic = 'Careers'});
  final Growth h;
  final Data? parent;
  final String topic;
  @override
  State<Community> createState() => _CommunityState();
}

class _CommunityState extends State<Community> {
  late String topic = widget.topic;
  int offset = 0;
  bool sending = false;
  String? draft;
  late Future<List<Data>> posts = read();
  Future<List<Data>> read([String? text]) =>
      widget.h.posts(topic, text, widget.parent?['id'], offset);
  void load(int next, [String? name]) => setState(() {
    if (name != null) {
      topic = name;
      draft = null;
    }
    offset = next;
    posts = read();
  });
  Future<void> compose() async {
    final text =
        draft ??
        await prompt(
          context,
          topic,
          widget.parent == null ? 'Share a question or idea' : 'Write a reply',
          max: 500,
        );
    if (text == null || !mounted || sending) return;
    setState(() => sending = true);
    try {
      offset = 0;
      final updated = await read(text);
      if (mounted)
        setState(() {
          posts = Future.value(updated);
          draft = null;
        });
    } catch (e) {
      if (mounted) {
        draft = text;
        message(
          context,
          e is HubError
              ? e.message
              : 'Refresh to check whether your post was sent.',
        );
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.parent == null ? 'Professional network' : 'Discussion',
      ),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: sending ? null : () => load(0),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: HubBody(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          previewNote(widget.h),
          if (widget.parent == null)
            Wrap(
              spacing: 6,
              children: [
                for (final name in ['Careers', 'Projects', 'Mentor Q&A'])
                  ChoiceChip(
                    label: Text(name),
                    selected: name == topic,
                    onSelected: sending ? null : (_) => load(0, name),
                  ),
              ],
            )
          else
            Panel(child: SelectableText(widget.parent!['body'])),
          if (draft != null) ...[
            SelectableText(draft!),
            TextButton(
              onPressed: sending ? null : () => setState(() => draft = null),
              child: const Text('Discard draft'),
            ),
          ],
          FilledButton.icon(
            icon: const Icon(Icons.add),
            onPressed: sending ? null : compose,
            label: Text(
              sending
                  ? 'Sending…'
                  : draft != null
                  ? 'Retry sending'
                  : widget.parent == null
                  ? 'Start a discussion'
                  : 'Reply',
            ),
          ),
          FutureBuilder<List<Data>>(
            future: posts,
            builder: (c, s) {
              if (s.connectionState != ConnectionState.done)
                return const LinearProgressIndicator();
              if (s.hasError)
                return TextButton(
                  onPressed: () => load(0),
                  child: const Text('Could not load discussions. Retry'),
                );
              final feed = s.data!;
              final paged = useSupabaseHub && !widget.h.demo;
              return Column(
                children: [
                  if (offset > 0)
                    TextButton(
                      onPressed: sending ? null : () => load(offset - 25),
                      child: const Text('Newer posts'),
                    ),
                  if (feed.isEmpty)
                    Text(
                      widget.parent == null
                          ? 'Be first to share a question.'
                          : 'No replies yet',
                    ),
                  for (final p in feed.take(paged ? 25 : feed.length))
                    Card(
                      child: ListTile(
                        title: Text(p['mine'] == 1 ? 'You' : 'Member'),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p['body']),
                            if (p['created'] != null)
                              Text(
                                DateFormat.yMMMd().add_jm().format(
                                  DateTime.parse(p['created']).toLocal(),
                                ),
                              ),
                            if (widget.parent == null && p['id'] != null)
                              TextButton(
                                onPressed: () async {
                                  await Navigator.push(
                                    c,
                                    MaterialPageRoute(
                                      builder: (_) => Community(
                                        widget.h,
                                        parent: p,
                                        topic: topic,
                                      ),
                                    ),
                                  );
                                  if (mounted) load(offset);
                                },
                                child: Text('Replies (${p["replies"]})'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (paged && feed.length > 25)
                    TextButton(
                      onPressed: sending ? null : () => load(offset + 25),
                      child: const Text('Older posts'),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}
