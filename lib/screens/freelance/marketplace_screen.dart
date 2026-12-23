import '../../core/design_system/scenes.dart';
import '../../widgets/responsive_layout.dart';
import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/freelance_project_model.dart';
import '../../services/freelance_service.dart';
import 'post_project_screen.dart';
import 'project_details_screen.dart';

class MarketplaceScreen extends StatefulWidget {
  const MarketplaceScreen({super.key});

  @override
  State<MarketplaceScreen> createState() => _MarketplaceScreenState();
}

class _MarketplaceScreenState extends State<MarketplaceScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FreelanceService _freelanceService = FreelanceService();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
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
        title: const Text('Marketplace'),
        bottom: TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          controller: _tabController,
          labelColor: AppTheme.primaryColor,
          unselectedLabelColor: AppTheme.textSecondaryColor,
          indicatorColor: AppTheme.primaryColor,
          tabs: const [
            Tab(text: 'Browse Projects'),
            Tab(text: 'My Projects'),
            Tab(text: 'My Gigs'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildBrowseTab(), _buildMyProjectsTab(), _buildMyGigsTab()],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final result = await Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const PostProjectScreen()),
          );

          // Refresh if project was posted
          if (result == true && mounted) {
            setState(() {
              // This will trigger rebuild and refresh streams
            });
          }
        },
        icon: const Icon(Icons.add),
        label: const Text('Post Project'),
      ),
    );
  }

  Widget _buildBrowseTab() {
    return StreamBuilder<List<FreelanceProjectModel>>(
      stream: _freelanceService.getOpenProjects(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError)
          return SceneEmpty(
            Scene.market,
            'Couldn’t load this list',
            'Check your connection and try again.',
            action: 'Retry',
            tap: () => setState(() {}),
          );
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _buildEmptyState('No projects available', Icons.work_off);
        }

        return ResponsiveCardGrid(
          itemCount: snapshot.data!.length,
          maxWidth: 1200,
          tabletColumns: 2,
          laptopColumns: 2,
          desktopColumns: 3,
          runSpacing: 0,
          bottomPadding: 108,
          itemBuilder: (context, index) {
            final project = snapshot.data![index];
            return ProjectCard(project);
          },
        );
      },
    );
  }

  Widget _buildMyProjectsTab() {
    return StreamBuilder<List<FreelanceProjectModel>>(
      stream: _freelanceService.getMyProjects(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError)
          return SceneEmpty(
            Scene.market,
            'Couldn’t load this list',
            'Check your connection and try again.',
            action: 'Retry',
            tap: () => setState(() {}),
          );
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _buildEmptyState('No posted projects', Icons.post_add);
        }

        return ResponsiveCardGrid(
          itemCount: snapshot.data!.length,
          maxWidth: 1200,
          tabletColumns: 2,
          laptopColumns: 2,
          desktopColumns: 3,
          runSpacing: 0,
          bottomPadding: 108,
          itemBuilder: (context, index) {
            final project = snapshot.data![index];
            return ProjectCard(project);
          },
        );
      },
    );
  }

  Widget _buildMyGigsTab() {
    return StreamBuilder<List<FreelanceProjectModel>>(
      stream: _freelanceService.getAssignedProjects(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError)
          return SceneEmpty(
            Scene.market,
            'Couldn’t load this list',
            'Check your connection and try again.',
            action: 'Retry',
            tap: () => setState(() {}),
          );
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _buildEmptyState('No active gigs', Icons.work_outline);
        }

        return ResponsiveCardGrid(
          itemCount: snapshot.data!.length,
          maxWidth: 1200,
          tabletColumns: 2,
          laptopColumns: 2,
          desktopColumns: 3,
          runSpacing: 0,
          bottomPadding: 108,
          itemBuilder: (context, index) {
            final project = snapshot.data![index];
            return ProjectCard(project);
          },
        );
      },
    );
  }

  Widget _buildEmptyState(String message, IconData icon) {
    return SceneEmpty(
      Scene.market,
      message,
      icon == Icons.post_add
          ? 'Use Post Project to share your brief.'
          : 'Check back for new work or post a project of your own.',
    );
  }
}

class ProjectCard extends StatelessWidget {
  const ProjectCard(this.project, {super.key});
  final FreelanceProjectModel project;
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              decoration: BoxDecoration(
                color: _getDifficultyColor(project.difficulty),
                borderRadius: BorderRadius.circular(18),
              ),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          project.difficulty.name.toUpperCase(),
                          style: const TextStyle(
                            color: midnight,
                            letterSpacing: 1.3,
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          project.title,
                          style: const TextStyle(
                            fontSize: 21,
                            color: midnight,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const CustomPaint(
                    size: Size(58, 62),
                    painter: ScenePainter(Scene.market),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              project.description,
              style: Theme.of(context).textTheme.bodyMedium,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: project.requiredSkills
                  .take(3)
                  .map(
                    (skill) => Chip(
                      label: Text(skill),
                      backgroundColor: AppTheme.primaryColor.withOpacity(0.1),
                      labelStyle: const TextStyle(
                        color: midnight,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '\$${project.budget.toStringAsFixed(0)}',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: AppTheme.successColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            ProjectDetailsScreen(project: project),
                      ),
                    );
                  },
                  child: const Text('View Details'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color _getDifficultyColor(ProjectDifficulty difficulty) {
    switch (difficulty) {
      case ProjectDifficulty.beginner:
        return mint;
      case ProjectDifficulty.intermediate:
        return sun;
      case ProjectDifficulty.advanced:
        return peach;
    }
  }
}
