import 'package:flutter/material.dart';
import '../data/admin_catalog_repository.dart';
import '../data/admin_repository.dart';

class AdminCatalogPricingView extends StatefulWidget {
  const AdminCatalogPricingView({super.key});

  @override
  State<AdminCatalogPricingView> createState() => _AdminCatalogPricingViewState();
}

class _AdminCatalogPricingViewState extends State<AdminCatalogPricingView> with SingleTickerProviderStateMixin {
  final AdminCatalogRepository _repository = AdminCatalogRepository();
  late TabController _tabController;

  bool _isLoading = false;
  String? _errorMessage;

  List<Map<String, dynamic>> _services = [];
  List<Map<String, dynamic>> _surgeRules = [];
  List<Map<String, dynamic>> _categories = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        _repository.fetchServices().catchError((_) => <Map<String, dynamic>>[]),
        _repository.fetchSurgeRules().catchError((_) => <Map<String, dynamic>>[]),
        _repository.fetchCategories().catchError((_) => <Map<String, dynamic>>[]),
      ]);

      if (mounted) {
        setState(() {
          _services = results[0];
          _surgeRules = results[1];
          _categories = results[2];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _showPriceHistoryDialog(Map<String, dynamic> service) async {
    final serviceId = service['id']?.toString() ?? '';
    showDialog(
      context: context,
      builder: (ctx) => FutureBuilder<List<Map<String, dynamic>>>(
        future: AdminRepository.instance.fetchServicePriceHistory(serviceId),
        builder: (ctx, snap) => AlertDialog(
          title: Text('Price History — ${service['title'] ?? 'Service'}'),
          content: SizedBox(
            width: 480,
            height: 300,
            child: snap.connectionState == ConnectionState.waiting
                ? const Center(child: CircularProgressIndicator())
                : snap.hasError
                    ? Center(child: Text('Failed to load price history: ${snap.error}'))
                    : (snap.data ?? []).isEmpty
                        ? const Center(child: Text('No price changes recorded yet.'))
                        : ListView.separated(
                            itemCount: snap.data!.length,
                            separatorBuilder: (_, _) => const Divider(height: 1),
                            itemBuilder: (_, i) {
                              final h = snap.data![i];
                              final oldR = ((h['oldPricePaise'] as num?) ?? 0) / 100;
                              final newR = ((h['newPricePaise'] as num?) ?? 0) / 100;
                              return ListTile(
                                dense: true,
                                title: Text('Rs ${oldR.toStringAsFixed(0)} → Rs ${newR.toStringAsFixed(0)}'),
                                subtitle: Text('${h['reason'] ?? 'Updated'} • ${h['createdAt'] ?? ''}'),
                              );
                            },
                          ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        ),
      ),
    );
  }

  void _showQuoteDialog() {
    final serviceIdController = TextEditingController(text: _services.isNotEmpty ? _services.first['id'] : '');
    final pincodeController = TextEditingController(text: '110001');
    Map<String, dynamic>? quoteResult;
    bool calculating = false;
    String? quoteError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.calculate_outlined, color: Color(0xFF38BDF8)),
              SizedBox(width: 8),
              Text('Customer Price Quote Preview'),
            ],
          ),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: serviceIdController,
                    decoration: const InputDecoration(labelText: 'Service ID', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pincodeController,
                    decoration: const InputDecoration(labelText: 'PIN Code (optional)', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: calculating
                        ? null
                        : () async {
                            setDialogState(() {
                              calculating = true;
                              quoteError = null;
                            });
                            try {
                              final res = await _repository.calculatePriceQuote({
                                'serviceId': serviceIdController.text.trim(),
                                'pincode': pincodeController.text.trim().isEmpty ? null : pincodeController.text.trim(),
                              });
                              setDialogState(() {
                                quoteResult = res;
                                calculating = false;
                              });
                            } catch (e) {
                              setDialogState(() {
                                quoteError = e.toString();
                                calculating = false;
                              });
                            }
                          },
                    child: calculating
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Calculate Quote'),
                  ),
                  if (quoteError != null) ...[
                    const SizedBox(height: 12),
                    Text(quoteError!, style: const TextStyle(color: Colors.red)),
                  ],
                  if (quoteResult != null) ...[
                    const Divider(height: 24),
                    Text('Base Price: Rs ${quoteResult!['service']?['basePriceRupees'] ?? 0}'),
                    Text('Add-ons Total: Rs ${(quoteResult!['addonsTotalPaise'] ?? 0) / 100}'),
                    Text('Surge Multiplier: ${quoteResult!['surge']?['multiplier'] ?? 1.0}x'),
                    Text('Surge Fee: Rs ${quoteResult!['surge']?['totalSurgeRupees'] ?? 0}'),
                    Text('GST (${quoteResult!['tax']?['taxPercent'] ?? 18}%): Rs ${quoteResult!['tax']?['taxRupees'] ?? 0}'),
                    const SizedBox(height: 8),
                    Text(
                      'Grand Total: Rs ${quoteResult!['grandTotalRupees'] ?? 0} (${quoteResult!['grandTotalPaise'] ?? 0} paise)',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.green),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const Text('Catalog & Pricing (B2)'),
        backgroundColor: const Color(0xFF1E293B),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.build_circle_outlined), text: 'Services'),
            Tab(icon: Icon(Icons.trending_up), text: 'Surge Rules'),
            Tab(icon: Icon(Icons.category_outlined), text: 'Categories'),
          ],
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.calculate_outlined, color: Color(0xFF38BDF8)),
            label: const Text('Quote Preview', style: TextStyle(color: Color(0xFF38BDF8))),
            onPressed: _showQuoteDialog,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Error: $_errorMessage', style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
                    ],
                  ),
                )
              : TabBarView(
                  controller: _tabController,
                  children: [
                    // Tab 1: Services
                    _services.isEmpty
                        ? const Center(child: Text('No services found', style: TextStyle(color: Colors.white70)))
                        : ListView.separated(
                            itemCount: _services.length,
                            separatorBuilder: (_, _) => const Divider(color: Color(0xFF334155), height: 1),                            itemBuilder: (context, index) {
                              final item = _services[index];
                              final bp = item['basePriceRupees'] ?? ((item['basePricePaise'] ?? 0) / 100);
                              final tax = item['taxRatePercent'] ?? ((item['taxRateBasisPoints'] ?? 1800) / 100);
                              return ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: const Color(0xFF38BDF8).withAlpha(51),
                                  child: const Icon(Icons.miscellaneous_services, color: Color(0xFF38BDF8)),
                                ),
                                title: Text(item['title'] ?? 'Untitled', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                                subtitle: Text(
                                  'Base: Rs $bp  |  GST: $tax%  |  Duration: ${item['durationMinutes'] ?? 60}m',
                                  style: const TextStyle(color: Colors.white60),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'Price History',
                                      icon: const Icon(Icons.history, color: Color(0xFF38BDF8), size: 20),
                                      onPressed: () => _showPriceHistoryDialog(item),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: (item['isActive'] == true) ? Colors.green.withAlpha(51) : Colors.red.withAlpha(51),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        (item['isActive'] == true) ? 'ACTIVE' : 'INACTIVE',
                                        style: TextStyle(
                                          color: (item['isActive'] == true) ? Colors.green : Colors.red,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),

                    // Tab 2: Surge Rules
                    _surgeRules.isEmpty
                        ? const Center(child: Text('No surge rules configured', style: TextStyle(color: Colors.white70)))
                        : ListView.separated(
                            itemCount: _surgeRules.length,
                            separatorBuilder: (_, _) => const Divider(color: Color(0xFF334155), height: 1),                            itemBuilder: (context, index) {
                              final rule = _surgeRules[index];
                              return ListTile(
                                leading: const Icon(Icons.bolt, color: Colors.amber),
                                title: Text(rule['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                                subtitle: Text(
                                  'Type: ${rule['ruleType']} | Multiplier: ${rule['multiplier'] ?? 1.0}x | Flat Surge: Rs ${rule['flatSurgeRupees'] ?? 0}',
                                  style: const TextStyle(color: Colors.white60),
                                ),
                                trailing: Text(
                                  (rule['isActive'] == true) ? 'ACTIVE' : 'DISABLED',
                                  style: TextStyle(
                                    color: (rule['isActive'] == true) ? Colors.green : Colors.grey,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              );
                            },
                          ),

                    // Tab 3: Categories
                    _categories.isEmpty
                        ? const Center(child: Text('No categories found', style: TextStyle(color: Colors.white70)))
                        : ListView.separated(
                            itemCount: _categories.length,
                            separatorBuilder: (_, _) => const Divider(color: Color(0xFF334155), height: 1),                            itemBuilder: (context, index) {
                              final cat = _categories[index];
                              return ListTile(
                                leading: const Icon(Icons.folder_outlined, color: Color(0xFF38BDF8)),
                                title: Text(cat['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                                subtitle: Text('Slug: ${cat['slug']}', style: const TextStyle(color: Colors.white60)),
                              );
                            },
                          ),
                  ],
                ),
    );
  }
}
