import 'widgets/admin_section_tabs.dart';
import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminDataImportView extends StatefulWidget {
  const AdminDataImportView({super.key});

  @override
  State<AdminDataImportView> createState() => _AdminDataImportViewState();
}

class _AdminDataImportViewState extends State<AdminDataImportView>
    with SingleTickerProviderStateMixin {
  final _repository = AdminRepository();
  late TabController _tabController;

  static const _importTypes = ['CUSTOMERS', 'WORKERS', 'SERVICES', 'PINCODES', 'COUPONS'];
  static const _typeFormats = {
    'CUSTOMERS': 'fullName, email, phone',
    'WORKERS': 'fullName, email, phone, serviceCategory, pincode',
    'SERVICES': 'name, categoryId, basePricePaise, durationMinutes',
    'PINCODES': 'pincode, city, state, serviceAreaId',
    'COUPONS': 'code, discountType, discountValue, maxUsage, expiresAt',
  };

  int _selectedTypeIndex = 0;
  bool _isLoading = false;
  bool _historyLoading = true;
  String? _historyError;
  List<Map<String, dynamic>> _history = [];
  Map<String, dynamic>? _dryRunResult;
  final _csvCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _importTypes.length + 1, vsync: this);
    _loadHistory();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _csvCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    setState(() { _historyLoading = true; _historyError = null; });
    try {
      final jobs = await _repository.fetchImportJobs();
      if (mounted) setState(() { _history = jobs; _historyLoading = false; });
    } catch (e) {
      if (mounted) setState(() { _historyError = e.toString(); _historyLoading = false; });
    }
  }

  List<Map<String, dynamic>> _parseCsv(String csv) {
    final lines = csv.trim().split('\n');
    if (lines.length < 2) return [];
    final headers = lines[0].split(',').map((h) => h.trim()).toList();
    return lines.skip(1).map((line) {
      final values = line.split(',').map((v) => v.trim()).toList();
      final row = <String, dynamic>{};
      for (var i = 0; i < headers.length; i++) { row[headers[i]] = i < values.length ? values[i] : ''; }
      return row;
    }).toList();
  }

  Future<void> _runDryRun() async {
    final type = _importTypes[_selectedTypeIndex];
    final rows = _parseCsv(_csvCtrl.text);
    if (rows.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Paste CSV data with header row first'), backgroundColor: Colors.orange));
      return;
    }
    setState(() { _isLoading = true; _dryRunResult = null; });
    try {
      final result = await _repository.previewDataImport(type, rows);
      if (mounted) setState(() { _dryRunResult = result; _isLoading = false; });
    } catch (e) {
      if (mounted) setState(() { _isLoading = false; });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Dry run failed: $e'), backgroundColor: Colors.red));
    }
  }

  Future<void> _executeImport() async {
    if (_dryRunResult == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Run a dry run first'), backgroundColor: Colors.orange));
      return;
    }
    final errors = (_dryRunResult?['errors'] as List?) ?? [];
    if (errors.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Fix validation errors before executing import'), backgroundColor: Colors.red));
      return;
    }
    final type = _importTypes[_selectedTypeIndex];
    final rows = _parseCsv(_csvCtrl.text);
    setState(() => _isLoading = true);
    try {
      await _repository.executeDataImport(type, rows);
      if (mounted) {
        setState(() { _isLoading = false; _dryRunResult = null; _csvCtrl.clear(); });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Import executed successfully'), backgroundColor: Colors.green));
        _loadHistory();
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Import failed: $e'), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: const Color(0xFF0D0E12),
          child: AdminSectionTabs(TabBar(
            controller: _tabController,
            labelColor: const Color(0xFFD5B572),
            unselectedLabelColor: Colors.white54,
            indicatorColor: const Color(0xFFD5B572),
            isScrollable: true,
            onTap: (i) {
              if (i < _importTypes.length) {
                setState(() { _selectedTypeIndex = i; _dryRunResult = null; _csvCtrl.clear(); });
              }
            },
            tabs: [
              ..._importTypes.map((t) => Tab(text: t)),
              const Tab(text: 'History'),
            ],
          )),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              ..._importTypes.asMap().entries.map((e) => _buildImportTab(e.key, e.value)),
              _buildHistoryTab(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildImportTab(int index, String type) {
    final isSelected = _selectedTypeIndex == index;
    if (!isSelected && _selectedTypeIndex != index) {
      // Show this tab's content only when active
    }
    final format = _typeFormats[type] ?? '';
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Import $type', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFF18191E), borderRadius: BorderRadius.circular(8)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('CSV Format (first row = header)', style: TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(format, style: const TextStyle(color: Colors.amber, fontSize: 12, fontFamily: 'monospace')),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _selectedTypeIndex == index ? _csvCtrl : TextEditingController(),
            maxLines: 10,
            style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'monospace'),
            decoration: InputDecoration(
              hintText: 'Paste CSV here...\n$format\nrow1val1,row1val2,...',
              hintStyle: const TextStyle(color: Colors.white24, fontSize: 12),
              filled: true, fillColor: const Color(0xFF18191E),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF2D2E34))),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF2D2E34))),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              ElevatedButton.icon(
                onPressed: _isLoading ? null : () { _selectedTypeIndex = index; _runDryRun(); },
                icon: const Icon(Icons.preview, size: 16),
                label: const Text('Dry Run'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF334155), foregroundColor: Colors.white),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: _isLoading ? null : () { _selectedTypeIndex = index; _executeImport(); },
                icon: const Icon(Icons.upload, size: 16),
                label: const Text('Execute Import'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: Colors.black),
              ),
              if (_isLoading) const Padding(
                padding: EdgeInsets.only(left: 12),
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            ],
          ),
          if (_dryRunResult != null && _selectedTypeIndex == index) ...[
            const SizedBox(height: 20),
            const Text('Dry Run Result', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
            const SizedBox(height: 8),
            _buildDryRunResult(_dryRunResult!),
          ],
        ],
      ),
    );
  }

  Widget _buildDryRunResult(Map<String, dynamic> result) {
    final valid = result['validCount'] ?? result['valid'] ?? 0;
    final invalid = result['invalidCount'] ?? result['invalid'] ?? 0;
    final errors = (result['errors'] as List?) ?? [];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: errors.isEmpty ? Colors.green.shade900.withValues(alpha: 0.3) : Colors.red.shade900.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: errors.isEmpty ? Colors.green : Colors.red),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(errors.isEmpty ? Icons.check_circle : Icons.error, color: errors.isEmpty ? Colors.green : Colors.red),
            const SizedBox(width: 8),
            Text('Valid rows: $valid · Invalid rows: $invalid', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ]),
          if (errors.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text('Validation Errors:', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 13)),
            const SizedBox(height: 6),
            ...errors.take(10).map((e) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('• ${e is Map ? (e['message'] ?? e.toString()) : e.toString()}', style: const TextStyle(color: Colors.red, fontSize: 12)),
            )),
            if (errors.length > 10) Text('... and ${errors.length - 10} more errors', style: const TextStyle(color: Colors.red, fontSize: 12)),
          ],
        ],
      ),
    );
  }

  Widget _buildHistoryTab() {
    if (_historyLoading) return const Center(child: CircularProgressIndicator());
    if (_historyError != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(_historyError!, style: const TextStyle(color: Colors.red)), const SizedBox(height: 12),
      ElevatedButton(onPressed: _loadHistory, child: const Text('Retry')),
    ]));
    if (_history.isEmpty) return const Center(child: Text('No import history yet.', style: TextStyle(color: Colors.white54)));
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _history.length,
      itemBuilder: (ctx, i) {
        final job = _history[i];
        final status = job['status'] ?? 'UNKNOWN';
        return ListTile(
          leading: Icon(status == 'COMPLETED' ? Icons.check_circle : status == 'FAILED' ? Icons.error : Icons.pending, color: status == 'COMPLETED' ? Colors.green : status == 'FAILED' ? Colors.red : Colors.orange),
          title: Text('${job['importType'] ?? '—'} · ${job['rowCount'] ?? 0} rows', style: const TextStyle(color: Colors.white, fontSize: 13)),
          subtitle: Text('Status: $status · By: ${job['importedByName'] ?? '—'}\n${job['createdAt'] ?? ''}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
        );
      },
    );
  }
}
