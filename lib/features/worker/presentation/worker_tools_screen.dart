import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerToolsScreen extends StatefulWidget {
  const WorkerToolsScreen({super.key});

  @override
  State<WorkerToolsScreen> createState() => _WorkerToolsScreenState();
}

class _WorkerToolsScreenState extends State<WorkerToolsScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _tools = [];

  @override
  void initState() {
    super.initState();
    _loadTools();
  }

  Future<void> _loadTools() async {
    setState(() => _isLoading = true);
    final list = await _repository.fetchTools();
    if (mounted) {
      setState(() {
        _tools = list;
        _isLoading = false;
      });
    }
  }

  void _showRegisterToolSheet() {
    final nameCtrl = TextEditingController();
    final catCtrl = TextEditingController(text: 'Power Tools');
    final serialCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String condition = 'GOOD';
    final formKey = GlobalKey<FormState>();
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(bottomCtx).viewInsets.bottom + 20,
          ),
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Register Equipment / Tool',
                        style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(bottomCtx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Tool Name *', hintText: 'e.g. Bosch Hammer Drill, Fluke Multimeter'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Tool name required' : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: catCtrl,
                          decoration: const InputDecoration(labelText: 'Category', hintText: 'Power Tools / Hand Tools'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: condition,
                          decoration: const InputDecoration(labelText: 'Condition'),
                          items: const [
                            DropdownMenuItem(value: 'EXCELLENT', child: Text('Excellent')),
                            DropdownMenuItem(value: 'GOOD', child: Text('Good')),
                            DropdownMenuItem(value: 'NEEDS_REPAIR', child: Text('Needs Repair')),
                            DropdownMenuItem(value: 'DAMAGED', child: Text('Damaged')),
                          ],
                          onChanged: (val) {
                            if (val != null) setSheetState(() => condition = val);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: serialCtrl,
                    decoration: const InputDecoration(labelText: 'Serial / Asset Number', hintText: 'Optional manufacturer S/N'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Operational Notes', hintText: 'Calibration dates, maintenance reminders...'),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: isSaving
                          ? null
                          : () async {
                              if (!formKey.currentState!.validate()) return;
                              setSheetState(() => isSaving = true);

                              await _repository.registerTool(
                                name: nameCtrl.text.trim(),
                                category: catCtrl.text.trim(),
                                condition: condition,
                                serialNumber: serialCtrl.text.trim(),
                                notes: notesCtrl.text.trim(),
                              );

                              if (bottomCtx.mounted) Navigator.of(bottomCtx).pop();
                              _loadTools();
                            },
                      child: isSaving
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Register Tool'),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Tools & Equipment'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Register Tool',
            onPressed: _showRegisterToolSheet,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _tools.isEmpty
              ? Center(
                  child: FixKaroEmptyState(
                    title: 'No tools registered',
                    description: 'Log and monitor maintenance for your operational tools and diagnostic gear.',
                    action: ElevatedButton.icon(
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Register First Tool'),
                      onPressed: _showRegisterToolSheet,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                  itemCount: _tools.length,
                  itemBuilder: (ctx, i) {
                    final tool = _tools[i];
                    final id = tool['id']?.toString() ?? '';
                    final name = tool['name'] ?? 'Equipment';
                    final category = tool['category'] ?? 'General';
                    final condition = tool['condition'] ?? 'GOOD';
                    final serial = tool['serialNumber'] ?? '';
                    final nextMaintenance = tool['nextMaintenanceDate'];

                    final isRepairNeeded = condition == 'NEEDS_REPAIR' || condition == 'DAMAGED';

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: (isRepairNeeded ? FixKaroDesignSystem.warningAmber : FixKaroDesignSystem.successGreen).withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                isRepairNeeded ? Icons.build_circle_outlined : Icons.handyman_rounded,
                                color: isRepairNeeded ? FixKaroDesignSystem.warningAmber : FixKaroDesignSystem.successGreen,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          name,
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: (isRepairNeeded ? FixKaroDesignSystem.warningAmber : FixKaroDesignSystem.successGreen).withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          condition,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: isRepairNeeded ? FixKaroDesignSystem.warningAmber : FixKaroDesignSystem.successGreen,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '$category ${serial.isNotEmpty ? '• S/N: $serial' : ''}',
                                    style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                                  ),
                                  if (nextMaintenance != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'Next Maintenance: $nextMaintenance',
                                      style: const TextStyle(fontSize: 11, color: FixKaroTheme.softFawn, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.more_vert_rounded),
                              onPressed: () {
                                showModalBottomSheet(
                                  context: context,
                                  builder: (sheetCtx) => SafeArea(
                                    child: Wrap(
                                      children: [
                                        ListTile(
                                          leading: const Icon(Icons.check_circle_outline_rounded, color: FixKaroDesignSystem.successGreen),
                                          title: const Text('Mark as Good Condition'),
                                          onTap: () async {
                                            Navigator.of(sheetCtx).pop();
                                            await _repository.updateTool(id: id, condition: 'GOOD', status: 'AVAILABLE');
                                            _loadTools();
                                          },
                                        ),
                                        ListTile(
                                          leading: const Icon(Icons.build_rounded, color: FixKaroDesignSystem.warningAmber),
                                          title: const Text('Mark Needs Repair'),
                                          onTap: () async {
                                            Navigator.of(sheetCtx).pop();
                                            await _repository.updateTool(id: id, condition: 'NEEDS_REPAIR', status: 'MAINTENANCE_DUE');
                                            _loadTools();
                                          },
                                        ),
                                        ListTile(
                                          leading: const Icon(Icons.report_problem_outlined, color: FixKaroDesignSystem.errorRose),
                                          title: const Text('Mark Lost / Damaged'),
                                          onTap: () async {
                                            Navigator.of(sheetCtx).pop();
                                            await _repository.updateTool(id: id, condition: 'DAMAGED');
                                            _loadTools();
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
