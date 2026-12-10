import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminKnowledgeSopView extends StatefulWidget {
  const AdminKnowledgeSopView({super.key});

  @override
  State<AdminKnowledgeSopView> createState() => _AdminKnowledgeSopViewState();
}

class _AdminKnowledgeSopViewState extends State<AdminKnowledgeSopView> {
  final AdminRepository _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _articles = [];
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final list = await _repository.fetchKnowledgeArticles(search: _searchCtrl.text.trim());
    if (mounted) {
      setState(() {
        _articles = list;
        _isLoading = false;
      });
    }
  }

  Future<void> _showCreateArticleModal() async {
    final titleCtrl = TextEditingController();
    final contentCtrl = TextEditingController();
    final categoryCtrl = TextEditingController(text: 'REFUND_HANDLING');
    bool ackRequired = true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Create Admin SOP / Knowledge Article'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'SOP Title')),
              TextField(controller: categoryCtrl, decoration: const InputDecoration(labelText: 'Category')),
              TextField(controller: contentCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Article Content / Guidelines')),
              CheckboxListTile(
                title: const Text('Require Staff Acknowledgement'),
                value: ackRequired,
                onChanged: (val) => setModalState(() => ackRequired = val ?? true),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (titleCtrl.text.isNotEmpty && contentCtrl.text.isNotEmpty) {
                  final success = await _repository.createKnowledgeArticle(
                    title: titleCtrl.text.trim(),
                    content: contentCtrl.text.trim(),
                    category: categoryCtrl.text.trim(),
                    mandatoryAckRequired: ackRequired,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (success) _loadData();
                }
              },
              child: const Text('Publish SOP'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Knowledge & SOP Center'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
          IconButton(icon: const Icon(Icons.note_add), onPressed: _showCreateArticleModal, tooltip: 'Create Article'),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        labelText: 'Search SOPs & Guidelines',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: IconButton(icon: const Icon(Icons.clear), onPressed: () { _searchCtrl.clear(); _loadData(); }),
                        border: const OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _loadData(),
                    ),
                    const SizedBox(height: 16),
                    const Text('Standard Operating Procedures (SOPs)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _articles.length,
                      itemBuilder: (ctx, idx) {
                        final art = _articles[idx];
                        final isAckRequired = art['mandatoryAckRequired'] == true;

                        return Card(
                          child: ExpansionTile(
                            leading: Icon(Icons.menu_book, color: isAckRequired ? Colors.indigo : Colors.grey),
                            title: Text(art['title'] ?? ''),
                            subtitle: Text('Category: ${art['category']} | Version: v${art['version']} | Acks: ${art['acknowledgementCount']}'),
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(art['content'] ?? ''),
                                    const SizedBox(height: 12),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text('Updated: ${art['updatedDate']}'),
                                        ElevatedButton.icon(
                                          icon: const Icon(Icons.check_circle_outline),
                                          label: const Text('Acknowledge SOP'),
                                          onPressed: () async {
                                            final success = await _repository.acknowledgeSop(art['id']);
                                            if (success) {
                                              if (mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('SOP Acknowledged with Audit Timestamp!')));
                                              }
                                              _loadData();
                                            }
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
