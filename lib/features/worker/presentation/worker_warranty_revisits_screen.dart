import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/worker_repository.dart';

class WorkerWarrantyRevisitsScreen extends StatefulWidget {
  const WorkerWarrantyRevisitsScreen({super.key});

  @override
  State<WorkerWarrantyRevisitsScreen> createState() => _WorkerWarrantyRevisitsScreenState();
}

class _WorkerWarrantyRevisitsScreenState extends State<WorkerWarrantyRevisitsScreen>
    with SingleTickerProviderStateMixin {
  final WorkerRepository _repository = WorkerRepository.instance;
  late final TabController _tabController;

  static const Color primaryBlue = Color(0xFF1976D2);
  static const Color successGreen = FixKaroDesignSystem.successGreen;
  static const Color accentRed = FixKaroDesignSystem.errorRose;

  bool _isLoading = true;
  List<Map<String, dynamic>> _warranties = [];
  List<Map<String, dynamic>> _revisits = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final results = await Future.wait([
      _repository.fetchWarranties(),
      _repository.fetchWarrantyRevisits(),
    ]);
    if (mounted) {
      setState(() {
        _warranties = results[0];
        _revisits = results[1];
        _isLoading = false;
      });
    }
  }

  Future<void> _updateStatus(String revisitId, String newStatus, {String? invalidReason}) async {
    final success = await _repository.updateWarrantyRevisitStatus(
      revisitId,
      newStatus,
      invalidReason: invalidReason,
    );
    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Warranty revisit status updated to $newStatus'),
          backgroundColor: successGreen,
        ),
      );
      _loadData();
    }
  }

  void _showReportInvalidDialog(String revisitId) {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Report Invalid Warranty'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Specify why this revisit does not qualify under the original service warranty (e.g., third-party tampering, new unrelated issue, physical damage):',
              style: TextStyle(fontSize: 13, color: FixKaroTheme.mutedText),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Enter reason for invalid warranty...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: accentRed),
            onPressed: () {
              final reason = reasonController.text.trim();
              if (reason.isEmpty) return;
              Navigator.pop(ctx);
              _updateStatus(revisitId, 'INVALID_WARRANTY', invalidReason: reason);
            },
            child: const Text('Submit Report', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Warranty & Revisits'),
        backgroundColor: Colors.white,
        foregroundColor: FixKaroTheme.carbonBlack,
        elevation: 0.5,
        bottom: TabBar(
          controller: _tabController,
          labelColor: primaryBlue,
          unselectedLabelColor: FixKaroTheme.mutedText,
          indicatorColor: primaryBlue,
          tabs: [
            Tab(text: 'Revisits (${_revisits.length})'),
            Tab(text: 'Warranties (${_warranties.length})'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildRevisitsTab(),
                _buildWarrantiesTab(),
              ],
            ),
    );
  }

  Widget _buildRevisitsTab() {
    if (_revisits.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle_outline, size: 64, color: successGreen),
              SizedBox(height: 12),
              Text(
                'No Pending Revisits',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text(
                'Great job! All your completed warranty services are running smoothly.',
                textAlign: TextAlign.center,
                style: TextStyle(color: FixKaroTheme.mutedText),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _revisits.length,
        itemBuilder: (context, index) {
          final item = _revisits[index];
          final status = item['revisitStatus'] as String? ?? 'REQUESTED';
          final isRequested = status == 'REQUESTED';
          final isAccepted = status == 'ACCEPTED';
          final isVisited = status == 'VISITED';
          final isCompleted = status == 'COMPLETED';
          final isInvalid = status == 'INVALID_WARRANTY';

          Color statusBg = Colors.blue.shade50;
          Color statusText = Colors.blue.shade800;
          if (isCompleted) {
            statusBg = Colors.green.shade50;
            statusText = Colors.green.shade800;
          } else if (isInvalid) {
            statusBg = Colors.red.shade50;
            statusText = Colors.red.shade800;
          } else if (isVisited) {
            statusBg = Colors.orange.shade50;
            statusText = Colors.orange.shade800;
          }

          return Card(
            margin: const EdgeInsets.only(bottom: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.grey.shade200),
            ),
            elevation: 1,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          item['serviceName'] ?? 'Warranty Service',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: FixKaroTheme.carbonBlack,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: statusBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          status.replaceAll('_', ' '),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: statusText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Linked Booking ID: ${item['originalBookingId']}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: primaryBlue,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.person_outline, size: 14, color: FixKaroTheme.mutedText),
                      const SizedBox(width: 4),
                      Text(
                        item['customerName'] ?? 'Customer',
                        style: const TextStyle(fontSize: 13, color: FixKaroTheme.mutedText),
                      ),
                      const SizedBox(width: 12),
                      const Icon(Icons.shield_outlined, size: 14, color: FixKaroTheme.mutedText),
                      const SizedBox(width: 4),
                      Text(
                        'Warranty until ${item['warrantyExpiry'] ?? 'N/A'}',
                        style: const TextStyle(fontSize: 13, color: FixKaroTheme.mutedText),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  const Text(
                    'Customer Reported Issue:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Text(
                      item['customerIssue'] ?? 'No issue description provided.',
                      style: const TextStyle(fontSize: 13, color: FixKaroTheme.carbonBlack),
                    ),
                  ),
                  if (item['invalidReason'] != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Invalid Reason: ${item['invalidReason']}',
                      style: const TextStyle(fontSize: 12, color: accentRed, fontStyle: FontStyle.italic),
                    ),
                  ],
                  const SizedBox(height: 14),
                  if (!isCompleted && !isInvalid)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (isRequested)
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryBlue,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            ),
                            icon: const Icon(Icons.thumb_up, size: 16),
                            label: const Text('Accept Revisit'),
                            onPressed: () => _updateStatus(item['id'], 'ACCEPTED'),
                          ),
                        if (isAccepted)
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.orange.shade700,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            ),
                            icon: const Icon(Icons.directions_walk, size: 16),
                            label: const Text('Mark Visited'),
                            onPressed: () => _updateStatus(item['id'], 'VISITED'),
                          ),
                        if (isVisited)
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: successGreen,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            ),
                            icon: const Icon(Icons.check, size: 16),
                            label: const Text('Complete Revisit'),
                            onPressed: () => _updateStatus(item['id'], 'COMPLETED'),
                          ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: accentRed,
                            side: const BorderSide(color: accentRed),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          ),
                          icon: const Icon(Icons.report_problem_outlined, size: 16),
                          label: const Text('Report Invalid'),
                          onPressed: () => _showReportInvalidDialog(item['id']),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildWarrantiesTab() {
    if (_warranties.isEmpty) {
      return const Center(child: Text('No service warranties on record.'));
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _warranties.length,
        itemBuilder: (context, index) {
          final w = _warranties[index];
          final isActive = w['status'] == 'ACTIVE';

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: ListTile(
              contentPadding: const EdgeInsets.all(14),
              leading: CircleAvatar(
                backgroundColor: isActive ? Colors.green.shade50 : Colors.grey.shade100,
                child: Icon(
                  isActive ? Icons.verified_user : Icons.schedule,
                  color: isActive ? successGreen : Colors.grey,
                ),
              ),
              title: Text(
                w['serviceName'] ?? 'Service',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 4),
                  Text('Booking: ${w['bookingId']} • Completed: ${w['completionDate']}'),
                  const SizedBox(height: 2),
                  Text(
                    'Warranty: ${w['warrantyDays']} Days (Expires ${w['warrantyExpiry']})',
                    style: TextStyle(
                      color: isActive ? successGreen : Colors.grey,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isActive ? Colors.green.shade50 : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isActive ? 'Active' : 'Expired',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isActive ? Colors.green.shade800 : Colors.grey.shade700,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
