import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

class AdminSearchDiscoveryView extends StatefulWidget {
  const AdminSearchDiscoveryView({super.key});

  @override
  State<AdminSearchDiscoveryView> createState() => _AdminSearchDiscoveryViewState();
}

class _AdminSearchDiscoveryViewState extends State<AdminSearchDiscoveryView>
    with SingleTickerProviderStateMixin {
  final _repository = AdminRepository();
  bool _isLoading = true;
  late TabController _tabController;

  Map<String, dynamic>? _analytics;
  List<Map<String, dynamic>> _synonyms = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final analyticsRes = await _repository.fetchSearchAnalytics();
    final synonymsRes = await _repository.fetchSearchSynonyms();
    setState(() {
      _analytics = analyticsRes;
      _synonyms = synonymsRes;
      _isLoading = false;
    });
  }

  void _showAddSynonymDialog() {
    final termCtrl = TextEditingController();
    final synonymsCtrl = TextEditingController();
    bool isBidirectional = true;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: const Text('Add Search Synonym Rule', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: termCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Primary Search Term (e.g. AC Repair)', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: synonymsCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Synonyms (comma separated, e.g. Aircon, Cooling, HVAC)', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    title: const Text('Bidirectional Synonyms', style: TextStyle(color: Colors.white)),
                    value: isBidirectional,
                    onChanged: (val) => setDlgState(() => isBidirectional = val),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (termCtrl.text.trim().isEmpty || synonymsCtrl.text.trim().isEmpty) return;
                    final list = synonymsCtrl.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
                    final ok = await _repository.createSearchSynonym(
                      term: termCtrl.text.trim(),
                      synonyms: list,
                      isBidirectional: isBidirectional,
                    );
                    if (ok && mounted) {
                      Navigator.pop(ctx);
                      _loadData();
                    }
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                  child: const Text('Save Synonym'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Search & Discovery Management Center',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Monitor queries, zero-result searches, configure synonyms and ranking boost',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: _showAddSynonymDialog,
                  icon: const Icon(Icons.add),
                  label: const Text('Add Synonym Rule'),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TabBar(
              controller: _tabController,
              indicatorColor: const Color(0xFF10B981),
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white54,
              tabs: const [
                Tab(text: 'Search Analytics & Zero-Results'),
                Tab(text: 'Synonym Dictionary'),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        // Analytics Tab
                        SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  _buildMetricCard('Total Searches', '${_analytics?['totalSearches'] ?? 0}', Colors.blueAccent),
                                  const SizedBox(width: 16),
                                  _buildMetricCard('Zero-Result Searches', '${_analytics?['zeroResultCount'] ?? 0}', Colors.orangeAccent),
                                ],
                              ),
                              const SizedBox(height: 24),
                              const Text('Popular Search Queries', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                              const SizedBox(height: 12),
                              ...((_analytics?['popularQueries'] as List? ?? []).map((q) {
                                return Card(
                                  color: const Color(0xFF1E293B),
                                  child: ListTile(
                                    title: Text(q['queryText'] ?? '', style: const TextStyle(color: Colors.white)),
                                    trailing: Text('${q['count']} searches', style: const TextStyle(color: Colors.white70)),
                                  ),
                                );
                              })),
                              const SizedBox(height: 24),
                              const Text('Zero-Result Queries (Needs Synonym or New Service)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                              const SizedBox(height: 12),
                              ...((_analytics?['zeroResultQueries'] as List? ?? []).map((z) {
                                return Card(
                                  color: const Color(0xFF1E293B),
                                  child: ListTile(
                                    title: Text(z['queryText'] ?? '', style: const TextStyle(color: Colors.white)),
                                    trailing: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                      child: Text('${z['count']} zero-results', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 12)),
                                    ),
                                  ),
                                );
                              })),
                            ],
                          ),
                        ),
                        // Synonyms Tab
                        _synonyms.isEmpty
                            ? const Center(child: Text('No search synonyms configured.', style: TextStyle(color: Colors.white54)))
                            : ListView.builder(
                                itemCount: _synonyms.length,
                                itemBuilder: (context, index) {
                                  final syn = _synonyms[index];
                                  return Card(
                                    color: const Color(0xFF1E293B),
                                    margin: const EdgeInsets.only(bottom: 12),
                                    child: ListTile(
                                      title: Text('Term: ${syn['term']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                      subtitle: Text('Synonyms: ${syn['synonyms']}', style: const TextStyle(color: Colors.white70)),
                                      trailing: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(color: Colors.blue.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                        child: Text(syn['isBidirectional'] == true ? 'BIDIRECTIONAL' : 'ONE-WAY', style: const TextStyle(color: Colors.blueAccent, fontSize: 11)),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCard(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 14)),
            const SizedBox(height: 8),
            Text(value, style: TextStyle(color: color, fontSize: 28, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}
