import 'find_matches_screen.dart';
import '../growth/events.dart';
import '../../core/design_system/scenes.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../growth/room.dart';
import '../../config/theme.dart';
import '../../models/skill_exchange_model.dart';
import '../../services/skill_exchange_service.dart';
import '../../widgets/exchange_dialogs.dart';
import '../learning_request/browse_requests_screen.dart';
import '../learning_request/post_request_screen.dart';

class ExchangesScreen extends StatefulWidget {
  const ExchangesScreen({super.key});

  @override
  State<ExchangesScreen> createState() => _ExchangesScreenState();
}

class _ExchangesScreenState extends State<ExchangesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final SkillExchangeService _exchangeService = SkillExchangeService();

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
          SizedBox(
            height: 58,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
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

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: snapshot.data!.length,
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
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          itemCount: rows.length + 1,
          itemBuilder: (context, index) {
            if (index == rows.length)
              return Column(
                children: [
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
              );
            final exchange = snapshot.data![index];
            return _buildExchangeCard(exchange, isActive: true);
          },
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

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: snapshot.data!.length,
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
        meetingLink: result['meetingLink'],
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Exchange scheduled with ${exchange.requesterName}!'),
          backgroundColor: AppTheme.successColor,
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
            if (isActive)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => study(context, 'exchange', exchange.id),
                      icon: const Icon(Icons.video_call),
                      label: const Text('Join video'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        // Simple completion using the service
                        try {
                          final currentUserId =
                              FirebaseAuth.instance.currentUser?.uid;
                          await _exchangeService.completeExchange(
                            exchangeId: exchange.id,
                            isRequester: exchange.requesterId == currentUserId,
                            rating: 5.0, // Default rating for now
                            review: 'Exchange completed successfully',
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
                              content: const Text(
                                'Could not finish the exchange. Refresh and try again.',
                              ),
                              backgroundColor: AppTheme.errorColor,
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.check),
                      label: const Text('Complete'),
                    ),
                  ),
                ],
              ),
            if (isCompleted)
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
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(String message, IconData icon) {
    return ListView(
      padding: const EdgeInsets.all(16),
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
