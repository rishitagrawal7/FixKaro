import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminCouponsView extends StatefulWidget {
  const AdminCouponsView({super.key});

  @override
  State<AdminCouponsView> createState() => _AdminCouponsViewState();
}

class _AdminCouponsViewState extends State<AdminCouponsView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _coupons = [];
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadCoupons();
  }

  Future<void> _loadCoupons() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _repository.fetchAdminCoupons();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _coupons = list;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load promotional coupons.';
        });
      }
    }
  }

  void _showCreateDialog() {
    final codeCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final valueCtrl = TextEditingController();
    final minOrderCtrl = TextEditingController(text: '0');
    final maxDiscountCtrl = TextEditingController();
    final limitCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    String type = 'FLAT';
    bool firstOrderOnly = false;
    bool isSubmitting = false;
    String? dialogError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Create New Promotional Coupon', style: TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 480,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (dialogError != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.red.shade900.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.redAccent),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: Colors.white, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              dialogError!,
                              style: const TextStyle(color: Colors.white, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  TextField(
                    key: const Key('coupon_code_field'),
                    controller: codeCtrl,
                    decoration: const InputDecoration(labelText: 'Coupon Code (e.g. FESTIVE200)'),
                    textCapitalization: TextCapitalization.characters,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('coupon_title_field'),
                    controller: titleCtrl,
                    decoration: const InputDecoration(labelText: 'Title'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('coupon_desc_field'),
                    controller: descCtrl,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('Discount Type: ', style: TextStyle(color: Colors.white70)),
                      DropdownButton<String>(
                        value: type,
                        dropdownColor: const Color(0xFF1E293B),
                        items: const [
                          DropdownMenuItem(value: 'FLAT', child: Text('Flat (Paise/₹)')),
                          DropdownMenuItem(value: 'PERCENTAGE', child: Text('Percentage (%)')),
                        ],
                        onChanged: isSubmitting ? null : (v) => setDlgState(() => type = v ?? 'FLAT'),
                      ),
                    ],
                  ),
                  TextField(
                    key: const Key('coupon_value_field'),
                    controller: valueCtrl,
                    decoration: InputDecoration(
                      labelText: type == 'FLAT' ? 'Value in Paise (e.g. 15000 = ₹150)' : 'Percentage (e.g. 10 = 10%)',
                    ),
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 8),
                  if (type == 'PERCENTAGE')
                    TextField(
                      controller: maxDiscountCtrl,
                      decoration: const InputDecoration(labelText: 'Max Discount Cap in Paise (e.g. 10000 = ₹100)'),
                      keyboardType: TextInputType.number,
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: minOrderCtrl,
                    decoration: const InputDecoration(labelText: 'Min Order in Paise (e.g. 49900 = ₹499)'),
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: limitCtrl,
                    decoration: const InputDecoration(labelText: 'Total Redemption Limit (optional)'),
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    title: const Text('First Booking Only', style: TextStyle(color: Colors.white70)),
                    value: firstOrderOnly,
                    onChanged: isSubmitting ? null : (v) => setDlgState(() => firstOrderOnly = v),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('coupon_reason_field'),
                    controller: reasonCtrl,
                    decoration: const InputDecoration(labelText: 'Audit Reason (Required)'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              key: const Key('coupon_submit_button'),
              onPressed: isSubmitting
                  ? null
                  : () async {
                      setDlgState(() => dialogError = null);
                      if (codeCtrl.text.trim().isEmpty) {
                        setDlgState(() => dialogError = 'Coupon code is required.');
                        return;
                      }
                      if (valueCtrl.text.trim().isEmpty) {
                        setDlgState(() => dialogError = 'Coupon value is required.');
                        return;
                      }
                      if (reasonCtrl.text.trim().isEmpty) {
                        setDlgState(() => dialogError = 'Audit reason is required.');
                        return;
                      }

                      final val = int.tryParse(valueCtrl.text.trim());
                      if (val == null || val <= 0) {
                        setDlgState(() => dialogError = 'Value must be a positive integer.');
                        return;
                      }

                      // Blank optional boxes mean no minimum, cap or limit; anything else must be a number
                      if (!adminNumbersOk(context, whole: {if (minOrderCtrl.text.trim().isNotEmpty) 'Min Order': minOrderCtrl, if (maxDiscountCtrl.text.trim().isNotEmpty) 'Max Discount Cap': maxDiscountCtrl, if (limitCtrl.text.trim().isNotEmpty) 'Total Redemption Limit': limitCtrl})) return;
                      final minO = int.tryParse(minOrderCtrl.text.trim()) ?? 0;
                      final maxD = int.tryParse(maxDiscountCtrl.text.trim());
                      final lim = int.tryParse(limitCtrl.text.trim());

                      setDlgState(() => isSubmitting = true);

                      try {
                        await _repository.createAdminCoupon({
                          'code': codeCtrl.text.trim().toUpperCase(),
                          'title': titleCtrl.text.trim().isEmpty ? codeCtrl.text.trim().toUpperCase() : titleCtrl.text.trim(),
                          'description': descCtrl.text.trim().isEmpty
                              ? (titleCtrl.text.trim().isEmpty
                                  ? codeCtrl.text.trim().toUpperCase()
                                  : titleCtrl.text.trim())
                              : descCtrl.text.trim(),
                          'type': type,
                          'valuePaise': val,
                          'minOrderPaise': minO,
                          if (maxD != null && maxD > 0) 'maxDiscountPaise': maxD,
                          if (lim != null && lim > 0) 'totalLimit': lim,
                          'firstOrderOnly': firstOrderOnly,
                          'reason': reasonCtrl.text.trim(),
                        });

                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Coupon ${codeCtrl.text.trim().toUpperCase()} created successfully!'),
                              backgroundColor: Colors.green,
                            ),
                          );
                        }
                        _loadCoupons();
                      } catch (e) {
                        setDlgState(() {
                          isSubmitting = false;
                          dialogError = e.toString().replaceFirst('Exception: ', '');
                        });
                      }
                    },
              child: isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Create Coupon'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = _coupons.where((c) {
      final code = (c['code']?.toString() ?? '').toLowerCase();
      final title = (c['title']?.toString() ?? '').toLowerCase();
      return query.isEmpty || code.contains(query) || title.contains(query);
    }).toList();

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Search coupons by code or title...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Create Coupon'),
                onPressed: _showCreateDialog,
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                onPressed: _loadCoupons,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
                  ? FixKaroErrorState(message: _errorMessage!, onRetry: _loadCoupons)
                  : filtered.isEmpty
                      ? const Center(
                          child: FixKaroEmptyState(
                            title: 'No Coupons Found',
                            description: 'No promo codes match your query.',
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                          itemCount: filtered.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final c = filtered[index];
                            final code = c['code']?.toString() ?? '';
                            final title = c['title']?.toString() ?? '';
                            final type = c['type']?.toString() ?? 'FLAT';
                            final val = c['valuePaise'] ?? c['value'] ?? 0;
                            final redemptions = c['redemptionCount'] ?? 0;
                            final status = c['status']?.toString() ?? 'ACTIVE';
                            final isFirst = c['firstOrderOnly'] == true;

                            final displayVal = type == 'PERCENTAGE'
                                ? '$val%'
                                : '₹${((val is int ? val : (val as num).toInt()) / 100).toStringAsFixed(0)}';

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF38BDF8).withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(Icons.confirmation_num_rounded, color: Color(0xFF38BDF8), size: 24),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(code, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: status == 'ACTIVE' ? Colors.green.shade900 : Colors.red.shade900,
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(status, style: const TextStyle(fontSize: 11, color: Colors.white)),
                                            ),
                                            if (isFirst) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: Colors.amber.shade900,
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: const Text('1st Order Only', style: TextStyle(fontSize: 11, color: Colors.white)),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(title, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                                        const SizedBox(height: 4),
                                        Text('Value: $displayVal | Redemptions: $redemptions', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                  Switch(
                                    value: status == 'ACTIVE',
                                    onChanged: (active) async {
                                      final why = await askAdminReason(context, title: active ? 'Activate coupon' : 'Deactivate coupon');
                                      if (why == null || !context.mounted) return;
                                      await runAdminAction(
                                        context,
                                        () => _repository.updateAdminCoupon(c['id'], {'status': active ? 'ACTIVE' : 'INACTIVE', 'reason': why}),
                                        failure: 'Coupon not changed',
                                      );
                                      if (mounted) _loadCoupons();
                                    },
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
