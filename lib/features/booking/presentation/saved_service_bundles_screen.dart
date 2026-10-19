import 'package:flutter/material.dart';
import '../data/booking_repository.dart';

class SavedServiceBundlesScreen extends StatefulWidget {
  const SavedServiceBundlesScreen({super.key});

  @override
  State<SavedServiceBundlesScreen> createState() =>
      _SavedServiceBundlesScreenState();
}

class _SavedServiceBundlesScreenState extends State<SavedServiceBundlesScreen> {
  final BookingRepository _repo = BookingRepository.instance;
  bool _isLoading = true;
  String? _error;
  List<dynamic> _bundles = [];

  @override
  void initState() {
    super.initState();
    _loadBundles();
  }

  Future<void> _loadBundles() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final list = await _repo.fetchSavedBundles();
      setState(() {
        _bundles = list;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _deleteBundle(String bundleId) async {
    await _repo.deleteSavedBundle(bundleId);
    _loadBundles();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Saved Service Bundles'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loadBundles,
          )
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _bundles.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 12),
            Text('Error loading saved bundles: $_error'),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _loadBundles, child: const Text('Retry')),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Explanatory Note
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.amber.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.amber.shade200),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.inventory_2_outlined, color: Colors.amber.shade900),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Saved bundles let you re-request your favorite recurring multi-service combinations in 1 tap. Current catalog prices are always recalculated live from the backend.',
                  style: TextStyle(color: Colors.amber.shade900, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_bundles.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                'No saved bundles yet. Save your favorite recurring service combinations for fast one-tap booking.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ),
          )
        else
          ..._bundles.map((bundle) {
            final bundleId = bundle['id'] ?? 'BNDL';
            final title = bundle['title'] ?? 'Custom Bundle';
            final desc = bundle['description'] ?? '';
            final estTotal = bundle['catalogEstimatedTotalRupees'] ?? 0;
            final items = (bundle['items'] as List?) ?? [];

            return Card(
              margin: const EdgeInsets.only(bottom: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              elevation: 2,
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
                            title.toString(),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Delete Bundle',
                          icon: const Icon(Icons.delete_outline, size: 20, color: Colors.grey),
                          onPressed: () => _deleteBundle(bundleId),
                        ),
                      ],
                    ),
                    if (desc.toString().isNotEmpty) ...[
                      Text(desc.toString(), style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
                      const SizedBox(height: 8),
                    ],
                    const Divider(),
                    const Text('Included Services:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: Colors.grey)),
                    const SizedBox(height: 6),
                    ...items.map((item) {
                      final itemTitle = item['serviceTitle'] ?? 'Service';
                      final qty = item['quantity'] ?? 1;
                      final unitPrice = item['currentUnitPriceRupees'] ?? 0;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('• $itemTitle (x$qty)', style: const TextStyle(fontSize: 13)),
                            Text('₹${unitPrice * qty}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                          ],
                        ),
                      );
                    }),
                    const Divider(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Catalog Total (Live)', style: TextStyle(fontSize: 11, color: Colors.grey)),
                            Text(
                              '₹$estTotal',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.indigo),
                            ),
                          ],
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo, foregroundColor: Colors.white),
                          icon: const Icon(Icons.flash_on, size: 16),
                          label: const Text('Book Bundle'),
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Configuring bundle "$title" into booking checkout...')),
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
