import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

class AdminCustomerFeedbackIntelligenceView extends StatefulWidget {
  const AdminCustomerFeedbackIntelligenceView({super.key});

  @override
  State<AdminCustomerFeedbackIntelligenceView> createState() => _AdminCustomerFeedbackIntelligenceViewState();
}

class _AdminCustomerFeedbackIntelligenceViewState extends State<AdminCustomerFeedbackIntelligenceView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _feedbacks = [];
  Map<String, dynamic> _metrics = {};
  String _searchQuery = '';
  String _sentimentFilter = 'ALL';
  String _categoryFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchFeedbackIntelligence(
      search: _searchQuery.isEmpty ? null : _searchQuery,
      sentiment: _sentimentFilter == 'ALL' ? null : _sentimentFilter,
      category: _categoryFilter == 'ALL' ? null : _categoryFilter,
    );
    if (res != null) {
      _feedbacks = List<Map<String, dynamic>>.from(res['feedbacks'] ?? []);
      _metrics = Map<String, dynamic>.from(res['metrics'] ?? {});
    }
    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    final topThemes = List<Map<String, dynamic>>.from(_metrics['topComplaintThemes'] ?? []);

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF3B82F6)))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('INDEX 69 — Customer Voice & Feedback Intelligence', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  const Text('AI & sentiment-analyzed customer feedback, recurring complaint themes, service & worker quality analytics.', style: TextStyle(color: const Color(0xFF94A3B8), fontSize: 14)),
                  const SizedBox(height: 20),

                  // Metrics Cards
                  Row(
                    children: [
                      _buildMetricCard('Average CSAT Rating', '${_metrics['averageRating'] ?? 4.2} ★', Colors.amber),
                      const SizedBox(width: 12),
                      _buildMetricCard('Positive Sentiment', '${_metrics['positiveSentimentPct'] ?? 72.5}%', const Color(0xFF10B981)),
                      const SizedBox(width: 12),
                      _buildMetricCard('Negative Sentiment', '${_metrics['negativeSentimentPct'] ?? 18.0}%', Colors.redAccent),
                      const SizedBox(width: 12),
                      _buildMetricCard('Unresolved Queue', '${_metrics['unresolvedQueueCount'] ?? 0}', Colors.orange),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Complaint Themes Highlight
                  if (topThemes.isNotEmpty) ...[
                    const Text('Top Recurring Complaint Themes', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: topThemes.map((t) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3))),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.warning_amber, color: Colors.redAccent, size: 16),
                              const SizedBox(width: 8),
                              Text(t['theme'] ?? '', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(color: Colors.redAccent.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                child: Text('${t['count']} occurrences', style: const TextStyle(color: Colors.redAccent, fontSize: 11, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Filters
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            hintText: 'Search feedback comment, service, worker...',
                            hintStyle: const TextStyle(color: Colors.white38),
                            prefixIcon: const Icon(Icons.search, color: Colors.white38),
                            filled: true,
                            fillColor: const Color(0xFF1E293B),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                          ),
                          onChanged: (val) {
                            _searchQuery = val;
                            _loadData();
                          },
                        ),
                      ),
                      const SizedBox(width: 16),
                      DropdownButton<String>(
                        dropdownColor: const Color(0xFF1E293B),
                        value: _sentimentFilter,
                        style: const TextStyle(color: Colors.white),
                        items: const [
                          DropdownMenuItem(value: 'ALL', child: Text('All Sentiments')),
                          DropdownMenuItem(value: 'POSITIVE', child: Text('POSITIVE')),
                          DropdownMenuItem(value: 'NEUTRAL', child: Text('NEUTRAL')),
                          DropdownMenuItem(value: 'NEGATIVE', child: Text('NEGATIVE')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _sentimentFilter = val);
                            _loadData();
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Feedback Table
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _feedbacks.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (ctx, i) {
                      final fb = _feedbacks[i];
                      final rating = fb['rating'] ?? 5;
                      final sent = fb['sentiment'] ?? 'NEUTRAL';
                      final sentColor = sent == 'POSITIVE' ? const Color(0xFF10B981) : (sent == 'NEGATIVE' ? Colors.redAccent : Colors.amber);

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(12)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Row(
                                  children: List.generate(5, (idx) {
                                    return Icon(
                                      idx < rating ? Icons.star : Icons.star_border,
                                      color: Colors.amber,
                                      size: 16,
                                    );
                                  }),
                                ),
                                const SizedBox(width: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(color: sentColor.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                  child: Text(sent, style: TextStyle(color: sentColor, fontSize: 11, fontWeight: FontWeight.bold)),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(color: Colors.blue.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                  child: Text(fb['category'] ?? '', style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 11, fontWeight: FontWeight.bold)),
                                ),
                                const Spacer(),
                                Text(fb['status'] ?? '', style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: const Icon(Icons.check_circle_outline, color: Color(0xFF10B981)),
                                  tooltip: 'Mark Resolved',
                                  onPressed: () async {
                                    final ok = await _repository.updateFeedbackStatus(fb['id'], status: 'RESOLVED');
                                    if (ok) {
                                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Feedback marked resolved.')));
                                      _loadData();
                                    }
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text('"${fb['comment']}"', style: const TextStyle(color: Colors.white, fontSize: 14, fontStyle: FontStyle.italic)),
                            const SizedBox(height: 6),
                            Text('Category: ${fb['serviceCategory']} • Worker: ${fb['workerName'] ?? 'Unassigned'} • City: ${fb['city']}', style: const TextStyle(color: const Color(0xFF94A3B8), fontSize: 12)),
                            if (fb['complaintTheme'] != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text('Theme Tag: ${fb['complaintTheme']}', style: const TextStyle(color: Colors.redAccent, fontSize: 12, fontWeight: FontWeight.bold)),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildMetricCard(String title, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withValues(alpha: 0.3))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(color: const Color(0xFF94A3B8), fontSize: 12)),
            const SizedBox(height: 6),
            Text(value, style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}
