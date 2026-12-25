import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminPlatformSettingsView extends StatefulWidget {
  const AdminPlatformSettingsView({super.key});

  @override
  State<AdminPlatformSettingsView> createState() => _AdminPlatformSettingsViewState();
}

class _AdminPlatformSettingsViewState extends State<AdminPlatformSettingsView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _settings;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchPlatformSettings();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _settings = res;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load centralized platform settings.';
        });
      }
    }
  }

  Future<void> _editGeneralSettings() async {
    final gen = _settings?['general'] as Map<String, dynamic>? ?? {};
    final nameCtrl = TextEditingController(text: gen['platformName']?.toString() ?? 'FixKaro');
    final contactCtrl = TextEditingController(text: gen['supportContact']?.toString() ?? '');
    final emailCtrl = TextEditingController(text: gen['supportEmail']?.toString() ?? '');
    bool maintenance = gen['maintenanceMode'] == true;

    final updated = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('General Platform Settings'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Platform Name', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              TextField(controller: contactCtrl, decoration: const InputDecoration(labelText: 'Support Contact Phone', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Support Email', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              SwitchListTile(
                title: const Text('Global Maintenance Mode'),
                subtitle: const Text('Pause new customer booking creation during maintenance windows'),
                value: maintenance,
                onChanged: (val) => setModalState(() => maintenance = val),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save Settings'),
            ),
          ],
        ),
      ),
    );

    if (updated != true || !mounted) return;

    final ok = await _repository.updatePlatformSettings({
      'general': {
        'platformName': nameCtrl.text.trim(),
        'supportContact': contactCtrl.text.trim(),
        'supportEmail': emailCtrl.text.trim(),
        'maintenanceMode': maintenance,
      }
    });

    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('General settings updated.'), backgroundColor: FixKaroDesignSystem.successGreen));
      _loadSettings();
    }
  }

  Future<void> _editFinanceSettings() async {
    final fin = _settings?['finance'] as Map<String, dynamic>? ?? {};
    final commCtrl = TextEditingController(text: (fin['platformCommissionPercent'] ?? 15.0).toString());
    final gstCtrl = TextEditingController(text: (fin['gstPercent'] ?? 18.0).toString());
    final minPayoutCtrl = TextEditingController(text: (((fin['minPayoutThresholdPaise'] ?? 50000) as num) / 100).toStringAsFixed(0));

    final updated = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Finance & Commission Configuration'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: commCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Platform Commission (%)', suffixText: '%', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: gstCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'GST Tax Rate (%)', suffixText: '%', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: minPayoutCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Minimum Worker Payout Threshold (₹)', prefixText: '₹ ', border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Apply Financial Rules'),
          ),
        ],
      ),
    );

    if (updated != true || !mounted) return;

    if (!adminNumbersOk(context, decimal: {'Platform Commission': commCtrl, 'GST Tax Rate': gstCtrl, 'Minimum Worker Payout': minPayoutCtrl})) return;
    final comm = double.parse(commCtrl.text.trim());
    final gst = double.parse(gstCtrl.text.trim());
    final minPayoutRupees = double.parse(minPayoutCtrl.text.trim());

    final ok = await _repository.updatePlatformSettings({
      'finance': {
        'platformCommissionPercent': comm,
        'gstPercent': gst,
        'minPayoutThresholdPaise': (minPayoutRupees * 100).round(),
      }
    });

    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Finance configuration updated.'), backgroundColor: FixKaroDesignSystem.successGreen));
      _loadSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 48),
            const SizedBox(height: 12),
            Text(_errorMessage!, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadSettings, child: const Text('Retry')),
          ],
        ),
      );
    }

    final s = _settings ?? {};
    final general = s['general'] as Map<String, dynamic>? ?? {};
    final booking = s['booking'] as Map<String, dynamic>? ?? {};
    final worker = s['workerOperations'] as Map<String, dynamic>? ?? {};
    final finance = s['finance'] as Map<String, dynamic>? ?? {};
    final customer = s['customer'] as Map<String, dynamic>? ?? {};
    final security = s['security'] as Map<String, dynamic>? ?? {};
    final lastUpdated = s['lastUpdated']?.toString() ?? 'N/A';

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Centralized Platform Settings Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('Server-authoritative system parameters • Last updated: $lastUpdated', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
            IconButton(icon: const Icon(Icons.refresh_rounded, color: Colors.white), onPressed: _loadSettings),
          ],
        ),
        const SizedBox(height: 24),

        // Grid of Settings Cards
        LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 900;

            final cardGeneral = _buildSettingsCard(
              title: 'General & Support',
              icon: Icons.tune_rounded,
              color: const Color(0xFF3B82F6),
              onEdit: _editGeneralSettings,
              items: [
                _buildCardRow('Platform Name', general['platformName']?.toString() ?? 'FixKaro'),
                _buildCardRow('Support Helpline', general['supportContact']?.toString() ?? 'N/A'),
                _buildCardRow('Support Email', general['supportEmail']?.toString() ?? 'N/A'),
                _buildCardRow('Maintenance Mode', general['maintenanceMode'] == true ? '🔴 ENABLED' : '🟢 DISABLED'),
              ],
            );

            final cardFinance = _buildSettingsCard(
              title: 'Finance & Tax Rules',
              icon: Icons.account_balance_rounded,
              color: const Color(0xFF10B981),
              onEdit: _editFinanceSettings,
              items: [
                _buildCardRow('Platform Commission', '${finance['platformCommissionPercent'] ?? 15}%'),
                _buildCardRow('GST Tax Rate', '${finance['gstPercent'] ?? 18}%'),
                _buildCardRow('Min Payout Threshold', '₹${(((finance['minPayoutThresholdPaise'] ?? 50000) as num) / 100).toStringAsFixed(0)}'),
              ],
            );

            final cardBooking = _buildSettingsCard(
              title: 'Booking Rules',
              icon: Icons.calendar_month_rounded,
              color: const Color(0xFFF59E0B),
              items: [
                _buildCardRow('Min Advance Time', '${booking['minAdvanceBookingMinutes'] ?? 60} mins'),
                _buildCardRow('Slot Duration', '${booking['bookingSlotDurationMinutes'] ?? 60} mins'),
                _buildCardRow('Max Advance Window', '${booking['maxAdvanceBookingDays'] ?? 30} days'),
              ],
            );

            final cardWorker = _buildSettingsCard(
              title: 'Worker Operations',
              icon: Icons.engineering_rounded,
              color: const Color(0xFF8B5CF6),
              items: [
                _buildCardRow('Assignment Timeout', '${worker['workerAssignmentTimeoutSeconds'] ?? 180} secs'),
                _buildCardRow('Acceptance Response', '${worker['workerResponseTimeoutSeconds'] ?? 60} secs'),
                _buildCardRow('Max Concurrent Jobs', '${worker['maxConcurrentJobsPerWorker'] ?? 2} active'),
              ],
            );

            final cardCustomer = _buildSettingsCard(
              title: 'Customer Policy',
              icon: Icons.verified_user_rounded,
              color: const Color(0xFFEC4899),
              items: [
                _buildCardRow('Cancellation Window', '${customer['freeCancellationWindowMinutes'] ?? 30} mins'),
                _buildCardRow('Service Warranty', '${customer['serviceWarrantyDays'] ?? 30} days'),
              ],
            );

            final cardSecurity = _buildSettingsCard(
              title: 'Operational Security',
              icon: Icons.shield_rounded,
              color: const Color(0xFF6366F1),
              items: [
                _buildCardRow('Admin Session Expiry', '${security['sessionTimeoutHours'] ?? 24} hours'),
                _buildCardRow('Withdrawal OTP Required', security['requireOtpForWithdrawals'] == true ? 'YES' : 'NO'),
                _buildCardRow('Strict PIN Code Check', security['strictPincodeEnforcement'] == true ? 'ACTIVE' : 'OFF'),
              ],
            );

            if (isNarrow) {
              return Column(
                children: [
                  cardGeneral, const SizedBox(height: 16),
                  cardFinance, const SizedBox(height: 16),
                  cardBooking, const SizedBox(height: 16),
                  cardWorker, const SizedBox(height: 16),
                  cardCustomer, const SizedBox(height: 16),
                  cardSecurity,
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Column(children: [cardGeneral, const SizedBox(height: 16), cardBooking, const SizedBox(height: 16), cardCustomer])),
                const SizedBox(width: 16),
                Expanded(child: Column(children: [cardFinance, const SizedBox(height: 16), cardWorker, const SizedBox(height: 16), cardSecurity])),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildSettingsCard({required String title, required IconData icon, required Color color, VoidCallback? onEdit, required List<Widget> items}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1F2937)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(icon, color: color, size: 20),
                  const SizedBox(width: 10),
                  Text(title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
              if (onEdit != null)
                IconButton(
                  icon: const Icon(Icons.edit_rounded, color: Color(0xFF9CA3AF), size: 18),
                  onPressed: onEdit,
                  tooltip: 'Edit Parameters',
                ),
            ],
          ),
          const Divider(color: Color(0xFF1F2937), height: 24),
          ...items,
        ],
      ),
    );
  }

  Widget _buildCardRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }
}
