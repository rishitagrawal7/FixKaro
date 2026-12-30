import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

/// Phase 2.5: Controls Tab in Settings Hub
/// Exposes Global Kill Switches, Fee & Commission Config, and Approval Limits.
/// Allows SUPER_ADMIN to adjust platform controls while providing read-only visibility to ADMIN.
class AdminPlatformControlsTab extends StatefulWidget {
  final Map<String, dynamic>? initialControls;
  const AdminPlatformControlsTab({super.key, this.initialControls});

  @override
  State<AdminPlatformControlsTab> createState() => _AdminPlatformControlsTabState();
}

class _AdminPlatformControlsTabState extends State<AdminPlatformControlsTab> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;
  String? _successMessage;

  // Kill switches
  bool _bookingsEnabled = true;
  bool _codEnabled = true;
  bool _couponsEnabled = true;
  bool _expressFeeEnabled = true;
  bool _workerSignupEnabled = true;
  bool _maintenanceMode = false;
  String? _maintenanceMessage;

  // Fees & Commission
  double _commissionPercent = 20.0;
  int _expressFeePaise = 10000;
  int _platformFeePaise = 4900;
  int _cancellationFeePaise = 9900;
  int _cashInHandRiskLimitPaise = 500000;

  // Approval Limits
  int _refundApprovalLimitPaise = 200000;
  int _payoutAdjustmentLimitPaise = 500000;
  int _couponDiscountLimitPaise = 100000;

  bool _isSuperAdmin = false;

  /// Money boxes that do not hold an amount of 0 or more: nothing is saved while there is one.
  final _badAmounts = <String>{};

  @override
  void initState() {
    super.initState();
    _repository.adminContextNotifier.addListener(_onAdminContextUpdated);
    _isSuperAdmin = _repository.adminContextNotifier.value?.isSuperAdmin == true;
    if (widget.initialControls != null) {
      _applyControlsData(widget.initialControls!);
      _isLoading = false;
    } else {
      _loadControls();
    }
  }

  @override
  void dispose() {
    _repository.adminContextNotifier.removeListener(_onAdminContextUpdated);
    super.dispose();
  }

  void _onAdminContextUpdated() {
    final ctxSuper = _repository.adminContextNotifier.value?.isSuperAdmin == true;
    if (mounted && ctxSuper != _isSuperAdmin) {
      setState(() => _isSuperAdmin = ctxSuper);
    }
  }

  void _applyControlsData(Map<String, dynamic> res) {
    _badAmounts.clear();
    _bookingsEnabled = res['bookingsEnabled'] ?? true;
    _codEnabled = res['codEnabled'] ?? true;
    _couponsEnabled = res['couponsEnabled'] ?? true;
    _expressFeeEnabled = res['expressFeeEnabled'] ?? true;
    _workerSignupEnabled = res['workerSignupEnabled'] ?? true;
    _maintenanceMode = res['maintenanceMode'] ?? false;
    _maintenanceMessage = res['maintenanceMessage'];

    _commissionPercent = (res['commissionPercent'] as num?)?.toDouble() ?? 20.0;
    _expressFeePaise = res['expressFeePaise'] ?? 10000;
    _platformFeePaise = res['platformFeePaise'] ?? 4900;
    _cancellationFeePaise = res['cancellationFeePaise'] ?? 9900;
    _cashInHandRiskLimitPaise = res['cashInHandRiskLimitPaise'] ?? 500000;

    _refundApprovalLimitPaise = res['refundApprovalLimitPaise'] ?? 200000;
    _payoutAdjustmentLimitPaise = res['payoutAdjustmentLimitPaise'] ?? 500000;
    _couponDiscountLimitPaise = res['couponDiscountLimitPaise'] ?? 100000;

    _isSuperAdmin = res['isSuperAdmin'] ?? false;
  }

  Future<void> _loadControls() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchPlatformControls();
      if (mounted) {
        if (res != null) {
          setState(() {
            _applyControlsData(res);
            _isLoading = false;
          });
        } else {
          setState(() {
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Failed to load platform controls: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _saveControls() async {
    if (_badAmounts.isNotEmpty) {
      setState(() {
        _successMessage = null;
        _errorMessage = 'Not saved. Enter an amount of 0 or more: ${_badAmounts.join(', ')}';
      });
      return;
    }
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Confirm Founder Control Changes', style: TextStyle(color: Color(0xFFF1F5F9), fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Changes to fees, commission and kill switches will apply to new bookings immediately and create an immutable audit record.',
              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: reasonController,
              style: const TextStyle(color: Color(0xFFF1F5F9)),
              decoration: const InputDecoration(
                labelText: 'Audit Reason *',
                labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                hintText: 'e.g., Seasonal commission adjustment or emergency halt',
                hintStyle: TextStyle(color: Color(0xFF64748B)),
                enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF334155))),
                focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF0EA5E9))),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF94A3B8))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0EA5E9)),
            onPressed: () {
              if (reasonController.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('Save & Apply', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final payload = {
        'bookingsEnabled': _bookingsEnabled,
        'codEnabled': _codEnabled,
        'couponsEnabled': _couponsEnabled,
        'expressFeeEnabled': _expressFeeEnabled,
        'workerSignupEnabled': _workerSignupEnabled,
        'maintenanceMode': _maintenanceMode,
        'maintenanceMessage': _maintenanceMessage,
        'commissionPercent': _commissionPercent,
        'expressFeePaise': _expressFeePaise,
        'platformFeePaise': _platformFeePaise,
        'cancellationFeePaise': _cancellationFeePaise,
        'cashInHandRiskLimitPaise': _cashInHandRiskLimitPaise,
        'refundApprovalLimitPaise': _refundApprovalLimitPaise,
        'payoutAdjustmentLimitPaise': _payoutAdjustmentLimitPaise,
        'couponDiscountLimitPaise': _couponDiscountLimitPaise,
        'reason': reasonController.text.trim(),
      };

      await _repository.updatePlatformControls(payload);

      if (mounted) {
        setState(() {
          _isSaving = false;
          _successMessage = 'Platform controls successfully updated and applied.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = e is Exception ? e.toString().replaceFirst('Exception: ', '') : e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFF0EA5E9)));
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header / Role Banner
          Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Founder Platform Controls',
                    style: TextStyle(color: Color(0xFFF1F5F9), fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isSuperAdmin
                        ? 'Authenticated as SUPER_ADMIN: Full modification privilege'
                        : 'Read-only view (Requires SUPER_ADMIN role to modify controls)',
                    style: TextStyle(
                      color: _isSuperAdmin ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              if (_isSuperAdmin)
                ElevatedButton.icon(
                  onPressed: _isSaving ? null : _saveControls,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0EA5E9),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                  icon: const Icon(Icons.save_rounded, size: 18, color: Colors.white),
                  label: Text(_isSaving ? 'Saving...' : 'Apply Controls', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
            ],
          ),

          if (_successMessage != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFF065F46).withValues(alpha: 0.3), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF10B981))),
              child: Row(children: [
                const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 18),
                const SizedBox(width: 8),
                Text(_successMessage!, style: const TextStyle(color: Color(0xFF10B981), fontSize: 13)),
              ]),
            ),
          ],

          if (_errorMessage != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFF991B1B).withValues(alpha: 0.3), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFEF4444))),
              child: Row(children: [
                const Icon(Icons.error_outline_rounded, color: Color(0xFFEF4444), size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(_errorMessage!, style: const TextStyle(color: Color(0xFFEF4444), fontSize: 13))),
              ]),
            ),
          ],

          const SizedBox(height: 24),

          // 1. GLOBAL KILL SWITCHES
          _buildCard(
            title: 'Global Operational Kill Switches',
            icon: Icons.power_settings_new_rounded,
            iconColor: const Color(0xFFEF4444),
            child: Column(
              children: [
                _buildSwitchTile('Bookings Enabled', 'Enables new customer booking creation across all platforms', _bookingsEnabled, (v) => setState(() => _bookingsEnabled = v)),
                _buildSwitchTile('COD Enabled', 'Allows Cash on Delivery as a valid payment option at checkout', _codEnabled, (v) => setState(() => _codEnabled = v)),
                _buildSwitchTile('Coupons & Promos Enabled', 'Permits coupon discount validation and redemption', _couponsEnabled, (v) => setState(() => _couponsEnabled = v)),
                _buildSwitchTile('Express Priority Fee Enabled', 'Allows ₹100 express priority booking surcharge option', _expressFeeEnabled, (v) => setState(() => _expressFeeEnabled = v)),
                _buildSwitchTile('Worker Signup Enabled', 'Allows new partner workers to register and complete onboarding', _workerSignupEnabled, (v) => setState(() => _workerSignupEnabled = v)),
                _buildSwitchTile('Emergency Maintenance Mode', 'Halts entire platform with custom maintenance banner', _maintenanceMode, (v) => setState(() => _maintenanceMode = v)),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // 2. FEE & COMMISSION CONFIG
          _buildCard(
            title: 'Fee & Commission Configuration',
            icon: Icons.currency_rupee_rounded,
            iconColor: const Color(0xFF10B981),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSliderTile('Worker Commission', '${_commissionPercent.toStringAsFixed(1)}%', _commissionPercent, 5.0, 40.0, (v) => setState(() => _commissionPercent = v)),
                _buildMoneyField('Express Priority Fee (₹)', _expressFeePaise, (paise) => _expressFeePaise = paise),
                _buildMoneyField('Platform Convenience Fee (₹)', _platformFeePaise, (paise) => _platformFeePaise = paise),
                _buildMoneyField('Cancellation Fee (₹)', _cancellationFeePaise, (paise) => _cancellationFeePaise = paise),
                _buildMoneyField('Worker Cash-in-Hand Risk Limit (₹)', _cashInHandRiskLimitPaise, (paise) => _cashInHandRiskLimitPaise = paise),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // 3. APPROVAL LIMITS
          _buildCard(
            title: 'Authorization Thresholds (Approval Engine Routing)',
            icon: Icons.verified_user_rounded,
            iconColor: const Color(0xFFF59E0B),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildMoneyField('Refund Approval Limit (₹)', _refundApprovalLimitPaise, (paise) => _refundApprovalLimitPaise = paise),
                _buildMoneyField('Payout Adjustment Limit (₹)', _payoutAdjustmentLimitPaise, (paise) => _payoutAdjustmentLimitPaise = paise),
                _buildMoneyField('Coupon Discount Limit (₹)', _couponDiscountLimitPaise, (paise) => _couponDiscountLimitPaise = paise),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard({required String title, required IconData icon, required Color iconColor, required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: iconColor, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: const TextStyle(color: Color(0xFFF1F5F9), fontSize: 16, fontWeight: FontWeight.bold))),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _buildSwitchTile(String label, String subtitle, bool value, ValueChanged<bool> onChanged) {
    return Material(
      color: Colors.transparent,
      child: SwitchListTile(
        value: value,
        onChanged: _isSuperAdmin ? onChanged : null,
        activeThumbColor: const Color(0xFF0EA5E9),
        title: Text(label, style: const TextStyle(color: Color(0xFFF1F5F9), fontSize: 14, fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
      ),
    );
  }

  Widget _buildSliderTile(String label, String displayVal, double currentVal, double min, double max, ValueChanged<double> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(color: Color(0xFFF1F5F9), fontSize: 14, fontWeight: FontWeight.w600)),
              Text(displayVal, style: const TextStyle(color: Color(0xFF0EA5E9), fontSize: 14, fontWeight: FontWeight.bold)),
            ],
          ),
          Slider(
            value: currentVal,
            min: min,
            max: max,
            divisions: 35,
            activeColor: const Color(0xFF0EA5E9),
            onChanged: _isSuperAdmin ? onChanged : null,
          ),
        ],
      ),
    );
  }

  /// Shows paise as rupees and hands back what is typed as paise.
  Widget _buildMoneyField(String label, int paise, ValueChanged<int> onPaise) =>
      _buildNumberField(label, rupeesText(paise), (v) {
        final rupees = double.tryParse(v.trim());
        if (rupees == null || !rupees.isFinite || rupees < 0) {
          _badAmounts.add(label);
        } else {
          _badAmounts.remove(label);
          onPaise((rupees * 100).round());
        }
      });

  Widget _buildNumberField(String label, String initialVal, ValueChanged<String> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: TextFormField(
        initialValue: initialVal,
        enabled: _isSuperAdmin,
        keyboardType: TextInputType.number,
        style: const TextStyle(color: Color(0xFFF1F5F9)),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
          enabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF334155))),
          focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF0EA5E9))),
          disabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF1E293B))),
        ),
        onChanged: onChanged,
      ),
    );
  }
}
