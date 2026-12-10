import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminDataPipelineView extends StatefulWidget {
  const AdminDataPipelineView({super.key});

  @override
  State<AdminDataPipelineView> createState() => _AdminDataPipelineViewState();
}

class _AdminDataPipelineViewState extends State<AdminDataPipelineView>
    with SingleTickerProviderStateMixin {
  final AdminRepository _repo = AdminRepository();
  late TabController _tabController;

  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _pipelines = [];
  // fetchDataPipelineReconciliation returns Map? (with 'entities' list inside), not a bare List
  Map<String, dynamic>? _reconciliationData;
  List<Map<String, dynamic>> _alerts = [];

  String? _categoryFilter;

  static const _categories = [
    'BOOKINGS',
    'CUSTOMERS',
    'WORKERS',
    'PAYMENTS',
    'REFUNDS',
    'PAYOUTS',
    'SERVICES',
    'OPERATIONS',
    'WORKFORCE',
    'FINANCE',
    'AUDIT',
    'ANALYTICS',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _repo.fetchDataPipelines(category: _categoryFilter),
        _repo.fetchDataPipelineReconciliation(),
        _repo.fetchDataPipelineAlerts(),
      ]);
      if (mounted) {
        setState(() {
          _pipelines = (results[0] as List? ?? [])
              .map((e) => e is Map ? Map<String, dynamic>.from(e) : <String, dynamic>{})
              .toList();
          if (results[1] is Map) {
            _reconciliationData = Map<String, dynamic>.from(results[1] as Map);
          } else if (results[1] is List) {
            _reconciliationData = {'entities': (results[1] as List).map((e) => e is Map ? Map<String, dynamic>.from(e) : <String, dynamic>{}).toList()};
          } else {
            _reconciliationData = null;
          }
          _alerts = (results[2] as List? ?? [])
              .map((e) => e is Map ? Map<String, dynamic>.from(e) : <String, dynamic>{})
              .toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Color _healthColor(String? h) {
    switch (h) {
      case 'HEALTHY':
        return Colors.green.shade600;
      case 'STALE':
        return Colors.orange.shade700;
      case 'ERROR':
        return Colors.red.shade600;
      default:
        return Colors.grey;
    }
  }

  void _showSnack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Data Warehouse & BI Pipeline Control'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Pipelines'),
            Tab(text: 'Reconciliation'),
            Tab(text: 'Alerts'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, size: 48, color: Colors.red),
                  const SizedBox(height: 12),
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _loadData,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                _buildPipelinesTab(),
                _buildReconciliationTab(),
                _buildAlertsTab(),
              ],
            ),
    );
  }

  Widget _buildPipelinesTab() {
    return RefreshIndicator(
      onRefresh: _loadData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    const Icon(Icons.filter_list, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String?>(
                          isExpanded: true,
                          value: _categoryFilter,
                          hint: const Text('All Categories'),
                          items: [
                            const DropdownMenuItem(
                              value: null,
                              child: Text('All Categories'),
                            ),
                            ..._categories.map(
                              (c) => DropdownMenuItem(value: c, child: Text(c)),
                            ),
                          ],
                          onChanged: (v) {
                            setState(() => _categoryFilter = v);
                            _loadData();
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Analytical Data Pipelines',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            if (_pipelines.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('No pipelines match the current category.'),
                ),
              )
            else
              ..._pipelines.map((p) {
                final id = p['id']?.toString() ?? '';
                final status = p['status'] as String? ?? 'ACTIVE';
                final health = p['health'] as String? ?? 'HEALTHY';
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p['name']?.toString() ?? '',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                  Text(
                                    'Category: ${p['category']} | Source: ${p['source']}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Chip(
                              label: Text(
                                health,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                              backgroundColor: _healthColor(health),
                            ),
                          ],
                        ),
                        const Divider(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Records Processed: ${p['recordsProcessed']}'),
                            Text(
                              'Freshness: ${p['freshnessPct']}%',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Last Run: ${p['lastSuccessfulRun']} (${p['durationSeconds']}s)',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            ElevatedButton.icon(
                              icon: const Icon(Icons.play_arrow, size: 16),
                              label: const Text('Run / Retry Pipeline'),
                              onPressed: () async {
                                final ok = await _repo.triggerDataPipeline(id);
                                if (ok) {
                                  _showSnack('Pipeline execution triggered');
                                  _loadData();
                                } else {
                                  _showSnack('Failed to trigger pipeline');
                                }
                              },
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: () async {
                                final newStatus = status == 'ACTIVE'
                                    ? 'PAUSED'
                                    : 'ACTIVE';
                                final ok = await _repo.toggleDataPipelineStatus(
                                  id,
                                  newStatus,
                                );
                                if (ok) {
                                  _showSnack(
                                    'Pipeline status set to $newStatus',
                                  );
                                  _loadData();
                                } else {
                                  _showSnack('Failed to update status');
                                }
                              },
                              child: Text(
                                status == 'ACTIVE' ? 'Pause' : 'Resume',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildReconciliationTab() {
    // fetchDataPipelineReconciliation returns a Map; entities list is under 'entities' key
    final entities = (_reconciliationData?['entities'] as List?)
        ?.cast<Map<String, dynamic>>() ?? [];
    if (entities.isEmpty) {
      return const Center(child: Text('No reconciliation data available.'));
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Data Reconciliation: PostgreSQL DB vs Analytical DW',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(Colors.grey.shade100),
              columns: const [
                DataColumn(label: Text('Entity')),
                DataColumn(label: Text('DB Count'), numeric: true),
                DataColumn(label: Text('DW Count'), numeric: true),
                DataColumn(label: Text('Discrepancy'), numeric: true),
                DataColumn(label: Text('Status')),
              ],
              rows: entities.map((r) {
                final status = r['status'] as String?;
                final isMatched = status == 'MATCHED';
                return DataRow(
                  cells: [
                    DataCell(Text(r['entity']?.toString() ?? '')),
                    DataCell(Text('${r['dbCount'] ?? 0}')),
                    DataCell(Text('${r['dwCount'] ?? 0}')),
                    DataCell(
                      Text(
                        '${r['discrepancy'] ?? 0}',
                        style: TextStyle(
                          color: isMatched ? Colors.green : Colors.red,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    DataCell(
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: isMatched
                              ? Colors.green.shade100
                              : Colors.red.shade100,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          status ?? '',
                          style: TextStyle(
                            color: isMatched
                                ? Colors.green.shade800
                                : Colors.red.shade800,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlertsTab() {
    if (_alerts.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'All data pipelines operating normally with zero alerts.',
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _alerts.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final alt = _alerts[i];
        return Card(
          child: ListTile(
            leading: const Icon(
              Icons.warning_amber_rounded,
              color: Colors.orange,
            ),
            title: Text(alt['message']?.toString() ?? ''),
            subtitle: Text('Pipeline ID: ${alt['pipelineId']}'),
          ),
        );
      },
    );
  }
}
