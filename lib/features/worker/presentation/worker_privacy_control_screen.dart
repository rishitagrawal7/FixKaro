import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/worker_repository.dart';

class WorkerPrivacyControlScreen extends StatefulWidget {
  const WorkerPrivacyControlScreen({super.key});

  @override
  State<WorkerPrivacyControlScreen> createState() => _WorkerPrivacyControlScreenState();
}

class _WorkerPrivacyControlScreenState extends State<WorkerPrivacyControlScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic> _privacySettings = {};
  Map<String, dynamic> _dataSummary = {};

  static const Color primaryBlue = Color(0xFF1976D2);
  static const Color successGreen = FixKaroDesignSystem.successGreen;
  static const Color accentRed = FixKaroDesignSystem.errorRose;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final results = await Future.wait([
      _repository.fetchPrivacySettings(),
      _repository.fetchStoredDataSummary(),
    ]);
    if (mounted) {
      setState(() {
        _privacySettings = results[0];
        _dataSummary = results[1];
        _isLoading = false;
      });
    }
  }

  Future<void> _updateSetting(String key, dynamic value) async {
    final updated = Map<String, dynamic>.from(_privacySettings);
    updated[key] = value;
    setState(() => _privacySettings = updated);

    await _repository.updatePrivacySettings(
      profileVisibility: key == 'profileVisibility' ? value as String : null,
      customerContactVisibility: key == 'customerContactVisibility' ? value as String : null,
      locationSharingStatus: key == 'locationSharingStatus' ? value as String : null,
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Privacy preferences updated successfully'),
          duration: Duration(seconds: 1),
        ),
      );
    }
  }

  Future<void> _requestDataArchive() async {
    final res = await _repository.requestDataArchive();
    if (mounted) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Data Archive Requested'),
          content: Text(
            res['message'] ??
                'Your personal data archive export has been scheduled. You will receive a secure download link via SMS within 24 hours.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );
    }
  }

  void _showDeactivationDialog() {
    final confirmController = TextEditingController();
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Deactivate / Delete Account',
          style: TextStyle(color: accentRed, fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Are you sure you want to delete your partner account? This action has the following consequences:',
                style: TextStyle(fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 8),
              const Text('• All scheduled jobs and active shifts will be cancelled.', style: TextStyle(fontSize: 12, color: Colors.grey)),
              const Text('• Any unwithdrawn wallet balance will be held for final settlement.', style: TextStyle(fontSize: 12, color: Colors.grey)),
              const Text('• You will lose your verified partner ratings and badges.', style: TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 16),
              const Text('Reason for leaving (Optional):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              TextField(
                controller: reasonController,
                decoration: const InputDecoration(
                  hintText: 'e.g. Relocating, career switch...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Type "DELETE" in capital letters to confirm:',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: accentRed),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: confirmController,
                decoration: const InputDecoration(
                  hintText: 'DELETE',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: accentRed),
            onPressed: () async {
              if (confirmController.text.trim().toUpperCase() != 'DELETE') {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please type DELETE to confirm deactivation')),
                );
                return;
              }
              Navigator.pop(ctx);
              final success = await _repository.deactivateAccount(
                'DELETE',
                reason: reasonController.text.trim(),
              );
              if (success && mounted) {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
            },
            child: const Text('Permanently Deactivate', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = List<String>.from((_dataSummary['storedCategories'] as List?) ?? []);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacy & Data Control Center'),
        backgroundColor: Colors.white,
        foregroundColor: FixKaroTheme.carbonBlack,
        elevation: 0.5,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _sectionHeader('Account Privacy & Sharing'),
                Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.visibility_outlined, color: primaryBlue),
                        title: const Text('Public Profile Visibility', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        subtitle: Text(
                          _privacySettings['profileVisibility'] == 'PUBLIC'
                              ? 'Visible to nearby customers searching for services'
                              : 'Hidden from public directory',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: DropdownButton<String>(
                          value: _privacySettings['profileVisibility'] ?? 'PUBLIC',
                          underline: const SizedBox(),
                          items: const [
                            DropdownMenuItem(value: 'PUBLIC', child: Text('Public')),
                            DropdownMenuItem(value: 'CUSTOMERS_ONLY', child: Text('Customers Only')),
                            DropdownMenuItem(value: 'PRIVATE', child: Text('Private')),
                          ],
                          onChanged: (val) {
                            if (val != null) _updateSetting('profileVisibility', val);
                          },
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.phone_forwarded, color: primaryBlue),
                        title: const Text('Customer Calling Privacy', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        subtitle: Text(
                          _privacySettings['customerContactVisibility'] == 'MASKED_RELAY'
                              ? 'Virtual Cloud Masking enabled (Personal number hidden)'
                              : 'Direct mobile number',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: DropdownButton<String>(
                          value: _privacySettings['customerContactVisibility'] ?? 'MASKED_RELAY',
                          underline: const SizedBox(),
                          items: const [
                            DropdownMenuItem(value: 'MASKED_RELAY', child: Text('Masked Relay')),
                            DropdownMenuItem(value: 'DIRECT', child: Text('Direct Mobile')),
                          ],
                          onChanged: (val) {
                            if (val != null) _updateSetting('customerContactVisibility', val);
                          },
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.location_searching, color: primaryBlue),
                        title: const Text('Live Location Sharing', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        subtitle: Text(
                          _privacySettings['locationSharingStatus'] ?? 'PRECISE_EN_ROUTE_ONLY',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: DropdownButton<String>(
                          value: _privacySettings['locationSharingStatus'] ?? 'PRECISE_EN_ROUTE_ONLY',
                          underline: const SizedBox(),
                          items: const [
                            DropdownMenuItem(value: 'PRECISE_EN_ROUTE_ONLY', child: Text('En Route Only')),
                            DropdownMenuItem(value: 'ALWAYS_ON_JOB', child: Text('Always On Job')),
                            DropdownMenuItem(value: 'DISABLED', child: Text('Disabled')),
                          ],
                          onChanged: (val) {
                            if (val != null) _updateSetting('locationSharingStatus', val);
                          },
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                _sectionHeader('What Information FixKaro Stores'),
                Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'We store only the minimum data required to match you with nearby customers and process payouts:',
                          style: TextStyle(fontSize: 13, color: FixKaroTheme.mutedText),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _statChip('Jobs Completed', '${_dataSummary['jobHistoryRecords'] ?? 124}'),
                            _statChip('Earnings Ledger', '${_dataSummary['earningsTransactions'] ?? 86}'),
                            _statChip('Payout Accounts', '${_dataSummary['payoutAccountsRegistered'] ?? 1}'),
                            _statChip('KYC Records', '${_dataSummary['kycDocumentsStored'] ?? 2}'),
                          ],
                        ),
                        const SizedBox(height: 14),
                        ...categories.map((cat) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle, size: 14, color: successGreen),
                              const SizedBox(width: 8),
                              Expanded(child: Text(cat, style: const TextStyle(fontSize: 12))),
                            ],
                          ),
                        )),
                        const Divider(height: 24),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _requestDataArchive,
                            icon: const Icon(Icons.download_for_offline, size: 18),
                            label: const Text('Download My Data Archive (JSON/ZIP)'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                _sectionHeader('Device System Permissions'),
                Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Column(
                    children: [
                      _permissionTile(Icons.camera_alt_outlined, 'Camera', 'Required for work proof & invoice receipts', true),
                      const Divider(height: 1),
                      _permissionTile(Icons.location_on_outlined, 'Location', 'Required for job dispatch matching & navigation', true),
                      const Divider(height: 1),
                      _permissionTile(Icons.notifications_none, 'Notifications', 'Required for urgent customer job alerts', true),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                _sectionHeader('Danger Zone'),
                Card(
                  color: Colors.red.shade50.withValues(alpha: 0.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Colors.red.shade200),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Deactivate Partner Account',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: accentRed),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Permanently deactivate your partner membership, remove dispatch availability, and delete stored personal identifiers.',
                          style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                        ),
                        const SizedBox(height: 14),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accentRed,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: _showDeactivationDialog,
                          icon: const Icon(Icons.delete_forever, size: 18),
                          label: const Text('Deactivate / Delete Account'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 30),
              ],
            ),
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: FixKaroTheme.mutedText),
      ),
    );
  }

  Widget _statChip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text('$label: $value', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
    );
  }

  Widget _permissionTile(IconData icon, String title, String subtitle, bool isGranted) {
    return ListTile(
      leading: Icon(icon, color: primaryBlue),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isGranted ? Colors.green.shade50 : Colors.red.shade50,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          isGranted ? 'Allowed' : 'Denied',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: isGranted ? Colors.green.shade800 : Colors.red.shade800,
          ),
        ),
      ),
    );
  }
}
