import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerServiceAreasScreen extends StatefulWidget {
  const WorkerServiceAreasScreen({super.key});

  @override
  State<WorkerServiceAreasScreen> createState() => _WorkerServiceAreasScreenState();
}

class _WorkerServiceAreasScreenState extends State<WorkerServiceAreasScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = false;
  List<Map<String, dynamic>> _serviceAreas = [];

  @override
  void initState() {
    super.initState();
    _loadServiceAreas();
  }

  Future<void> _loadServiceAreas() async {
    setState(() => _isLoading = true);
    try {
      _serviceAreas = await _repository.fetchServiceAreas();
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  void _showAddAreaSheet() {
    final cityController = TextEditingController(text: 'Delhi');
    final areaController = TextEditingController();
    final pincodeController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Add Service Operating Area',
                    style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Receive automated job dispatches from customers located in this locality or pincode.',
                    style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: cityController,
                    decoration: const InputDecoration(
                      labelText: 'City',
                      hintText: 'e.g. Delhi, Mumbai, Bengaluru',
                    ),
                    validator: (v) => v == null || v.trim().isEmpty ? 'City is required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: areaController,
                    decoration: const InputDecoration(
                      labelText: 'Area / Locality Name',
                      hintText: 'e.g. Connaught Place, Rohini Sector 9',
                    ),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Area name is required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: pincodeController,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: '6-digit Pincode',
                      hintText: 'e.g. 110001',
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Pincode is required';
                      if (v.trim().replaceAll(RegExp(r'\D'), '').length != 6) {
                        return 'Enter a valid 6-digit Indian pincode';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: isSaving
                          ? null
                          : () async {
                              if (!formKey.currentState!.validate()) return;
                              setSheetState(() => isSaving = true);
                              final success = await _repository.addServiceArea(
                                city: cityController.text.trim(),
                                areaName: areaController.text.trim(),
                                pincode: pincodeController.text.trim(),
                              );
                              if (ctx.mounted) {
                                Navigator.of(ctx).pop();
                              }
                              if (mounted) {
                                if (success) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Service area added successfully!'),
                                      backgroundColor: FixKaroDesignSystem.successGreen,
                                    ),
                                  );
                                  _loadServiceAreas();
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Failed to add service area. Please try again.'),
                                      backgroundColor: FixKaroDesignSystem.errorRose,
                                    ),
                                  );
                                }
                              }
                            },

                      child: isSaving
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Add Service Area'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleRemoveArea(String areaId, String areaName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Service Area'),
        content: Text('Are you sure you want to stop receiving job dispatches from $areaName?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await _repository.removeServiceArea(areaId);
      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Removed $areaName from your service areas.')),
          );
          _loadServiceAreas();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to remove service area.'),
              backgroundColor: FixKaroDesignSystem.errorRose,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Operating Service Areas'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_location_alt_rounded),
            tooltip: 'Add Area',
            onPressed: _showAddAreaSheet,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _serviceAreas.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const FixKaroEmptyState(
                          title: 'No service areas set',
                          description: 'Add your operating localities and pincodes to start receiving automated job dispatches nearby.',
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Add Operating Area'),
                          onPressed: _showAddAreaSheet,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                  itemCount: _serviceAreas.length,
                  itemBuilder: (ctx, i) {
                    final a = _serviceAreas[i];
                    final areaId = a['id']?.toString() ?? '$i';
                    final areaName = a['areaName'] ?? a['name'] ?? 'Locality';
                    final city = a['city'] ?? 'Delhi';
                    final pincode = a['pincode'] ?? '';

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.location_on_rounded, color: FixKaroTheme.softFawn, size: 20),
                        ),
                        title: Text(areaName, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('$city • Pincode: $pincode'),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, color: FixKaroDesignSystem.errorRose),
                          tooltip: 'Remove',
                          onPressed: () => _handleRemoveArea(areaId, areaName),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
