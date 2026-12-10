import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminServiceAreaView extends StatefulWidget {
  const AdminServiceAreaView({
    super.key,
    this.initialCities,
    this.initialAreas,
  });

  final List<Map<String, dynamic>>? initialCities;
  final List<Map<String, dynamic>>? initialAreas;

  @override
  State<AdminServiceAreaView> createState() => _AdminServiceAreaViewState();
}

class _AdminServiceAreaViewState extends State<AdminServiceAreaView> with SingleTickerProviderStateMixin {
  final AdminRepository _repository = AdminRepository.instance;
  late TabController _tabController;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _cities = [];
  List<Map<String, dynamic>> _areas = [];
  int _expressFeePaise = 10000;
  bool _expressFeeEnabled = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    if (widget.initialCities != null || widget.initialAreas != null) {
      _cities = widget.initialCities ?? [];
      _areas = widget.initialAreas ?? [];
      _isLoading = false;
    } else {
      _loadData();
    }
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
      final cities = await _repository.fetchServiceCities();
      final areas = await _repository.fetchServiceAreas();
      final controls = await _repository.fetchPlatformControls().catchError((_) => null);

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _cities = cities;
        _areas = areas;
        if (controls != null) {
          _expressFeePaise = (controls['expressFeePaise'] as num?)?.toInt() ?? _expressFeePaise;
          _expressFeeEnabled = controls['expressFeeEnabled'] as bool? ?? _expressFeeEnabled;
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load operational service areas.';
        });
      }
    }
  }

  Future<void> _openExpressFeeDialog() async {
    final feeCtrl = TextEditingController(text: (_expressFeePaise / 100).toStringAsFixed(0));
    bool enabled = _expressFeeEnabled;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Express Delivery Fee'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                title: const Text('Express Fee Enabled'),
                value: enabled,
                onChanged: (v) => setD(() => enabled = v),
              ),
              TextField(
                controller: feeCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Express Fee (INR)', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final rupees = double.tryParse(feeCtrl.text.trim());
                if (rupees == null || rupees < 0) return;
                final paise = (rupees * 100).round();
                final res = await _repository.updatePlatformControls({
                  'expressFeePaise': paise,
                  'expressFeeEnabled': enabled,
                });
                if (res != null) {
                  _expressFeePaise = paise;
                  _expressFeeEnabled = enabled;
                }
                if (ctx.mounted) Navigator.pop(ctx, res != null);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved == true && mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Express fee updated.'), backgroundColor: FixKaroDesignSystem.successGreen),
      );
    }
  }

  Future<void> _openAddCityDialog() async {
    final nameController = TextEditingController();
    final stateController = TextEditingController(text: 'Delhi NCR');

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Operational City'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Expand FixKaro operations to a new city:'),
            const SizedBox(height: 14),
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'City Name', hintText: 'e.g. Gurugram, Noida, Bengaluru', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: stateController,
              decoration: const InputDecoration(labelText: 'State / Region', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
            onPressed: () async {
              final name = nameController.text.trim();
              final state = stateController.text.trim();
              if (name.isEmpty || state.isEmpty) return;

              final ok = await _repository.createServiceCity(name: name, state: state);
              if (ctx.mounted) Navigator.of(ctx).pop(ok);
            },
            child: const Text('Add Operating City'),
          ),
        ],
      ),
    );

    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Operating city added successfully.'),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      _loadData();
    } else if (created == false && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to add operating city. Please check parameters and retry.'),
          backgroundColor: FixKaroDesignSystem.errorRose,
        ),
      );
    }
  }

  Future<void> _openAddAreaDialog() async {
    if (_cities.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add an operating city first.')),
      );
      return;
    }

    String selectedCityId = _cities.first['id']?.toString() ?? '';
    final pincodeController = TextEditingController();
    final nameController = TextEditingController();

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Serviceable PIN Code / Zone'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Target City:'),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: selectedCityId,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: _cities.map((c) {
                  return DropdownMenuItem<String>(
                    value: c['id']?.toString() ?? '',
                    child: Text(c['name']?.toString() ?? 'City'),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) setDialogState(() => selectedCityId = val);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pincodeController,
                decoration: const InputDecoration(labelText: 'PIN Code', hintText: 'e.g. 110001, 122001', border: OutlineInputBorder()),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Zone / Sector Name', hintText: 'e.g. Connaught Place, Cyber City', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
              onPressed: () async {
                final pincode = pincodeController.text.trim();
                final name = nameController.text.trim();
                if (pincode.isEmpty || name.isEmpty) return;

                final ok = await _repository.createServiceArea(
                  cityId: selectedCityId,
                  pincode: pincode,
                  areaName: name,
                );
                if (ctx.mounted) Navigator.of(ctx).pop(ok);
              },
              child: const Text('Add PIN Code Zone'),
            ),
          ],
        ),
      ),
    );

    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Serviceable PIN code added successfully.'),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      _loadData();
    } else if (created == false && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to add PIN code. Ensure PIN code is unique and valid.'),
          backgroundColor: FixKaroDesignSystem.errorRose,
        ),
      );
    }
  }

  Future<void> _toggleAreaStatus(String areaId, bool currentActive) async {
    final success = await _repository.updateServiceArea(areaId, isActive: !currentActive);
    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(!currentActive ? 'Service area activated.' : 'Service area disabled.'),
          backgroundColor: !currentActive ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
        ),
      );
      _loadData();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to update service area status.'),
          backgroundColor: FixKaroDesignSystem.errorRose,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header
        Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Multi-City Service Area Management', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                  const SizedBox(height: 4),
                  Text(
                    'Manage operating cities (${_cities.length}) and serviceable PIN code zones (${_areas.length} configured).',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _openExpressFeeDialog,
                    icon: const Icon(Icons.bolt_rounded, size: 18, color: Color(0xFFD5B572)),
                    label: Text('Express Fee: ₹${(_expressFeePaise / 100).toStringAsFixed(0)}'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _openAddCityDialog,
                    icon: const Icon(Icons.location_city_rounded, size: 18),
                    label: const Text('Add Operating City'),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
                    onPressed: _openAddAreaDialog,
                    icon: const Icon(Icons.add_location_alt_rounded, size: 18),
                    label: const Text('Add PIN Code'),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Tabs
        Container(
          color: const Color(0xFF0D0E12),
          child: TabBar(
            controller: _tabController,
            labelColor: const Color(0xFFD5B572),
            unselectedLabelColor: const Color(0xFF9CA3AF),
            indicatorColor: const Color(0xFFD5B572),
            tabs: const [
              Tab(icon: Icon(Icons.map_rounded, size: 18), text: 'PIN Code Coverage Zones'),
              Tab(icon: Icon(Icons.location_city_rounded, size: 18), text: 'Operating Cities'),
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0xFF1F2937)),

        // Body List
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
                          Text(_errorMessage!, style: const TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Retry'),
                            onPressed: _loadData,
                          ),
                        ],
                      ),
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        // Tab 1: PIN Code Zones
                        RefreshIndicator(
                          onRefresh: _loadData,
                          child: _areas.isEmpty
                              ? const Center(
                                  child: FixKaroEmptyState(
                                    title: 'No PIN Codes Configured',
                                    description: 'Click "Add PIN Code" above to configure service zones.',
                                  ),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.all(20),
                                  itemCount: _areas.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                                  itemBuilder: (ctx, idx) {
                                    final area = _areas[idx];
                                    final id = area['id']?.toString() ?? '';
                                    final pincode = area['pincode']?.toString() ?? '';
                                    final name = area['areaName']?.toString() ?? 'Zone';
                                    final isActive = area['isActive'] != false;

                                    return FixKaroSectionCard(
                                      padding: const EdgeInsets.all(14),
                                      child: Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                              color: isActive ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.12) : FixKaroTheme.softFawn.withValues(alpha: 0.2),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Icon(Icons.pin_drop_rounded, color: isActive ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText, size: 20),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text('PIN: $pincode • $name', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                                const SizedBox(height: 4),
                                                Text(isActive ? 'Serviceable Doorstep Area' : 'Temporarily Disabled', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                                              ],
                                            ),
                                          ),
                                          Switch(
                                            value: isActive,
                                            activeThumbColor: FixKaroDesignSystem.successGreen,
                                            onChanged: (val) => _toggleAreaStatus(id, isActive),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),

                        // Tab 2: Operating Cities
                        RefreshIndicator(
                          onRefresh: _loadData,
                          child: _cities.isEmpty
                              ? const Center(
                                  child: FixKaroEmptyState(
                                    title: 'No Operating Cities',
                                    description: 'Click "Add City" above to launch FixKaro in a new city.',
                                  ),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.all(20),
                                  itemCount: _cities.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                                  itemBuilder: (ctx, idx) {
                                    final city = _cities[idx];
                                    final name = city['name']?.toString() ?? 'City';
                                    final state = city['state']?.toString() ?? 'Region';

                                    return FixKaroSectionCard(
                                      padding: const EdgeInsets.all(16),
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            backgroundColor: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                                            child: Text(name.substring(0, 1).toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFF4F4F5))),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                                const SizedBox(height: 4),
                                                Text('State: $state', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                                              ],
                                            ),
                                          ),
                                          FixKaroStatusBadge(label: 'OPERATIONAL', color: FixKaroDesignSystem.successGreen),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
        ),
      ],
    );
  }
}
