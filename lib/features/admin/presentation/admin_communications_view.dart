import 'package:flutter/material.dart';
import '../data/admin_communications_repository.dart';
import 'unsaved_tool_gate.dart';
import 'admin_action_dialog.dart';

class AdminCommunicationsView extends StatefulWidget {
  final AdminCommunicationsRepository? repository;

  const AdminCommunicationsView({super.key, this.repository});

  @override
  State<AdminCommunicationsView> createState() => _AdminCommunicationsViewState();
}

class _AdminCommunicationsViewState extends State<AdminCommunicationsView>
    with SingleTickerProviderStateMixin {
  late final AdminCommunicationsRepository _repository;
  late final TabController _tabController;

  bool _loading = false;
  String? _error;

  List<Map<String, dynamic>> _campaigns = [];
  List<Map<String, dynamic>> _deliveryLogs = [];
  List<Map<String, dynamic>> _providers = [];
  List<Map<String, dynamic>> _templates = [];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AdminCommunicationsRepository();
    _tabController = TabController(length: 4, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final campaigns = await _repository.fetchCampaigns();
      final logs = await _repository.fetchDeliveryLogs();
      final providers = await _repository.fetchProviders();
      List<Map<String, dynamic>> templates = [];
      try {
        templates = await _repository.fetchTemplates();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _campaigns = campaigns;
          _deliveryLogs = logs;
          _providers = providers;
          _templates = templates;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  void _showTestSendDialog() {
    final channelController = TextEditingController(text: 'SMS');
    final recipientController = TextEditingController();
    final messageController = TextEditingController(text: 'Test ping from FixKaro Admin');
    bool isSending = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Send Test Communication'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: channelController.text,
                  decoration: const InputDecoration(labelText: 'Channel'),
                  items: const [
                    DropdownMenuItem(value: 'SMS', child: Text('SMS')),
                    DropdownMenuItem(value: 'WHATSAPP', child: Text('WhatsApp')),
                    DropdownMenuItem(value: 'PUSH', child: Text('Push Notification')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setDialogState(() => channelController.text = val);
                    }
                  },
                ),
                TextField(
                  key: const Key('test_recipient_input'),
                  controller: recipientController,
                  decoration: const InputDecoration(
                    labelText: 'Recipient',
                    hintText: '+919876543210 or user@example.com',
                  ),
                ),
                TextField(
                  key: const Key('test_message_input'),
                  controller: messageController,
                  decoration: const InputDecoration(labelText: 'Message Body'),
                  maxLines: 3,
                ),
                if (isSending)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: CircularProgressIndicator(),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSending ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              key: const Key('btn_confirm_test_send'),
              onPressed: isSending
                  ? null
                  : () async {
                      if (recipientController.text.trim().isEmpty) return;
                      final why = await askAdminReason(ctx, title: 'Send test message', minLength: 5);
                      if (why == null || !ctx.mounted) return;
                      final messenger = ScaffoldMessenger.of(context);
                      final nav = Navigator.of(ctx);
                      setDialogState(() => isSending = true);
                      try {
                        final res = await _repository.testSend(
                          channel: channelController.text,
                          recipient: recipientController.text.trim(),
                          messageBody: messageController.text.trim(),
                          reason: why,
                        );
                        nav.pop();
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              res['success'] == true
                                  ? 'Test sent successfully'
                                  : 'Test failed: ${res['message']}',
                            ),
                          ),
                        );
                        if (mounted) {
                          _loadAll();
                        }
                      } catch (e) {
                        setDialogState(() => isSending = false);
                        messenger.showSnackBar(
                          SnackBar(content: Text('Error: $e')),
                        );
                      }
                    },
              child: const Text('Send Test'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCreateCampaignDialog() {
    final nameCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    String audience = 'ALL_CUSTOMERS';
    final List<String> channels = ['SMS'];
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Create Broadcast Campaign'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('campaign_name_input'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Campaign Name'),
                ),
                DropdownButtonFormField<String>(
                  initialValue: audience,
                  decoration: const InputDecoration(labelText: 'Target Audience'),
                  items: const [
                    DropdownMenuItem(value: 'ALL_CUSTOMERS', child: Text('All Customers')),
                    DropdownMenuItem(value: 'ACTIVE_WORKERS', child: Text('Active Workers')),
                    DropdownMenuItem(value: 'INACTIVE_WORKERS', child: Text('Inactive Workers')),
                    DropdownMenuItem(value: 'CUSTOM_SEGMENT', child: Text('Custom Segment')),
                  ],
                  onChanged: (val) {
                    if (val != null) setDialogState(() => audience = val);
                  },
                ),
                TextField(
                  key: const Key('campaign_title_input'),
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Notification Title (Optional)'),
                ),
                TextField(
                  key: const Key('campaign_body_input'),
                  controller: bodyCtrl,
                  decoration: const InputDecoration(labelText: 'Message Body'),
                  maxLines: 3,
                ),
                if (isSaving)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: CircularProgressIndicator(),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              key: const Key('btn_confirm_create_campaign'),
              onPressed: isSaving
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().isEmpty || bodyCtrl.text.trim().isEmpty) return;
                      final messenger = ScaffoldMessenger.of(context);
                      final nav = Navigator.of(ctx);
                      setDialogState(() => isSaving = true);
                      try {
                        await _repository.createCampaign({
                          'name': nameCtrl.text.trim(),
                          'targetAudience': audience,
                          'channels': channels,
                          'messageBody': bodyCtrl.text.trim(),
                          if (titleCtrl.text.trim().isNotEmpty) 'title': titleCtrl.text.trim(),
                        });
                        nav.pop();
                        messenger.showSnackBar(
                          const SnackBar(content: Text('Campaign created')),
                        );
                        if (mounted) {
                          _loadAll();
                        }
                      } catch (e) {
                        setDialogState(() => isSaving = false);
                        messenger.showSnackBar(
                          SnackBar(content: Text('Error: $e')),
                        );
                      }
                    },
              child: const Text('Create'),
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
        title: const Text('Communications & Messaging'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(key: Key('tab_campaigns'), text: 'Broadcasts'),
            Tab(key: Key('tab_templates'), text: 'Templates'),
            Tab(key: Key('tab_logs'), text: 'Delivery Logs'),
            Tab(key: Key('tab_providers'), text: 'Providers'),
          ],
        ),
        actions: [
          IconButton(
            key: const Key('btn_refresh_comm'),
            icon: const Icon(Icons.refresh),
            onPressed: _loadAll,
            tooltip: 'Refresh',
          ),
          if (unsavedToolsEnabled()) IconButton(
            key: const Key('btn_test_send'),
            icon: const Icon(Icons.send),
            onPressed: _showTestSendDialog,
            tooltip: 'Send Test',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const Key('fab_new_campaign'),
        onPressed: _showCreateCampaignDialog,
        tooltip: 'New Campaign',
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Error: $_error', style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _loadAll,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildCampaignsTab(),
                    _buildTemplatesTab(),
                    _buildDeliveryLogsTab(),
                    _buildProvidersTab(),
                  ],
                ),
    );
  }

  Widget _buildCampaignsTab() {
    if (_campaigns.isEmpty) {
      return const Center(child: Text('No broadcast campaigns found.'));
    }
    return ListView.builder(
      itemCount: _campaigns.length,
      itemBuilder: (context, index) {
        final c = _campaigns[index];
        final id = c['id']?.toString() ?? '';
        final name = c['name']?.toString() ?? 'Unnamed';
        final status = c['status']?.toString() ?? 'DRAFT';
        final sent = c['sentCount'] ?? 0;
        final target = c['targetCount'] ?? 0;
        final optOut = c['optOutCount'] ?? 0;

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: ListTile(
            title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              'Audience: ${c['targetAudience']} | Status: $status\n'
              'Sent: $sent / $target | Opt-outs respected: $optOut',
            ),
            isThreeLine: true,
            trailing: status == 'DRAFT'
                ? ElevatedButton(
                    key: Key('btn_send_campaign_$id'),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final why = await askAdminReason(context, title: 'Send campaign', minLength: 5);
                      if (why == null) return;
                      try {
                        await _repository.sendCampaign(id, why);
                        messenger.showSnackBar(
                          const SnackBar(content: Text('Campaign dispatched')),
                        );
                        if (mounted) {
                          _loadAll();
                        }
                      } catch (e) {
                        messenger.showSnackBar(
                          SnackBar(content: Text('Send failed: $e')),
                        );
                      }
                    },
                    child: const Text('Send'),
                  )
                : Chip(label: Text(status)),
          ),
        );
      },
    );
  }

  Widget _buildDeliveryLogsTab() {
    if (_deliveryLogs.isEmpty) {
      return const Center(child: Text('No delivery logs found.'));
    }
    return ListView.builder(
      itemCount: _deliveryLogs.length,
      itemBuilder: (context, index) {
        final log = _deliveryLogs[index];
        final channel = log['channel']?.toString() ?? 'UNKNOWN';
        final status = log['status']?.toString() ?? 'PENDING';
        final recipient = log['recipientMasked']?.toString() ?? log['recipient']?.toString() ?? '***';
        final error = log['errorMessage']?.toString();

        return ListTile(
          leading: Icon(
            status == 'DELIVERED'
                ? Icons.check_circle
                : status == 'FAILED'
                    ? Icons.error
                    : Icons.access_time,
            color: status == 'DELIVERED'
                ? Colors.green
                : status == 'FAILED'
                    ? Colors.red
                    : Colors.orange,
          ),
          title: Text('$channel -> $recipient'),
          subtitle: Text(
            error != null && error.isNotEmpty ? 'Status: $status ($error)' : 'Status: $status',
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (status == 'FAILED')
                TextButton(
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await _repository.retryDeliveryLog(log['id']?.toString() ?? '');
                      if (mounted) _loadAll();
                    } catch (e) {
                      messenger.showSnackBar(SnackBar(content: Text('Retry failed: $e')));
                    }
                  },
                  child: const Text('Retry'),
                ),
              Text(
                log['createdAt']?.toString().split('T').first ?? '',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTemplatesTab() {
    if (_templates.isEmpty) {
      return const Center(child: Text('No notification templates found.'));
    }
    return ListView.builder(
      itemCount: _templates.length,
      itemBuilder: (context, index) {
        final t = _templates[index];
        final key = t['templateKey']?.toString() ?? '';
        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: ListTile(
            title: Text('${t['name'] ?? key} ($key)', style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t['body']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  children: [
                    if (t['pushEnabled'] == true) const Chip(label: Text('PUSH', style: TextStyle(fontSize: 10)), visualDensity: VisualDensity.compact),
                    if (t['smsEnabled'] == true) const Chip(label: Text('SMS', style: TextStyle(fontSize: 10)), visualDensity: VisualDensity.compact),
                    if (t['whatsappEnabled'] == true) const Chip(label: Text('WA', style: TextStyle(fontSize: 10)), visualDensity: VisualDensity.compact),
                    if (t['emailEnabled'] == true) const Chip(label: Text('EMAIL', style: TextStyle(fontSize: 10)), visualDensity: VisualDensity.compact),
                  ],
                ),
              ],
            ),
            trailing: IconButton(
              icon: const Icon(Icons.preview_outlined),
              tooltip: 'Preview Template',
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  final res = await _repository.previewTemplate(key, {
                    'customerName': 'Rahul',
                    'bookingRef': 'FK-1001',
                    'workerName': 'Ramesh',
                    'amountRs': '599',
                    'reason': 'Schedule change',
                  });
                  if (!context.mounted) return;
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text('Preview: $key'),
                      content: Text('${res['subject'] ?? ''}\n\n${res['body'] ?? ''}'),
                      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
                    ),
                  );
                } catch (e) {
                  messenger.showSnackBar(SnackBar(content: Text('Preview failed: $e')));
                }
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildProvidersTab() {
    if (_providers.isEmpty) {
      return const Center(child: Text('No provider configurations found.'));
    }
    return ListView.builder(
      itemCount: _providers.length,
      itemBuilder: (context, index) {
        final p = _providers[index];
        final channel = p['channel']?.toString() ?? '';
        final provider = p['provider']?.toString() ?? '';
        final keyMasked = p['apiKeyMasked']?.toString() ?? '***';
        final sender = p['senderId']?.toString() ?? 'FixKaro';
        final isActive = p['isActive'] == true;

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: ListTile(
            leading: Icon(
              isActive ? Icons.cloud_done : Icons.cloud_off,
              color: isActive ? Colors.teal : Colors.grey,
            ),
            title: Text('$channel Provider: $provider'),
            subtitle: Text('Key: $keyMasked | Sender: $sender'),
            trailing: Switch(
              value: isActive,
              onChanged: (val) async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await _repository.updateProvider({
                    'channel': channel,
                    'provider': provider,
                    'isActive': val,
                  });
                  if (mounted) {
                    _loadAll();
                  }
                } catch (e) {
                  messenger.showSnackBar(
                    SnackBar(content: Text('Update failed: $e')),
                  );
                }
              },
            ),
          ),
        );
      },
    );
  }
}
