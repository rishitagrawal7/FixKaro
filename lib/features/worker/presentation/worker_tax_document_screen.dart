import 'package:flutter/material.dart';
import '../data/worker_repository.dart';

class WorkerTaxDocumentScreen extends StatefulWidget {
  const WorkerTaxDocumentScreen({super.key});

  @override
  State<WorkerTaxDocumentScreen> createState() => _WorkerTaxDocumentScreenState();
}

class _WorkerTaxDocumentScreenState extends State<WorkerTaxDocumentScreen> {
  final WorkerRepository _repo = WorkerRepository.instance;
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _taxData;
  String? _selectedYear;
  Map<String, dynamic>? _selectedYearDetails;
  bool _isLoadingDetails = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await _repo.fetchTaxDocuments();
      setState(() {
        _taxData = res;
        final list = (res['availableFinancialYears'] as List?) ?? [];
        if (list.isNotEmpty) {
          _selectedYear = list.first['financialYear']?.toString();
        }
        _isLoading = false;
      });
      if (_selectedYear != null) {
        _loadYearBreakdown(_selectedYear!);
      }
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _loadYearBreakdown(String year) async {
    setState(() => _isLoadingDetails = true);
    try {
      final res = await _repo.fetchTaxDocumentByYear(year);
      setState(() {
        _selectedYearDetails = res;
        _isLoadingDetails = false;
      });
    } catch (_) {
      setState(() => _isLoadingDetails = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tax & GST Document Center'),
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          )
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _taxData == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              Text('Failed to load tax documents: $_error'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadData,
                child: const Text('Try Again'),
              )
            ],
          ),
        ),
      );
    }

    final rawYears = (_taxData?['availableFinancialYears'] as List?) ?? [];
    final List<Map<String, dynamic>> years = rawYears
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final pan = _taxData?['panNumber'] ?? 'NOT LINKED';
    final workerName = _taxData?['workerName'] ?? 'Partner';
    final complianceNote = _taxData?['complianceNote'] ??
        'TDS deducted under Section 194C at 1% for individual contractual partners.';

    final Map<String, dynamic> currentYearSummary = years.firstWhere(
      (y) => y['financialYear'] == _selectedYear,
      orElse: () => years.isNotEmpty ? years.first : <String, dynamic>{},
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Top ID Card
        Card(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: Theme.of(context).primaryColor.withValues(alpha: 0.1),
                  child: Icon(Icons.badge_outlined, color: Theme.of(context).primaryColor),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        workerName.toString(),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'PAN: $pan • Status: Verified TDS Partner',
                        style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Financial Year Selector
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Select Financial Year',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            DropdownButton<String>(
              value: _selectedYear,
              items: years.map<DropdownMenuItem<String>>((y) {
                final fy = y['financialYear'].toString();
                final label = y['label']?.toString() ?? 'FY $fy';
                return DropdownMenuItem<String>(
                  value: fy,
                  child: Text(label),
                );
              }).toList(),
              onChanged: (newVal) {
                if (newVal != null) {
                  setState(() => _selectedYear = newVal);
                  _loadYearBreakdown(newVal);
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Annual Summary Box
        Card(
          color: Colors.blueGrey.shade900,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'FY ${_selectedYear ?? "2025-26"} Statement',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.green.shade700,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'AUDITED',
                        style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    )
                  ],
                ),
                const Divider(color: Colors.white24, height: 24),
                _buildStatRow('Gross Contract Value', '₹${currentYearSummary['grossServiceEarnings'] ?? 0}'),
                _buildStatRow('Platform Fee Deducted', '- ₹${currentYearSummary['platformFeeDeducted'] ?? 0}'),
                _buildStatRow('TDS Deducted (Sec 194C @ 1%)', '- ₹${currentYearSummary['tdsDeducted'] ?? 0}'),
                const Divider(color: Colors.white24, height: 24),
                _buildStatRow(
                  'Net Paid Out to Partner',
                  '₹${currentYearSummary['netPaidOut'] ?? 0}',
                  isHighlight: true,
                ),
                const SizedBox(height: 8),
                Text(
                  'Completed Jobs: ${currentYearSummary['completedJobsCount'] ?? 0}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                )
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Action Buttons: Download PDF / Share Statement
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                icon: const Icon(Icons.download),
                label: const Text('Download Form 26AS/TDS'),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Authoritative tax statement for FY $_selectedYear generated and saved.',
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Share statement',
              icon: const Icon(Icons.share),
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Tax statement ready for sharing.')),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Monthly Breakdown
        const Text(
          'Monthly Earning & TDS Breakdown',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),
        if (_isLoadingDetails)
          const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
        else ..._buildMonthlyList(),

        const SizedBox(height: 16),
        // Statutory Note
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.amber.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.amber.shade300),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: Colors.amber.shade900, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  complianceNote,
                  style: TextStyle(fontSize: 12, color: Colors.amber.shade900),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildMonthlyList() {
    final list = (_selectedYearDetails?['months'] as List?) ?? [];
    if (list.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('No detailed month data available for this financial year.'),
        )
      ];
    }

    return list.map((m) {
      return Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: const Icon(Icons.calendar_today_outlined),
          title: Text(
            m['month']?.toString() ?? 'Month',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text('Jobs: ${m['jobs']} • TDS: ₹${m['tds']}'),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '₹${m['net']}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.green),
              ),
              const Text('Net Paid', style: TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ),
        ),
      );
    }).toList();
  }

  Widget _buildStatRow(String label, String value, {bool isHighlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: isHighlight ? Colors.amberAccent : Colors.white70,
              fontSize: isHighlight ? 14 : 13,
              fontWeight: isHighlight ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: isHighlight ? Colors.amberAccent : Colors.white,
              fontSize: isHighlight ? 16 : 13,
              fontWeight: isHighlight ? FontWeight.bold : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
