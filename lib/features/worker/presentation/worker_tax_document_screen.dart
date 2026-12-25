import 'package:flutter/material.dart';
import '../../../core/network/user_message.dart';
import '../data/worker_repository.dart';
import '../../../core/services/localization_service.dart';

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
        _error = userMessage(e, fallbackKey: 'worker.data_unavailable');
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
        title: Text(tr('worker.common.tax_gst_document_center')),
        elevation: 0,
        actions: [
          IconButton(
            tooltip: tr('worker.tax_document.refresh'),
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
              Text(tr('worker.tax_document.failed_to_load_tax', {'error': _error})),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadData,
                child: Text(tr('worker.tax_document.try_again')),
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
    final pan = _taxData?['panNumber'] ?? tr('worker.tax.not_linked');
    final workerName = _taxData?['workerName'] ?? tr('worker.tax.partner');
    final complianceNote = _taxData?['complianceNote'] ??
        tr('worker.tax_document.tds_deducted_under_section');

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
                        tr('worker.tax_document.pan_pan_status_verified', {'pan': pan}),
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
            Text(
              tr('worker.tax_document.select_financial_year'),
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
                      tr('worker.tax_document.fy_selectedyear_statement', {'selectedYear': _selectedYear ?? "2025-26"}),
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
                      child: Text(
                        tr('worker.tax_document.audited'),
                        style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    )
                  ],
                ),
                const Divider(color: Colors.white24, height: 24),
                _buildStatRow(tr('worker.tax.gross_value'), '₹${currentYearSummary['grossServiceEarnings'] ?? 0}'),
                _buildStatRow(tr('worker.tax.platform_fee'), '- ₹${currentYearSummary['platformFeeDeducted'] ?? 0}'),
                _buildStatRow(tr('worker.tax.tds'), '- ₹${currentYearSummary['tdsDeducted'] ?? 0}'),
                const Divider(color: Colors.white24, height: 24),
                _buildStatRow(
                  tr('worker.tax_document.net_paid_out_to'),
                  '₹${currentYearSummary['netPaidOut'] ?? 0}',
                  isHighlight: true,
                ),
                const SizedBox(height: 8),
                Text(
                  tr('worker.tax_document.completed_jobs', {'count': currentYearSummary['completedJobsCount'] ?? 0}),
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
                label: Text(tr('worker.tax_document.download_form_26as_tds')),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        tr('worker.tax_document.authoritative_tax_statement_for', {'selectedYear': _selectedYear}),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: tr('worker.tax_document.share_statement'),
              icon: const Icon(Icons.share),
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(tr('worker.tax_document.tax_statement_ready_for'))),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Monthly Breakdown
        Text(
          tr('worker.tax_document.monthly_earning_tds_breakdown'),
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
        Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text(tr('worker.tax_document.no_detailed_month_data')),
        )
      ];
    }

    return list.map((m) {
      return Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: const Icon(Icons.calendar_today_outlined),
          title: Text(
            m['month']?.toString() ?? tr('worker.tax.month'),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(tr('worker.tax_document.month_jobs_tds', {'jobs': m['jobs'], 'tds': m['tds']})),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                tr('worker.common.rupees_amount', {'amount': m['net']}),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.green),
              ),
              Text(tr('worker.tax_document.net_paid'), style: TextStyle(fontSize: 11, color: Colors.grey)),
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
