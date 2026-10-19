import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerServiceGuidesScreen extends StatefulWidget {
  const WorkerServiceGuidesScreen({super.key});

  @override
  State<WorkerServiceGuidesScreen> createState() => _WorkerServiceGuidesScreenState();
}

class _WorkerServiceGuidesScreenState extends State<WorkerServiceGuidesScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _guides = [];
  String _searchQuery = '';
  String _selectedCategory = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadGuides();
  }

  Future<void> _loadGuides() async {
    setState(() => _isLoading = true);
    final list = await _repository.fetchServiceGuides(
      query: _searchQuery.isNotEmpty ? _searchQuery : null,
      category: _selectedCategory != 'ALL' ? _selectedCategory : null,
    );
    if (mounted) {
      setState(() {
        _guides = list;
        _isLoading = false;
      });
    }
  }

  void _showGuideDetailsModal(Map<String, dynamic> guide) {
    final name = guide['serviceName'] ?? 'Service SOP';
    final category = guide['category'] ?? 'General';
    final duration = guide['estimatedMinutes'] ?? 45;
    final precautions = (guide['safetyPrecautions'] as List<dynamic>?) ?? [];
    final tools = (guide['requiredTools'] as List<dynamic>?) ?? [];
    final before = (guide['beforeSteps'] as List<dynamic>?) ?? [];
    final during = (guide['duringSteps'] as List<dynamic>?) ?? [];
    final completion = (guide['completionSteps'] as List<dynamic>?) ?? [];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        minChildSize: 0.5,
        expand: false,
        builder: (ctx, scrollCtrl) => SingleChildScrollView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                        Text('$category • Est. Duration: $duration mins', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13)),
                      ],
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(ctx).pop()),
                ],
              ),
              const SizedBox(height: 16),
              if (precautions.isNotEmpty) ...[
                _buildSectionHeader('Safety Precautions', Icons.security_rounded, FixKaroDesignSystem.errorRose),
                ...precautions.map((p) => _buildBulletPoint(p.toString())),
                const SizedBox(height: 16),
              ],
              if (tools.isNotEmpty) ...[
                _buildSectionHeader('Tools Required', Icons.handyman_outlined, FixKaroTheme.softFawn),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: tools.map((t) => Chip(
                    label: Text(t.toString(), style: const TextStyle(fontSize: 11)),
                    padding: EdgeInsets.zero,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  )).toList(),
                ),
                const SizedBox(height: 16),
              ],
              _buildSectionHeader('1. Before Starting', Icons.looks_one_rounded, const Color(0xFF3B82F6)),
              ...before.map((b) => _buildBulletPoint(b.toString())),
              const SizedBox(height: 14),
              _buildSectionHeader('2. During Service Execution', Icons.looks_two_rounded, const Color(0xFF8B5CF6)),
              ...during.map((d) => _buildBulletPoint(d.toString())),
              const SizedBox(height: 14),
              _buildSectionHeader('3. Before Completion & Handover', Icons.looks_3_rounded, FixKaroDesignSystem.successGreen),
              ...completion.map((c) => _buildBulletPoint(c.toString())),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: color)),
        ],
      ),
    );
  }

  Widget _buildBulletPoint(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('• ', style: TextStyle(fontWeight: FontWeight.bold, color: FixKaroTheme.softFawn)),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.3))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Service SOP Guides'),
      ),
      body: Column(
        children: [
          Container(
            color: FixKaroDesignSystem.cardSurface,
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
            child: Column(
              children: [
                TextField(
                  onChanged: (val) {
                    _searchQuery = val.trim();
                    _loadGuides();
                  },
                  decoration: const InputDecoration(
                    hintText: 'Search service guides or tools...',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ['ALL', 'Plumbing', 'Electrical'].map((cat) {
                      final isSelected = _selectedCategory == cat;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(cat),
                          selected: isSelected,
                          onSelected: (_) {
                            setState(() => _selectedCategory = cat);
                            _loadGuides();
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _guides.isEmpty
                    ? const Center(
                        child: FixKaroEmptyState(
                          title: 'No guides found',
                          description: 'Try searching for a different trade or service category.',
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                        itemCount: _guides.length,
                        itemBuilder: (ctx, i) {
                          final g = _guides[i];
                          final name = g['serviceName'] ?? '';
                          final category = g['category'] ?? '';
                          final duration = g['estimatedMinutes'] ?? 45;

                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: ListTile(
                              leading: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.menu_book_rounded, color: FixKaroTheme.softFawn, size: 20),
                              ),
                              title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text('$category • $duration mins standard duration'),
                              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                              onTap: () => _showGuideDetailsModal(g),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
