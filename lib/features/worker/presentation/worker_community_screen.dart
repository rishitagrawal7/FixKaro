import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerCommunityScreen extends StatefulWidget {
  const WorkerCommunityScreen({super.key});

  @override
  State<WorkerCommunityScreen> createState() => _WorkerCommunityScreenState();
}

class _WorkerCommunityScreenState extends State<WorkerCommunityScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _posts = [];
  String _selectedFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadPosts();
  }

  Future<void> _loadPosts() async {
    setState(() => _isLoading = true);
    try {
      final list = await _repository.fetchCommunityFeed();
      if (mounted) {
        setState(() {
          _posts = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleReaction(String postId, String reaction) async {
    await _repository.reactCommunityPost(postId, reaction);
    setState(() {
      for (final p in _posts) {
        if (p['id'] == postId) {
          p['userReaction'] = reaction;
          if (reaction == 'LIKE') p['likesCount'] = (p['likesCount'] as num? ?? 0) + 1;
          if (reaction == 'APPLAUD') p['applaudsCount'] = (p['applaudsCount'] as num? ?? 0) + 1;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _posts.where((p) {
      if (_selectedFilter == 'ALL') return true;
      return p['category'] == _selectedFilter;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Partner Community & Hub'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadPosts,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadPosts,
              color: FixKaroDesignSystem.successGreen,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 800),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Safe Community Banner
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF047857), Color(0xFF059669)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
                          ),
                          child: const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Official Partner Broadcast & Tips',
                                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                              ),
                              SizedBox(height: 6),
                              Text(
                                'Verified company announcements, field safety standards, and partner achievements. Zero customer personal data is ever shared.',
                                style: TextStyle(color: Colors.white70, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Filter Chips
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _buildFilterChip('All Posts', 'ALL'),
                              const SizedBox(width: 8),
                              _buildFilterChip('Official', 'OFFICIAL_ANNOUNCEMENT'),
                              const SizedBox(width: 8),
                              _buildFilterChip('Safety Tips', 'SAFETY_TIP'),
                              const SizedBox(width: 8),
                              _buildFilterChip('Success Stories', 'SUCCESS_STORY'),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        if (filtered.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 40),
                            child: FixKaroEmptyState(
                              title: 'No community posts found',
                              description: 'Stay tuned for official updates and technical tips.',
                            ),
                          )
                        else
                          ...filtered.map(_buildPostCard),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _selectedFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => setState(() => _selectedFilter = value),
      selectedColor: FixKaroDesignSystem.successGreen.withValues(alpha: 0.15),
      labelStyle: TextStyle(
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText,
      ),
    );
  }

  Widget _buildPostCard(Map<String, dynamic> post) {
    final id = post['id'] as String? ?? '';
    final category = post['category'] as String? ?? 'ANNOUNCEMENT';
    final title = post['title'] as String? ?? '';
    final content = post['content'] as String? ?? '';
    final author = post['authorTitle'] as String? ?? 'FixKaro Team';
    final likes = post['likesCount'] as num? ?? 0;
    final applauds = post['applaudsCount'] as num? ?? 0;
    final userReaction = post['userReaction'] as String?;

    Color badgeColor;
    if (category == 'OFFICIAL_ANNOUNCEMENT') {
      badgeColor = const Color(0xFF2563EB);
    } else if (category == 'SAFETY_TIP') {
      badgeColor = FixKaroDesignSystem.warningAmber;
    } else {
      badgeColor = FixKaroDesignSystem.successGreen;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    category.replaceAll('_', ' '),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: badgeColor),
                  ),
                ),
                const Spacer(),
                Text(author, style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
              ],
            ),
            const SizedBox(height: 10),
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 8),
            Text(content, style: const TextStyle(fontSize: 13, height: 1.4)),
            const Divider(height: 24),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => _handleReaction(id, 'LIKE'),
                  icon: Icon(
                    userReaction == 'LIKE' ? Icons.thumb_up_alt : Icons.thumb_up_alt_outlined,
                    size: 16,
                    color: userReaction == 'LIKE' ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText,
                  ),
                  label: Text('$likes Likes', style: TextStyle(color: userReaction == 'LIKE' ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText)),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: () => _handleReaction(id, 'APPLAUD'),
                  icon: Icon(
                    userReaction == 'APPLAUD' ? Icons.emoji_events : Icons.emoji_events_outlined,
                    size: 16,
                    color: userReaction == 'APPLAUD' ? FixKaroDesignSystem.warningAmber : FixKaroTheme.mutedText,
                  ),
                  label: Text('$applauds Applauds', style: TextStyle(color: userReaction == 'APPLAUD' ? FixKaroDesignSystem.warningAmber : FixKaroTheme.mutedText)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
