import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../core/widgets/load_failed_view.dart';
import '../data/worker_repository.dart';
import '../../../core/services/localization_service.dart';

class WorkerExtraWorkQuotesScreen extends StatefulWidget {
  const WorkerExtraWorkQuotesScreen({
    super.key,
    required this.jobId,
    required this.taskNumber,
    this.repository,
  });

  /// Tests pass their own; the app uses WorkerRepository.instance.
  final WorkerRepository? repository;

  final String jobId;
  final String taskNumber;

  @override
  State<WorkerExtraWorkQuotesScreen> createState() => _WorkerExtraWorkQuotesScreenState();
}

class _WorkerExtraWorkQuotesScreenState extends State<WorkerExtraWorkQuotesScreen> {
  late final WorkerRepository _repository = widget.repository ?? WorkerRepository.instance;
  bool _isLoading = true;
  bool _loadFailed = false;
  List<Map<String, dynamic>> _quotes = [];

  @override
  void initState() {
    super.initState();
    _loadQuotes();
  }

  Future<void> _loadQuotes() async {
    setState(() => _isLoading = true);
    try {
      final list = await _repository.fetchExtraWorkQuotes(widget.jobId, throwOnError: true);
      if (mounted) {
        setState(() {
          _quotes = list;
          _isLoading = false;
          _loadFailed = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadFailed = true;
        });
      }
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
      builder: (ctx) {
        var saving = false;
        String? sheetError;
        return StatefulBuilder(builder: (ctx, setSheetState) => Container(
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
                  Text(tr('worker.extra_work_quotes.create_extra_work_quote'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: titleController,
                decoration: InputDecoration(
                  labelText: tr('worker.extra_work_quotes.work_title'),
                  hintText: tr('worker.extra_work_quotes.e_g_copper_pipe'),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: tr('worker.extra_work_quotes.detailed_scope_of_work'),
                  hintText: tr('worker.extra_work_quotes.why_this_additional_service'),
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
                      decoration: InputDecoration(
                        labelText: tr('worker.extra_work_quotes.parts_cost'),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: laborController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: tr('worker.extra_work_quotes.labor_cost'),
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
                key: const Key('worker_quote_submit'),
                onPressed: saving ? null : () async {
                  final title = titleController.text.trim();
                  final desc = descController.text.trim();
                  final parts = double.tryParse(partsController.text.trim()) ?? 0;
                  final labor = double.tryParse(laborController.text.trim()) ?? 0;

                  if (title.isEmpty || desc.isEmpty || (parts + labor) <= 0) {
                    setSheetState(() => sheetError = tr('form.fill_required_fields'));
                    return;
                  }
                  setSheetState(() {
                    saving = true;
                    sheetError = null;
                  });

                  // Close only once sent: on failure the sheet stays open with what was typed
                  final quote = await _repository.createExtraWorkQuote(
                    widget.jobId,
                    title: title,
                    description: desc,
                    partsCostRupees: parts,
                    laborCostRupees: labor,
                  );
                  if (!ctx.mounted) return;
                  if (quote != null) {
                    Navigator.pop(ctx);
                    _loadQuotes();
                  } else {
                    // Shown in the sheet: a snackbar would be hidden behind it
                    setSheetState(() {
                      saving = false;
                      sheetError = tr('worker.extra_work_quotes.quote_not_sent_please');
                    });
                  }
                },
                child: saving
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(tr('worker.extra_work_quotes.send_quote_to_customer'), style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              if (sheetError != null) ...[
                const SizedBox(height: 10),
                Text(sheetError!, key: const Key('worker_quote_error'), style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 13)),
              ],
            ],
          ),
        ),
      ));
      },
    );
  }

  Future<void> _handleExecute(String quoteId) async {
    final ok = await _repository.updateExtraWorkQuoteStatus(widget.jobId, quoteId, 'EXECUTED');
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('worker.extra_work_quotes.extra_work_marked_executed')),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      _loadQuotes();
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('worker.extra_work_quotes.not_accepted_the_customer'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('worker.extra_work_quotes.extra_work_quotes_tasknumber', {'taskNumber': widget.taskNumber})),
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
        label: Text(tr('worker.extra_work_quotes.add_quote'), style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _quotes.isEmpty && _loadFailed
              ? LoadFailedView(onRetry: _loadQuotes)
              : _quotes.isEmpty
              ? Center(
                  child: FixKaroEmptyState(
                    title: tr('worker.extra_work_quotes.no_extra_work_quotes'),
                    description: tr('worker.extra_work_quotes.if_additional_parts_or'),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                  itemCount: _quotes.length,
                  itemBuilder: (ctx, i) {
                    final q = _quotes[i];
                    final quoteId = q['id'] ?? '';
                    final title = q['title'] ?? tr('worker.extra_work.additional_work');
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
                                    Text(tr('worker.extra_work_quotes.total_extra_quote'), style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                                    Text(tr('worker.extra_work_quotes.totalrupees', {'totalRupees': totalRupees}), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                                if (status == 'APPROVED')
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: FixKaroDesignSystem.successGreen,
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: () => _handleExecute(quoteId),
                                    child: Text(tr('worker.extra_work_quotes.mark_executed')),
                                  )
                                else if (status == 'EXECUTED')
                                  Row(
                                    children: [
                                      Icon(Icons.check_circle_rounded, color: FixKaroDesignSystem.successGreen, size: 18),
                                      SizedBox(width: 4),
                                      Text(tr('worker.extra_work_quotes.credited_to_ledger'), style: TextStyle(color: FixKaroDesignSystem.successGreen, fontWeight: FontWeight.bold, fontSize: 12)),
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
