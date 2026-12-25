import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminWorkerTrainingView extends StatefulWidget {
  const AdminWorkerTrainingView({super.key});

  @override
  State<AdminWorkerTrainingView> createState() => _AdminWorkerTrainingViewState();
}

class _AdminWorkerTrainingViewState extends State<AdminWorkerTrainingView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _courses = [];
  List<Map<String, dynamic>> _certifications = [];
  int _selectedTab = 0; // 0: Catalog, 1: Certifications

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        _repository.fetchTrainingCourses(),
        _repository.fetchCertifications(),
      ]);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _courses = results[0];
        _certifications = results[1];
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load training & certification data.';
        });
      }
    }
  }

  Future<void> _openCreateCourseModal() async {
    final nameCtrl = TextEditingController();
    final catCtrl = TextEditingController(text: 'AC Servicing');
    final descCtrl = TextEditingController();
    final durCtrl = TextEditingController(text: '4');
    bool req = true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Create Training Course'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Course Name', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: catCtrl, decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: durCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duration (Hours)', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              CheckboxListTile(
                title: const Text('Mandatory Required Course'),
                value: req,
                onChanged: (val) => setModalState(() => req = val ?? true),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              onPressed: () async {
                if (nameCtrl.text.isEmpty) return;
                if (!adminNumbersOk(context, decimal: {'Duration (Hours)': durCtrl})) return;
                final ok = await _repository.createTrainingCourse(
                  courseName: nameCtrl.text.trim(),
                  category: catCtrl.text.trim(),
                  description: descCtrl.text.trim(),
                  required: req,
                  durationHours: num.parse(durCtrl.text.trim()),
                );
                if (ctx.mounted && ok) {
                  Navigator.of(ctx).pop();
                  _loadData();
                }
              },
              child: const Text('Create Course'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 48),
            const SizedBox(height: 12),
            Text(_errorMessage!),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Worker Training & Certification Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Skill qualification courses, compliance training, assessment scores & official certifications', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              icon: const Icon(Icons.school_rounded, size: 18),
              label: const Text('New Course'),
              onPressed: _openCreateCourseModal,
            ),
          ],
        ),
        const SizedBox(height: 20),

        // Tabs
        Row(
          children: [
            ChoiceChip(
              label: Text('Training Catalog (${_courses.length})'),
              selected: _selectedTab == 0,
              onSelected: (sel) => setState(() => _selectedTab = 0),
            ),
            const SizedBox(width: 10),
            ChoiceChip(
              label: Text('Certifications (${_certifications.length})'),
              selected: _selectedTab == 1,
              onSelected: (sel) => setState(() => _selectedTab = 1),
            ),
          ],
        ),
        const SizedBox(height: 20),

        if (_selectedTab == 0) ...[
          _courses.isEmpty
              ? const FixKaroEmptyState(title: 'No Courses', description: 'No training courses in catalog.')
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _courses.length,
                  separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                  itemBuilder: (ctx, idx) {
                    final crs = _courses[idx];
                    final name = crs['courseName']?.toString() ?? '';
                    final cat = crs['category']?.toString() ?? '';
                    final desc = crs['description']?.toString() ?? '';
                    final isReq = crs['required'] == true;
                    final dur = crs['durationHours'] ?? 0;

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF111827),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1F2937)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.menu_book_rounded, color: Color(0xFF60A5FA), size: 24),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                    const SizedBox(width: 8),
                                    FixKaroStatusBadge(label: cat, color: const Color(0xFF60A5FA)),
                                    if (isReq) ...[
                                      const SizedBox(width: 8),
                                      const FixKaroStatusBadge(label: 'MANDATORY', color: FixKaroDesignSystem.errorRose),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text('$desc • Duration: ${dur}h', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ] else ...[
          _certifications.isEmpty
              ? const FixKaroEmptyState(title: 'No Certifications', description: 'No worker certifications issued.')
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _certifications.length,
                  separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                  itemBuilder: (ctx, idx) {
                    final cert = _certifications[idx];
                    final type = cert['certificationType']?.toString() ?? '';
                    final worker = cert['workerId']?.toString() ?? '';
                    final ref = cert['certRef']?.toString() ?? '';
                    final exp = cert['expiryDate']?.toString() ?? '';

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF111827),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1F2937)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.workspace_premium_rounded, color: Colors.amber, size: 24),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(type, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                const SizedBox(height: 2),
                                Text('Worker: $worker • Ref: $ref • Expires: $exp', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                              ],
                            ),
                          ),
                          const FixKaroStatusBadge(label: 'ACTIVE', color: FixKaroDesignSystem.successGreen),
                        ],
                      ),
                    );
                  },
                ),
        ],
      ],
    );
  }
}
