import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminSecurityRiskView extends StatefulWidget {
  const AdminSecurityRiskView({super.key});

  @override
  State<AdminSecurityRiskView> createState() => _AdminSecurityRiskViewState();
}

class _AdminSecurityRiskViewState extends State<AdminSecurityRiskView> with SingleTickerProviderStateMixin {
  final AdminRepository _repository = AdminRepository.instance;
  late TabController _tabController;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _riskQueue = [];
  List<Map<String, dynamic>> _complianceQueue = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadRiskData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadRiskData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final riskRes = await _repository.fetchRiskQueue();
      final complianceRes = await _repository.fetchComplianceExpiryQueue();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _riskQueue = riskRes;
        _complianceQueue = complianceRes;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load security & compliance queues.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header
        Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Security, Risk Operations & Compliance Desk', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                    const SizedBox(height: 4),
                    const Text('Monitor abnormal activity flags & upcoming document/certification expiries.', style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                  ],
                ),
              ),
              IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadRiskData),
            ],
          ),
        ),

        // Tab Bar
        Container(
          color: const Color(0xFF0D0E12),
          child: TabBar(
            controller: _tabController,
            labelColor: const Color(0xFFD5B572),
            unselectedLabelColor: const Color(0xFF9CA3AF),
            indicatorColor: const Color(0xFFD5B572),
            tabs: [
              Tab(text: 'Suspicious Risk Queue (${_riskQueue.length})'),
              Tab(text: 'Document Expiry Queue (${_complianceQueue.length})'),
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0xFF1F2937)),

        // Tab Views
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 48),
                          const SizedBox(height: 12),
                          Text(_errorMessage!),
                          const SizedBox(height: 16),
                          ElevatedButton(onPressed: _loadRiskData, child: const Text('Retry')),
                        ],
                      ),
                    )
                  : TabBarView(
                  controller: _tabController,
                  children: [
                    // Tab 1: Risk Review Queue
                    _riskQueue.isEmpty
                        ? const Center(child: FixKaroEmptyState(title: 'Risk Queue Clear', description: 'No suspicious activity flags detected.'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(20),
                            itemCount: _riskQueue.length,
                            separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                            itemBuilder: (ctx, idx) {
                              final item = _riskQueue[idx];
                              final level = item['riskLevel']?.toString() ?? 'HIGH';
                              final reason = item['reason']?.toString() ?? '';
                              final entityType = item['entityType']?.toString() ?? '';
                              final entityId = item['entityId']?.toString() ?? '';

                              Color levelColor = FixKaroDesignSystem.errorRose;
                              if (level == 'MEDIUM') levelColor = Colors.amber;

                              return FixKaroSectionCard(
                                padding: const EdgeInsets.all(16),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: levelColor.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Icon(Icons.security_rounded, color: levelColor, size: 20),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('$entityType ID: $entityId — $reason', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                          const SizedBox(height: 2),
                                          Text('Status: ${item['status']} • Flagged at: ${item['flaggedAt']}', style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF))),
                                        ],
                                      ),
                                    ),
                                    FixKaroStatusBadge(label: '$level RISK', color: levelColor),
                                  ],
                                ),
                              );
                            },
                          ),

                    // Tab 2: Compliance Expiry Queue
                    _complianceQueue.isEmpty
                        ? const Center(child: FixKaroEmptyState(title: 'No Compliance Expiries', description: 'All partner documents valid.'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(20),
                            itemCount: _complianceQueue.length,
                            separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                            itemBuilder: (ctx, idx) {
                              final d = _complianceQueue[idx];
                              final worker = d['workerName']?.toString() ?? 'Technician';
                              final docType = d['documentType']?.toString() ?? 'DOCUMENT';
                              final days = d['daysRemaining'] ?? 14;

                              return FixKaroSectionCard(
                                padding: const EdgeInsets.all(16),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: Colors.amber.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Icon(Icons.badge_rounded, color: Colors.amber, size: 20),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('$worker — $docType', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                          const SizedBox(height: 2),
                                          Text('Expires in $days days (${d['expiresAt']})', style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF))),
                                        ],
                                      ),
                                    ),
                                    FixKaroStatusBadge(label: '$days DAYS LEFT', color: Colors.amber),
                                  ],
                                ),
                              );
                            },
                          ),
                  ],
                ),
        ),
      ],
    );
  }
}
