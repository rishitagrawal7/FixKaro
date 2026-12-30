import 'dart:typed_data';
import 'dart:async';
import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/booking_repository.dart';
import '../domain/booking_model.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/utils/visible_poller.dart';

/// "HH:mm" in local time for a message's createdAt; empty when it is missing or not a date (never a crash).
String chatTimeLabel(Object? createdAt) {
  final parsed = DateTime.tryParse(createdAt?.toString() ?? '');
  if (parsed == null) return '';
  final t = parsed.toLocal();
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.booking,
  });

  final BookingModel booking;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final BookingRepository _bookingRepo = BookingRepository.instance;
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _isLoading = false;
  bool _isSending = false;
  String? _errorMessage;
  List<Map<String, dynamic>> _messages = [];

  // Adaptive polling state — no WebSocket/SSE on the backend, so we use
  // adaptive backoff: fast after activity, backing off to 15 s when idle.
  late final VisiblePoller _poller = VisiblePoller(
    interval: () => _pollInterval,
    isVisible: () => mounted && TickerMode.valuesOf(context).enabled,
    onPoll: () => _loadMessages(silent: true),
  );
  Duration _pollInterval = const Duration(seconds: 2);
  int _idleCycles = 0; // consecutive polls without new messages
  int _lastMessageCount = 0;
  static const Duration _minInterval = Duration(seconds: 2);
  static const Duration _maxInterval = Duration(seconds: 15);

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _markRead();
    _poller.start();
  }

  /// Back from a page that covered this one: catch up now, not one interval later.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) _poller.wake();
  }

  @override
  void dispose() {
    _poller.stop();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Reset poll interval to minimum (called after user sends a message).
  void _resetPollBackoff() {
    _idleCycles = 0;
    _pollInterval = _minInterval;
    _poller.reschedule();
  }

  /// Advance backoff: increase interval on consecutive idle polls.
  void _advancePollBackoff(bool hadNewMessages) {
    if (hadNewMessages) {
      _idleCycles = 0;
      _pollInterval = _minInterval;
    } else {
      _idleCycles++;
      if (_idleCycles >= 3) {
        // Back off: 2s → 5s → 10s → 15s max
        final nextMs = (_pollInterval.inMilliseconds * 1.5).round();
        _pollInterval = Duration(
            milliseconds: nextMs.clamp(
                _minInterval.inMilliseconds, _maxInterval.inMilliseconds));
      }
    }
  }

  Future<void> _loadMessages({bool silent = false}) async {
    if (!silent) setState(() => _isLoading = true);
    try {
      final msgs = await _bookingRepo.fetchJobChatMessages(widget.booking.id, throwOnError: true);
      if (mounted) {
        final hadNew = msgs.length != _lastMessageCount;
        _advancePollBackoff(hadNew);
        _lastMessageCount = msgs.length;
        if (hadNew && silent) _markRead();
        setState(() {
          _messages = msgs;
          _errorMessage = null;
          if (!silent) _isLoading = false;
        });
        if (hadNew || !silent) _scrollToBottom();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          if (!silent) _isLoading = false;
          if (_messages.isEmpty) {
            _errorMessage = tr('chat.connect_failed');
          }
        });
      }
    }
  }

  Future<void> _markRead() async {
    try {
      await _bookingRepo.markJobChatMessagesRead(widget.booking.id);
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
    final text = _textController.text.trim();
    if (text.isEmpty || _isSending) return;

    setState(() => _isSending = true);

    try {
      final success = await _bookingRepo.sendJobChatMessage(widget.booking.id, text);
      if (mounted) {
        if (success) {
          // Cleared only once sent: a failed message stays in the box to send again
          _textController.clear();
          _resetPollBackoff(); // immediate re-poll + reset backoff
          await _loadMessages(silent: true);
          _scrollToBottom();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(tr('chat.failed_to_deliver_message_please')),
              backgroundColor: FixKaroDesignSystem.errorRose,
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('chat.network_error_sending_message'))),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  /// Decoded once per photo. A broken data URI becomes empty bytes, which the error icon covers.
  final Map<String, ImageProvider> _photos = {};

  ImageProvider _photoImage(String photo) => _photos.putIfAbsent(photo, () {
        if (photo.startsWith('http')) return NetworkImage(photo);
        try {
          return MemoryImage(UriData.parse(photo).contentAsBytes());
        } on FormatException {
          return MemoryImage(Uint8List(0));
        }
      });

  @override
  Widget build(BuildContext context) {
    final pro = widget.booking.assignedProfessional;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            CircleAvatar(
              backgroundColor: FixKaroTheme.softFawn,
              child: Text(
                pro?.name.isNotEmpty == true ? pro!.name.substring(0, 1) : 'T',
                style: const TextStyle(color: FixKaroTheme.carbonBlack, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pro?.name ?? tr('fixkaro_specialist'),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    tr('chat.booking', {'displayReference': widget.booking.displayReference}),
                    style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: tr('chat.refresh'),
            onPressed: _isLoading ? null : () => _loadMessages(),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_errorMessage != null && _messages.isNotEmpty)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, size: 16, color: FixKaroDesignSystem.errorRose),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12),
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        setState(() => _errorMessage = null);
                        _loadMessages();
                      },
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        child: Text(
                          tr('chat.retry'),
                          style: TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    GestureDetector(
                      onTap: () => setState(() => _errorMessage = null),
                      child: const Icon(Icons.close, size: 14, color: FixKaroDesignSystem.errorRose),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _errorMessage != null && _messages.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FixKaroEmptyState(
                                  title: tr('chat.unable_to_load_messages'),
                                  description: _errorMessage!,
                                ),
                                const SizedBox(height: 16),
                                ElevatedButton.icon(
                                  onPressed: () => _loadMessages(),
                                  icon: const Icon(Icons.refresh_rounded, size: 18),
                                  label: Text(tr('chat.retry')),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: FixKaroTheme.carbonBlack,
                                    foregroundColor: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _messages.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: FixKaroEmptyState(
                                  title: tr('chat.no_messages_yet'),
                                  description: tr('chat.empty_desc', {'name': pro?.name ?? tr('chat.your_technician')}),
                                ),
                              ),
                            )
                          : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                          itemCount: _messages.length,
                          itemBuilder: (context, index) {
                            final msg = _messages[index];
                            final isSenderCustomer = (msg['senderRole'] == 'CUSTOMER') ||
                                (msg['senderType'] == 'customer') ||
                                (msg['isCustomer'] == true);
                            final text = msg['messageText'] ?? msg['text'] ?? '';
                            final photo = msg['attachmentUrl']?.toString() ?? '';
                            final timeStr = chatTimeLabel(msg['createdAt']);

                            return Align(
                              alignment: isSenderCustomer
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                constraints: BoxConstraints(
                                  maxWidth: MediaQuery.of(context).size.width * 0.75,
                                ),
                                decoration: BoxDecoration(
                                  color: isSenderCustomer
                                      ? FixKaroTheme.carbonBlack
                                      : FixKaroDesignSystem.cardSurface,
                                  borderRadius: BorderRadius.circular(
                                    FixKaroDesignSystem.radiusMd,
                                  ),
                                  border: isSenderCustomer
                                      ? null
                                      : Border.all(color: FixKaroDesignSystem.cardBorder),
                                ),
                                child: Column(
                                  crossAxisAlignment: isSenderCustomer
                                      ? CrossAxisAlignment.end
                                      : CrossAxisAlignment.start,
                                  children: [
                                    if (photo.startsWith('http') || photo.startsWith('data:image/'))
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: 6),
                                        child: Image(
                                          // Decoded at the size shown: a full photo per row runs a cheap phone out of memory
                                          image: ResizeImage.resizeIfNeeded(
                                              (200 * MediaQuery.devicePixelRatioOf(context)).round(), null, _photoImage(photo)),
                                          key: const Key('chat_photo'),
                                          width: 200,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, size: 40),
                                        ),
                                      ),
                                    Text(
                                      text.toString(),
                                      style: TextStyle(
                                        color: isSenderCustomer
                                            ? Colors.white
                                            : FixKaroTheme.carbonBlack,
                                      ),
                                    ),
                                    if (timeStr.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        timeStr,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: isSenderCustomer
                                              ? Colors.white70
                                              : FixKaroTheme.mutedText,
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
            Container(
              padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
              decoration: const BoxDecoration(
                color: FixKaroDesignSystem.cardSurface,
                border: Border(
                  top: BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      decoration: InputDecoration(
                        hintText: tr('chat.type_your_message_to_technician'),
                        border: InputBorder.none,
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  IconButton(
                    icon: _isSending
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send_rounded, color: FixKaroTheme.softFawn),
                    onPressed: _isSending ? null : _sendMessage,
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
