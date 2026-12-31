import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

class AdminReviewModerationView extends StatefulWidget {
  const AdminReviewModerationView({super.key});

  @override
  State<AdminReviewModerationView> createState() => _AdminReviewModerationViewState();
}

class _AdminReviewModerationViewState extends State<AdminReviewModerationView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _queue = [];
  String _statusFilter = 'ALL';
  String _reasonFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchReviewModerationQueue(
      moderationStatus: _statusFilter == 'ALL' ? null : _statusFilter,
      reportReason: _reasonFilter == 'ALL' ? null : _reasonFilter,
    );
    setState(() {
      _queue = res;
      _isLoading = false;
    });
  }

  String _shortId(Object? id) {
    final s = id?.toString() ?? '';
    return s.length > 8 ? s.substring(0, 8) : s;
  }

  void _showModerationActionDialog(Map<String, dynamic> item) {
    final notesCtrl = TextEditingController();
    String action = 'HIDE';

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: Text('Moderate Review #${_shortId(item['reviewId'] ?? item['id'])}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Review Content: "${item['text'] ?? item['contentSnippet'] ?? "N/A"}"', style: const TextStyle(color: Colors.white70, fontStyle: FontStyle.italic)),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    dropdownColor: const Color(0xFF1E293B),
                    initialValue: action,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Moderation Action', labelStyle: TextStyle(color: Colors.white70)),
                    items: const [
                      DropdownMenuItem(value: 'HIDE', child: Text('Hide Review (Content Safety Policy)')),
                      DropdownMenuItem(value: 'RESTORE', child: Text('Restore / Approve Review')),
                      DropdownMenuItem(value: 'DISMISS', child: Text('Dismiss Report')),
                    ],
                    onChanged: (val) => setDlgState(() => action = val!),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Admin Note / Rationale', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(this.context);
                    final ok = await _repository.moderateReview(
                      item['id'].toString(),
                      action: action,
                      adminNotes: notesCtrl.text.trim(),
                    );
                    if (ok && mounted) {
                      Navigator.pop(ctx);
                      _loadData();
                    } else if (!ok) {
                      messenger.showSnackBar(SnackBar(content: Text(_repository.lastModerationError ?? 'The review was not changed.'), backgroundColor: Colors.red));
                    }
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: action == 'RESTORE' ? const Color(0xFF10B981) : Colors.redAccent),
                  child: Text(action == 'RESTORE' ? 'Restore Review' : 'Apply Action'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Review Moderation & Content Safety Center',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Review reported content, abusive language, hide/restore customer reviews with full audit trail',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: _loadData,
                  icon: const Icon(Icons.refresh, color: Colors.white),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<String>(
                  dropdownColor: const Color(0xFF1E293B),
                  value: _statusFilter,
                  style: const TextStyle(color: Colors.white),
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('All Statuses')),
                    DropdownMenuItem(value: 'PENDING_REVIEW', child: Text('Pending Review')),
                    DropdownMenuItem(value: 'HIDDEN', child: Text('Hidden')),
                    DropdownMenuItem(value: 'RESTORED', child: Text('Restored')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _statusFilter = val);
                      _loadData();
                    }
                  },
                ),
                const SizedBox(width: 16),
                DropdownButton<String>(
                  dropdownColor: const Color(0xFF1E293B),
                  value: _reasonFilter,
                  style: const TextStyle(color: Colors.white),
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('All Report Reasons')),
                    DropdownMenuItem(value: 'PROFANITY', child: Text('Profanity / Abuse')),
                    DropdownMenuItem(value: 'SPAM', child: Text('Spam')),
                    DropdownMenuItem(value: 'FAKE_REVIEW', child: Text('Fake Review')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _reasonFilter = val);
                      _loadData();
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _queue.isEmpty
                      ? const Center(child: Text('No reviews in moderation queue.', style: TextStyle(color: Colors.white54)))
                      : ListView.builder(
                          itemCount: _queue.length,
                          itemBuilder: (context, index) {
                            final item = _queue[index];
                            final status = item['moderationStatus']?.toString() ?? (item['flagged'] == true ? 'FLAGGED' : 'PENDING_REVIEW');
                            final isHidden = status == 'HIDDEN';

                            return Card(
                              color: const Color(0xFF1E293B),
                              margin: const EdgeInsets.only(bottom: 12),
                              child: ListTile(
                                title: Row(
                                  children: [
                                    Text('Review ID: ${item['reviewId']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                    const SizedBox(width: 12),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: isHidden ? Colors.red.withValues(alpha: 0.2) : Colors.amber.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        status,
                                        style: TextStyle(color: isHidden ? Colors.red : Colors.amber, fontSize: 11, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 6.0),
                                  child: Text(
                                    [
                                      if (item['rating'] != null) 'Rating: ${item['rating']}',
                                      if (item['reportReason'] != null) 'Reason: ${item['reportReason']}',
                                      'Content: "${item['text'] ?? item['contentSnippet'] ?? ''}"',
                                    ].join(' | ') + '\nAdmin Notes: ${item['adminNotes'] ?? "None"}',
                                    style: const TextStyle(color: Colors.white70),
                                  ),
                                ),
                                trailing: ElevatedButton(
                                  onPressed: () => _showModerationActionDialog(item),
                                  style: ElevatedButton.styleFrom(backgroundColor: isHidden ? const Color(0xFF10B981) : Colors.orangeAccent),
                                  child: Text(isHidden ? 'Restore Review' : 'Moderate'),
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
