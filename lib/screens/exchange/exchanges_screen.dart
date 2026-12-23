import 'find_matches_screen.dart';
import '../growth/events.dart';
import '../../core/design_system/scenes.dart';
import '../../utils/responsive.dart';
import '../../widgets/responsive_layout.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/theme.dart';
import '../../models/skill_exchange_model.dart';
import '../../services/skill_exchange_service.dart';
import '../../widgets/exchange_dialogs.dart';
import '../learning_request/browse_requests_screen.dart';
import '../learning_request/post_request_screen.dart';
import '../learning_plan/learning_plan_screen.dart';
import '../video/video_learning_room_screen.dart';
import '../video/zoho_meeting_room_screen.dart';
import '../../services/zoho_meeting_service.dart';
import '../../widgets/review_dialog.dart';
import '../../models/review_model.dart';

class ExchangesScreen extends StatefulWidget {
  const ExchangesScreen({super.key});

  @override
  State<ExchangesScreen> createState() => _ExchangesScreenState();
}

class _ExchangesScreenState extends State<ExchangesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final SkillExchangeService _exchangeService = SkillExchangeService();
  final ZohoMeetingService _zohoMeetingService = ZohoMeetingService();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Exchanges'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppTheme.primaryColor,
          unselectedLabelColor: AppTheme.textSecondaryColor,
          indicatorColor: AppTheme.primaryColor,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(text: 'Pending'),
            Tab(text: 'Active'),
            Tab(text: 'Completed'),
            Tab(text: 'Learning Board'),
          ],
        ),
        actions: [
          // Show Post button when on Learning Board tab
          ValueListenableBuilder<int>(
            valueListenable: _tabController.animation != null
                ? _TabIndexNotifier(_tabController)
                : ValueNotifier(0),
            builder: (context, tabIndex, child) {
              if (tabIndex == 3) {
                return IconButton(
                  icon: const Icon(Icons.add_circle_outline),
                  tooltip: 'Post Learning Request',
                  onPressed: () async {
                    final result = await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const PostLearningRequestScreen(),
                      ),
                    );
                    if (result == true) {
                      // Refresh the tab if needed
                      setState(() {});
                    }
                  },
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          ResponsiveContainer(
            maxWidth: 1200,
            padding: EdgeInsets.zero,
            child: SizedBox(
              height: 58,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: Responsive.pagePadding(context).copyWith(
                  top: 0,
                  bottom: 0,
                ),
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.person_search),
                    label: const Text('Discover peers'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const FindMatchesScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: const Icon(Icons.live_tv),
                    label: const Text('Live events'),
                    onPressed: () => events(context),
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: const Icon(Icons.add),
                    label: const Text('Request a skill'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PostLearningRequestScreen(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildPendingTab(),
                _buildActiveTab(),
                _buildCompletedTab(),
                const BrowseLearningRequestsScreen(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingTab() {
    return StreamBuilder<List<SkillExchangeModel>>(
      stream: _exchangeService.getPendingRequests(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError)
          return SceneEmpty(
            Scene.peers,
            'Couldn’t load this list',
            'Check your connection and try again.',
            action: 'Retry',
            tap: () => setState(() {}),
          );
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _buildEmptyState('No pending requests', Icons.inbox);
        }

        return ResponsiveCardGrid(
          itemCount: snapshot.data!.length,
          maxWidth: 1200,
          tabletColumns: 2,
          laptopColumns: 2,
          desktopColumns: 2,
          runSpacing: 0,
          itemBuilder: (context, index) {
            final exchange = snapshot.data![index];
            return _buildExchangeCard(exchange);
          },
        );
      },
    );
  }

  Widget _buildActiveTab() {
    return StreamBuilder<List<SkillExchangeModel>>(
      stream: _exchangeService.getActiveExchanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError)
          return SceneEmpty(
            Scene.peers,
            'Couldn’t load this list',
            'Check your connection and try again.',
            action: 'Retry',
            tap: () => setState(() {}),
          );
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _buildEmptyState('No active exchanges', Icons.swap_horiz);
        }

        final rows = snapshot.data!;
        return SingleChildScrollView(
          child: ResponsiveContainer(
            maxWidth: 1200,
            padding: Responsive.pagePadding(context).copyWith(
              top: 8,
              bottom: 24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ResponsiveGrid(
                  smallMobileColumns: 1,
                  largeMobileColumns: 1,
                  tabletColumns: 2,
                  laptopColumns: 2,
                  desktopColumns: 2,
                  spacing: 16,
                  runSpacing: 0,
                  children: [
                    for (final exchange in rows)
                      _buildExchangeCard(exchange, isActive: true),
                  ],
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.groups_outlined),
                  title: const Text('Practise in a group'),
                  subtitle: const Text(
                    'Join an upcoming meetup or conference.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => events(context),
                ),
                ListTile(
                  leading: const Icon(Icons.school_outlined),
                  title: const Text('Help another learner'),
                  subtitle: const Text(
                    'Explore open requests on the Learning Board.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _tabController.animateTo(3),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCompletedTab() {
    return StreamBuilder<List<SkillExchangeModel>>(
      stream: _exchangeService.getCompletedExchanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError)
          return SceneEmpty(
            Scene.peers,
            'Couldn’t load this list',
            'Check your connection and try again.',
            action: 'Retry',
            tap: () => setState(() {}),
          );
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _buildEmptyState(
            'No completed exchanges yet',
            Icons.check_circle_outline,
          );
        }

        return ResponsiveCardGrid(
          itemCount: snapshot.data!.length,
          maxWidth: 1200,
          tabletColumns: 2,
          laptopColumns: 2,
          desktopColumns: 2,
          runSpacing: 0,
          itemBuilder: (context, index) {
            final exchange = snapshot.data![index];
            return _buildExchangeCard(exchange, isCompleted: true);
          },
        );
      },
    );
  }

  Future<void> _acceptExchange(SkillExchangeModel exchange) async {
    // Show schedule dialog
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => ScheduleExchangeDialog(exchange: exchange),
    );

    if (result == null) return;

    // Accept and schedule exchange
    try {
      await _exchangeService.acceptExchangeRequest(
        exchangeId: exchange.id,
        scheduledTime: result['scheduledTime'],
        duration: result['duration'],
        sessionType: result['sessionType'],
        meetingLink: result['meetingLink'],
      );

      String? zohoWarning;
      if (result['sessionType'] == 'zoho_meet') {
        try {
          await _zohoMeetingService.createZohoMeeting(
            exchangeId: exchange.id,
            topic: 'XchangeHub: ${exchange.skillRequested}',
            startTime: result['scheduledTime'] as DateTime?,
            durationMinutes: result['duration'] as int?,
          );
        } catch (zohoErr) {
          zohoWarning =
              'Exchange scheduled, but Zoho Meeting setup needs retry in Zoho Meet lobby: $zohoErr';
        }
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            zohoWarning ??
                (result['sessionType'] == 'zoho_meet'
                    ? 'Exchange & Zoho Meeting scheduled with ${exchange.requesterName}!'
                    : 'Exchange scheduled with ${exchange.requesterName}!'),
          ),
          backgroundColor:
              zohoWarning != null ? AppTheme.warningColor : AppTheme.successColor,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to schedule exchange: $e'),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  Widget _buildExchangeCard(
    SkillExchangeModel exchange, {
    bool isActive = false,
    bool isCompleted = false,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExchangeHeader(
              exchange,
              viewer: FirebaseAuth.instance.currentUser?.uid,
              isActive: isActive,
              isCompleted: isCompleted,
            ),
            if (exchange.message != null) ...[
              const SizedBox(height: 12),
              Text(
                exchange.message!,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],

            // Show scheduled time for active exchanges
            if (isActive && exchange.scheduledTime != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.schedule,
                      size: 16,
                      color: AppTheme.primaryColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Scheduled: ${exchange.scheduledTime!.toString().substring(0, 16)}',
                        style: const TextStyle(
                          color: AppTheme.primaryColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 12),

            // Action buttons based on state
            if (!isActive && !isCompleted)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        try {
                          await _exchangeService.rejectExchangeRequest(
                            exchange.id,
                          );
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Exchange declined. ${exchange.requesterName} has been notified and can apply for another exchange.',
                              ),
                              backgroundColor: AppTheme.textSecondaryColor,
                            ),
                          );
                        } catch (e) {
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Error declining exchange: $e'),
                              backgroundColor: AppTheme.errorColor,
                            ),
                          );
                        }
                      },
                      child: const Text('Decline'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        await _acceptExchange(exchange);
                      },
                      child: const Text('Accept'),
                    ),
                  ),
                ],
              ),
            if (isActive) ...[
              // Primary In-App WebRTC Video Room Action
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
                    final bool isRequester = exchange.requesterId == currentUserId;
                    final String peerId = isRequester ? exchange.teacherId : exchange.requesterId;
                    final String peerName = isRequester ? exchange.teacherName : exchange.requesterName;
                    final String? peerImageUrl = isRequester ? exchange.teacherImageUrl : exchange.requesterImageUrl;

                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => VideoLearningRoomScreen(
                          exchangeId: exchange.id,
                          currentUserId: currentUserId,
                          peerId: peerId,
                          peerName: peerName,
                          peerImageUrl: peerImageUrl,
                          skillName: exchange.skillRequested,
                          googleMeetFallbackLink: exchange.meetingLink,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.video_call, size: 22),
                  label: const Text('Start Learning Session'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ResponsiveActionRow(
                minInlineWidth: 340,
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () {
                      final currentUserId =
                          FirebaseAuth.instance.currentUser?.uid ?? '';
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => LearningPlanScreen(
                            exchangeId: exchange.id,
                            mentorId: exchange.teacherId,
                            learnerId: exchange.requesterId,
                            skillName: exchange.skillRequested,
                            currentUserId: currentUserId,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.assignment_outlined, size: 18),
                    label: const Text('Plan'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      if (exchange.isZohoMeeting) {
                        final currentUserId =
                            FirebaseAuth.instance.currentUser?.uid ?? '';
                        final outcome = await Navigator.push<String>(
                          context,
                          MaterialPageRoute(
                            builder: (context) => ZohoMeetingRoomScreen(
                              exchange: exchange,
                              currentUserId: currentUserId,
                            ),
                          ),
                        );
                        if (outcome == 'complete' && mounted) {
                          await _completeExchangeFlow(exchange);
                        }
                        return;
                      }

                      // Always open the default Google Meet link fallback
                      try {
                        final defaultMeetLink =
                            exchange.meetingLink ??
                            'https://meet.google.com/mqd-mrrv-afq';
                        debugPrint('🎥 Opening Google Meet: $defaultMeetLink');
                        final uri = Uri.parse(defaultMeetLink);
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                        } else {
                          throw Exception('Could not launch meeting link');
                        }
                      } catch (e) {
                        debugPrint('❌ Meeting error: $e');
                        if (!mounted) return;

                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Error opening meeting: $e'),
                            backgroundColor: AppTheme.errorColor,
                          ),
                        );
                      }
                    },
                    icon: Icon(
                      exchange.isZohoMeeting
                          ? Icons.groups_rounded
                          : Icons.open_in_new,
                      size: 18,
                    ),
                    label: Text(exchange.isZohoMeeting ? 'Zoho Meet' : 'Meet'),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _completeExchangeFlow(exchange),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Complete'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.successColor,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ],
            if (isCompleted) ...[
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.successColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.check_circle,
                      color: AppTheme.successColor,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Exchange Completed',
                      style: TextStyle(
                        color: AppTheme.successColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => LearningPlanScreen(
                          exchangeId: exchange.id,
                          mentorId: exchange.teacherId,
                          learnerId: exchange.requesterId,
                          skillName: exchange.skillRequested,
                          currentUserId: currentUserId,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.assignment_outlined),
                  label: const Text('View Learning Plan'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _completeExchangeFlow(SkillExchangeModel exchange) async {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    if (currentUserId == null) return;

    final bool isRequester = exchange.requesterId == currentUserId;
    final String revieweeId =
        isRequester ? exchange.teacherId : exchange.requesterId;
    final String revieweeName =
        isRequester ? exchange.teacherName : exchange.requesterName;

    final bool? reviewSubmitted = await showDialog<bool>(
      context: context,
      builder: (context) => ReviewDialog(
        revieweeId: revieweeId,
        revieweeName: revieweeName,
        type: ReviewType.skillExchange,
        relatedId: exchange.id,
      ),
    );

    if (reviewSubmitted != true) return;

    try {
      await _exchangeService.completeExchange(
        exchangeId: exchange.id,
        isRequester: isRequester,
        rating: 5.0,
        review: 'Exchange completed',
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Exchange marked as completed!'),
          backgroundColor: AppTheme.successColor,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: $e'),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  Widget _buildEmptyState(String message, IconData icon) {
    return ResponsiveContainer(
      maxWidth: 900,
      padding: EdgeInsets.zero,
      child: ListView(
        padding: Responsive.pagePadding(context).copyWith(top: 16, bottom: 24),
        children: [
          FeaturePanel(
            Scene.peers,
            message,
            'Choose a skill to meet someone who can teach it.',
            label: 'Discover Peers',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FindMatchesScreen()),
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            leading: Icon(icon),
            title: const Text('How exchanges work'),
            subtitle: const Text(
              'Offer a skill, agree on a time and join a peer call from Active. Mark it complete afterwards.',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.school_outlined),
            title: const Text('Browse the Learning Board'),
            subtitle: const Text('Find someone who needs your skills.'),
            trailing: const Icon(Icons.arrow_forward),
            onTap: () => _tabController.animateTo(3),
          ),
        ],
      ),
    );
  }
}

// Helper class to track tab controller index
class _TabIndexNotifier extends ValueNotifier<int> {
  _TabIndexNotifier(TabController controller) : super(controller.index) {
    controller.addListener(() {
      value = controller.index;
    });
  }
}

class ExchangeInfo extends StatelessWidget {
  const ExchangeInfo(this.exchange, {super.key});
  final SkillExchangeModel exchange;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          exchange.skillRequested,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        Chip(
          label: Text(
            exchange.status == ExchangeStatus.inProgress
                ? 'In progress'
                : exchange.status.name,
          ),
        ),
        ListTile(
          leading: const Icon(Icons.school_outlined),
          title: Text(exchange.teacherName),
          subtitle: const Text('Teacher'),
        ),
        ListTile(
          leading: const Icon(Icons.person_outline),
          title: Text(exchange.requesterName),
          subtitle: const Text('Learner'),
        ),
        Text(
          exchange.skillOffered.isEmpty
              ? 'Free exchange'
              : 'In return · ${exchange.skillOffered}',
        ),
      ],
    ),
  );
}

class ExchangeHeader extends StatelessWidget {
  const ExchangeHeader(
    this.exchange, {
    super.key,
    required this.viewer,
    required this.isActive,
    required this.isCompleted,
  });
  final SkillExchangeModel exchange;
  final String? viewer;
  final bool isActive, isCompleted;
  @override
  Widget build(BuildContext context) {
    final learning = viewer == exchange.requesterId;
    final name = learning ? exchange.teacherName : exchange.requesterName;
    final photo = learning
        ? exchange.teacherImageUrl
        : exchange.requesterImageUrl;
    final shade = isCompleted
        ? mint
        : isActive
        ? lilac
        : sun;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: shade,
            borderRadius: BorderRadius.circular(19),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isCompleted
                    ? 'COMPLETED'
                    : isActive
                    ? 'ACTIVE SESSION'
                    : 'REQUEST',
                style: const TextStyle(
                  color: midnight,
                  fontSize: 11,
                  letterSpacing: 1.6,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                exchange.skillRequested,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: midnight,
                ),
              ),
              Text(
                'In return · ${exchange.skillOffered.isEmpty ? "Free exchange" : exchange.skillOffered}',
                style: const TextStyle(color: midnight),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            CircleAvatar(
              backgroundColor: shade,
              foregroundColor: midnight,
              backgroundImage: photo != null ? NetworkImage(photo) : null,
              child: photo == null
                  ? Text(name.isEmpty ? '?' : name.characters.first)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(name, style: Theme.of(context).textTheme.titleMedium),
            ),
            IconButton(
              tooltip: 'Exchange details',
              icon: const Icon(Icons.open_in_new),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                builder: (_) => SafeArea(
                  child: SingleChildScrollView(child: ExchangeInfo(exchange)),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
