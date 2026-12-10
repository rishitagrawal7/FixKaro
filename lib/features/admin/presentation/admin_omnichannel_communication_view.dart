import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

class AdminOmnichannelCommunicationView extends StatefulWidget {
  const AdminOmnichannelCommunicationView({super.key});

  @override
  State<AdminOmnichannelCommunicationView> createState() => _AdminOmnichannelCommunicationViewState();
}

class _AdminOmnichannelCommunicationViewState extends State<AdminOmnichannelCommunicationView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _providers = [];
  String _channelFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final msgs = await _repository.fetchOmnichannelMessages(
      channel: _channelFilter == 'ALL' ? null : _channelFilter,
    );
    final provs = await _repository.fetchCommunicationProviderHealth();
    setState(() {
      _messages = msgs;
      _providers = provs;
      _isLoading = false;
    });
  }

  void _showSendMessageDialog() {
    final recipientCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    final templateCtrl = TextEditingController();
    String channel = 'WHATSAPP';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Send Omnichannel Message', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButton<String>(
                value: channel,
                dropdownColor: const Color(0xFF1E293B),
                style: const TextStyle(color: Colors.white),
                items: ['WHATSAPP', 'SMS', 'EMAIL', 'PUSH']
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setDialogState(() => channel = val);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: recipientCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Recipient ID / Phone / Email', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: templateCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Template ID (Optional)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: bodyCtrl,
                maxLines: 3,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Message Body', labelStyle: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0EA5E9)),
              onPressed: () async {
                if (recipientCtrl.text.isEmpty || bodyCtrl.text.isEmpty) return;
                final success = await _repository.sendOmnichannelMessage(
                  recipientId: recipientCtrl.text.trim(),
                  channel: channel,
                  messageBody: bodyCtrl.text.trim(),
                  templateId: templateCtrl.text.trim().isNotEmpty ? templateCtrl.text.trim() : null,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (success) _loadData();
              },
              child: const Text('Send'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Omnichannel Communication Platform',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadData,
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0EA5E9)),
            onPressed: _showSendMessageDialog,
            icon: const Icon(Icons.send, size: 16),
            label: const Text('Send Message'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          // Provider Health Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: const Color(0xFF1E293B),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  const Text('Provider Health: ', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)),
                  const SizedBox(width: 8),
                  if (_providers.isEmpty)
                    const Text('No providers configured', style: TextStyle(color: Colors.white54))
                  else
                    ..._providers.map((p) => Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: p['healthy'] == true ? Colors.green.withValues(alpha: 0.2) : Colors.red.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: p['healthy'] == true ? Colors.green : Colors.red),
                          ),
                          child: Text(
                            '${p['providerName']} (${p['channel']}): ${p['healthy'] == true ? "HEALTHY" : "DOWN"}',
                            style: TextStyle(
                              color: p['healthy'] == true ? Colors.green : Colors.red,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        )),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            color: const Color(0xFF0F172A),
            child: Row(
              children: [
                const Text('Channel Filter: ', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                DropdownButton<String>(
                  value: _channelFilter,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white),
                  items: ['ALL', 'WHATSAPP', 'SMS', 'EMAIL', 'PUSH']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _channelFilter = val);
                      _loadData();
                    }
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF0EA5E9)))
                : _messages.isEmpty
                    ? const Center(child: Text('No communication log entries found.', style: TextStyle(color: Colors.white60)))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _messages.length,
                        itemBuilder: (ctx, i) {
                          final item = _messages[i];
                          return Card(
                            color: const Color(0xFF1E293B),
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFF0EA5E9).withValues(alpha: 0.2),
                                child: Text(
                                  (item['channel'] as String? ?? 'M').substring(0, 1),
                                  style: const TextStyle(color: Color(0xFF0EA5E9), fontWeight: FontWeight.bold),
                                ),
                              ),
                              title: Text(
                                '[${item['channel']}] ➔ ${item['recipientId']}',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                item['messageBody'] ?? '',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white70),
                              ),
                              trailing: Chip(
                                label: Text(
                                  item['deliveryStatus'] ?? 'SENT',
                                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                                backgroundColor: item['deliveryStatus'] == 'DELIVERED'
                                    ? Colors.green.withValues(alpha: 0.4)
                                    : Colors.blue.withValues(alpha: 0.4),
                              ),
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
