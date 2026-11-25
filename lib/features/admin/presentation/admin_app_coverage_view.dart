import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminAppCoverageView extends StatefulWidget {
  final AdminRepository? repository;
  final void Function(String targetModule)? onNavigateModule;
  const AdminAppCoverageView({super.key, this.repository, this.onNavigateModule});

  @override
  State<AdminAppCoverageView> createState() => _AdminAppCoverageViewState();
}

class _AdminAppCoverageViewState extends State<AdminAppCoverageView> {
  String _appFilter = 'ALL';
  String _statusFilter = 'ALL';
  String _search = '';
  bool _loading = false;
  String? _error;
  List<Map<String, String>> _liveEntries = [];

  static const Map<String, Map<String, int>> _beforeAfterCounts = {
    'customer_app': {'beforeHardcoded': 9, 'afterHardcoded': 0, 'adminControlled': 9},
    'customer_web': {'beforeHardcoded': 4, 'afterHardcoded': 0, 'adminControlled': 4},
    'worker_app': {'beforeHardcoded': 7, 'afterHardcoded': 0, 'adminControlled': 7},
  };

  static const List<Map<String, String>> _baselineEntries = [
    {'id': 'c1', 'app': 'customer_app', 'screen': 'checkout_screen.dart', 'item': 'Payment methods, COD limits, tip presets, fee labels', 'kind': 'Price/Payment', 'status': 'ADMIN-CONTROLLED', 'module': 'Checkout & Payment Rules'},
    {'id': 'c2', 'app': 'customer_app', 'screen': 'booking_summary_screen.dart', 'item': 'Lead time, cutoff, min order, reschedule limits', 'kind': 'Limit/Rule', 'status': 'ADMIN-CONTROLLED', 'module': 'Booking Rules'},
    {'id': 'c3', 'app': 'customer_app', 'screen': 'address_form_sheet.dart', 'item': 'Serviceability message & sample phone hint', 'kind': 'Phone/Text', 'status': 'ADMIN-CONTROLLED', 'module': 'Booking Rules & Localization'},
    {'id': 'c4', 'app': 'customer_app', 'screen': 'home_repository.dart', 'item': 'Popular searches, synonyms, recommended & rebook rows', 'kind': 'List/Discovery', 'status': 'ADMIN-CONTROLLED', 'module': 'Discovery Control'},
    {'id': 'c5', 'app': 'customer_app', 'screen': 'app_config_service.dart', 'item': 'Min version, force update, maintenance, banners, support', 'kind': 'Config', 'status': 'ADMIN-CONTROLLED', 'module': 'Versions & Messaging'},
    {'id': 'c6', 'app': 'customer_app', 'screen': 'feature_flag_service.dart', 'item': 'Rollout %, cohort/area targeting, kill switch', 'kind': 'Flag', 'status': 'ADMIN-CONTROLLED', 'module': 'Feature Flags & Rollouts'},
    {'id': 'c7', 'app': 'customer_app', 'screen': 'worker_card.dart', 'item': 'Worker card photo/rating/badge/KYC visibility', 'kind': 'Trust', 'status': 'ADMIN-CONTROLLED', 'module': 'Trust Display Rules'},
    {'id': 'w1', 'app': 'customer_web', 'screen': 'customer_web_home_view.dart', 'item': 'SEO meta, city/service pages, testimonials with proof, FAQs', 'kind': 'CMS/SEO', 'status': 'ADMIN-CONTROLLED', 'module': 'Customer Web CMS & SEO'},
    {'id': 'w2', 'app': 'customer_web', 'screen': 'customer_web_booking_view.dart', 'item': 'Checkout payment rules, tip presets, slot visibility', 'kind': 'Price/Payment', 'status': 'ADMIN-CONTROLLED', 'module': 'Checkout & Booking Rules'},
    {'id': 'w3', 'app': 'customer_web', 'screen': 'customer_web_cart_modal.dart', 'item': 'Minimum order & fee labels', 'kind': 'Price', 'status': 'ADMIN-CONTROLLED', 'module': 'Checkout & Payment Rules'},
    {'id': 'wk1', 'app': 'worker_app', 'screen': 'worker_repository.dart', 'item': 'Support phone, store URL, insurance PDF URL', 'kind': 'Phone/URL', 'status': 'ADMIN-CONTROLLED', 'module': 'Worker Content & Versions'},
    {'id': 'wk2', 'app': 'worker_app', 'screen': 'worker_onboarding', 'item': 'Step order, required docs, quiz pass mark, kit deposit', 'kind': 'Rules', 'status': 'ADMIN-CONTROLLED', 'module': 'Worker Onboarding Config'},
    {'id': 'wk3', 'app': 'worker_app', 'screen': 'worker_offers', 'item': 'Offer expiry, sequential/broadcast, rejection penalty, max concurrent', 'kind': 'Rules', 'status': 'ADMIN-CONTROLLED', 'module': 'Job Offer Engine'},
    {'id': 'wk4', 'app': 'worker_app', 'screen': 'worker_safety', 'item': 'Geofence radius, selfie check-in, SOS queue, mock-location flag', 'kind': 'Safety', 'status': 'ADMIN-CONTROLLED', 'module': 'Worker Safety & Location'},
    {'id': 'wk5', 'app': 'worker_app', 'screen': 'worker_device', 'item': 'Single active device, multi-account detection, rooted flag', 'kind': 'Security', 'status': 'ADMIN-CONTROLLED', 'module': 'Device Integrity'},
    {'id': 'wk6', 'app': 'worker_app', 'screen': 'worker_earnings', 'item': 'Payout schedule, min payout, bank cooling period', 'kind': 'Finance', 'status': 'ADMIN-CONTROLLED', 'module': 'Earnings & Withdrawals'},
  ];

  @override
  void initState() {
    super.initState();
    _liveEntries = List<Map<String, String>>.from(_baselineEntries);
    if (widget.repository != null) {
      _syncFromBackend();
    }
  }

  Future<void> _syncFromBackend() async {
    if (widget.repository == null) return;
    setState(() { _loading = true; _error = null; });
    try {
      final res = await widget.repository!.fetchB17AppCoverage();
      final list = res['data'];
      if (!mounted) return;
      if (list is List && list.isNotEmpty) {
        setState(() {
          _liveEntries = list.map((e) {
            final m = Map<String, dynamic>.from(e as Map);
            return {
              'id': (m['id'] ?? '').toString(),
              'app': (m['app_id'] ?? 'CUSTOMER_APP').toString().toLowerCase(),
              'screen': (m['screen'] ?? '').toString(),
              'item': (m['field_name'] ?? '').toString(),
              'kind': (m['field_type'] ?? 'TEXT').toString(),
              'status': (m['status'] ?? 'ADMIN-CONTROLLED').toString(),
              'module': (m['admin_module'] ?? 'app_config').toString(),
            };
          }).toList();
          _loading = false;
        });
      } else {
        setState(() => _loading = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _convertEntry(Map<String, String> entry) async {
    if (widget.repository == null) return;
    final keyCtrl = TextEditingController(text: entry['item'] ?? '');
    final reasonCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Convert Hardcoded Item to Config'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: keyCtrl, decoration: const InputDecoration(labelText: 'Config Key')),
          TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason (required)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (reasonCtrl.text.trim().isEmpty) return;
              await widget.repository!.convertB17CoverageItem(entry['id'] ?? '', keyCtrl.text.trim(), entry['module'] ?? 'app_config', reasonCtrl.text.trim());
              if (ctx.mounted) Navigator.pop(ctx);
              _syncFromBackend();
            },
            child: const Text('Convert'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _liveEntries.where((e) {
      if (_appFilter != 'ALL' && e['app'] != _appFilter) return false;
      if (_statusFilter != 'ALL' && e['status'] != _statusFilter) return false;
      if (_search.isNotEmpty) {
        final q = _search.toLowerCase();
        return e['screen']!.toLowerCase().contains(q) ||
            e['item']!.toLowerCase().contains(q) ||
            e['module']!.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    int countApp(String app) => _liveEntries.where((e) => e['app'] == app).length;
    int countStatus(String st) => _liveEntries.where((e) => e['status'] == st).length;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(child: Text('App Control Coverage Map (Phase 0 -> 100% Controlled)', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold))),
            if (widget.repository != null)
              IconButton(onPressed: _syncFromBackend, icon: const Icon(Icons.refresh, color: Colors.white70)),
          ]),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              _badge('Customer App', '${countApp('customer_app')} tracked (Before 9 HC -> After ${_beforeAfterCounts['customer_app']!['afterHardcoded']} HC)', Colors.blueAccent),
              _badge('Customer Web', '${countApp('customer_web')} tracked (Before 4 HC -> After ${_beforeAfterCounts['customer_web']!['afterHardcoded']} HC)', Colors.tealAccent),
              _badge('Worker App', '${countApp('worker_app')} tracked (Before 7 HC -> After ${_beforeAfterCounts['worker_app']!['afterHardcoded']} HC)', Colors.orangeAccent),
              _badge('Admin-Controlled', '${countStatus('ADMIN-CONTROLLED')}', Colors.greenAccent),
              _badge('Hardcoded Remaining', '${countStatus('HARDCODED')}', Colors.amberAccent),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text('Sync error (showing baseline): $_error', style: const TextStyle(color: Colors.redAccent, fontSize: 12))),
              TextButton(onPressed: _syncFromBackend, child: const Text('Retry')),
            ]),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: const InputDecoration(
                    hintText: 'Search screen, item, module...',
                    hintStyle: TextStyle(color: Colors.white38),
                    prefixIcon: Icon(Icons.search, color: Colors.white38, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _search = v.trim()),
                ),
              ),
              DropdownButton<String>(
                value: _appFilter,
                dropdownColor: const Color(0xFF1E293B),
                style: const TextStyle(color: Colors.white),
                items: const [
                  DropdownMenuItem(value: 'ALL', child: Text('All Apps')),
                  DropdownMenuItem(value: 'customer_app', child: Text('Customer App')),
                  DropdownMenuItem(value: 'customer_web', child: Text('Customer Web')),
                  DropdownMenuItem(value: 'worker_app', child: Text('Worker App')),
                ],
                onChanged: (v) => setState(() => _appFilter = v ?? 'ALL'),
              ),
              DropdownButton<String>(
                value: _statusFilter,
                dropdownColor: const Color(0xFF1E293B),
                style: const TextStyle(color: Colors.white),
                items: const [
                  DropdownMenuItem(value: 'ALL', child: Text('All Statuses')),
                  DropdownMenuItem(value: 'ADMIN-CONTROLLED', child: Text('ADMIN-CONTROLLED')),
                  DropdownMenuItem(value: 'HARDCODED', child: Text('HARDCODED')),
                  DropdownMenuItem(value: 'BACKEND', child: Text('BACKEND')),
                ],
                onChanged: (v) => setState(() => _statusFilter = v ?? 'ALL'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? const Center(child: Text('No coverage entries match filter.', style: TextStyle(color: Colors.white54)))
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final e = filtered[i];
                          final st = e['status']!;
                          final color = st == 'ADMIN-CONTROLLED' ? Colors.greenAccent : (st == 'HARDCODED' ? Colors.amberAccent : Colors.lightBlueAccent);
                          return Card(
                            color: const Color(0xFF18191E),
                            child: ListTile(
                              title: Text('${e['app']} · ${e['screen']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                              subtitle: Text('${e['item']} (${e['kind']}) → ${e['module']}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                              trailing: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                                if (st == 'HARDCODED' && widget.repository != null)
                                  TextButton(onPressed: () => _convertEntry(e), child: const Text('Convert')),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
                                  child: Text(st, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
                                ),
                              ]),
                              onTap: () => widget.onNavigateModule?.call(e['module']!),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _badge(String label, String val, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: const Color(0xFF18191E), borderRadius: BorderRadius.circular(8), border: Border.all(color: color.withValues(alpha: 0.4))),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$label: ', style: const TextStyle(color: Colors.white54, fontSize: 12)),
            Text(val, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12)),
          ],
        ),
      );
}
