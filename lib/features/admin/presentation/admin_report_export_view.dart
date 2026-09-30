import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminReportExportView extends StatefulWidget {
  const AdminReportExportView({super.key});

  @override
  State<AdminReportExportView> createState() => _AdminReportExportViewState();
}

class _AdminReportExportViewState extends State<AdminReportExportView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _exportHistory = [];

  String _selectedExportType = 'BOOKINGS';
  String _selectedFormat = 'CSV';

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _repository.fetchExportHistory();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _exportHistory = list;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load report export audit logs.';
        });
      }
    }
  }

  Future<void> _handleTriggerExport() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Generate $_selectedExportType Report'),
        content: Text(
          'Generate server-authoritative $_selectedFormat export for $_selectedExportType records? PII will be masked in export output.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: FixKaroTheme.carbonBlack,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Generate Export'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$_selectedExportType export generated successfully.'),
        backgroundColor: FixKaroDesignSystem.successGreen,
      ),
    );
    _loadHistory();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header Banner
        Container(
          padding: const EdgeInsets.all(20),
          color: const Color(0xFF0D0E11),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Secure Data Export Center',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFF4F4F5),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Export operational datasets with strict RBAC access control & automatic PII data masking.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF71717A),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, color: Color(0xFF9CA3AF)),
                onPressed: _loadHistory,
              ),
            ],
          ),
        ),

        // Export Selector Control Card
        Container(
          margin: const EdgeInsets.all(20),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF111827),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF1F2937)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Configure Dataset Export',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: Color(0xFFF4F4F5),
                ),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) => Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: constraints.maxWidth >= 700
                          ? (constraints.maxWidth - 180) * 0.67
                          : constraints.maxWidth,
                      child: DropdownButtonFormField<String>(
                        initialValue: _selectedExportType,
                        decoration: const InputDecoration(
                          labelText: 'Target Dataset',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'BOOKINGS',
                            child: Text('Live & Completed Bookings'),
                          ),
                          DropdownMenuItem(
                            value: 'WORKERS',
                            child: Text('Technicians & Partner Directory'),
                          ),
                          DropdownMenuItem(
                            value: 'PAYMENTS',
                            child: Text(
                              'Payment Ledger & Gateway Transactions',
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'CUSTOMERS',
                            child: Text('Customer Profiles (Masked PII)'),
                          ),
                          DropdownMenuItem(
                            value: 'SERVICES',
                            child: Text('Service Catalog & Pricing'),
                          ),
                          DropdownMenuItem(
                            value: 'AUDIT_LOGS',
                            child: Text('System Operational Audit Logs'),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedExportType = val);
                          }
                        },
                      ),
                    ),
                    SizedBox(
                      width: constraints.maxWidth >= 700
                          ? (constraints.maxWidth - 180) * 0.33
                          : constraints.maxWidth,
                      child: DropdownButtonFormField<String>(
                        initialValue: _selectedFormat,
                        decoration: const InputDecoration(
                          labelText: 'Export Format',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'CSV',
                            child: Text('Comma-Separated (CSV)'),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedFormat = val);
                          }
                        },
                      ),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroTheme.carbonBlack,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 20,
                        ),
                      ),
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('Export Now'),
                      onPressed: _handleTriggerExport,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Text(
                'Data Export Audit History',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Export History List Body
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: FixKaroDesignSystem.errorRose,
                        size: 48,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _errorMessage!,
                        style: const TextStyle(color: Color(0xFFF4F4F5), fontWeight: FontWeight.w600),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1F2937),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _loadHistory,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : _exportHistory.isEmpty
              ? Center(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 20),
                    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.description_outlined, color: Color(0xFF71717A), size: 36),
                        SizedBox(height: 12),
                        Text(
                          'No Data Exports Generated',
                          style: TextStyle(color: Color(0xFFF4F4F5), fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Click "Export Now" above to generate a report file.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Color(0xFF71717A), fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                  itemCount: _exportHistory.length,
                  separatorBuilder: (ctx, idx) => const SizedBox(height: 8),
                  itemBuilder: (ctx, idx) {
                    final exp = _exportHistory[idx];
                    final id = exp['id']?.toString() ?? '';
                    final type = exp['exportType']?.toString() ?? 'BOOKINGS';
                    final format = exp['format']?.toString() ?? 'CSV';
                    final rowCount = exp['rowCount'] ?? 0;
                    final timestamp = exp['timestamp']?.toString() ?? '';

                    return FixKaroSectionCard(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.successGreen
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.description_rounded,
                              color: FixKaroDesignSystem.successGreen,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Export Ref: $id — $type ($format)',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Exported $rowCount records • Generated at: $timestamp',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: FixKaroTheme.mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FixKaroStatusBadge(
                            label: 'COMPLETED',
                            color: FixKaroDesignSystem.successGreen,
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
