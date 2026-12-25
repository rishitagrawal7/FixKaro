import 'package:flutter/material.dart';
import '../../../core/widgets/load_failed_view.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../../../core/services/localization_service.dart';

class WorkerServiceAreasScreen extends StatefulWidget {
  const WorkerServiceAreasScreen({super.key, this.repository});

  /// Tests pass their own; the app uses WorkerRepository.instance.
  final WorkerRepository? repository;

  @override
  State<WorkerServiceAreasScreen> createState() => _WorkerServiceAreasScreenState();
}

class _WorkerServiceAreasScreenState extends State<WorkerServiceAreasScreen> {
  late final WorkerRepository _repository = widget.repository ?? WorkerRepository.instance;
  bool _isLoading = false;
  bool _loadFailed = false;
  List<Map<String, dynamic>> _serviceAreas = [];

  @override
  void initState() {
    super.initState();
    _loadServiceAreas();
  }

  Future<void> _loadServiceAreas() async {
    setState(() => _isLoading = true);
    _loadFailed = false;
    try {
      _serviceAreas = await _repository.fetchServiceAreas(throwOnError: true);
    } catch (_) {
      _loadFailed = true;
    }
    if (mounted) setState(() => _isLoading = false);
  }

  void _showAddAreaSheet() {
    // The worker's own city, not a made-up one
    final cityController = TextEditingController(text: _repository.profileNotifier.value.currentCity);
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
                    tr('worker.service_areas.add_service_operating_area'),
                    style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('worker.service_areas.receive_automated_job_dispatches'),
                    style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: cityController,
                    decoration: InputDecoration(
                      labelText: tr('worker.common.city'),
                      hintText: tr('worker.service_areas.e_g_delhi_mumbai'),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty ? tr('worker.service_areas.city_is_required') : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: areaController,
                    decoration: InputDecoration(
                      labelText: tr('worker.service_areas.area_locality_name'),
                      hintText: tr('worker.service_areas.e_g_connaught_place'),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty ? tr('worker.service_areas.area_name_is_required') : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: pincodeController,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: InputDecoration(
                      labelText: tr('worker.service_areas.6_digit_pincode'),
                      hintText: tr('worker.service_areas.e_g_110001'),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return tr('worker.service_areas.pincode_is_required');
                      if (v.trim().replaceAll(RegExp(r'\D'), '').length != 6) {
                        return tr('worker.service_areas.enter_a_valid_6');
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
                                    SnackBar(
                                      content: Text(tr('worker.service_areas.service_area_added_successfully')),
                                      backgroundColor: FixKaroDesignSystem.successGreen,
                                    ),
                                  );
                                  _loadServiceAreas();
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(tr('worker.service_areas.failed_to_add_service')),
                                      backgroundColor: FixKaroDesignSystem.errorRose,
                                    ),
                                  );
                                }
                              }
                            },

                      child: isSaving
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : Text(tr('worker.service_areas.add_service_area')),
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
        title: Text(tr('worker.service_areas.remove_service_area')),
        content: Text(tr('worker.service_areas.are_you_sure_you', {'areaName': areaName})),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(tr('worker.common.cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('worker.service_areas.remove')),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await _repository.removeServiceArea(areaId);
      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('worker.service_areas.removed_areaname_from_your', {'areaName': areaName}))),
          );
          _loadServiceAreas();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(tr('worker.service_areas.failed_to_remove_service')),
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
        title: Text(tr('worker.service_areas.operating_service_areas')),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_location_alt_rounded),
            tooltip: tr('worker.service_areas.add_area'),
            onPressed: _showAddAreaSheet,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadFailed
          ? LoadFailedView(onRetry: _loadServiceAreas)
          : _serviceAreas.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        FixKaroEmptyState(
                          title: tr('worker.service_areas.no_service_areas_set'),
                          description: tr('worker.service_areas.add_your_operating_localities'),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.add_rounded),
                          label: Text(tr('worker.service_areas.add_operating_area')),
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
                    final areaName = a['areaName'] ?? a['name'] ?? tr('worker.service_areas.locality');
                    final city = a['city'] ?? '';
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
                        subtitle: Text(tr('worker.service_areas.city_pincode_pincode', {'city': city, 'pincode': pincode})),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, color: FixKaroDesignSystem.errorRose),
                          tooltip: tr('worker.service_areas.remove'),
                          onPressed: () => _handleRemoveArea(areaId, areaName),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
