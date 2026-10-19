import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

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

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _services = [];
  List<Map<String, dynamic>> _categories = [];
  String _searchQuery = '';
  String? _selectedCategory;

  static const List<String> _workerEligibilityOptions = [
    'ALL_VERIFIED',
    'TIER_1_SPECIALIST',
    'CERTIFIED_PRO',
    'BACKGROUND_CHECKED',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialServices != null || widget.initialCategories != null) {
      _services = widget.initialServices ?? [];
      _categories = widget.initialCategories ?? [];
      _isLoading = false;
    } else {
      _loadCatalog();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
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

  Future<void> _handleEditService(Map<String, dynamic> service) async {
    final id = service['id']?.toString() ?? '';
    final titleController = TextEditingController(text: service['title']?.toString() ?? service['name']?.toString() ?? '');
    final subcatController = TextEditingController(text: service['subcategory']?.toString() ?? '');
    final descController = TextEditingController(text: service['description']?.toString() ?? '');
    final imageController = TextEditingController(text: service['imageUrl']?.toString() ?? '');
    final pricePaise = (service['basePricePaise'] as num?) ?? 0;
    final priceController = TextEditingController(text: (pricePaise / 100).toStringAsFixed(0));
    final durationController = TextEditingController(text: (service['durationMinutes'] ?? 60).toString());
    final commissionController = TextEditingController(text: (service['commissionPercent'] ?? 15.0).toString());
    String selectedEligibility = service['workerEligibility']?.toString() ?? 'ALL_VERIFIED';
    bool isActive = service['isActive'] != false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text('Edit Service: ${titleController.text}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 600),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(labelText: 'Service Title *', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: subcatController,
                          decoration: const InputDecoration(labelText: 'Subcategory', border: OutlineInputBorder()),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _workerEligibilityOptions.contains(selectedEligibility)
                              ? selectedEligibility
                              : _workerEligibilityOptions.first,
                          decoration: const InputDecoration(labelText: 'Worker Eligibility', border: OutlineInputBorder()),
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
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: priceController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Base Price (₹) *', prefixText: '₹ ', border: OutlineInputBorder()),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: durationController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Duration (Mins)', border: OutlineInputBorder()),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: commissionController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Commission %', suffixText: '%', border: OutlineInputBorder()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: imageController,
                    decoration: const InputDecoration(labelText: 'Image URL', hintText: 'https://...', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descController,
                    decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder()),
                    maxLines: 3,
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    title: const Text('Active in Marketplace'),
                    subtitle: Text(isActive ? 'Visible to customers and workers' : 'Hidden from booking search'),
                    value: isActive,
                    onChanged: (v) => setModalState(() => isActive = v),
                    contentPadding: EdgeInsets.zero,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    final priceRupees = double.tryParse(priceController.text.trim()) ?? 0;
    final duration = int.tryParse(durationController.text.trim()) ?? 60;
    final commission = double.tryParse(commissionController.text.trim()) ?? 15.0;

    final success = await _repository.updateService(
      id,
      title: titleController.text.trim(),
      description: descController.text.trim(),
      basePricePaise: (priceRupees * 100).toInt(),
      durationMinutes: duration,
      isActive: isActive,
      subcategory: subcatController.text.trim(),
      imageUrl: imageController.text.trim(),
      workerEligibility: selectedEligibility,
      commissionPercent: commission,
    );

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Service updated successfully.'), backgroundColor: FixKaroDesignSystem.successGreen),
      );
      _loadCatalog();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to update service. Please check fields and retry.'),
          backgroundColor: FixKaroDesignSystem.errorRose,
        ),
      );
    }
  }

  Future<void> _handleCreateService() async {
    final titleController = TextEditingController();
    final subcatController = TextEditingController();
    final descController = TextEditingController();
    final priceController = TextEditingController();
    final durationController = TextEditingController(text: '60');
    final commissionController = TextEditingController(text: '15');
    final imageController = TextEditingController();
    String selectedEligibility = 'ALL_VERIFIED';
    bool isActive = true;
    String? chosenCategory = _categories.isNotEmpty ? _categories.first['id']?.toString() : 'cat_general';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: const Text('Create New Catalog Service'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 600),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_categories.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue: chosenCategory,
                      decoration: const InputDecoration(labelText: 'Category *', border: OutlineInputBorder()),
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
                    controller: titleController,
                    decoration: const InputDecoration(labelText: 'Service Title *', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: subcatController,
                          decoration: const InputDecoration(labelText: 'Subcategory', border: OutlineInputBorder()),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: selectedEligibility,
                          decoration: const InputDecoration(labelText: 'Worker Eligibility', border: OutlineInputBorder()),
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
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: priceController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Base Price (₹) *', prefixText: '₹ ', border: OutlineInputBorder()),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: durationController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Duration (Mins)', border: OutlineInputBorder()),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: commissionController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Commission %', suffixText: '%', border: OutlineInputBorder()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: imageController,
                    decoration: const InputDecoration(labelText: 'Image URL', hintText: 'https://...', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descController,
                    decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder()),
                    maxLines: 3,
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    title: const Text('Active in Marketplace'),
                    subtitle: const Text('Immediately available for customer booking and worker dispatch'),
                    value: isActive,
                    onChanged: (v) => setModalState(() => isActive = v),
                    contentPadding: EdgeInsets.zero,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.white),
              onPressed: () {
                if (titleController.text.trim().isNotEmpty && priceController.text.trim().isNotEmpty) {
                  Navigator.of(ctx).pop(true);
                }
              },
              child: const Text('Create Service'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    final priceRupees = double.tryParse(priceController.text.trim()) ?? 0;
    final duration = int.tryParse(durationController.text.trim()) ?? 60;
    final commission = double.tryParse(commissionController.text.trim()) ?? 15.0;

    final success = await _repository.createService(
      categoryId: chosenCategory ?? 'cat_general',
      title: titleController.text.trim(),
      description: descController.text.trim().isNotEmpty ? descController.text.trim() : null,
      basePricePaise: (priceRupees * 100).toInt(),
      durationMinutes: duration,
      isActive: isActive,
      subcategory: subcatController.text.trim(),
      imageUrl: imageController.text.trim(),
      workerEligibility: selectedEligibility,
      commissionPercent: commission,
    );

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Service created successfully.'), backgroundColor: FixKaroDesignSystem.successGreen),
      );
      _loadCatalog();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to create service.')),
      );
    }
  }

  Future<void> _handleToggleAvailability(String serviceId, String title, bool currentActive) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(currentActive ? 'Deactivate Service' : 'Activate Service'),
        content: Text('Are you sure you want to ${currentActive ? "disable" : "enable"} "$title"?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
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

    final success = await _repository.updateService(serviceId, isActive: !currentActive);
    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Service availability updated.'),
          backgroundColor: !currentActive ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
        ),
      );
      _loadCatalog();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to update service availability.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = _services.where((s) {
      final title = (s['title']?.toString() ?? s['name']?.toString() ?? '').toLowerCase();
      final id = (s['id']?.toString() ?? '').toLowerCase();
      final subcat = (s['subcategory']?.toString() ?? '').toLowerCase();
      final matchesCat = _selectedCategory == null || s['categoryId'] == _selectedCategory;
      final matchesQuery = query.isEmpty || title.contains(query) || id.contains(query) || subcat.contains(query);
      return matchesCat && matchesQuery;
    }).toList();

    return Column(
      children: [
        // Search & Action Header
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
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search services by name, subcategory or code...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val),
                ),
              ),
              const SizedBox(width: 16),
              if (_categories.isNotEmpty) ...[
                DropdownButton<String?>(
                  value: _selectedCategory,
                  hint: const Text('All Categories'),
                  underline: const SizedBox.shrink(),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All Categories'),
                    ),
                    ..._categories.map((c) => DropdownMenuItem<String?>(
                          value: c['id']?.toString(),
                          child: Text(c['name']?.toString() ?? c['title']?.toString() ?? 'Category'),
                        )),
                  ],
                  onChanged: (val) => setState(() => _selectedCategory = val),
                ),
                const SizedBox(width: 12),
              ],
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New Service'),
                onPressed: _handleCreateService,
              ),
              const SizedBox(width: 12),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Refresh',
                onPressed: _loadCatalog,
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Services Catalog Body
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
                          ElevatedButton(onPressed: _loadCatalog, child: const Text('Retry')),
                        ],
                      ),
                    )
                  : filtered.isEmpty
                      ? const Center(
                          child: FixKaroEmptyState(
                            title: 'No Services Found',
                            description: 'No catalog services match your current query.',
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                          itemCount: filtered.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final s = filtered[index];
                            final id = s['id']?.toString() ?? '';
                            final title = s['title']?.toString() ?? s['name']?.toString() ?? 'Service';
                            final subcat = s['subcategory']?.toString() ?? '';
                            final basePricePaise = (s['basePricePaise'] as num?) ?? 0;
                            final priceRupees = (basePricePaise / 100).toStringAsFixed(0);
                            final duration = s['durationMinutes'] ?? 60;
                            final commission = s['commissionPercent'] ?? 15;
                            final eligibility = (s['workerEligibility']?.toString() ?? 'ALL_VERIFIED').replaceAll('_', ' ');
                            final isActive = s['isActive'] != false;
                            final imageUrl = s['imageUrl']?.toString() ?? '';

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Service Image or Fallback Icon
                                  Container(
                                    width: 56,
                                    height: 56,
                                    decoration: BoxDecoration(
                                      color: (isActive ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText).withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: imageUrl.isNotEmpty
                                        ? Image.network(
                                            imageUrl,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) => Icon(
                                              Icons.design_services_rounded,
                                              color: isActive ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText,
                                              size: 28,
                                            ),
                                          )
                                        : Icon(
                                            Icons.design_services_rounded,
                                            color: isActive ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText,
                                            size: 28,
                                          ),
                                  ),
                                  const SizedBox(width: 16),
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
                                            FixKaroStatusBadge(
                                              label: isActive ? 'ACTIVE' : 'DISABLED',
                                              color: isActive ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
                                            ),
                                            const SizedBox(width: 8),
                                            Text('₹$priceRupees', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Wrap(
                                          spacing: 12,
                                          runSpacing: 4,
                                          children: [
                                            Text('ID: $id', style: const TextStyle(color: const Color(0xFF9CA3AF), fontSize: 12)),
                                            if (subcat.isNotEmpty)
                                              Text('Subcategory: $subcat', style: const TextStyle(color: const Color(0xFF9CA3AF), fontSize: 12)),
                                            Text('Duration: ${duration}m', style: const TextStyle(color: const Color(0xFF9CA3AF), fontSize: 12)),
                                            Text('Commission: $commission%', style: const TextStyle(color: const Color(0xFF9CA3AF), fontSize: 12)),
                                            Text('Eligibility: $eligibility', style: const TextStyle(color: const Color(0xFF9CA3AF), fontSize: 12)),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  IconButton(
                                    icon: const Icon(Icons.edit_rounded, size: 20),
                                    tooltip: 'Edit Service Details',
                                    onPressed: () => _handleEditService(s),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: isActive ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen,
                                      side: BorderSide(color: isActive ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen),
                                    ),
                                    onPressed: () => _handleToggleAvailability(id, title, isActive),
                                    child: Text(isActive ? 'Disable' : 'Enable'),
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
