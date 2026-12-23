import '../xubi_tour.dart';
import '../../core/design_system/scenes.dart';
import '../../utils/responsive.dart';
import '../../widgets/responsive_layout.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../config/theme.dart';
import '../../models/mentor_metrics_model.dart';
import '../../services/mentor_quality_service.dart';
import '../../services/enhancement_services.dart';
import '../portfolio/portfolio_view_screen.dart';
import 'edit_profile_screen.dart';
import 'privacy_policy_screen.dart';
import 'request_verification_dialog.dart';
import '../../widgets/verified_certificate_dialog.dart';
import '../admin/skill_verifications_admin_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final user = authProvider.currentUser;

    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            tooltip: 'Replay Xubi tour',
            onPressed: () => XubiTour.open(context),
            icon: const Icon(Icons.help_outline_rounded),
          ),
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const EditProfileScreen(),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () {
              _showLogoutDialog(context, authProvider);
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: ResponsiveContainer(
          maxWidth: 1120,
          padding: Responsive.pagePadding(context).copyWith(top: 12, bottom: 28),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final twoColumn =
                  constraints.maxWidth >= ResponsiveBreakpoints.laptopMin;
              final profileHeader = Container(
                padding: EdgeInsets.all(constraints.maxWidth < 360 ? 14 : 18),
                decoration: BoxDecoration(
                  color: sky,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 34,
                          backgroundColor: Colors.white,
                          backgroundImage: user.profileImageUrl != null
                              ? NetworkImage(user.profileImageUrl!)
                              : null,
                          child: user.profileImageUrl == null
                              ? Text(
                                  user.fullName.isEmpty
                                      ? '?'
                                      : user.fullName.characters.first
                                            .toUpperCase(),
                                  style: const TextStyle(
                                    color: midnight,
                                    fontSize: 30,
                                    fontWeight: FontWeight.w900,
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user.fullName,
                                style: const TextStyle(
                                  color: midnight,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                '@${user.username}',
                                style: const TextStyle(color: midnight),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (user.bio?.isNotEmpty == true)
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Text(
                          user.bio!,
                          style: const TextStyle(color: midnight),
                        ),
                      ),
                    const SizedBox(height: 18),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _metric(
                          'Level',
                          '${user.level}',
                          Icons.trending_up,
                          Colors.white,
                        ),
                        _metric(
                          'XP Points',
                          '${user.xpPoints}',
                          Icons.bolt,
                          sun,
                        ),
                        _metric(
                          'Rating',
                          user.averageRating.toStringAsFixed(1),
                          Icons.star,
                          mint,
                        ),
                      ],
                    ),
                  ],
                ),
              );

              final achievementsCard = Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Achievements',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _metric(
                          'Exchanges',
                          '${user.completedExchanges}',
                          Icons.swap_horiz,
                          mint,
                        ),
                        _metric(
                          'Projects',
                          '${user.completedProjects}',
                          Icons.work,
                          peach,
                        ),
                        _metric(
                          'Badges',
                          '${user.badges.length}',
                          Icons.military_tech,
                          lilac,
                        ),
                      ],
                    ),
                  ],
                ),
              );

              final actionButtons = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => PortfolioViewScreen(user: user),
                        ),
                      );
                    },
                    icon: const Icon(Icons.folder_special),
                    label: const Text('View My Portfolio'),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (context) => RequestVerificationDialog(
                          userId: user.uid,
                          availableSkills: user.skillsToTeach,
                          verifiedSkills: user.verifiedSkills,
                        ),
                      );
                    },
                    icon: const Icon(Icons.verified),
                    label: const Text('Request Skill Verification'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.successColor,
                      minimumSize: const Size(double.infinity, 50),
                    ),
                  ),
                  if (Firebase.apps.isNotEmpty)
                    FutureBuilder<bool>(
                      future: VerificationService().isReviewer(),
                      builder: (context, snapshot) {
                        if (snapshot.data == true) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: OutlinedButton.icon(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        const SkillVerificationsAdminScreen(),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.gavel),
                              label: const Text('Reviewer Verification Portal'),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(double.infinity, 50),
                                foregroundColor: AppTheme.primaryColor,
                                side: const BorderSide(
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                            ),
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const PrivacyPolicyScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.privacy_tip),
                    label: const Text('Privacy Policy'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                      foregroundColor: AppTheme.primaryColor,
                      side: const BorderSide(color: AppTheme.primaryColor),
                    ),
                  ),
                ],
              );

              final teachSection = _buildSection(
                context,
                'Skills I Can Teach',
                user.skillsToTeach,
                AppTheme.primaryColor,
                verifiedSkills: user.verifiedSkills,
                userId: user.uid,
                userName: user.fullName,
              );

              final learnSection = _buildSection(
                context,
                'Skills I Want to Learn',
                user.skillsToLearn,
                AppTheme.secondaryColor,
                userId: user.uid,
                userName: user.fullName,
              );

              final mentorSection = _buildMentorQualitySection(context, user.uid);

              if (twoColumn) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          profileHeader,
                          achievementsCard,
                          actionButtons,
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          teachSection,
                          learnSection,
                          mentorSection,
                        ],
                      ),
                    ),
                  ],
                );
              }

              return ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    profileHeader,
                    teachSection,
                    learnSection,
                    achievementsCard,
                    mentorSection,
                    actionButtons,
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _metric(String label, String value, IconData icon, Color color) =>
      Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 3),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              Icon(icon, color: midnight),
              Text(
                value,
                style: const TextStyle(
                  color: midnight,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: midnight,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
  Widget _buildSection(
    BuildContext context,
    String title,
    List<String> items,
    Color color, {
    List<String> verifiedSkills = const [],
    String? userId,
    String? userName,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            Text(
              'No skills added yet',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppTheme.textSecondaryColor,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: items.map((skill) {
                final isVerified = verifiedSkills.contains(skill);
                final chipWidget = Chip(
                  avatar: isVerified
                      ? const Icon(Icons.verified, size: 16, color: AppTheme.successColor)
                      : null,
                  label: Text(
                    isVerified ? '$skill (XchangeHub Verified)' : skill,
                  ),
                  side: BorderSide.none,
                  backgroundColor: color.withValues(alpha: 0.1),
                  labelStyle: TextStyle(
                    color: color,
                    fontWeight: isVerified ? FontWeight.bold : FontWeight.w500,
                  ),
                );

                if (isVerified && userId != null && userName != null) {
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      showDialog(
                        context: context,
                        builder: (context) => VerifiedCertificateDialog(
                          userId: userId,
                          userName: userName,
                          skill: skill,
                        ),
                      );
                    },
                    child: chipWidget,
                  );
                }

                return chipWidget;
              }).toList(),
            ),
        ],
      ),
    );
  }

  void _showLogoutDialog(BuildContext context, AuthProvider authProvider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              await authProvider.signOut();
              if (context.mounted) {
                Navigator.of(
                  context,
                ).pushNamedAndRemoveUntil('/login', (route) => false);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
            ),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }

  Widget _buildMentorQualitySection(BuildContext context, String userId) {
    if (Firebase.apps.isEmpty) return const SizedBox.shrink();
    final qualityService = MentorQualityService();

    return StreamBuilder<MentorMetricsModel?>(
      stream: qualityService.watchMentorMetrics(userId),
      builder: (context, snapshot) {
        final metrics = snapshot.data;
        if (metrics == null) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surfaceColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Row(
                        children: [
                          Icon(Icons.verified_user, color: AppTheme.primaryColor),
                          SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Mentor Quality & Reputation',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (metrics.sufficientHistory && metrics.qualityScore != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.successColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.successColor),
                        ),
                        child: Text(
                          '${metrics.qualityScore} / 100',
                          style: const TextStyle(
                            color: AppTheme.successColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.grey.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'New Mentor',
                          style: TextStyle(fontSize: 11, color: AppTheme.textSecondaryColor),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildQualityMetricTile(
                      context,
                      'Delivery Rate',
                      '${metrics.topicDeliveryRate.toStringAsFixed(0)}%',
                      Icons.task_alt,
                    ),
                    _buildQualityMetricTile(
                      context,
                      'Plans Finished',
                      '${metrics.learningPlansCompleted}',
                      Icons.assignment_turned_in,
                    ),
                    _buildQualityMetricTile(
                      context,
                      'Confirmed Topics',
                      '${metrics.topicsLearnerConfirmed}',
                      Icons.thumb_up,
                    ),
                  ],
                ),
                if (metrics.validatedLearningIssues > 0) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Validated Accountability Record: ${metrics.validatedLearningIssues} issue(s) resolved',
                    style: const TextStyle(fontSize: 11, color: AppTheme.warningColor, fontWeight: FontWeight.w500),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildQualityMetricTile(BuildContext context, String label, String value, IconData icon) {
    return Column(
      children: [
        Icon(icon, color: AppTheme.primaryColor, size: 22),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppTheme.textSecondaryColor),
        ),
      ],
    );
  }
}
