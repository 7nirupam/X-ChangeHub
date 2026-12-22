import '../../core/design_system/scenes.dart';
import 'package:flutter/material.dart';
import '../../models/user_model.dart';
import '../../services/user_service.dart';
import '../../services/portfolio_service.dart';
import '../../models/portfolio_item_model.dart';
import '../../config/theme.dart';

class PortfolioViewScreen extends StatefulWidget {
  final UserModel user;

  const PortfolioViewScreen({super.key, required this.user});

  @override
  State<PortfolioViewScreen> createState() => _PortfolioViewScreenState();
}

class _PortfolioViewScreenState extends State<PortfolioViewScreen> {
  final UserService _userService = UserService();
  final PortfolioService _portfolioService = PortfolioService();
  List<PortfolioItemModel> _portfolioItems = [];
  bool _isLoading = true;
  bool _isGeneratingPDF = false;

  @override
  void initState() {
    super.initState();
    _loadPortfolio();
  }

  Future<void> _loadPortfolio() async {
    try {
      final items = await _userService.getUserPortfolio(widget.user.uid);
      setState(() {
        _portfolioItems = items;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _generateAndSharePDF() async {
    setState(() {
      _isGeneratingPDF = true;
    });

    try {
      final pdfFile = await _portfolioService.generatePortfolioPDF(widget.user);
      await _portfolioService.sharePortfolio(pdfFile);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      setState(() {
        _isGeneratingPDF = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Portfolio'),
        actions: [
          IconButton(
            icon: _isGeneratingPDF
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.share),
            onPressed: _isGeneratingPDF ? null : _generateAndSharePDF,
            tooltip: 'Generate & Share PDF',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _portfolioItems.isEmpty
          ? const SceneEmpty(
              Scene.awards,
              'Your portfolio is empty',
              'Complete an exchange or a project to add your first achievement.',
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _portfolioItems.length,
              itemBuilder: (context, index) {
                final item = _portfolioItems[index];
                return _buildPortfolioCard(item);
              },
            ),
    );
  }

  Widget _buildPortfolioCard(PortfolioItemModel item) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FeaturePanel(
              switch (item.type) {
                'project' => Scene.market,
                'exchange' => Scene.peers,
                _ => Scene.awards,
              },
              item.title,
              item.type.toUpperCase(),
            ),
            const SizedBox(height: 8),
            Text(
              item.description,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: item.skills
                  .map(
                    (skill) => Chip(
                      label: Text(skill),
                      backgroundColor: AppTheme.primaryColor.withOpacity(0.1),
                      labelStyle: const TextStyle(
                        color: midnight,
                        fontSize: 12,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
            if (item.rating != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(Icons.star, color: Colors.amber, size: 20),
                  const SizedBox(width: 4),
                  Text(
                    item.rating!.toStringAsFixed(1),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
            ],
            if (item.review != null && item.review!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '"${item.review}"',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
