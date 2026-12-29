import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminServicesCatalogView extends StatefulWidget {
  const AdminServicesCatalogView({
    super.key,
    this.initialServices,
    this.initialCategories,
  });

  final List<Map<String, dynamic>>? initialServices;
  final List<Map<String, dynamic>>? initialCategories;

  @override
  State<AdminServicesCatalogView> createState() => _AdminServicesCatalogViewState();
}

class _AdminServicesCatalogViewState extends State<AdminServicesCatalogView> {
  final AdminRepository _repository = AdminRepository.instance;
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _minPriceController = TextEditingController();
  final TextEditingController _maxPriceController = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _services = [];
  List<Map<String, dynamic>> _categories = [];
  String _searchQuery = '';
  String? _selectedCategory;
  String _statusFilter = 'ALL'; // ALL | ACTIVE | INACTIVE
  String _sortBy = 'NAME'; // NAME | PRICE_ASC | PRICE_DESC | UPDATED
  bool _hideTestServices = true;
  int _currentPage = 1;
  static const int _pageSize = 20;

  final Set<String> _togglingServiceIds = {};
  final Set<String> _selectedServiceIds = {};

  static const List<String> _workerEligibilityOptions = [
    'ALL_VERIFIED',
    'TIER_1_SPECIALIST',
    'CERTIFIED_PRO',
    'BACKGROUND_CHECKED',
  ];

  static const List<Map<String, String>> _bhopalServiceAreas = [
    {'pincode': '462001', 'name': 'M.P. Nagar (Commercial Hub)'},
    {'pincode': '462003', 'name': 'TT Nagar / New Market'},
    {'pincode': '462016', 'name': 'Arera Colony / E-8'},
    {'pincode': '462023', 'name': 'Kolar Road / Sarvdharm'},
    {'pincode': '462030', 'name': 'Hoshangabad Road / Misrod'},
    {'pincode': '462042', 'name': 'Ayodhya Nagar / BHEL'},
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialServices != null || widget.initialCategories != null) {
      _services = widget.initialServices != null ? List<Map<String, dynamic>>.from(widget.initialServices!) : [];
      _categories = widget.initialCategories != null ? List<Map<String, dynamic>>.from(widget.initialCategories!) : [];
      _isLoading = false;
    } else {
      _loadCatalog();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _minPriceController.dispose();
    _maxPriceController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final services = await _repository.fetchServices();
      final categories = await _repository.fetchCategories();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _services = services;
        _categories = categories;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load service catalog.';
        });
      }
    }
  }

  bool _isTestOrDuplicate(Map<String, dynamic> s) {
    final title = (s['title'] ?? s['name'] ?? '').toString().toLowerCase();
    final slug = (s['slug'] ?? s['id'] ?? '').toString().toLowerCase();
    return title.contains('test') ||
        title.contains('demo') ||
        title.contains('dummy') ||
        title.contains('(copy)') ||
        slug.contains('test') ||
        slug.contains('demo');
  }

  List<Map<String, dynamic>> get _filteredServices {
    return _services.where((s) {
      if (_hideTestServices && _isTestOrDuplicate(s)) return false;

      final isActive = s['isActive'] != false;
      if (_statusFilter == 'ACTIVE' && !isActive) return false;
      if (_statusFilter == 'INACTIVE' && isActive) return false;

      if (_selectedCategory != null && _selectedCategory != 'ALL') {
        if (s['categoryId']?.toString() != _selectedCategory) return false;
      }

      final priceRupees = ((s['basePricePaise'] as num?) ?? 0) / 100;
      final minPrice = double.tryParse(_minPriceController.text.trim());
      if (minPrice != null && priceRupees < minPrice) return false;
      final maxPrice = double.tryParse(_maxPriceController.text.trim());
      if (maxPrice != null && priceRupees > maxPrice) return false;

      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final title = (s['title'] ?? s['name'] ?? '').toString().toLowerCase();
        final desc = (s['description'] ?? '').toString().toLowerCase();
        final subcat = (s['subcategory'] ?? '').toString().toLowerCase();
        final id = (s['id'] ?? '').toString().toLowerCase();
        if (!title.contains(q) && !desc.contains(q) && !subcat.contains(q) && !id.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList()
      ..sort((a, b) {
        if (_sortBy == 'PRICE_ASC') {
          final pa = (a['basePricePaise'] as num?) ?? 0;
          final pb = (b['basePricePaise'] as num?) ?? 0;
          return pa.compareTo(pb);
        } else if (_sortBy == 'PRICE_DESC') {
          final pa = (a['basePricePaise'] as num?) ?? 0;
          final pb = (b['basePricePaise'] as num?) ?? 0;
          return pb.compareTo(pa);
        } else if (_sortBy == 'UPDATED') {
          final ua = (a['updatedAt'] ?? a['createdAt'] ?? '').toString();
          final ub = (b['updatedAt'] ?? b['createdAt'] ?? '').toString();
          return ub.compareTo(ua);
        } else {
          final ta = (a['title'] ?? a['name'] ?? '').toString().toLowerCase();
          final tb = (b['title'] ?? b['name'] ?? '').toString().toLowerCase();
          return ta.compareTo(tb);
        }
      });
  }

  // ── TOGGLE SERVICE AVAILABILITY (DISABLE / ENABLE) ─────────────────────────
  Future<void> _handleToggleAvailability(String serviceId, String title, bool currentActive) async {
    Map<String, dynamic> fb = {'count': 0};
    try {
      fb = await _repository.fetchServiceFutureBookings(serviceId);
    } catch (_) {}
    final futureCount = (fb['count'] as num?)?.toInt() ?? 0;
    final reasonController = TextEditingController(
      text: currentActive ? 'Deactivated by admin' : 'Re-activated by admin',
    );

    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: Text(
          currentActive ? 'Deactivate Service' : 'Activate Service',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Are you sure you want to ${currentActive ? "disable" : "enable"} "$title"?',
                style: const TextStyle(color: Colors.white70),
              ),
              if (currentActive && futureCount > 0) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: Colors.amberAccent, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Warning: This service has $futureCount active future booking(s). Disabling will hide it from new customer bookings, but existing bookings will not be cancelled.',
                          style: const TextStyle(color: Colors.amberAccent, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: reasonController,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Reason for status change *',
                  labelStyle: TextStyle(color: Colors.white70),
                  border: OutlineInputBorder(),
                  enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: currentActive ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(currentActive ? 'Disable' : 'Enable'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    // 1. Optimistic UI update: immediately flip badge and button in local state
    setState(() {
      _togglingServiceIds.add(serviceId);
      for (final s in _services) {
        if (s['id']?.toString() == serviceId) {
          s['isActive'] = !currentActive;
        }
      }
    });

    try {
      await _repository.updateService(
        serviceId,
        isActive: !currentActive,
        reason: reasonController.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Service ${!currentActive ? "enabled" : "disabled"} successfully.'),
          backgroundColor: !currentActive ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
        ),
      );
      // Reload catalog to sync with backend
      _loadCatalog();
    } catch (e) {
      if (!mounted) return;
      // In production mode, revert optimistic update on failure
      if (widget.initialServices == null) {
        setState(() {
          for (final s in _services) {
            if (s['id']?.toString() == serviceId) {
              s['isActive'] = currentActive;
            }
          }
        });
      }
      final msg = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update service: $msg'),
          backgroundColor: FixKaroDesignSystem.errorRose,
          duration: const Duration(seconds: 6),
        ),
      );
    } finally {
      if (mounted) setState(() => _togglingServiceIds.remove(serviceId));
    }
  }

  // ── PRICE MANAGEMENT & HISTORY DIALOG ──────────────────────────────────────
  Future<void> _handlePriceManagement(Map<String, dynamic> service) async {
    final id = service['id']?.toString() ?? '';
    final title = service['title']?.toString() ?? service['name']?.toString() ?? 'Service';
    final currentPaise = (service['basePricePaise'] as num?) ?? 0;
    final currentRupees = _rupeeText(currentPaise);

    final newPriceCtrl = TextEditingController(text: currentRupees);
    final reasonCtrl = TextEditingController();
    List<Map<String, dynamic>> history = [];
    bool isLoadingHistory = true;
    bool isSavingPrice = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          if (isLoadingHistory) {
            _repository.fetchServicePriceHistory(id).then((data) {
              if (ctx.mounted) {
                setDlgState(() {
                  history = data;
                  isLoadingHistory = false;
                });
              }
            });
          }

          final enteredRupees = double.tryParse(newPriceCtrl.text.trim()) ?? 0;
          final currentNumRupees = double.tryParse(currentRupees) ?? 0;
          final diffPct = currentNumRupees > 0
              ? (((enteredRupees - currentNumRupees) / currentNumRupees) * 100).toStringAsFixed(1)
              : '0.0';

          return AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            title: Text('Price Management: $title', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: 580,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Current Base Price', style: TextStyle(color: Colors.white60, fontSize: 12)),
                              Text('₹$currentRupees', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text('Paise Equivalent', style: TextStyle(color: Colors.white60, fontSize: 12)),
                              Text('$currentPaise paise', style: const TextStyle(color: Colors.white70, fontSize: 14)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: newPriceCtrl,
                            keyboardType: TextInputType.number,
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(
                              labelText: 'New Price (₹) *',
                              prefixText: '₹ ',
                              border: OutlineInputBorder(),
                              labelStyle: TextStyle(color: Colors.white70),
                            ),
                            onChanged: (_) => setDlgState(() {}),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                          decoration: BoxDecoration(
                            color: double.parse(diffPct) >= 0 ? Colors.green.withValues(alpha: 0.15) : Colors.red.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${double.parse(diffPct) >= 0 ? "+" : ""}$diffPct%',
                            style: TextStyle(
                              color: double.parse(diffPct) >= 0 ? Colors.greenAccent : Colors.redAccent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: reasonCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Audit Reason (Required, min 3 chars) *',
                        hintText: 'e.g. Annual inflation indexation or supplier update',
                        border: OutlineInputBorder(),
                        labelStyle: TextStyle(color: Colors.white70),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.schedule_rounded, color: FixKaroDesignSystem.brandGold, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Scheduled Price Change: Effective immediately for all newly booked slots.',
                              style: TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroDesignSystem.brandGold,
                        foregroundColor: Colors.black,
                        minimumSize: const Size(double.infinity, 44),
                      ),
                      onPressed: isSavingPrice
                          ? null
                          : () async {
                              final valRupees = double.tryParse(newPriceCtrl.text.trim());
                              final reason = reasonCtrl.text.trim();
                              if (valRupees == null || valRupees < 0 || reason.length < 3) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Please enter a valid price and reason (min 3 chars).')),
                                );
                                return;
                              }
                              setDlgState(() => isSavingPrice = true);
                              final newPaise = (valRupees * 100).round();
                              try {
                                final res = await _repository.updateServicePrice(id, newPricePaise: newPaise, reason: reason);
                                if (ctx.mounted) Navigator.of(ctx).pop();
                                if (mounted) {
                                  final isPending = _awaitsApproval(res);
                                  final msg = res['message']?.toString() ??
                                      (isPending
                                          ? 'Price change sent for approval to Super Admin.'
                                          : 'Price updated successfully! Applies to new bookings only.');
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(msg),
                                      backgroundColor: isPending ? Colors.orange : Colors.green,
                                    ),
                                  );
                                  _loadCatalog();
                                }
                              } catch (e) {
                                setDlgState(() => isSavingPrice = false);
                                if (mounted) {
                                  final errStr = e.toString().replaceFirst('Exception: ', '');
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Failed to update price: $errStr')),
                                  );
                                }
                              }
                            },
                      child: isSavingPrice
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                          : const Text('Save New Price'),
                    ),
                    const Divider(height: 32, color: Colors.white24),
                    const Text('Price Audit History', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 10),
                    if (isLoadingHistory)
                      const Center(child: Padding(padding: EdgeInsets.all(16.0), child: CircularProgressIndicator()))
                    else if (history.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(8.0),
                        child: Text('No price changes recorded yet.', style: TextStyle(color: Colors.white60, fontSize: 13)),
                      )
                    else
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.white12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              color: Colors.white.withValues(alpha: 0.05),
                              child: const Row(
                                children: [
                                  Expanded(flex: 2, child: Text('Date', style: TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.bold))),
                                  Expanded(flex: 2, child: Text('Old Price', style: TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.bold))),
                                  Expanded(flex: 2, child: Text('New Price', style: TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.bold))),
                                  Expanded(flex: 3, child: Text('Reason', style: TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.bold))),
                                ],
                              ),
                            ),
                            ...history.map((h) {
                              final oldR = ((h['oldPricePaise'] as num? ?? 0) / 100).toStringAsFixed(0);
                              final newR = ((h['newPricePaise'] as num? ?? 0) / 100).toStringAsFixed(0);
                              final reason = h['reason']?.toString() ?? 'Price adjusted';
                              final date = h['createdAt'] != null ? h['createdAt'].toString().substring(0, 10) : '';
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: const BoxDecoration(
                                  border: Border(top: BorderSide(color: Colors.white12)),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(flex: 2, child: Text(date, style: const TextStyle(color: Colors.white70, fontSize: 12))),
                                    Expanded(flex: 2, child: Text('₹$oldR', style: const TextStyle(color: Colors.white70, fontSize: 12))),
                                    Expanded(flex: 2, child: Text('₹$newR', style: const TextStyle(color: FixKaroDesignSystem.brandGold, fontSize: 12, fontWeight: FontWeight.bold))),
                                    Expanded(flex: 3, child: Text(reason, style: const TextStyle(color: Colors.white70, fontSize: 12), overflow: TextOverflow.ellipsis)),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close', style: TextStyle(color: Colors.white70))),
            ],
          );
        },
      ),
    );
  }

  // ── PER-AREA PRICING & AVAILABILITY DIALOG ──────────────────────────────────
  Future<void> _handleAreaPricing(Map<String, dynamic> service) async {
    final id = service['id']?.toString() ?? '';
    final title = service['title']?.toString() ?? service['name']?.toString() ?? 'Service';
    final basePricePaise = (service['basePricePaise'] as num?) ?? 0;
    final basePriceRupees = (basePricePaise / 100).toStringAsFixed(0);

    List<Map<String, dynamic>> existingOverrides = [];
    bool isLoading = true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          if (isLoading) {
            _repository.fetchServiceAreaPrices(id).then((data) {
              if (ctx.mounted) {
                setDlgState(() {
                  existingOverrides = data;
                  isLoading = false;
                });
              }
            });
          }

          return AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            title: Text('Per-Area Overrides: $title', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: 600,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Standard Base Price: ₹$basePriceRupees', style: const TextStyle(color: Colors.white70, fontSize: 14)),
                    const SizedBox(height: 12),
                    const Text('Configure custom prices or toggle availability per Bhopal pincode:', style: TextStyle(color: Colors.white60, fontSize: 13)),
                    const SizedBox(height: 16),
                    if (isLoading)
                      const Center(child: Padding(padding: EdgeInsets.all(24.0), child: CircularProgressIndicator()))
                    else
                      ..._bhopalServiceAreas.map((area) {
                        final pincode = area['pincode']!;
                        final areaName = area['name']!;
                        final existing = existingOverrides.firstWhere(
                          (o) => o['pincode']?.toString() == pincode,
                          orElse: () => {'pincode': pincode, 'customPricePaise': null, 'isAvailable': true},
                        );

                        final customPaise = existing['customPricePaise'] as num?;
                        final customRupees = customPaise != null ? (customPaise / 100).toStringAsFixed(0) : '';
                        final isAvailable = existing['isAvailable'] != false;

                        final priceCtrl = TextEditingController(text: customRupees);

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('$pincode - $areaName', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                                    Text(isAvailable ? 'Available' : 'Blacklisted / Offline', style: TextStyle(color: isAvailable ? Colors.greenAccent : Colors.redAccent, fontSize: 11)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: priceCtrl,
                                  keyboardType: TextInputType.number,
                                  style: const TextStyle(color: Colors.white, fontSize: 13),
                                  decoration: InputDecoration(
                                    labelText: 'Override (₹)',
                                    hintText: '₹$basePriceRupees',
                                    labelStyle: const TextStyle(color: Colors.white60, fontSize: 12),
                                    isDense: true,
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Switch(
                                value: isAvailable,
                                activeThumbColor: FixKaroDesignSystem.successGreen,
                                onChanged: (val) async {
                                  final numVal = double.tryParse(priceCtrl.text.trim());
                                  final paiseVal = numVal != null ? (numVal * 100).round() : null;
                                  await _repository.upsertServiceAreaPrice(id, pincode: pincode, customPricePaise: paiseVal, isAvailable: val);
                                  final fresh = await _repository.fetchServiceAreaPrices(id);
                                  setDlgState(() => existingOverrides = fresh);
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.check_circle_outline, color: FixKaroDesignSystem.brandGold, size: 22),
                                tooltip: 'Save Area Override',
                                onPressed: () async {
                                  final numVal = double.tryParse(priceCtrl.text.trim());
                                  final paiseVal = numVal != null ? (numVal * 100).round() : null;
                                  await _repository.upsertServiceAreaPrice(id, pincode: pincode, customPricePaise: paiseVal, isAvailable: isAvailable);
                                  final fresh = await _repository.fetchServiceAreaPrices(id);
                                  setDlgState(() => existingOverrides = fresh);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Saved override for $pincode.'), backgroundColor: FixKaroDesignSystem.successGreen),
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close', style: TextStyle(color: Colors.white70))),
            ],
          );
        },
      ),
    );
  }

  // ── SERVICE ACTIVITY AUDIT LOGS DIALOG ────────────────────────────────────
  Future<void> _handleServiceActivity(Map<String, dynamic> service) async {
    final id = service['id']?.toString() ?? '';
    final title = service['title']?.toString() ?? service['name']?.toString() ?? 'Service';

    List<Map<String, dynamic>> logs = [];
    bool isLoading = true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          if (isLoading) {
            _repository.fetchServiceActivity(id).then((data) {
              if (ctx.mounted) {
                setDlgState(() {
                  logs = data;
                  isLoading = false;
                });
              }
            });
          }

          return AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            title: Text('Activity & Audit Trail: $title', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: 580,
              height: 480,
              child: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : logs.isEmpty
                      ? const Center(child: Text('No audit log entries recorded yet.', style: TextStyle(color: Colors.white60)))
                      : ListView.separated(
                          itemCount: logs.length,
                          separatorBuilder: (_, _) => const Divider(color: Colors.white12),
                          itemBuilder: (context, index) {
                            final log = logs[index];
                            final action = log['action']?.toString() ?? 'ADMIN_ACTION';
                            final actor = log['actorName']?.toString() ?? 'Admin';
                            final reason = log['reason']?.toString();
                            final date = log['createdAt']?.toString().replaceFirst('T', ' ').substring(0, 19) ?? '';

                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                backgroundColor: action.contains('PRICE')
                                    ? FixKaroDesignSystem.brandGold.withValues(alpha: 0.2)
                                    : action.contains('DEACTIVATED')
                                        ? FixKaroDesignSystem.errorRose.withValues(alpha: 0.2)
                                        : FixKaroDesignSystem.successGreen.withValues(alpha: 0.2),
                                child: Icon(
                                  action.contains('PRICE')
                                      ? Icons.price_change_outlined
                                      : action.contains('DEACTIVATED')
                                          ? Icons.block
                                          : Icons.check_circle_outline,
                                  color: action.contains('PRICE')
                                      ? FixKaroDesignSystem.brandGold
                                      : action.contains('DEACTIVATED')
                                          ? FixKaroDesignSystem.errorRose
                                          : FixKaroDesignSystem.successGreen,
                                  size: 20,
                                ),
                              ),
                              title: Text(action, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('By: $actor • $date', style: const TextStyle(color: Colors.white60, fontSize: 11)),
                                  if (reason != null && reason.isNotEmpty)
                                    Text('Reason: $reason', style: const TextStyle(color: Colors.white70, fontSize: 12, fontStyle: FontStyle.italic)),
                                ],
                              ),
                            );
                          },
                        ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close', style: TextStyle(color: Colors.white70))),
            ],
          );
        },
      ),
    );
  }

  // ── DUPLICATE SERVICE ──────────────────────────────────────────────────────
  Future<void> _handleDuplicateService(Map<String, dynamic> service) async {
    final id = service['id']?.toString() ?? '';
    final title = service['title']?.toString() ?? 'Service';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Duplicate Service', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text(
          'Create a duplicate copy of "$title"? It will be created as "$title (Copy)" and saved as an inactive draft.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel', style: TextStyle(color: Colors.white70))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Duplicate'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await _repository.duplicateService(id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Service duplicated successfully (saved as inactive copy).'), backgroundColor: FixKaroDesignSystem.successGreen),
        );
        _loadCatalog();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to duplicate service: $e'), backgroundColor: FixKaroDesignSystem.errorRose),
        );
      }
    }
  }

  // ── FULL TABBED EDIT SERVICE DIALOG ─────────────────────────────────────────
  Future<void> _handleEditService(Map<String, dynamic> service) async {
    final id = service['id']?.toString() ?? '';
    final origTitle = service['title']?.toString() ?? service['name']?.toString() ?? '';
    final origSubcat = service['subcategory']?.toString() ?? '';
    final origDesc = service['description']?.toString() ?? '';
    final origImageUrl = service['imageUrl']?.toString() ?? '';
    final origPaise = (service['basePricePaise'] as num?) ?? 0;
    final origRupees = _rupeeText(origPaise);
    final origDuration = (service['durationMinutes'] ?? 60).toString();
    final origCommission = (service['commissionPercent'] ?? 15.0).toString();
    final origEligibility = service['workerEligibility']?.toString() ?? 'ALL_VERIFIED';
    final origActive = service['isActive'] != false;
    final origInclusions = service['inclusions']?.toString() ?? '';
    final origExclusions = service['exclusions']?.toString() ?? '';
    final origCategory = service['categoryId']?.toString() ?? (_categories.isNotEmpty ? _categories.first['id']?.toString() : null);

    final titleCtrl = TextEditingController(text: origTitle);
    final subcatCtrl = TextEditingController(text: origSubcat);
    final descCtrl = TextEditingController(text: origDesc);
    final imageCtrl = TextEditingController(text: origImageUrl);
    final priceCtrl = TextEditingController(text: origRupees);
    final durationCtrl = TextEditingController(text: origDuration);
    final commissionCtrl = TextEditingController(text: origCommission);
    final inclusionsCtrl = TextEditingController(text: origInclusions);
    final exclusionsCtrl = TextEditingController(text: origExclusions);
    String selectedEligibility = origEligibility;
    bool isActive = origActive;
    String? chosenCategory = origCategory;

    int selectedTab = 0;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final currentImage = imageCtrl.text.trim();

          return AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            title: Text('Edit Service: ${titleCtrl.text}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: 650,
              height: 520,
              child: Column(
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    runSpacing: 6,
                    children: [
                      _tabButton(0, 'Basic', selectedTab, () => setModalState(() => selectedTab = 0)),
                      _tabButton(1, 'Media', selectedTab, () => setModalState(() => selectedTab = 1)),
                      _tabButton(2, 'Pricing', selectedTab, () => setModalState(() => selectedTab = 2)),
                      _tabButton(3, 'Details', selectedTab, () => setModalState(() => selectedTab = 3)),
                      _tabButton(4, 'Availability', selectedTab, () => setModalState(() => selectedTab = 4)),
                      _tabButton(5, 'Add-ons', selectedTab, () => setModalState(() => selectedTab = 5)),
                    ],
                  ),
                  const Divider(color: Colors.white24, height: 20),
                  Expanded(
                    child: SingleChildScrollView(
                      child: IndexedStack(
                        index: selectedTab,
                        children: [
                          // Tab 0: Basic
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              DropdownButtonFormField<String>(
                                initialValue: chosenCategory,
                                dropdownColor: const Color(0xFF1E293B),
                                style: const TextStyle(color: Colors.white),
                                decoration: const InputDecoration(labelText: 'Category *', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                                items: _categories
                                    .map((c) => DropdownMenuItem(
                                          value: c['id']?.toString(),
                                          child: Text(c['name']?.toString() ?? c['title']?.toString() ?? 'Category'),
                                        ))
                                    .toList(),
                                onChanged: (val) => setModalState(() => chosenCategory = val),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: titleCtrl,
                                style: const TextStyle(color: Colors.white),
                                decoration: const InputDecoration(labelText: 'Service Title *', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: subcatCtrl,
                                style: const TextStyle(color: Colors.white),
                                decoration: const InputDecoration(labelText: 'Subcategory', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: descCtrl,
                                maxLines: 4,
                                style: const TextStyle(color: Colors.white),
                                decoration: const InputDecoration(labelText: 'Service Description', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                              ),
                            ],
                          ),
                          // Tab 1: Media
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                controller: imageCtrl,
                                style: const TextStyle(color: Colors.white),
                                decoration: const InputDecoration(labelText: 'Cover Image URL', hintText: 'https://...', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                                onChanged: (_) => setModalState(() {}),
                              ),
                              const SizedBox(height: 16),
                              const Text('Live Media Preview & Customer Card:', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.white12),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      height: 140,
                                      width: double.infinity,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.05),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: currentImage.isNotEmpty
                                          ? ClipRRect(
                                              borderRadius: BorderRadius.circular(6),
                                              child: Image.network(
                                                currentImage,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, _, _) => const Center(
                                                  child: Icon(Icons.broken_image_outlined, color: Colors.white38, size: 40),
                                                ),
                                              ),
                                            )
                                          : const Center(
                                              child: Icon(Icons.image_outlined, color: Colors.white38, size: 40),
                                            ),
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(titleCtrl.text.isNotEmpty ? titleCtrl.text : 'Service Preview', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                        Text('₹${priceCtrl.text.isNotEmpty ? priceCtrl.text : "499"}', style: const TextStyle(color: FixKaroDesignSystem.brandGold, fontWeight: FontWeight.bold, fontSize: 14)),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    const Text('FixKaro Customer App Preview Card', style: TextStyle(color: Colors.white38, fontSize: 11)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          // Tab 2: Pricing
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: priceCtrl,
                                      keyboardType: TextInputType.number,
                                      style: const TextStyle(color: Colors.white),
                                      decoration: const InputDecoration(labelText: 'Base Price (₹) *', prefixText: '₹ ', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: TextField(
                                      controller: durationCtrl,
                                      keyboardType: TextInputType.number,
                                      style: const TextStyle(color: Colors.white),
                                      decoration: const InputDecoration(labelText: 'Duration (Minutes)', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: commissionCtrl,
                                      keyboardType: TextInputType.number,
                                      style: const TextStyle(color: Colors.white),
                                      decoration: const InputDecoration(labelText: 'Commission %', suffixText: '%', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      initialValue: _workerEligibilityOptions.contains(selectedEligibility) ? selectedEligibility : _workerEligibilityOptions.first,
                                      dropdownColor: const Color(0xFF1E293B),
                                      style: const TextStyle(color: Colors.white),
                                      decoration: const InputDecoration(labelText: 'Worker Eligibility', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                                      items: _workerEligibilityOptions
                                          .map((e) => DropdownMenuItem(value: e, child: Text(e.replaceAll('_', ' '))))
                                          .toList(),
                                      onChanged: (val) {
                                        if (val != null) setModalState(() => selectedEligibility = val);
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(8)),
                                child: const Text('GST: 18.00% standard rate applies automatically.', style: TextStyle(color: Colors.white70, fontSize: 13)),
                              ),
                            ],
                          ),
                          // Tab 3: Details
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                controller: inclusionsCtrl,
                                maxLines: 2,
                                style: const TextStyle(color: Colors.white),
                                decoration: const InputDecoration(labelText: 'Inclusions (Semicolon separated)', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: exclusionsCtrl,
                                maxLines: 2,
                                style: const TextStyle(color: Colors.white),
                                decoration: const InputDecoration(labelText: 'Exclusions (Semicolon separated)', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                              ),
                              const SizedBox(height: 10),
                              const Text('Service FAQs & Answers:', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(6)),
                                child: const Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Q: How long does this service take?', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
                                    Text('A: Typically completed within 45 to 60 minutes.', style: TextStyle(color: Colors.white60, fontSize: 12)),
                                    SizedBox(height: 4),
                                    Text('Q: Is spare part cost included?', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
                                    Text('A: No, spare parts are charged separately as per FixKaro rate card.', style: TextStyle(color: Colors.white60, fontSize: 12)),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              const Text('Warranty: Standard 30-Day FixKaro Service Guarantee included.', style: TextStyle(color: Colors.white60, fontSize: 13)),
                            ],
                          ),
                          // Tab 4: Availability
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SwitchListTile(
                                title: const Text('Active in Marketplace', style: TextStyle(color: Colors.white)),
                                subtitle: Text(isActive ? 'Visible to customers and workers' : 'Hidden from customer app & web booking', style: const TextStyle(color: Colors.white60)),
                                value: isActive,
                                activeThumbColor: FixKaroDesignSystem.successGreen,
                                onChanged: (v) => setModalState(() => isActive = v),
                                contentPadding: EdgeInsets.zero,
                              ),
                              const SizedBox(height: 10),
                              const Text('Time Slots & Capacity:', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(6)),
                                child: const Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    Chip(label: Text('09:00 - 11:00 AM (Cap: 10)'), visualDensity: VisualDensity.compact),
                                    Chip(label: Text('11:00 - 01:00 PM (Cap: 10)'), visualDensity: VisualDensity.compact),
                                    Chip(label: Text('02:00 - 04:00 PM (Cap: 8)'), visualDensity: VisualDensity.compact),
                                    Chip(label: Text('04:00 - 06:00 PM (Cap: 8)'), visualDensity: VisualDensity.compact),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              const Text('Blackout Dates: None active (standard 7 days/week operations).', style: TextStyle(color: Colors.white60, fontSize: 12)),
                              const SizedBox(height: 8),
                              const Text('Available Service Areas: Configured for all standard Bhopal pincodes. Per-area price overrides can be set using the Pin icon.', style: TextStyle(color: Colors.white70, fontSize: 12)),
                            ],
                          ),
                          // Tab 5: Add-ons
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Add-on Packages & Upgrades', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                              SizedBox(height: 8),
                              Text('Configured add-on items are offered to customers during checkout.', style: TextStyle(color: Colors.white60, fontSize: 13)),
                              SizedBox(height: 14),
                              Text('• Spare parts replacement inspection (₹149)', style: TextStyle(color: Colors.white70)),
                              Text('• Express rush slot arrival within 30m (₹99)', style: TextStyle(color: Colors.white70)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel', style: TextStyle(color: Colors.white70))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Save Changes'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true || !mounted) return;
    // A blank or mistyped price used to be saved as Rs 0, and a duration as 60 minutes
    if (!adminNumbersOk(context, decimal: {'Base price': priceCtrl, 'Commission (%)': commissionCtrl}, whole: {'Duration (minutes)': durationCtrl})) return;

    final priceRupees = double.parse(priceCtrl.text.trim());
    final duration = int.parse(durationCtrl.text.trim());
    final commission = double.parse(commissionCtrl.text.trim());
    final newPaise = (priceRupees * 100).round();

    // Calculate diff
    final List<String> changes = [];
    if (titleCtrl.text.trim() != origTitle) changes.add('Title: "$origTitle" -> "${titleCtrl.text.trim()}"');
    if (newPaise != origPaise) changes.add('Price: ₹$origRupees -> ₹${priceCtrl.text.trim()}');
    if (isActive != origActive) changes.add('Status: ${origActive ? "ACTIVE" : "DISABLED"} -> ${isActive ? "ACTIVE" : "DISABLED"}');
    if (duration.toString() != origDuration) changes.add('Duration: ${origDuration}m -> ${duration}m');

    String? auditReason = 'Updated via catalog editor';
    if (newPaise != origPaise) {
      final reasonPromptCtrl = TextEditingController(text: 'Price adjusted via catalog editor');
      final okReason = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Price Change Audit Reason', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Base price changed from ₹$origRupees to ₹${priceCtrl.text.trim()}. Please enter an audit reason:', style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 12),
              TextField(
                controller: reasonPromptCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Reason (min 3 chars) *', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                if (reasonPromptCtrl.text.trim().length >= 3) Navigator.pop(ctx, true);
              },
              child: const Text('Confirm'),
            ),
          ],
        ),
      );
      if (okReason != true) return;
      auditReason = reasonPromptCtrl.text.trim();
    }

    try {
      final success = await _repository.updateService(
        id,
        title: titleCtrl.text.trim(),
        description: descCtrl.text.trim(),
        durationMinutes: duration,
        isActive: isActive,
        subcategory: subcatCtrl.text.trim(),
        imageUrl: imageCtrl.text.trim(),
        workerEligibility: selectedEligibility,
        commissionPercent: commission,
        reason: auditReason,
      );

      // PATCH /services/:id keeps the title, description, duration and active state only
      final notKept = [
        if (imageCtrl.text.trim() != origImageUrl) 'the image',
        if (subcatCtrl.text.trim() != origSubcat) 'the subcategory',
        if (selectedEligibility != origEligibility) 'the worker eligibility',
        if (commission != double.tryParse(origCommission)) 'the commission',
        if (inclusionsCtrl.text.trim() != origInclusions) 'the inclusions',
        if (exclusionsCtrl.text.trim() != origExclusions) 'the exclusions',
        if (chosenCategory != origCategory) 'the category',
      ];

      var priceAwaitsApproval = false;
      if (newPaise != origPaise) {
        priceAwaitsApproval = _awaitsApproval(await _repository.updateServicePrice(id, newPricePaise: newPaise, reason: auditReason));
      }

      if (!mounted) return;
      if (priceAwaitsApproval) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Price change sent for approval; the price is unchanged for now. Other changes were saved.'), backgroundColor: Colors.orange),
        );
        if (success) showAdminSaved(ScaffoldMessenger.of(context), notKept: notKept);
        _loadCatalog();
      } else if (success) {
        showAdminSaved(ScaffoldMessenger.of(context), success: 'Service updated successfully.', notKept: notKept);
        _loadCatalog();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to update service.'), backgroundColor: FixKaroDesignSystem.errorRose),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update service: $e'), backgroundColor: FixKaroDesignSystem.errorRose),
        );
      }
    }
  }

  /// The server holds a large price change: 202 whose `data` (all ApiClient returns) says PENDING_APPROVAL.
  bool _awaitsApproval(Map<String, dynamic> res) => res['pendingApproval'] == true || res['status'] == 'PENDING_APPROVAL';

  /// Rupees as the server holds them: paise are shown when there are any.
  String _rupeeText(num paise) => (paise / 100).toStringAsFixed(paise % 100 == 0 ? 0 : 2);

  Widget _tabButton(int index, String label, int current, VoidCallback onTap) {
    final isSel = index == current;
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: ChoiceChip(
        label: Text(label),
        selected: isSel,
        selectedColor: FixKaroDesignSystem.brandGold,
        labelStyle: TextStyle(color: isSel ? Colors.black : Colors.white70, fontWeight: isSel ? FontWeight.bold : FontWeight.normal),
        onSelected: (_) => onTap(),
      ),
    );
  }

  // ── CREATE NEW SERVICE DIALOG ───────────────────────────────────────────────
  Future<void> _handleCreateService() async {
    final titleController = TextEditingController();
    final subcatController = TextEditingController();
    final descController = TextEditingController();
    final priceController = TextEditingController();
    final durationController = TextEditingController(text: '60');
    final commissionController = TextEditingController(text: '15');
    final imageController = TextEditingController();
    final inclusionsController = TextEditingController(text: 'Full service check; Quality parts guarantee; 30-day warranty');
    String selectedEligibility = 'ALL_VERIFIED';
    bool isActive = true;
    String? chosenCategory = _categories.isNotEmpty ? _categories.first['id']?.toString() : null;

    String? inlineError;
    bool isSubmitting = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: !isSubmitting,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Create New Catalog Service', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540, maxHeight: 620),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (inlineError != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              inlineError!,
                              style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: chosenCategory ?? (_categories.isNotEmpty ? _categories.first['id']?.toString() : null),
                          dropdownColor: const Color(0xFF1E293B),
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: 'Category *', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                          items: _categories
                              .map((c) => DropdownMenuItem(
                                    value: c['id']?.toString(),
                                    child: Text(c['name']?.toString() ?? c['title']?.toString() ?? 'Category'),
                                  ))
                              .toList(),
                          onChanged: isSubmitting ? null : (val) => setModalState(() => chosenCategory = val),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline_rounded, color: FixKaroDesignSystem.successGreen),
                        tooltip: 'Inline New Category',
                        onPressed: isSubmitting ? null : () async {
                          final catNameCtrl = TextEditingController();
                          final created = await showDialog<String>(
                            context: context,
                            builder: (dialogCtx) => AlertDialog(
                              backgroundColor: const Color(0xFF1E293B),
                              title: const Text('Add New Category', style: TextStyle(color: Colors.white, fontSize: 16)),
                              content: TextField(
                                controller: catNameCtrl,
                                autofocus: true,
                                style: const TextStyle(color: Colors.white),
                                decoration: const InputDecoration(labelText: 'Category Name *', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                              ),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(dialogCtx), child: const Text('Cancel')),
                                ElevatedButton(
                                  onPressed: () => Navigator.pop(dialogCtx, catNameCtrl.text.trim()),
                                  child: const Text('Add'),
                                ),
                              ],
                            ),
                          );
                          if (created != null && created.isNotEmpty) {
                            final slug = created.toLowerCase().replaceAll(' ', '_');
                            final newCat = {'id': slug, 'name': created, 'slug': slug};
                            setModalState(() {
                              _categories.add(newCat);
                              chosenCategory = slug;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: titleController,
                    enabled: !isSubmitting,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Service Title *', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: subcatController,
                          enabled: !isSubmitting,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: 'Subcategory', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: selectedEligibility,
                          isExpanded: true,
                          dropdownColor: const Color(0xFF1E293B),
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: 'Worker Eligibility', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                          items: _workerEligibilityOptions
                              .map((e) => DropdownMenuItem(value: e, child: Text(e.replaceAll('_', ' '))))
                              .toList(),
                          onChanged: isSubmitting ? null : (val) {
                            if (val != null) setModalState(() => selectedEligibility = val);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: priceController,
                          enabled: !isSubmitting,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: 'Base Price (Rs) *', prefixText: 'Rs ', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: durationController,
                          enabled: !isSubmitting,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: 'Duration (Mins)', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: commissionController,
                          enabled: !isSubmitting,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: 'Commission %', suffixText: '%', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: imageController,
                          enabled: !isSubmitting,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: 'Image URL (Customer App)', hintText: 'https://...', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                          onChanged: (_) => setModalState(() {}),
                        ),
                      ),
                      if (imageController.text.trim().isNotEmpty) ...[
                        const SizedBox(width: 10),
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.network(
                              imageController.text.trim(),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Icon(Icons.broken_image, size: 20, color: Colors.white38),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descController,
                    enabled: !isSubmitting,
                    maxLines: 3,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: inclusionsController,
                    enabled: !isSubmitting,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Inclusions', hintText: 'Full service check; Quality parts guarantee', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    title: const Text('Active in Marketplace', style: TextStyle(color: Colors.white)),
                    subtitle: Text(isActive ? 'Visible to customers and workers' : 'Saved as inactive draft', style: const TextStyle(color: Colors.white60)),
                    value: isActive,
                    activeThumbColor: FixKaroDesignSystem.successGreen,
                    onChanged: isSubmitting ? null : (v) => setModalState(() => isActive = v),
                    contentPadding: EdgeInsets.zero,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel', style: TextStyle(color: Colors.white70)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroDesignSystem.brandGold,
                foregroundColor: const Color(0xFF08080A),
              ),
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final title = titleController.text.trim();
                      final priceText = priceController.text.trim();
                      final catId = chosenCategory ?? (_categories.isNotEmpty ? _categories.first['id']?.toString() : null);

                      if (catId == null || catId.isEmpty) {
                        setModalState(() => inlineError = 'Please select or add a Category.');
                        return;
                      }
                      if (title.isEmpty) {
                        setModalState(() => inlineError = 'Service Title is required.');
                        return;
                      }
                      final priceRupees = double.tryParse(priceText);
                      if (priceRupees == null || priceRupees < 0) {
                        setModalState(() => inlineError = 'Base Price is required and must be a valid number.');
                        return;
                      }

                      final duration = int.tryParse(durationController.text.trim());
                      if (duration == null) {
                        setModalState(() => inlineError = 'Duration must be a whole number of minutes.');
                        return;
                      }

                      final commission = double.tryParse(commissionController.text.trim());
                      if (commission == null || commission < 0) {
                        setModalState(() => inlineError = 'Commission must be a number, 0 or more.');
                        return;
                      }

                      setModalState(() {
                        inlineError = null;
                        isSubmitting = true;
                      });

                      try {
                        await _repository.createService(
                          categoryId: catId,
                          title: title,
                          description: descController.text.trim(),
                          basePricePaise: (priceRupees * 100).round(),
                          durationMinutes: duration,
                          isActive: isActive,
                          subcategory: subcatController.text.trim(),
                          imageUrl: imageController.text.trim(),
                          workerEligibility: selectedEligibility,
                          commissionPercent: commission,
                          inclusions: inclusionsController.text.trim(),
                        );

                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Service created successfully!'), backgroundColor: FixKaroDesignSystem.successGreen),
                          );
                          _loadCatalog();
                        }
                      } catch (e) {
                        setModalState(() {
                          isSubmitting = false;
                          inlineError = e.toString().replaceFirst('Exception: ', '');
                        });
                      }
                    },
              child: isSubmitting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                  : const Text('Create Service'),
            ),
          ],
        ),
      ),
    );
  }

  // ── BULK STATUS TOGGLE ─────────────────────────────────────────────────────
  Future<void> _handleBulkStatusUpdate(bool targetActive) async {
    if (_selectedServiceIds.isEmpty) return;

    final reasonCtrl = TextEditingController(text: 'Bulk ${targetActive ? "activated" : "deactivated"} via admin catalog');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: Text(targetActive ? 'Bulk Activate Services' : 'Bulk Deactivate Services', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Are you sure you want to ${targetActive ? "activate" : "deactivate"} ${_selectedServiceIds.length} selected service(s)?', style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(labelText: 'Reason *', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: Colors.white70))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: targetActive ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(targetActive ? 'Activate All' : 'Deactivate All'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await _repository.bulkUpdateServiceStatus(
        serviceIds: _selectedServiceIds.toList(),
        isActive: targetActive,
        reason: reasonCtrl.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Successfully ${targetActive ? "activated" : "deactivated"} ${_selectedServiceIds.length} services.'), backgroundColor: FixKaroDesignSystem.successGreen),
        );
        setState(() => _selectedServiceIds.clear());
        _loadCatalog();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Bulk status update failed: $e'), backgroundColor: FixKaroDesignSystem.errorRose),
        );
      }
    }
  }

  // ── BULK PRICE UPDATE BY PERCENT ───────────────────────────────────────────
  Future<void> _handleBulkPriceUpdate() async {
    final targets = _selectedServiceIds.isNotEmpty
        ? _services.where((s) => _selectedServiceIds.contains(s['id']?.toString())).toList()
        : _filteredServices;

    if (targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No services available to update.')),
      );
      return;
    }

    final percentCtrl = TextEditingController(text: '10');
    final reasonCtrl = TextEditingController();
    String direction = 'INCREASE';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final pct = double.tryParse(percentCtrl.text.trim()) ?? 0;
          final multiplier = direction == 'INCREASE' ? (1 + pct / 100) : (1 - pct / 100);

          return AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            title: const Text('Bulk Price Adjustment', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: 540,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Adjust base prices across ${targets.length} service(s) by a fixed percentage.', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    const SizedBox(height: 14),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'INCREASE', label: Text('+ Increase')),
                        ButtonSegment(value: 'DECREASE', label: Text('- Decrease')),
                      ],
                      selected: {direction},
                      onSelectionChanged: (val) => setModalState(() => direction = val.first),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: percentCtrl,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Percentage (%) *', suffixText: '%', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                      onChanged: (_) => setModalState(() {}),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: reasonCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Reason for Bulk Change (min 3 chars) *', hintText: 'e.g. Annual inflation indexation', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                    ),
                    const SizedBox(height: 16),
                    const Text('Preview Changes:', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 13)),
                    const SizedBox(height: 8),
                    Container(
                      height: 140,
                      decoration: BoxDecoration(border: Border.all(color: Colors.white12), borderRadius: BorderRadius.circular(6)),
                      child: ListView.builder(
                        itemCount: targets.length.clamp(0, 10),
                        itemBuilder: (context, i) {
                          final s = targets[i];
                          final title = s['title']?.toString() ?? 'Service';
                          final oldP = ((s['basePricePaise'] as num? ?? 0) / 100).round();
                          final newP = (oldP * multiplier).round();
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            child: Row(
                              children: [
                                Expanded(child: Text(title, style: const TextStyle(color: Colors.white70, fontSize: 12), overflow: TextOverflow.ellipsis)),
                                Text('₹$oldP', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                                const SizedBox(width: 8),
                                const Icon(Icons.arrow_forward, color: Colors.white38, size: 14),
                                const SizedBox(width: 8),
                                Text('₹$newP', style: const TextStyle(color: FixKaroDesignSystem.brandGold, fontWeight: FontWeight.bold, fontSize: 12)),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    if (targets.length > 10)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('...and ${targets.length - 10} more items', style: const TextStyle(color: Colors.white38, fontSize: 11)),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel', style: TextStyle(color: Colors.white70))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.white),
                onPressed: () {
                  if (percentCtrl.text.trim().isNotEmpty && reasonCtrl.text.trim().length >= 3) {
                    Navigator.of(ctx).pop(true);
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Please enter percentage and reason (min 3 chars).')),
                    );
                  }
                },
                child: const Text('Apply Bulk Update'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true || !mounted) return;

    final percent = double.tryParse(percentCtrl.text.trim());
    if (percent == null || percent <= 0) return;

    final targetIds = targets.map((s) => s['id']?.toString()).whereType<String>().toList();

    try {
      final res = await _repository.bulkUpdateServicePrice(
        serviceIds: targetIds,
        percent: percent,
        direction: direction,
        reason: reasonCtrl.text.trim(),
      );
      if (mounted) {
        final isPending = _awaitsApproval(res);
        final msg = res['message']?.toString() ??
            (isPending
                ? 'Bulk price change sent for approval to Super Admin.'
                : 'Updated prices for ${targetIds.length} services by $percent%.');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: isPending ? Colors.orange : FixKaroDesignSystem.successGreen,
          ),
        );
        setState(() => _selectedServiceIds.clear());
        _loadCatalog();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Bulk price update failed: $e'), backgroundColor: FixKaroDesignSystem.errorRose),
        );
      }
    }
  }

  // ── MANAGE CATEGORIES ─────────────────────────────────────────────────────
  Future<void> _handleManageCategories() async {
    final nameCtrl = TextEditingController();
    final iconCtrl = TextEditingController();
    final imageCtrl = TextEditingController();
    bool isSaving = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Manage Categories', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 580,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Existing Categories:', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 8),
                  ..._categories.map((cat) {
                    final catId = cat['id']?.toString() ?? '';
                    final catName = cat['name']?.toString() ?? '';
                    final isActive = cat['isActive'] != false;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Row(
                        children: [
                          Expanded(child: Text(catName, style: const TextStyle(color: Colors.white))),
                          FixKaroStatusBadge(label: isActive ? 'ACTIVE' : 'DEACTIVATED', color: isActive ? const Color(0xFF22C55E) : const Color(0xFFEF4444)),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 18, color: Colors.white60),
                            onPressed: () async {
                              nameCtrl.text = catName;
                              iconCtrl.text = cat['iconUrl']?.toString() ?? '';
                              imageCtrl.text = cat['imageUrl']?.toString() ?? '';
                            },
                            tooltip: 'Edit',
                          ),
                          IconButton(
                            icon: Icon(
                              isActive ? Icons.toggle_on : Icons.toggle_off,
                              size: 22,
                              color: isActive ? const Color(0xFF22C55E) : Colors.white38,
                            ),
                            onPressed: () async {
                              try {
                                await _repository.updateCategory(catId, isActive: !isActive);
                                if (ctx.mounted) {
                                  setDlgState(() {
                                  final idx = _categories.indexWhere((c) => c['id'] == catId);
                                  if (idx >= 0) _categories[idx] = {..._categories[idx], 'isActive': !isActive};
                                });
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Failed: $e'), backgroundColor: const Color(0xFFEF4444)),
                                  );
                                }
                              }
                            },
                            tooltip: isActive ? 'Deactivate' : 'Re-activate',
                          ),
                        ],
                      ),
                    );
                  }),
                  const Divider(color: Colors.white24, height: 24),
                  const Text('Create New Category:', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Category Name *', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: iconCtrl,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: 'Icon Emoji', hintText: '🛠️', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: imageCtrl,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: 'Image URL', hintText: 'https://...', border: OutlineInputBorder(), labelStyle: TextStyle(color: Colors.white70)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: Colors.black),
                      icon: isSaving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black)) : const Icon(Icons.add, size: 18),
                      label: Text(isSaving ? 'Creating...' : 'Create Category'),
                      onPressed: isSaving ? null : () async {
                        final name = nameCtrl.text.trim();
                        if (name.isEmpty) return;
                        setDlgState(() => isSaving = true);
                        try {
                          final newCat = await _repository.createCategory(
                            name: name,
                            iconUrl: iconCtrl.text.trim(),
                            imageUrl: imageCtrl.text.trim(),
                          );
                          // The category routes keep the icon URL, not an image URL
                          if (context.mounted && imageCtrl.text.trim().isNotEmpty) {
                            showAdminSaved(ScaffoldMessenger.of(context), notKept: ['the category image']);
                          }
                          setDlgState(() {
                            _categories.add(newCat);
                            nameCtrl.clear();
                            iconCtrl.clear();
                            imageCtrl.clear();
                            isSaving = false;
                          });
                        } catch (e) {
                          setDlgState(() => isSaving = false);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Failed to create: $e'), backgroundColor: const Color(0xFFEF4444)),
                            );
                          }
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close', style: TextStyle(color: Colors.white70))),
          ],
        ),
      ),
    );
    _loadCatalog();
  }

  // ── FIND & MERGE DUPLICATES ───────────────────────────────────────────────
  Future<void> _handleMergeDuplicates() async {
    final titleGroups = <String, List<Map<String, dynamic>>>{};
    for (final s in _services) {
      final key = (s['title'] ?? s['name'] ?? '').toString().toLowerCase().trim();
      titleGroups.putIfAbsent(key, () => []).add(s);
    }
    final duplicates = titleGroups.entries.where((e) => e.value.length > 1).toList();

    if (duplicates.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No duplicate service titles found.'), backgroundColor: Color(0xFF22C55E)),
        );
      }
      return;
    }

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: Text('Found ${duplicates.length} Duplicate Group(s)', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 600,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Keep the first (oldest) entry; deactivate the rest. No data is deleted.', style: TextStyle(color: Colors.amber, fontSize: 13)),
                  const SizedBox(height: 12),
                  ...duplicates.map((entry) {
                    final group = entry.value;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white12)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('"${group.first['title'] ?? group.first['name']}" × ${group.length} copies', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                          const SizedBox(height: 6),
                          ...group.asMap().entries.map((e) {
                            final isFirst = e.key == 0;
                            final s = e.value;
                            final isActive = s['isActive'] != false;
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  Icon(isFirst ? Icons.check_circle : Icons.cancel_outlined, size: 16, color: isFirst ? const Color(0xFF22C55E) : const Color(0xFFEF4444)),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text('${s['id']} · ${isActive ? "ACTIVE" : "INACTIVE"}', style: const TextStyle(color: Colors.white60, fontSize: 12), overflow: TextOverflow.ellipsis)),
                                  if (!isFirst)
                                    Text(isActive ? '→ will deactivate' : '→ already inactive', style: TextStyle(color: isActive ? Colors.orange : Colors.white38, fontSize: 11)),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel', style: TextStyle(color: Colors.white70))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white),
              onPressed: () async {
                Navigator.of(ctx).pop();
                int count = 0;
                for (final entry in duplicates) {
                  final group = entry.value;
                  for (int i = 1; i < group.length; i++) {
                    final id = group[i]['id']?.toString();
                    if (id != null && group[i]['isActive'] != false) {
                      try {
                        await _repository.toggleServiceAvailability(id, false, reason: 'Duplicate merge by admin');
                        count++;
                      } catch (_) {}
                    }
                  }
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Deactivated $count duplicate entries.'), backgroundColor: const Color(0xFF22C55E)),
                  );
                  _loadCatalog();
                }
              },
              child: const Text('Deactivate Duplicates'),
            ),
          ],
        ),
      ),
    );
  }

  // ── CSV EXPORT & IMPORT ───────────────────────────────────────────────────
  void _handleExportCsv() {
    final buffer = StringBuffer();
    buffer.writeln('ID,Title,Category,BasePricePaise,BasePriceRupees,DurationMinutes,Active,BookingsCount');
    for (final s in _filteredServices) {
      final id = s['id']?.toString() ?? '';
      final title = (s['title']?.toString() ?? s['name']?.toString() ?? '').replaceAll(',', ' ');
      final cat = (s['categoryId']?.toString() ?? '').replaceAll(',', ' ');
      final paise = (s['basePricePaise'] as num?) ?? 0;
      final rupees = (paise / 100).toStringAsFixed(2);
      final dur = s['durationMinutes'] ?? 60;
      final active = s['isActive'] != false;
      final bookings = s['bookingsCount'] ?? 0;
      buffer.writeln('$id,$title,$cat,$paise,$rupees,$dur,$active,$bookings');
    }

    Clipboard.setData(ClipboardData(text: buffer.toString()));

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Exported ${_filteredServices.length} services to CSV (copied to clipboard).'),
        backgroundColor: FixKaroDesignSystem.brandGold,
      ),
    );
  }

  Future<void> _handleImportCsv() async {
    final csvCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Import Services from CSV', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 550,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Paste comma-separated rows in format:\nTitle, Category, PriceRupees, DurationMinutes, Active',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: csvCtrl,
                  maxLines: 8,
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'monospace'),
                  decoration: const InputDecoration(
                    hintText: 'AC Deep Cleaning, cat_ac, 499, 60, true\nFan Installation, cat_electrical, 199, 30, true',
                    hintStyle: TextStyle(color: Colors.white24),
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Colors.white70))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.brandGold, foregroundColor: Colors.black),
              onPressed: () async {
                final raw = csvCtrl.text.trim();
                if (raw.isEmpty) return;
                final lines = raw.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
                int imported = 0;
                for (final line in lines) {
                  final parts = line.split(',').map((p) => p.trim()).toList();
                  if (parts.length >= 3) {
                    final title = parts[0];
                    final cat = parts[1];
                    final price = double.tryParse(parts[2]);
                    final dur = parts.length >= 4 && parts[3].isNotEmpty ? int.tryParse(parts[3]) : 60;
                    // A row with a mistyped number is skipped, not imported at a made-up one
                    if (price == null || dur == null) continue;
                    final act = parts.length >= 5 ? parts[4].toLowerCase() != 'false' : true;
                    try {
                      await _repository.createService(
                        categoryId: cat,
                        title: title,
                        basePricePaise: (price * 100).round(),
                        durationMinutes: dur,
                        isActive: act,
                      );
                      imported++;
                    } catch (_) {}
                  }
                }
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Imported $imported of ${lines.length} rows from CSV.'), backgroundColor: FixKaroDesignSystem.successGreen),
                  );
                  _loadCatalog();
                }
              },
              child: const Text('Import Rows'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: FixKaroDesignSystem.brandGold));
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(_errorMessage!, style: const TextStyle(color: FixKaroDesignSystem.errorRose)),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _loadCatalog, child: const Text('Retry')),
          ],
        ),
      );
    }

    final filtered = _filteredServices;
    final totalPages = (filtered.length / _pageSize).ceil().clamp(1, 9999);
    final pagedServices = filtered.skip((_currentPage - 1) * _pageSize).take(_pageSize).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── TOP ACTION BAR: SEARCH, FILTERS, BUTTONS ─────────────────────────
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              // Row 1: Search & Category filter
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search services by title, category, ID...',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {
                                    _searchQuery = '';
                                    _currentPage = 1;
                                  });
                                },
                              )
                            : null,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (val) => setState(() {
                        _searchQuery = val.trim();
                        _currentPage = 1;
                      }),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedCategory ?? 'ALL',
                      isExpanded: true,
                      decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                      items: [
                        const DropdownMenuItem(value: 'ALL', child: Text('All Categories')),
                        ..._categories.map((c) => DropdownMenuItem(
                              value: c['id']?.toString(),
                              child: Text(c['name']?.toString() ?? c['title']?.toString() ?? 'Category', overflow: TextOverflow.ellipsis),
                            )),
                      ],
                      onChanged: (val) => setState(() {
                        _selectedCategory = val == 'ALL' ? null : val;
                        _currentPage = 1;
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Row 2: Sort, Add Service, Bulk, Actions
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  DropdownButton<String>(
                    value: _sortBy,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: 'NAME', child: Text('Sort: Name (A-Z)')),
                      DropdownMenuItem(value: 'PRICE_ASC', child: Text('Sort: Price (Low → High)')),
                      DropdownMenuItem(value: 'PRICE_DESC', child: Text('Sort: Price (High → Low)')),
                      DropdownMenuItem(value: 'UPDATED', child: Text('Sort: Recently Updated')),
                    ],
                    onChanged: (val) {
                      if (val != null) setState(() => _sortBy = val);
                    },
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.brandGold, foregroundColor: Colors.black),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('New Service'),
                        onPressed: _handleCreateService,
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.percent_rounded, size: 18),
                        label: const Text('Bulk Price %'),
                        onPressed: _handleBulkPriceUpdate,
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'More Catalog Actions',
                        icon: const Icon(Icons.more_vert),
                        onSelected: (val) {
                          if (val == 'EXPORT') _handleExportCsv();
                          if (val == 'IMPORT') _handleImportCsv();
                          if (val == 'CATEGORIES') _handleManageCategories();
                          if (val == 'MERGE_DUPS') _handleMergeDuplicates();
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(value: 'EXPORT', child: Row(children: [Icon(Icons.download, size: 18), SizedBox(width: 8), Text('Export CSV')])),
                          PopupMenuItem(value: 'IMPORT', child: Row(children: [Icon(Icons.upload, size: 18), SizedBox(width: 8), Text('Import CSV')])),
                          PopupMenuItem(value: 'CATEGORIES', child: Row(children: [Icon(Icons.category, size: 18), SizedBox(width: 8), Text('Manage Categories')])),
                          PopupMenuItem(value: 'MERGE_DUPS', child: Row(children: [Icon(Icons.merge_type, size: 18), SizedBox(width: 8), Text('Find Duplicates & Merge')])),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Filter chips (All / Active / Inactive) + Selection summary
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    label: Text('All (${_services.length})'),
                    selected: _statusFilter == 'ALL',
                    onSelected: (_) => setState(() {
                      _statusFilter = 'ALL';
                      _currentPage = 1;
                    }),
                  ),
                  ChoiceChip(
                    label: Text('Active (${_services.where((s) => s['isActive'] != false).length})'),
                    selected: _statusFilter == 'ACTIVE',
                    selectedColor: FixKaroDesignSystem.successGreen.withValues(alpha: 0.25),
                    onSelected: (_) => setState(() {
                      _statusFilter = 'ACTIVE';
                      _currentPage = 1;
                    }),
                  ),
                  ChoiceChip(
                    label: Text('Disabled (${_services.where((s) => s['isActive'] == false).length})'),
                    selected: _statusFilter == 'INACTIVE',
                    selectedColor: FixKaroDesignSystem.errorRose.withValues(alpha: 0.25),
                    onSelected: (_) => setState(() {
                      _statusFilter = 'INACTIVE';
                      _currentPage = 1;
                    }),
                  ),
                  FilterChip(
                    label: const Text('Hide Test Services'),
                    selected: _hideTestServices,
                    selectedColor: FixKaroDesignSystem.brandGold.withValues(alpha: 0.25),
                    onSelected: (val) => setState(() {
                      _hideTestServices = val;
                      _currentPage = 1;
                    }),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: _selectedServiceIds.length == filtered.length && filtered.isNotEmpty,
                        tristate: _selectedServiceIds.isNotEmpty && _selectedServiceIds.length < filtered.length,
                        onChanged: (val) {
                          setState(() {
                            if (val == true) {
                              _selectedServiceIds.addAll(filtered.map((s) => s['id']?.toString()).whereType<String>());
                            } else {
                              _selectedServiceIds.clear();
                            }
                          });
                        },
                      ),
                      const Text('Select All', style: TextStyle(fontSize: 13, color: Colors.white70)),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),

        // ── BULK SELECTION ACTION BANNER ─────────────────────────────────────
        if (_selectedServiceIds.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: FixKaroDesignSystem.brandGold.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: FixKaroDesignSystem.brandGold.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                Text(
                  '${_selectedServiceIds.length} service(s) selected',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandGold),
                ),
                const Spacer(),
                TextButton.icon(
                  icon: const Icon(Icons.check_circle_outline, size: 16, color: FixKaroDesignSystem.successGreen),
                  label: const Text('Activate', style: TextStyle(color: FixKaroDesignSystem.successGreen)),
                  onPressed: () => _handleBulkStatusUpdate(true),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  icon: const Icon(Icons.block, size: 16, color: FixKaroDesignSystem.errorRose),
                  label: const Text('Deactivate', style: TextStyle(color: FixKaroDesignSystem.errorRose)),
                  onPressed: () => _handleBulkStatusUpdate(false),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  icon: const Icon(Icons.percent_rounded, size: 16, color: Colors.white70),
                  label: const Text('Adjust Price %', style: TextStyle(color: Colors.white70)),
                  onPressed: _handleBulkPriceUpdate,
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: 'Clear selection',
                  onPressed: () => setState(() => _selectedServiceIds.clear()),
                ),
              ],
            ),
          ),

        // ── SERVICES LIST ────────────────────────────────────────────────────
        Expanded(
          child: pagedServices.isEmpty
              ? const Center(child: Text('No services found matching filters.', style: TextStyle(color: Color(0xFF9CA3AF))))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  itemCount: pagedServices.length,
                  itemBuilder: (context, index) {
                    final s = pagedServices[index];
                    final id = s['id']?.toString() ?? '';
                    final title = s['title']?.toString() ?? s['name']?.toString() ?? 'Service';
                    final subcat = s['subcategory']?.toString() ?? '';
                    final pricePaise = (s['basePricePaise'] as num?) ?? 0;
                    final priceRupees = (pricePaise / 100).toStringAsFixed(0);
                    final duration = s['durationMinutes'] ?? 60;
                    final commission = s['commissionPercent'] ?? 15.0;
                    final eligibility = (s['workerEligibility']?.toString() ?? 'ALL_VERIFIED').replaceAll('_', ' ');
                    final isActive = s['isActive'] != false;
                    final imageUrl = s['imageUrl']?.toString() ?? '';
                    final bookingsCount = s['bookingsCount'] ?? 0;
                    final isSelected = _selectedServiceIds.contains(id);

                    // Category Name resolution
                    final catObj = _categories.firstWhere(
                      (c) => c['id']?.toString() == s['categoryId']?.toString(),
                      orElse: () => {'name': s['category'] != null ? s['category']['name'] : 'Category'},
                    );
                    final catName = catObj['name']?.toString() ?? 'Service';

                    return Opacity(
                      opacity: isActive ? 1.0 : 0.60,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Row(
                          children: [
                            Checkbox(
                              value: isSelected,
                              onChanged: (val) {
                                setState(() {
                                  if (val == true) {
                                    _selectedServiceIds.add(id);
                                  } else {
                                    _selectedServiceIds.remove(id);
                                  }
                                });
                              },
                            ),
                            // Service Image Thumbnail
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.white12),
                              ),
                              child: imageUrl.isNotEmpty
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.network(
                                        imageUrl,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => Icon(
                                          Icons.design_services_rounded,
                                          color: isActive ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText,
                                          size: 24,
                                        ),
                                      ),
                                    )
                                  : Icon(
                                      Icons.design_services_rounded,
                                      color: isActive ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText,
                                      size: 24,
                                    ),
                            ),
                            const SizedBox(width: 14),
                            // Details
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          title,
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text('₹$priceRupees', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      FixKaroStatusBadge(
                                        label: catName.toUpperCase(),
                                        color: Colors.blueGrey,
                                      ),
                                      FixKaroStatusBadge(
                                        label: isActive ? 'ACTIVE' : 'DISABLED',
                                        color: isActive ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
                                      ),
                                      if (_isTestOrDuplicate(s))
                                        const FixKaroStatusBadge(
                                          label: 'TEST / DUP',
                                          color: Colors.amber,
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 4,
                                    children: [
                                      Text('ID: $id', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                      if (subcat.isNotEmpty)
                                        Text('Subcat: $subcat', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                      Text('18% GST', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                      Text('Duration: ${duration}m', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                      Text('Bookings: $bookingsCount', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                      Text('Comm: $commission%', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                      Text('Elig: $eligibility', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            // Row Action Buttons
                            IconButton(
                              icon: const Icon(Icons.price_change_outlined, size: 20),
                              tooltip: 'Price & History',
                              onPressed: () => _handlePriceManagement(s),
                            ),
                            IconButton(
                              icon: const Icon(Icons.location_on_outlined, size: 20),
                              tooltip: 'Per-Area Pricing',
                              onPressed: () => _handleAreaPricing(s),
                            ),
                            IconButton(
                              icon: const Icon(Icons.history_rounded, size: 20),
                              tooltip: 'Service Activity Audit',
                              onPressed: () => _handleServiceActivity(s),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_rounded, size: 20),
                              tooltip: 'Edit Service Details',
                              onPressed: () => _handleEditService(s),
                            ),
                            IconButton(
                              icon: const Icon(Icons.copy_rounded, size: 19),
                              tooltip: 'Duplicate Service',
                              onPressed: () => _handleDuplicateService(s),
                            ),
                            const SizedBox(width: 8),
                            // Disable / Enable Toggle Button
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: isActive ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen,
                                side: BorderSide(color: isActive ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen),
                              ),
                              onPressed: _togglingServiceIds.contains(id) ? null : () => _handleToggleAvailability(id, title, isActive),
                              child: _togglingServiceIds.contains(id)
                                  ? SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: isActive ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen,
                                      ),
                                    )
                                  : Text(isActive ? 'Disable' : 'Enable'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),

        // ── PAGINATION BAR ───────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Colors.white12)),
          ),
          child: Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Builder(
                builder: (context) {
                  final testHiddenCount = _hideTestServices ? _services.where(_isTestOrDuplicate).length : 0;
                  final suffix = testHiddenCount > 0 ? " ($testHiddenCount test hidden)" : "";
                  final totalCount = _hideTestServices ? "${filtered.length} of ${_services.length}" : "${filtered.length}";
                  return Text(
                    "Showing ${filtered.isEmpty ? 0 : ((_currentPage - 1) * _pageSize) + 1} - ${((_currentPage * _pageSize)).clamp(0, filtered.length)} of $totalCount services$suffix",
                    style: const TextStyle(color: Colors.white60, fontSize: 13),
                  );
                },
              ),
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left),
                    onPressed: _currentPage > 1
                        ? () => setState(() => _currentPage--)
                        : null,
                  ),
                  Text('Page $_currentPage of $totalPages', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  IconButton(
                    icon: const Icon(Icons.chevron_right),
                    onPressed: _currentPage < totalPages
                        ? () => setState(() => _currentPage++)
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
