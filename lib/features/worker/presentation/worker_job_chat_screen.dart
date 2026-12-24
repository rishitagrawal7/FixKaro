import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../core/widgets/load_failed_view.dart';
import '../data/worker_repository.dart';
import '../../../core/services/localization_service.dart';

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
  bool _loadFailed = false;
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
      _messages = await _repository.fetchJobChatMessages(widget.jobId, throwOnError: true);
      _loadFailed = false;
    } catch (_) {
      _loadFailed = true;
    }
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
            SnackBar(
              content: Text(tr('worker.job_chat.failed_to_send_message')),
              backgroundColor: FixKaroDesignSystem.errorRose,
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('worker.job_chat.error_sending_message')),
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

  void _openAttachPhotoSheet() {
    final captionCtrl = TextEditingController();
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('worker.job_chat.share_photo_with_customer'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Container(
              height: 110,
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.softSand,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: FixKaroDesignSystem.cardBorder),
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.photo_camera_rounded, size: 36, color: FixKaroTheme.softFawn),
                    SizedBox(height: 4),
                    Text(tr('worker.job_chat.on_site_appliance_inspection'), style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: captionCtrl,
              decoration: InputDecoration(
                hintText: tr('worker.job_chat.add_an_optional_note'),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroTheme.softFawn,
                foregroundColor: FixKaroTheme.carbonBlack,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                // There is no photo upload for chat yet: sending a made-up link would show customers a broken picture
                Navigator.pop(ctx);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(tr('worker.job_chat.photo_not_available')),
                    backgroundColor: FixKaroDesignSystem.errorRose,
                  ));
                }
              },
              child: Text(tr('worker.job_chat.send_photo_securely'), style: TextStyle(fontWeight: FontWeight.bold)),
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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.clientName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text(tr('worker.job_chat.job_tasknumber', {'taskNumber': widget.taskNumber}), style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Safe Privacy Banner
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              color: FixKaroDesignSystem.softSand,
              child: Row(
                children: [
                  Icon(Icons.security_rounded, size: 14, color: FixKaroDesignSystem.successGreen),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      tr('worker.job_chat.safe_job_chat_phone'),
                      style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.isTerminal)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                color: FixKaroTheme.mutedText.withValues(alpha: 0.1),
                child: Text(
                  tr('worker.job_chat.this_job_is_completed'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                ),
              ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _messages.isEmpty && _loadFailed
                      ? LoadFailedView(onRetry: _loadMessages)
                      : _messages.isEmpty
                      ? Center(
                          child: FixKaroEmptyState(
                            title: tr('worker.job_chat.no_messages_yet'),
                            description: tr('worker.job_chat.coordinate_service_details_or'),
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
                            final attachmentUrl = m['attachmentUrl'] as String?;
                            // The server sends UTC; show the phone's time (B-13)
                            final sentAt = DateTime.tryParse(m['createdAt']?.toString() ?? '')?.toLocal();
                            final time = sentAt?.toIso8601String().substring(11, 16) ?? '';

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
                                    if (attachmentUrl != null && attachmentUrl.isNotEmpty) ...[
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.network(
                                          attachmentUrl,
                                          width: 180,
                                          height: 120,
                                          cacheWidth: (180 * MediaQuery.devicePixelRatioOf(context)).round(),
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => Container(
                                            width: 180,
                                            height: 80,
                                            color: Colors.black12,
                                            child: const Icon(Icons.broken_image_rounded, size: 30, color: Colors.grey),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                    ],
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
                    IconButton(
                      icon: const Icon(Icons.add_a_photo_outlined, color: FixKaroTheme.mutedText),
                      onPressed: _openAttachPhotoSheet,
                    ),
                    Expanded(
                      child: TextField(
                        controller: _messageController,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: tr('worker.job_chat.type_a_message_to'),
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
