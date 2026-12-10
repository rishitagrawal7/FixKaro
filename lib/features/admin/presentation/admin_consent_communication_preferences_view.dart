import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

class AdminConsentCommunicationPreferencesView extends StatefulWidget {
  const AdminConsentCommunicationPreferencesView({super.key});

  @override
  State<AdminConsentCommunicationPreferencesView> createState() =>
      _AdminConsentCommunicationPreferencesViewState();
}

class _AdminConsentCommunicationPreferencesViewState
    extends State<AdminConsentCommunicationPreferencesView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _records = [];
  String _search = '';
  String _channelFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchConsentPreferences(
      search: _search.isEmpty ? null : _search,
      channel: _channelFilter == 'ALL' ? null : _channelFilter,
    );
    setState(() {
      _records = res;
      _isLoading = false;
    });
  }

  void _showInterceptionTestDialog() {
    final customerCtrl = TextEditingController();
    String channel = 'SMS';
    String messageType = 'MARKETING';
    Map<String, dynamic>? result;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: const Text(
                'Test Communication Interception',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: customerCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'Customer ID',
                      labelStyle: TextStyle(color: Colors.white70),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    dropdownColor: const Color(0xFF1E293B),
                    initialValue: channel,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'Channel',
                      labelStyle: TextStyle(color: Colors.white70),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'SMS', child: Text('SMS')),
                      DropdownMenuItem(value: 'WHATSAPP', child: Text('WhatsApp')),
                      DropdownMenuItem(value: 'EMAIL', child: Text('Email')),
                      DropdownMenuItem(value: 'PUSH', child: Text('Push')),
                    ],
                    onChanged: (val) => setDlgState(() => channel = val!),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    dropdownColor: const Color(0xFF1E293B),
                    initialValue: messageType,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'Message Type',
                      labelStyle: TextStyle(color: Colors.white70),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'MARKETING', child: Text('Marketing')),
                      DropdownMenuItem(value: 'TRANSACTIONAL', child: Text('Transactional')),
                    ],
                    onChanged: (val) => setDlgState(() => messageType = val!),
                  ),
                  if (result != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: (result!['allowed'] == true)
                            ? Colors.green.withValues(alpha: 0.2)
                            : Colors.red.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: (result!['allowed'] == true) ? Colors.green : Colors.red,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Status: ${result!['allowed'] == true ? "ALLOWED" : "BLOCKED / INTERCEPTED"}',
                            style: TextStyle(
                              color: (result!['allowed'] == true) ? Colors.green : Colors.red,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Reason: ${result!['reason'] ?? "N/A"}',
                            style: const TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close', style: TextStyle(color: Colors.white54)),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (customerCtrl.text.trim().isEmpty) return;
                    final res = await _repository.checkCommunicationInterception(
                      customerCtrl.text.trim(),
                      channel,
                      messageType,
                    );
                    setDlgState(() {
                      result = res;
                    });
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.blueAccent),
                  child: const Text('Check Interception'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showEditConsentDialog(Map<String, dynamic> item) {
    bool sms = item['smsConsent'] ?? true;
    bool whatsapp = item['whatsappConsent'] ?? true;
    bool email = item['emailConsent'] ?? true;
    bool push = item['pushConsent'] ?? true;
    bool marketingOptIn = item['marketingOptIn'] ?? true;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: Text(
                'Edit Preferences for Customer ${item['customerId']}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    title: const Text('Marketing Opt-In', style: TextStyle(color: Colors.white)),
                    subtitle: const Text('Global marketing communications opt-in', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    value: marketingOptIn,
                    onChanged: (val) => setDlgState(() => marketingOptIn = val),
                  ),
                  const Divider(color: Colors.white24),
                  SwitchListTile(
                    title: const Text('SMS Channel', style: TextStyle(color: Colors.white)),
                    value: sms,
                    onChanged: (val) => setDlgState(() => sms = val),
                  ),
                  SwitchListTile(
                    title: const Text('WhatsApp Channel', style: TextStyle(color: Colors.white)),
                    value: whatsapp,
                    onChanged: (val) => setDlgState(() => whatsapp = val),
                  ),
                  SwitchListTile(
                    title: const Text('Email Channel', style: TextStyle(color: Colors.white)),
                    value: email,
                    onChanged: (val) => setDlgState(() => email = val),
                  ),
                  SwitchListTile(
                    title: const Text('Push Notification Channel', style: TextStyle(color: Colors.white)),
                    value: push,
                    onChanged: (val) => setDlgState(() => push = val),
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
                    final ok = await _repository.updateConsentPreferences(
                      item['customerId'],
                      sms: sms,
                      whatsapp: whatsapp,
                      email: email,
                      push: push,
                      marketingOptIn: marketingOptIn,
                    );
                    if (ok && mounted) {
                      Navigator.pop(ctx);
                      _loadData();
                    }
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                  child: const Text('Save Changes'),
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Customer Consent & Communication Preferences',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Manage channel consent, marketing opt-ins, suppression status, and audit trail',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: _showInterceptionTestDialog,
                  icon: const Icon(IconData(0xe53a, fontFamily: 'MaterialIcons')),
                  label: const Text('Test Communication Interception'),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.blueAccent),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Search by Customer ID...',
                      hintStyle: const TextStyle(color: Colors.white38),
                      prefixIcon: const Icon(Icons.search, color: Colors.white54),
                      filled: true,
                      fillColor: const Color(0xFF1E293B),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                    ),
                    onChanged: (val) {
                      _search = val;
                      _loadData();
                    },
                  ),
                ),
                const SizedBox(width: 16),
                DropdownButton<String>(
                  dropdownColor: const Color(0xFF1E293B),
                  value: _channelFilter,
                  style: const TextStyle(color: Colors.white),
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('All Channels')),
                    DropdownMenuItem(value: 'SMS', child: Text('SMS Only')),
                    DropdownMenuItem(value: 'WHATSAPP', child: Text('WhatsApp Only')),
                    DropdownMenuItem(value: 'EMAIL', child: Text('Email Only')),
                    DropdownMenuItem(value: 'PUSH', child: Text('Push Only')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _channelFilter = val);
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
                  : _records.isEmpty
                      ? const Center(child: Text('No consent preference records found.', style: TextStyle(color: Colors.white54)))
                      : ListView.builder(
                          itemCount: _records.length,
                          itemBuilder: (context, index) {
                            final item = _records[index];
                            final isSuppressed = item['suppressed'] == true;
                            return Card(
                              color: const Color(0xFF1E293B),
                              margin: const EdgeInsets.only(bottom: 12),
                              child: ListTile(
                                title: Row(
                                  children: [
                                    Text('Customer ID: ${item['customerId']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                    const SizedBox(width: 12),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: item['marketingOptIn'] == true ? Colors.green.withValues(alpha: 0.2) : Colors.red.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        item['marketingOptIn'] == true ? 'MARKETING OPTED-IN' : 'MARKETING OPTED-OUT',
                                        style: TextStyle(
                                          color: item['marketingOptIn'] == true ? Colors.green : Colors.red,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    if (isSuppressed) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.orange.withValues(alpha: 0.2),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: const Text(
                                          'SUPPRESSED',
                                          style: TextStyle(color: Colors.orange, fontSize: 11, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 8.0),
                                  child: Text(
                                    'SMS: ${item['smsConsent'] == true ? "YES" : "NO"} | WhatsApp: ${item['whatsappConsent'] == true ? "YES" : "NO"} | Email: ${item['emailConsent'] == true ? "YES" : "NO"} | Push: ${item['pushConsent'] == true ? "YES" : "NO"}',
                                    style: const TextStyle(color: Colors.white70),
                                  ),
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.edit, color: Colors.blueAccent),
                                  onPressed: () => _showEditConsentDialog(item),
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
