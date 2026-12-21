import '../../core/design_system/scenes.dart';
import '../../core/design_system/hub.dart';
import 'package:flutter/material.dart';
import '../../models/user_model.dart';
import '../../services/user_service.dart';
import '../../config/theme.dart';

class LeaderboardScreen extends StatefulWidget {
  final Future<List<UserModel>> Function()? load;
  const LeaderboardScreen({super.key, this.load});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  List<UserModel> _topUsers = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadLeaderboard();
  }

  Future<void> _loadLeaderboard() async {
    try {
      final users =
          await (widget.load?.call() ??
              UserService().getLeaderboard(limit: 100));
      if (!mounted) return;
      setState(() {
        _topUsers = users;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Leaderboard'), centerTitle: true),
      body: HubBody(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _topUsers.isEmpty
            ? const Center(child: Text('No users found'))
            : ListView.builder(
                padding: const EdgeInsets.all(14),
                itemCount: _topUsers.length + (_topUsers.length >= 3 ? 1 : 0),
                itemBuilder: (context, i) {
                  if (_topUsers.length >= 3 && i == 0) return _buildPodium();
                  final n = i - (_topUsers.length >= 3 ? 1 : 0);
                  return _buildRankCard(_topUsers[n], n + 1);
                },
              ),
      ),
    );
  }

  Widget _buildPodium() {
    return Container(
      decoration: BoxDecoration(
        color: midnight,
        borderRadius: BorderRadius.circular(28),
      ),
      padding: const EdgeInsets.fromLTRB(12, 22, 12, 0),
      margin: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final rank in [2, 1, 3])
            Expanded(child: _buildPodiumItem(_topUsers[rank - 1], rank)),
        ],
      ),
    );
  }

  Widget _buildPodiumItem(UserModel user, int rank) {
    final color = [sun, mint, peach][rank - 1];
    return Column(
      children: [
        if (rank == 1)
          const Icon(Icons.emoji_events_rounded, color: sun, size: 28),
        CircleAvatar(
          radius: 26,
          foregroundColor: midnight,
          backgroundColor: color,
          backgroundImage: user.profileImageUrl == null
              ? null
              : NetworkImage(user.profileImageUrl!),
          child: user.profileImageUrl == null
              ? Text(
                  user.fullName.isEmpty ? '?' : user.fullName.characters.first,
                )
              : null,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            user.fullName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Container(
          width: double.infinity,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 12),
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(19)),
          ),
          child: Column(
            children: [
              Text(
                '#$rank',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  color: midnight,
                  fontSize: 22,
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${user.xpPoints} XP',
                  style: const TextStyle(
                    color: midnight,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SizedBox(height: [46.0, 22.0, 0.0][rank - 1]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRankCard(UserModel user, int rank) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: rank <= 10 ? AppTheme.primaryColor : Colors.grey,
          child: Text(
            '#$rank',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(user.fullName),
        subtitle: Text('Level ${user.level} • ${user.xpPoints} XP'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.star, color: Colors.amber, size: 20),
            const SizedBox(width: 4),
            Text(
              user.averageRating.toStringAsFixed(1),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }
}
