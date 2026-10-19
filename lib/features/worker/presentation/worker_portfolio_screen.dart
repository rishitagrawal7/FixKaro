import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/worker_repository.dart';

class WorkerPortfolioScreen extends StatefulWidget {
  const WorkerPortfolioScreen({super.key});

  @override
  State<WorkerPortfolioScreen> createState() => _WorkerPortfolioScreenState();
}

class _WorkerPortfolioScreenState extends State<WorkerPortfolioScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic> _portfolio = {};

  static const Color primaryBlue = Color(0xFF1976D2);
  static const Color successGreen = FixKaroDesignSystem.successGreen;

  @override
  void initState() {
    super.initState();
    _loadPortfolio();
  }

  Future<void> _loadPortfolio() async {
    setState(() => _isLoading = true);
    final data = await _repository.fetchPortfolio();
    if (mounted) {
      setState(() {
        _portfolio = data;
        _isLoading = false;
      });
    }
  }

  void _showAddEditItemDialog({Map<String, dynamic>? existingItem}) {
    final titleController = TextEditingController(text: existingItem?['title'] ?? '');
    final serviceController = TextEditingController(text: existingItem?['service'] ?? 'Plumbing');
    final descController = TextEditingController(text: existingItem?['description'] ?? '');
    final dateController = TextEditingController(
      text: existingItem?['completedDate'] ?? DateTime.now().toIso8601String().split('T')[0],
    );
    final achievementController = TextEditingController(text: existingItem?['achievement'] ?? '');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                existingItem == null ? 'Add Portfolio Item' : 'Edit Portfolio Item',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: titleController,
                decoration: const InputDecoration(
                  labelText: 'Project / Work Title *',
                  hintText: 'e.g. Complete Bathroom Pipeline Repair',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: serviceController,
                decoration: const InputDecoration(
                  labelText: 'Service Category *',
                  hintText: 'e.g. Plumbing, Electrical',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Short Description *',
                  hintText: 'Replaced damaged pipeline and pressure tested line...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: dateController,
                decoration: const InputDecoration(
                  labelText: 'Completion Date (YYYY-MM-DD)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: achievementController,
                decoration: const InputDecoration(
                  labelText: 'Result / Achievement (Optional)',
                  hintText: 'e.g. 100% Leakage Free Guarantee',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryBlue,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () async {
                    final title = titleController.text.trim();
                    final desc = descController.text.trim();
                    if (title.isEmpty || desc.isEmpty) return;
                    Navigator.pop(ctx);

                    if (existingItem == null) {
                      await _repository.addPortfolioItem(
                        title: title,
                        service: serviceController.text.trim(),
                        description: desc,
                        completedDate: dateController.text.trim(),
                        achievement: achievementController.text.trim().isNotEmpty
                            ? achievementController.text.trim()
                            : null,
                      );
                    } else {
                      await _repository.updatePortfolioItem(
                        existingItem['id'],
                        title: title,
                        service: serviceController.text.trim(),
                        description: desc,
                        completedDate: dateController.text.trim(),
                        achievement: achievementController.text.trim().isNotEmpty
                            ? achievementController.text.trim()
                            : null,
                      );
                    }
                    _loadPortfolio();
                  },
                  child: Text(
                    existingItem == null ? 'Save to Portfolio' : 'Update Item',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEditProfileDialog() {
    final aboutController = TextEditingController(text: _portfolio['aboutMe'] ?? '');
    final expController = TextEditingController(text: '${_portfolio['experienceYears'] ?? 6}');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Edit Professional Bio', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              TextField(
                controller: expController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Years of Experience', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: aboutController,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'About Me', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryBlue,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _repository.updatePortfolioProfile(
                      aboutMe: aboutController.text.trim(),
                      experienceYears: int.tryParse(expController.text.trim()),
                    );
                    _loadPortfolio();
                  },
                  child: const Text('Save Profile Bio', style: TextStyle(color: Colors.white)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = List<Map<String, dynamic>>.from((_portfolio['items'] as List?) ?? []);
    final specializations = List<String>.from((_portfolio['specializations'] as List?) ?? []);
    final languages = List<String>.from((_portfolio['languages'] as List?) ?? []);
    final certs = List<Map<String, dynamic>>.from((_portfolio['certifications'] as List?) ?? []);

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Professional Portfolio'),
        backgroundColor: Colors.white,
        foregroundColor: FixKaroTheme.carbonBlack,
        elevation: 0.5,
        actions: [
          IconButton(
            icon: const Icon(Icons.edit, color: primaryBlue),
            tooltip: 'Edit Bio & Experience',
            onPressed: _showEditProfileDialog,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: primaryBlue,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Add Work Sample', style: TextStyle(color: Colors.white)),
        onPressed: () => _showAddEditItemDialog(),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadPortfolio,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: Colors.blue.shade50,
                                child: const Icon(Icons.badge, color: primaryBlue),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Verified Professional',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                    ),
                                    Text(
                                      '${_portfolio['experienceYears'] ?? 6} Years Experience',
                                      style: const TextStyle(color: primaryBlue, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _portfolio['aboutMe'] ?? 'No bio provided.',
                            style: const TextStyle(fontSize: 14, height: 1.4, color: FixKaroTheme.carbonBlack),
                          ),
                          const Divider(height: 24),
                          const Text('Specializations:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroTheme.mutedText)),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: specializations.map((s) => Chip(
                              label: Text(s, style: const TextStyle(fontSize: 12)),
                              backgroundColor: Colors.blue.shade50,
                            )).toList(),
                          ),
                          const SizedBox(height: 10),
                          const Text('Languages:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroTheme.mutedText)),
                          const SizedBox(height: 4),
                          Text(languages.join(', '), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                          if (certs.isNotEmpty) ...[
                            const Divider(height: 24),
                            const Text('Verified Certifications:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroTheme.mutedText)),
                            const SizedBox(height: 8),
                            ...certs.map((c) => Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  const Icon(Icons.verified, size: 16, color: successGreen),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '${c['title']} (${c['issuer']}, ${c['year']})',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                            )),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Completed Work Showcase (${items.length})',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (items.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      alignment: Alignment.center,
                      child: const Text('No portfolio items yet. Tap "Add Work Sample" below to showcase your best work!'),
                    ),
                  ...items.map((item) => Card(
                    margin: const EdgeInsets.only(bottom: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: Colors.grey.shade200),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item['title'] ?? '',
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                ),
                              ),
                              PopupMenuButton<String>(
                                onSelected: (action) {
                                  if (action == 'edit') {
                                    _showAddEditItemDialog(existingItem: item);
                                  } else if (action == 'delete') {
                                    _repository.deletePortfolioItem(item['id']).then((_) => _loadPortfolio());
                                  }
                                },
                                itemBuilder: (ctx) => [
                                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                                  const PopupMenuItem(value: 'delete', child: Text('Remove')),
                                ],
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.blue.shade50,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  item['service'] ?? 'General',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blue.shade800),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                item['completedDate'] ?? '',
                                style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            item['description'] ?? '',
                            style: const TextStyle(fontSize: 13, height: 1.3),
                          ),
                          if (item['achievement'] != null) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.green.shade50,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.star, size: 14, color: successGreen),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      item['achievement'],
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.green.shade900,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )),
                  const SizedBox(height: 80),
                ],
              ),
            ),
    );
  }
}
