import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerFeedbackScreen extends StatefulWidget {
  const WorkerFeedbackScreen({super.key});

  @override
  State<WorkerFeedbackScreen> createState() => _WorkerFeedbackScreenState();
}

class _WorkerFeedbackScreenState extends State<WorkerFeedbackScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final WorkerRepository _repository = WorkerRepository.instance;

  // Form State
  String _category = 'FEATURE_REQUEST';
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isSubmitting = false;

  // History State
  bool _isLoadingHistory = true;
  List<Map<String, dynamic>> _history = [];

  final List<({String label, String value})> _categories = const [
    (label: 'Feature Request', value: 'FEATURE_REQUEST'),
    (label: 'Bug Report', value: 'BUG_REPORT'),
    (label: 'App Experience', value: 'APP_EXPERIENCE'),
    (label: 'Suggestion', value: 'SUGGESTION'),
    (label: 'Other', value: 'OTHER'),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadHistory();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoadingHistory = true);
    final items = await _repository.fetchFeedbackList();
    if (mounted) {
      setState(() {
        _history = items;
        _isLoadingHistory = false;
      });
    }
  }

  Future<void> _submitFeedback() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);

    final res = await _repository.submitFeedback(
      category: _category,
      title: _titleCtrl.text.trim(),
      description: _descCtrl.text.trim(),
    );

    if (mounted) {
      setState(() => _isSubmitting = false);
      if (res != null) {
        final refId = res['id'] ?? 'FBK-SUCCESS';
        _titleCtrl.clear();
        _descCtrl.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Feedback logged! Reference: #$refId'),
            backgroundColor: FixKaroDesignSystem.successGreen,
          ),
        );
        _loadHistory();
        _tabController.animateTo(1);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not submit feedback. Please try again.'),
            backgroundColor: FixKaroDesignSystem.errorRose,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Partner Product Feedback'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Give Feedback'),
            Tab(text: 'My Submissions'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildFormTab(),
          _buildHistoryTab(),
        ],
      ),
    );
  }

  Widget _buildFormTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: FixKaroSectionCard(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Help Improve FixKaro Partner App',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Direct line to our engineering & product team. We review worker submissions weekly.',
                    style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                  ),
                  const SizedBox(height: 18),
                  DropdownButtonFormField<String>(
                    initialValue: _category,
                    decoration: const InputDecoration(labelText: 'Feedback Category'),
                    items: _categories.map((c) => DropdownMenuItem(value: c.value, child: Text(c.label))).toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _category = val);
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _titleCtrl,
                    decoration: const InputDecoration(labelText: 'Summary / Title *', hintText: 'e.g., Add Hindi voice assistance for customer address'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Please enter a title' : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _descCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Detailed Feedback *',
                      hintText: 'Describe what would make your daily work easier...',
                    ),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Please describe your suggestion' : null,
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _isSubmitting ? null : _submitFeedback,
                      child: _isSubmitting
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Submit Product Feedback'),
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

  Widget _buildHistoryTab() {
    if (_isLoadingHistory) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_history.isEmpty) {
      return const Center(
        child: FixKaroEmptyState(
          title: 'No feedback submitted yet',
          description: 'Your submitted suggestions and bug reports will appear here.',
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
      itemCount: _history.length,
      itemBuilder: (ctx, i) {
        final item = _history[i];
        final id = item['id'] ?? '';
        final title = item['title'] ?? 'Feedback';
        final desc = item['description'] ?? '';
        final status = item['status'] ?? 'SUBMITTED';
        final cat = item['category'] ?? 'APP_EXPERIENCE';

        Color statusColor = FixKaroTheme.softFawn;
        if (status == 'RESOLVED' || status == 'PLANNED') {
          statusColor = FixKaroDesignSystem.successGreen;
        } else if (status == 'UNDER_REVIEW') {
          statusColor = const Color(0xFF3B82F6);
        }

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text('#$id', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: FixKaroTheme.softFawn)),
                    ),
                    FixKaroStatusBadge(label: status, color: statusColor),
                  ],
                ),
                const SizedBox(height: 8),
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 4),
                Text(desc, style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13)),
                const SizedBox(height: 8),
                Text('Category: $cat', style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
              ],
            ),
          ),
        );
      },
    );
  }
}
