import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../core/widgets/load_failed_view.dart';
import '../data/worker_repository.dart';
import '../../../core/services/localization_service.dart';

class WorkerReviewsScreen extends StatefulWidget {
  const WorkerReviewsScreen({super.key});

  @override
  State<WorkerReviewsScreen> createState() => _WorkerReviewsScreenState();
}

class _WorkerReviewsScreenState extends State<WorkerReviewsScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = false;
  Map<String, dynamic>? _summary;
  List<Map<String, dynamic>> _reviews = [];

  @override
  void initState() {
    super.initState();
    _loadRatingsAndReviews();
  }

  bool _loadFailed = false;

  Future<void> _loadRatingsAndReviews() async {
    setState(() => _isLoading = true);
    try {
      _summary = await _repository.fetchRatingsSummary(throwOnError: true);
      _reviews = await _repository.fetchRatingsList(throwOnError: true);
      _loadFailed = false;
    } catch (_) {
      _loadFailed = true;
    }
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    final avgRating = (_summary?['averageRating'] as num?)?.toDouble() ??
        _repository.profileNotifier.value.rating;
    final totalRatings = (_summary?['totalReviews'] as num?)?.toInt() ?? _reviews.length;
    // The server sends no breakdown, but it lists every review: count the stars from those (B-08)
    final breakdown = <String, int>{};
    for (final r in _reviews) {
      final star = '${(r['score'] as num?)?.toInt()}';
      breakdown[star] = (breakdown[star] ?? 0) + 1;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('worker.reviews.customer_ratings_feedback')),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          // No rating or count to show: not 0.0 and "0 reviews"
          : _loadFailed && _reviews.isEmpty
              ? LoadFailedView(onRetry: _loadRatingsAndReviews)
              : RefreshIndicator(
              onRefresh: _loadRatingsAndReviews,
              child: ListView(
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                children: [
                  // Overview Score Card
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              avgRating.toStringAsFixed(1),
                              style: const TextStyle(
                                fontSize: 44,
                                fontWeight: FontWeight.bold,
                                color: FixKaroTheme.softFawn,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: List.generate(5, (index) {
                                    return Icon(
                                      index < avgRating.floor()
                                          ? Icons.star_rounded
                                          : (index < avgRating
                                              ? Icons.star_half_rounded
                                              : Icons.star_outline_rounded),
                                      color: FixKaroTheme.softFawn,
                                      size: 22,
                                    );
                                  }),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  tr('worker.reviews.totalratings_total_reviews', {'totalRatings': totalRatings}),
                                  style: const TextStyle(
                                    color: FixKaroTheme.mutedText,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        if (breakdown.isNotEmpty) ...[
                          const Divider(height: 28),
                          _buildRatingBar(tr('reviews.n_star', {'n': 5}), breakdown['5'] ?? 0, totalRatings),
                          _buildRatingBar(tr('reviews.n_star', {'n': 4}), breakdown['4'] ?? 0, totalRatings),
                          _buildRatingBar(tr('reviews.n_star', {'n': 3}), breakdown['3'] ?? 0, totalRatings),
                          _buildRatingBar(tr('reviews.n_star', {'n': 2}), breakdown['2'] ?? 0, totalRatings),
                          _buildRatingBar(tr('reviews.n_star', {'n': 1}), breakdown['1'] ?? 0, totalRatings),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Reviews List Section Header
                  Text(
                    tr('worker.reviews.recent_customer_reviews_reviews', {'reviews': _reviews.length}),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 12),

                  if (_reviews.isEmpty)
                    Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: FixKaroEmptyState(
                          title: tr('worker.reviews.no_customer_reviews_yet'),
                          description: tr('worker.reviews.complete_more_service_jobs'),
                        ),
                      ),
                    )
                  else
                    ..._reviews.map((r) {
                      // Only what the customer actually wrote: no made-up praise, name or 5.0 rating
                      final customerName = (r['customerName'] ?? r['userName'] ?? tr('reviews.customer')).toString();
                      final serviceName = (r['serviceName'] ?? '').toString();
                      final comment = (r['reviewText'] ?? '').toString().trim();
                      final rating = (r['score'] as num?)?.toDouble() ?? 0.0;
                      final dateStr = r['createdAt']?.toString().split('T').first ?? '';

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    customerName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      const Icon(Icons.star_rounded, size: 16, color: FixKaroTheme.softFawn),
                                      const SizedBox(width: 4),
                                      Text(
                                        rating > 0 ? rating.toStringAsFixed(1) : '-',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                serviceName.isEmpty
                                    ? dateStr
                                    : tr('worker.reviews.servicename_datestr', {'serviceName': serviceName, 'dateStr': dateStr}),
                                style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12),
                              ),
                              if (comment.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Text(
                                  comment,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }

  Widget _buildRatingBar(String label, dynamic countVal, int total) {
    final count = (countVal as num?)?.toInt() ?? 0;
    final fraction = total > 0 ? (count / total).clamp(0.0, 1.0) : 0.0;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(label, style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 6,
                backgroundColor: FixKaroDesignSystem.cardBorder,
                color: FixKaroTheme.softFawn,
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 24,
            child: Text(
              tr('worker.common.count', {'count': count}),
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
