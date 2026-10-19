import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import 'worker_insurance_claims_screen.dart';

class WorkerBenefitsHubScreen extends StatefulWidget {
  const WorkerBenefitsHubScreen({super.key});

  @override
  State<WorkerBenefitsHubScreen> createState() => _WorkerBenefitsHubScreenState();
}

class _WorkerBenefitsHubScreenState extends State<WorkerBenefitsHubScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _benefits = [];
  String _selectedCategory = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadBenefits();
  }

  Future<void> _loadBenefits() async {
    setState(() => _isLoading = true);
    try {
      final list = await _repository.fetchBenefitsHub();
      if (mounted) {
        setState(() {
          _benefits = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _benefits.where((b) {
      if (_selectedCategory == 'ALL') return true;
      return b['category'] == _selectedCategory;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Partner Benefits Hub'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadBenefits,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadBenefits,
              color: FixKaroDesignSystem.successGreen,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 800),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Hub Banner
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF1E3A8A), Color(0xFF2563EB)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
                          ),
                          child: const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'FixKaro Partner Welfare & Perks',
                                style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                              ),
                              SizedBox(height: 6),
                              Text(
                                'Exclusive healthcare, welfare grants, fuel rebates, and tool discounts curated for our verified professionals.',
                                style: TextStyle(color: Colors.white70, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Category Chips
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _buildCategoryFilterChip('All Perks', 'ALL'),
                              const SizedBox(width: 8),
                              _buildCategoryFilterChip('Healthcare', 'HEALTHCARE'),
                              const SizedBox(width: 8),
                              _buildCategoryFilterChip('Insurance', 'INSURANCE'),
                              const SizedBox(width: 8),
                              _buildCategoryFilterChip('Equipment', 'EQUIPMENT'),
                              const SizedBox(width: 8),
                              _buildCategoryFilterChip('Mobility', 'MOBILITY'),
                              const SizedBox(width: 8),
                              _buildCategoryFilterChip('Welfare', 'WELFARE'),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        if (filtered.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 40),
                            child: FixKaroEmptyState(
                              title: 'No benefits in this category',
                              description: 'Check back soon as new perks and welfare partners are regularly added.',
                            ),
                          )
                        else
                          ...filtered.map(_buildBenefitCard),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildCategoryFilterChip(String label, String value) {
    final isSelected = _selectedCategory == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => setState(() => _selectedCategory = value),
      selectedColor: FixKaroDesignSystem.successGreen.withValues(alpha: 0.15),
      labelStyle: TextStyle(
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText,
      ),
    );
  }

  Widget _buildBenefitCard(Map<String, dynamic> item) {
    final title = item['title'] as String? ?? 'Partner Benefit';
    final provider = item['provider'] as String? ?? 'FixKaro Perks';
    final description = item['description'] as String? ?? '';
    final status = item['status'] as String? ?? 'UNLOCKED';
    final rank = item['rankRequired'] as String? ?? 'BRONZE';
    final actionTitle = item['actionTitle'] as String? ?? 'View Details';

    Color statusColor;
    String statusLabel;
    if (status == 'ACTIVE') {
      statusColor = FixKaroDesignSystem.successGreen;
      statusLabel = 'ACTIVE';
    } else if (status == 'UNLOCKED') {
      statusColor = const Color(0xFF2563EB);
      statusLabel = 'UNLOCKED';
    } else {
      statusColor = FixKaroDesignSystem.warningAmber;
      statusLabel = 'REQUIRES $rank';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('Provided by $provider', style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
            const SizedBox(height: 8),
            Text(description, style: const TextStyle(fontSize: 13, height: 1.35)),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: () {
                    if (item['category'] == 'INSURANCE') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const WorkerInsuranceClaimsScreen()),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('$actionTitle instruction sent to your registered SMS/email.'),
                          backgroundColor: FixKaroDesignSystem.successGreen,
                        ),
                      );
                    }
                  },
                  child: Text(actionTitle),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
