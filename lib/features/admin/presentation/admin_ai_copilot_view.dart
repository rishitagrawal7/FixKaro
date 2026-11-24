import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminAiCopilotView extends StatefulWidget {
  const AdminAiCopilotView({super.key});

  @override
  State<AdminAiCopilotView> createState() => _AdminAiCopilotViewState();
}

class _AdminAiCopilotViewState extends State<AdminAiCopilotView> {
  final AdminRepository _repo = AdminRepository();
  final TextEditingController _queryController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _isQuerying = false;
  final List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _history = [];

  static const _suggestedQuestions = [
    'Why did cancellations increase this week?',
    'Which cities have capacity problems?',
    'Which services have the highest refund rate?',
    'Show workers with declining quality metrics.',
    'What operational issues need attention today?',
    "Summarize today's important Admin alerts."
  ];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _queryController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final h = await _repo.fetchAiCopilotHistory();
    if (mounted) setState(() => _history = h);
  }

  Future<void> _sendQuery(String prompt) async {
    if (prompt.trim().isEmpty) return;
    final userMsg = {'role': 'USER', 'prompt': prompt, 'timestamp': DateTime.now().toIso8601String()};
    setState(() {
      _messages.add(userMsg);
      _isQuerying = true;
    });
    _queryController.clear();
    _scrollToBottom();

    final res = await _repo.queryAiCopilot(prompt: prompt);

    if (mounted) {
      setState(() {
        _isQuerying = false;
        if (res != null) {
          _messages.add({
            'role': 'ASSISTANT',
            'data': res,
            'timestamp': DateTime.now().toIso8601String()
          });
        } else {
          _messages.add({
            'role': 'ASSISTANT',
            'data': {
              'answer': 'Error querying AI Copilot service. Please try again.',
              'keyMetrics': [],
              'suggestedActions': [],
              'isAvailable': false
            },
            'timestamp': DateTime.now().toIso8601String()
          });
        }
      });
      _scrollToBottom();
      _loadHistory();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _showSnack(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Operations Copilot'),
        actions: [
          IconButton(icon: const Icon(Icons.history), tooltip: 'Query History', onPressed: _showHistorySheet),
        ],
      ),
      body: Column(
        children: [
          // Banner Status
          Container(
            color: Colors.indigo.shade50,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: const Row(children: [
              Icon(Icons.auto_awesome, color: Colors.indigo, size: 18),
              SizedBox(width: 8),
              Expanded(child: Text('AI Decision Support Layer — Controlled Tool Access (No Direct DB Queries)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.indigo))),
            ]),
          ),

          // Suggested Chips
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: _suggestedQuestions.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final q = _suggestedQuestions[i];
                return ActionChip(
                  label: Text(q, style: const TextStyle(fontSize: 11)),
                  avatar: const Icon(Icons.help_outline, size: 14),
                  onPressed: _isQuerying ? null : () => _sendQuery(q),
                );
              },
            ),
          ),
          const Divider(height: 1),

          // Chat Messages List
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.chat_bubble_outline_rounded, size: 64, color: Colors.grey.shade400),
                        const SizedBox(height: 12),
                        const Text('Ask AI Copilot about operational data & trends', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text('Tap a suggested question above or type a query below.', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length,
                    itemBuilder: (ctx, idx) {
                      final msg = _messages[idx];
                      if (msg['role'] == 'USER') {
                        return _buildUserBubble(msg['prompt'] as String);
                      } else {
                        return _buildAssistantBubble(msg['data'] as Map<String, dynamic>);
                      }
                    },
                  ),
          ),

          if (_isQuerying)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: 8),
                Text('Querying analytical tools & generating report...', style: TextStyle(fontSize: 12)),
              ]),
            ),

          // Input Bar
          Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              color: Color(0xFF111827),
              border: Border(top: BorderSide(color: Color(0xFF1F2937))),
            ),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _queryController,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    hintText: 'Ask AI Copilot about operational metrics...',
                    hintStyle: TextStyle(color: Color(0xFF9CA3AF)),
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  onSubmitted: _isQuerying ? null : _sendQuery,
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                icon: const Icon(Icons.send),
                onPressed: _isQuerying ? null : () => _sendQuery(_queryController.text),
              ),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _buildUserBubble(String prompt) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12, left: 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF2563EB),
          borderRadius: BorderRadius.circular(16).copyWith(bottomRight: Radius.zero),
        ),
        child: Text(prompt, style: const TextStyle(color: Colors.white, fontSize: 14)),
      ),
    );
  }

  Widget _buildAssistantBubble(Map<String, dynamic> data) {
    final answer = data['answer']?.toString() ?? '';
    final metrics = (data['keyMetrics'] as List? ?? []).cast<Map<String, dynamic>>();
    final trends = (data['relevantTrends'] as List? ?? []).cast<String>();
    final actions = (data['suggestedActions'] as List? ?? []).cast<Map<String, dynamic>>();
    final provider = data['aiProvider']?.toString() ?? 'COPILOT';

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16, right: 32),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF161B26),
          border: Border.all(color: const Color(0xFF222B3D)),
          borderRadius: BorderRadius.circular(16).copyWith(bottomLeft: Radius.zero),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.auto_awesome, color: Color(0xFF60A5FA), size: 16),
            const SizedBox(width: 6),
            Text('Copilot ($provider)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF60A5FA))),
            const Spacer(),
            if (data['sanitized'] == true)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: const Color(0xFF065F46).withValues(alpha: 0.3), borderRadius: BorderRadius.circular(4)),
                child: const Text('PII Sanitized', style: TextStyle(fontSize: 10, color: Color(0xFF34D399), fontWeight: FontWeight.bold)),
              ),
          ]),
          const SizedBox(height: 8),
          Text(answer, style: const TextStyle(fontSize: 14, height: 1.4, color: Color(0xFFF4F4F5))),
          if (metrics.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Key Metrics:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8, runSpacing: 6,
              children: metrics.map((m) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFF0D1117), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFF1F2937))),
                child: Text('${m['label']}: ${m['value']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFD5B572))),
              )).toList(),
            ),
          ],
          if (trends.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Contributing Trends:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            ...trends.map((t) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text('• $t', style: const TextStyle(fontSize: 12)),
            )),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Recommended Actions (Requires Admin Confirmation):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.deepOrange)),
            const SizedBox(height: 6),
            ...actions.map((act) => OutlinedButton.icon(
              icon: const Icon(Icons.check_circle_outline, size: 16),
              label: Text(act['title']?.toString() ?? 'Execute Action'),
              style: OutlinedButton.styleFrom(foregroundColor: Colors.deepOrange, side: const BorderSide(color: Colors.deepOrange)),
              onPressed: () => _confirmAndExecuteAction(act),
            )),
          ],
        ]),
      ),
    );
  }

  Future<void> _confirmAndExecuteAction(Map<String, dynamic> action) async {
    bool isConfirmed = false;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('Confirm Action Execution'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Action: ${action['title']}'),
            Text('Type: ${action['actionType']} | Entity: ${action['entityId'] ?? 'N/A'}'),
            const SizedBox(height: 12),
            CheckboxListTile(
              title: const Text('I confirm execution of this operational action.', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              value: isConfirmed,
              onChanged: (v) => setSt(() => isConfirmed = v ?? false),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: !isConfirmed ? null : () async {
                final _ = await _repo.executeAiCopilotAction(
                  actionType: action['actionType']?.toString() ?? 'GENERIC_ACTION',
                  actionPayload: action,
                  confirmationConfirmed: true,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                _showSnack('Action executed successfully');
              },
              child: const Text('Execute Confirmed Action'),
            ),
          ],
        ),
      ),
    );
  }

  void _showHistorySheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Copilot Query Audit Log', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Expanded(
            child: _history.isEmpty
                ? const Center(child: Text('No previous query logs.'))
                : ListView.builder(
                    itemCount: _history.length,
                    itemBuilder: (_, i) {
                      final item = _history[i];
                      return ListTile(
                        dense: true,
                        title: Text(item['query']?.toString() ?? ''),
                        subtitle: Text('By: ${item['adminId']} | Tools: ${(item['toolsInvoked'] as List? ?? []).join(', ')}'),
                        trailing: Text(item['resultStatus']?.toString() ?? '', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}
