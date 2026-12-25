import '../../core/design_system/scenes.dart';
import '../../utils/responsive.dart';
import '../../widgets/responsive_layout.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/growth.dart';
import '../../widgets/notification_icon.dart';
import '../exchange/find_matches_screen.dart';
import '../batch/browse_batches_screen.dart';
import '../learning_request/browse_requests_screen.dart';
import '../portfolio/leaderboard_screen.dart';
import '../home/explore_screen.dart';
import 'room.dart';

const violet = Color(0xff5346ca),
    teal = Color(0xff00786f),
    ink = Color(0xff191d3a);
void push(BuildContext context, Widget screen) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
void message(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));
Widget heading(String text) => Padding(
  padding: const EdgeInsets.only(top: 21, bottom: 10),
  child: Text(
    text,
    style: const TextStyle(
      fontSize: 19,
      fontWeight: FontWeight.w800,
      color: ink,
    ),
  ),
);
Widget tile(
  IconData icon,
  String title,
  String detail,
  VoidCallback tap, {
  Color color = violet,
}) => Container(
  margin: const EdgeInsets.only(bottom: 9),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: const Color(0xffe6e7f3)),
  ),
  child: Material(
    type: MaterialType.transparency,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: .1),
        child: Icon(icon, color: color),
      ),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
      subtitle: Text(detail, style: const TextStyle(fontSize: 13)),
      trailing: const Icon(Icons.chevron_right, size: 19),
      onTap: tap,
    ),
  ),
);
Widget banner(
  String label,
  String title,
  String body,
  String cta,
  VoidCallback tap, {
  IconData icon = Icons.auto_awesome,
}) => Container(
  width: double.infinity,
  clipBehavior: Clip.antiAlias,
  decoration: BoxDecoration(
    gradient: const LinearGradient(
      colors: [Color(0xff262055), Color(0xff5144c4)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    borderRadius: BorderRadius.circular(24),
  ),
  child: Stack(
    children: [
      Positioned(
        top: -42,
        right: -38,
        child: Icon(
          icon,
          size: 194,
          color: Colors.white.withValues(alpha: .08),
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(21),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Color(0xff9af4d6),
                letterSpacing: 1.3,
                fontWeight: FontWeight.w800,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 25,
                height: 1.13,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              style: const TextStyle(
                color: Color(0xffe4e3ff),
                height: 1.35,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 15),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xffb7f6dc),
                foregroundColor: ink,
              ),
              onPressed: tap,
              label: Text(cta),
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              iconAlignment: IconAlignment.end,
            ),
          ],
        ),
      ),
    ],
  ),
);
Widget previewNote(Growth h) => h.demo
    ? const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Text(
          'TEST MODE   ·   Local learning data & simulated payments',
          style: TextStyle(
            color: teal,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      )
    : const SizedBox.shrink();
void peers(BuildContext c, Growth h) =>
    push(c, h.guest ? GuestPeers(h) : const FindMatchesScreen());

class Dashboard extends StatelessWidget {
  const Dashboard(this.h, this.select, {super.key});
  final Growth h;
  final ValueChanged<int> select;
  @override
  Widget build(BuildContext context) {
    final user = h.guest ? null : context.watch<AuthProvider>().currentUser;
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.swap_horizontal_circle_rounded, color: violet, size: 32),
            SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('X-ChangeHub'),
              ),
            ),
          ],
        ),
        actions: [if (!h.guest) const NotificationIcon()],
      ),
      body: ListenableBuilder(
        listenable: h,
        builder: (c, _) => RefreshIndicator(
          onRefresh: h.load,
          child: ResponsiveContainer(
            maxWidth: 1120,
            padding: EdgeInsets.zero,
            child: ListView(
              padding: Responsive.pagePadding(c).copyWith(top: 14, bottom: 28),
              children: [
              previewNote(h),
              StudioHero(
                h.premium ? 'PREMIUM MEMBER' : 'SKILL EXCHANGE',
                'Hi, ${user?.username.isNotEmpty == true ? user!.username : "learner"}!',
                'Teach a skill. Find your next study partner.',
                action: 'Discover Peers',
                tap: () => peers(c, h),
              ),
              const SizedBox(height: 14),
              Material(
                color: midnight,
                borderRadius: BorderRadius.circular(22),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 5,
                  ),
                  leading: const CircleAvatar(
                    backgroundColor: mint,
                    foregroundColor: midnight,
                    child: Icon(Icons.videocam_rounded),
                  ),
                  title: const Text(
                    'Study Rooms',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: h.isWebStudioUnconfigured
                      ? null
                      : Text(
                          h.premium
                              ? 'Unlimited study time · HD'
                              : h.error != null
                              ? 'Time unavailable · tap to retry'
                              : !h.loaded
                              ? 'Checking allowance…'
                              : '${clockTime(h.remaining)} left today · resets at midnight IST',
                          style: const TextStyle(color: Colors.white70),
                        ),
                  trailing: const Icon(
                    Icons.arrow_forward_rounded,
                    color: Colors.white,
                  ),
                  onTap: () {
                    if (h.isWebStudioUnconfigured) {
                      select(1);
                      return;
                    }
                    if (h.error != null) {
                      h.load();
                      return;
                    }
                    if (h.guest) {
                      push(c, StudyRoom(h, 'exchange', 'practice'));
                    } else {
                      select(1);
                    }
                  },
                ),
              ),
              heading('Learn together'),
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
                if (!h.guest) ...[
                  (
                    'Leaderboard',
                    Icons.emoji_events_rounded,
                    sun,
                    () => push(c, const LeaderboardScreen()),
                  ),
                  (
                    'Explore skills',
                    Icons.explore_rounded,
                    peach,
                    () => push(c, const ExploreScreen()),
                  ),
                ],
              ]),
              const SizedBox(height: 14),
              FeaturePanel(
                Scene.awards,
                h.isWebStudioUnconfigured
                    ? 'Learning hub'
                    : h.premium
                    ? 'My learning plan'
                    : 'Career studio',
                h.isWebStudioUnconfigured
                    ? 'Peers, group batches & skill exchanges'
                    : 'Practice, mentoring and workshops',
                label: 'Open Learning hub',
                onTap: () => select(2),
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

class GuestPeers extends StatelessWidget {
  const GuestPeers(this.h, {super.key, this.circles = false});
  final Growth h;
  final bool circles;
  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(
      title: Text(circles ? 'Mini Group Activities' : 'Discover Peers'),
    ),
    body: ListenableBuilder(
      listenable: h,
      builder: (c, _) => ListView(
        padding: const EdgeInsets.all(18),
        children: [
          previewNote(h),
          Text(circles ? 'Study circles' : 'Test exchanges · tap to connect'),
          const SizedBox(height: 14),
          for (final entry
              in (circles
                      ? {
                          'Cloud study circle':
                              'Deploy a portfolio · 4 members',
                          'English conversation':
                              'Interview practice · 3 members',
                        }
                      : {
                          'Mira Shah': 'Offers design · Wants Python',
                          'Aarav Patil': 'Offers cloud · Wants English',
                        })
                  .entries)
            tile(
              circles ? Icons.groups : Icons.person_outline,
              entry.key,
              h.data[entry.key] == true
                  ? 'Joined · open study room'
                  : entry.value,
              () async {
                if (h.data[entry.key] == true) {
                  push(
                    c,
                    StudyRoom(h, circles ? 'batch' : 'exchange', entry.key),
                  );
                  return;
                }
                final accept = await showDialog<bool>(
                  context: c,
                  builder: (d) => AlertDialog(
                    title: Text(entry.key),
                    content: Text(
                      '${entry.value}\n\nThis test simulates acceptance on this device.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(d, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(d, true),
                        child: Text(circles ? 'Join circle' : 'Start exchange'),
                      ),
                    ],
                  ),
                );
                if (accept == true) {
                  h.data[entry.key] = true;
                  await h.save();
                }
              },
            ),
        ],
      ),
    ),
  );
}

class GuestMarket extends StatelessWidget {
  const GuestMarket(this.h, {super.key});
  final Growth h;
  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: const Text('Marketplace')),
    body: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        previewNote(h),
        const FeaturePanel(
          Scene.market,
          'Find your next project',
          'Sign in to post work or apply for a project.',
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Back to sign in'),
        ),
      ],
    ),
  );
}

class GuestAccount extends StatelessWidget {
  const GuestAccount(this.h, {super.key});
  final Growth h;
  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: const Text('Test profile')),
    body: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        previewNote(h),
        tile(
          Icons.refresh,
          'Reset test profile',
          'Clear local progress and return to Free',
          () async {
            if (await showDialog<bool>(
                  context: c,
                  builder: (d) => AlertDialog(
                    title: const Text('Clear test data?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(d, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(d, true),
                        child: const Text('Reset'),
                      ),
                    ],
                  ),
                ) ==
                true) {
              h.data = {};
              await h.save();
              await h.load();
              if (c.mounted) message(c, 'Test profile reset');
            }
          },
        ),
        tile(
          Icons.login,
          'Sign in',
          'Return to X-ChangeHub',
          () => Navigator.pop(c),
        ),
      ],
    ),
  );
}
