import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerExtraWorkQuotesScreen extends StatefulWidget {
  const WorkerExtraWorkQuotesScreen({
    super.key,
    required this.jobId,
    required this.taskNumber,
  });

  final String jobId;
  final String taskNumber;

  @override
  State<WorkerExtraWorkQuotesScreen> createState() => _WorkerExtraWorkQuotesScreenState();
}

class _WorkerExtraWorkQuotesScreenState extends State<WorkerExtraWorkQuotesScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _quotes = [];

  @override
  void initState() {
    super.initState();
    _loadQuotes();
  }

  Future<void> _loadQuotes() async {
    setState(() => _isLoading = true);
    try {
      final list = await _repository.fetchExtraWorkQuotes(widget.jobId);
      if (mounted) {
        setState(() {
          _quotes = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openCreateQuoteSheet() {
    final titleController = TextEditingController();
    final descController = TextEditingController();
    final partsController = TextEditingController();
    final laborController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          left: 20,
          right: 20,
          top: 20,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Create Extra Work Quote', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: titleController,
                decoration: const InputDecoration(
                  labelText: 'Work Title',
                  hintText: 'e.g. Copper Pipe Extension 3m',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Detailed Scope of Work',
                  hintText: 'Why this additional service is required...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: partsController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Parts Cost (₹)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: laborController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Labor Cost (₹)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroTheme.softFawn,
                  foregroundColor: FixKaroTheme.carbonBlack,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () async {
                  final title = titleController.text.trim();
                  final desc = descController.text.trim();
                  final parts = double.tryParse(partsController.text.trim()) ?? 0;
                  final labor = double.tryParse(laborController.text.trim()) ?? 0;

                  if (title.isEmpty || desc.isEmpty || (parts + labor) <= 0) return;

                  Navigator.pop(ctx);
                  final quote = await _repository.createExtraWorkQuote(
                    widget.jobId,
                    title: title,
                    description: desc,
                    partsCostRupees: parts,
                    laborCostRupees: labor,
                  );
                  if (quote != null) {
                    _loadQuotes();
                  } else if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Quote not sent. Please try again.')),
                    );
                  }
                },
                child: const Text('Send Quote to Customer', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleExecute(String quoteId) async {
    final ok = await _repository.updateExtraWorkQuoteStatus(widget.jobId, quoteId, 'EXECUTED');
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Extra work marked EXECUTED. Earning credited to your ledger.'),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      _loadQuotes();
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Not accepted. The customer must approve the quote first.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Extra Work Quotes (#${widget.taskNumber})'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadQuotes,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateQuoteSheet,
        backgroundColor: FixKaroTheme.softFawn,
        foregroundColor: FixKaroTheme.carbonBlack,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Quote', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _quotes.isEmpty
              ? const Center(
                  child: FixKaroEmptyState(
                    title: 'No extra work quotes',
                    description: 'If additional parts or labor are discovered on site, create an authorized quote here.',
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                  itemCount: _quotes.length,
                  itemBuilder: (ctx, i) {
                    final q = _quotes[i];
                    final quoteId = q['id'] ?? '';
                    final title = q['title'] ?? 'Additional Work';
                    final desc = q['description'] ?? '';
                    final totalPaise = q['totalAmountPaise'] as num? ?? 0;
                    final totalRupees = (totalPaise / 100).toStringAsFixed(0);
                    final status = q['status'] ?? 'PENDING_CUSTOMER_APPROVAL';

                    Color statusColor;
                    if (status == 'EXECUTED') {
                      statusColor = FixKaroDesignSystem.successGreen;
                    } else if (status == 'APPROVED') {
                      statusColor = const Color(0xFF2563EB);
                    } else {
                      statusColor = FixKaroDesignSystem.warningAmber;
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
                                Text(quoteId, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: FixKaroTheme.mutedText)),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: statusColor.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    status.toString().replaceAll('_', ' '),
                                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            const SizedBox(height: 4),
                            Text(desc, style: const TextStyle(fontSize: 13, color: FixKaroTheme.mutedText)),
                            const Divider(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Total Extra Quote', style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                                    Text('₹$totalRupees', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                                if (status == 'APPROVED')
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: FixKaroDesignSystem.successGreen,
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: () => _handleExecute(quoteId),
                                    child: const Text('Mark Executed'),
                                  )
                                else if (status == 'EXECUTED')
                                  const Row(
                                    children: [
                                      Icon(Icons.check_circle_rounded, color: FixKaroDesignSystem.successGreen, size: 18),
                                      SizedBox(width: 4),
                                      Text('Credited to Ledger', style: TextStyle(color: FixKaroDesignSystem.successGreen, fontWeight: FontWeight.bold, fontSize: 12)),
                                    ],
                                  )
                              ],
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
