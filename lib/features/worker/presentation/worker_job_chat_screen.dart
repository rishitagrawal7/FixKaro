import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerJobChatScreen extends StatefulWidget {
  const WorkerJobChatScreen({
    super.key,
    required this.jobId,
    required this.clientName,
    required this.taskNumber,
    this.isTerminal = false,
  });

  final String jobId;
  final String clientName;
  final String taskNumber;
  final bool isTerminal;

  @override
  State<WorkerJobChatScreen> createState() => _WorkerJobChatScreenState();
}

class _WorkerJobChatScreenState extends State<WorkerJobChatScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _isLoading = false;
  bool _isSending = false;
  List<Map<String, dynamic>> _messages = [];

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _markRead();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadMessages() async {
    setState(() => _isLoading = true);
    try {
      _messages = await _repository.fetchJobChatMessages(widget.jobId);
    } catch (_) {}
    if (mounted) {
      setState(() => _isLoading = false);
      _scrollToBottom();
    }
  }

  Future<void> _markRead() async {
    try {
      await _repository.markJobChatMessagesRead(widget.jobId);
    } catch (_) {}
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || widget.isTerminal || _isSending) return;

    setState(() => _isSending = true);
    _messageController.clear();

    try {
      final success = await _repository.sendJobChatMessage(widget.jobId, text);
      if (success) {
        await _loadMessages();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to send message. Please retry.'),
              backgroundColor: FixKaroDesignSystem.errorRose,
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Error sending message.'),
            backgroundColor: FixKaroDesignSystem.errorRose,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.clientName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text('Job ${widget.taskNumber}', style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (widget.isTerminal)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                color: FixKaroTheme.mutedText.withValues(alpha: 0.1),
                child: const Text(
                  'This job is completed/closed. Messages are read-only.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                ),
              ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _messages.isEmpty
                      ? const Center(
                          child: FixKaroEmptyState(
                            title: 'No messages yet',
                            description: 'Coordinate service details or arrival instructions with the customer.',
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                          itemCount: _messages.length,
                          itemBuilder: (ctx, i) {
                            final m = _messages[i];
                            final isMe = m['senderRole'] == 'WORKER' || m['senderId'] == _repository.profileNotifier.value.id;
                            final text = m['messageText'] ?? m['content'] ?? '';
                            final time = m['createdAt'] != null ? m['createdAt'].toString().split('T').last.substring(0, 5) : '';

                            return Align(
                              alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                                decoration: BoxDecoration(
                                  color: isMe ? FixKaroTheme.softFawn : FixKaroDesignSystem.cardSurface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: isMe ? null : Border.all(color: FixKaroDesignSystem.cardBorder),
                                ),
                                child: Column(
                                  crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      text,
                                      style: TextStyle(
                                        color: isMe ? Colors.white : FixKaroTheme.carbonBlack,
                                        fontSize: 14,
                                      ),
                                    ),
                                    if (time.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        time,
                                        style: TextStyle(
                                          color: isMe ? Colors.white70 : FixKaroTheme.mutedText,
                                          fontSize: 10,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),
            if (!widget.isTerminal)
              Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  color: FixKaroDesignSystem.cardSurface,
                  border: Border(top: BorderSide(color: FixKaroDesignSystem.cardBorder)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _messageController,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: 'Type a message to customer...',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                          ),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        ),
                        onSubmitted: (_) => _sendMessage(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      style: IconButton.styleFrom(backgroundColor: FixKaroTheme.softFawn),
                      icon: _isSending
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                      onPressed: _sendMessage,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
