import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../widgets/customer_web_responsive_container.dart';

class CustomerWebChatView extends StatefulWidget {
  final BookingModel? booking;
  final VoidCallback? onBack;

  const CustomerWebChatView({
    super.key,
    this.booking,
    this.onBack,
  });

  @override
  State<CustomerWebChatView> createState() => _CustomerWebChatViewState();
}

class _CustomerWebChatViewState extends State<CustomerWebChatView> {
  final BookingRepository _bookingRepository = BookingRepository.instance;
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _isLoading = false;
  bool _isSending = false;
  String? _errorMessage;
  Timer? _pollingTimer;

  List<Map<String, dynamic>> _messages = [];

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _markRead();
    if (widget.booking != null) {
      _pollingTimer = Timer.periodic(const Duration(seconds: 8), (_) {
        if (mounted) _loadMessages(silent: true);
      });
    }
  }

  @override
  void didUpdateWidget(CustomerWebChatView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.booking?.id != widget.booking?.id) {
      _loadMessages();
      _markRead();
    }
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadMessages({bool silent = false}) async {
    if (widget.booking == null) return;
    if (!silent) setState(() => _isLoading = true);

    try {
      final msgs = await _bookingRepository.fetchJobChatMessages(widget.booking!.id);
      if (mounted) {
        setState(() {
          _messages = msgs;
          _errorMessage = null;
          if (!silent) _isLoading = false;
        });
        if (!silent) _scrollToBottom();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          if (!silent) _isLoading = false;
          if (!silent && _messages.isEmpty) {
            _errorMessage = 'Unable to load chat messages. Tap to retry.';
          }
        });
      }
    }
  }

  Future<void> _markRead() async {
    if (widget.booking == null) return;
    try {
      await _bookingRepository.markJobChatMessagesRead(widget.booking!.id);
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
    if (text.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    _messageController.clear();

    final now = DateTime.now();
    final timeStr =
        '${now.hour > 12 ? now.hour - 12 : (now.hour == 0 ? 12 : now.hour)}:${now.minute.toString().padLeft(2, '0')} ${now.hour >= 12 ? 'PM' : 'AM'}';

    final optimisticMsg = <String, dynamic>{
      'isMe': true,
      'senderRole': 'CUSTOMER',
      'messageText': text,
      'time': timeStr,
      'createdAt': now.toIso8601String(),
    };

    setState(() {
      _messages.add(optimisticMsg);
    });
    _scrollToBottom();

    if (widget.booking != null) {
      try {
        final success = await _bookingRepository.sendJobChatMessage(widget.booking!.id, text);
        if (success) {
          await _loadMessages(silent: true);
        } else if (mounted) {
          setState(() {
            _errorMessage = 'Message failed to deliver. Please check your connection and retry.';
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _errorMessage = 'Network error while sending message. Please retry.';
          });
        }
      }
    }

    if (mounted) {
      setState(() => _isSending = false);
    }
  }

  bool _isMe(Map<String, dynamic> msg) {
    final role = (msg['senderRole'] ?? msg['senderType'] ?? '').toString().toUpperCase();
    if (role == 'CUSTOMER') return true;
    if (role == 'WORKER' || role == 'SPECIALIST') return false;
    if (msg['isMe'] == true) return true;
    if (msg['isCustomer'] == true) return true;
    return false;
  }

  String _getMessageText(Map<String, dynamic> msg) {
    return (msg['messageText'] ?? msg['text'] ?? '').toString();
  }

  String _getMessageTime(Map<String, dynamic> msg) {
    if (msg['time'] != null) return msg['time'].toString();
    final rawDate = msg['createdAt']?.toString();
    if (rawDate != null && rawDate.isNotEmpty) {
      final dt = DateTime.tryParse(rawDate);
      if (dt != null) {
        final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
        final period = dt.hour >= 12 ? 'PM' : 'AM';
        return '$hour:${dt.minute.toString().padLeft(2, '0')} $period';
      }
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);
    final workerName = widget.booking?.assignedProfessional?.name ?? 'FixKaro Specialist';

    return CustomerWebResponsiveContainer(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              if (widget.onBack != null)
                IconButton(
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_back, color: FixKaroTheme.mutedText),
                ),
              CircleAvatar(
                radius: 20,
                backgroundColor: FixKaroTheme.softFawn,
                child: const Icon(Icons.person, color: FixKaroTheme.carbonBlack, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      workerName,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: FixKaroDesignSystem.successGreen,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          widget.booking != null
                              ? 'Online • Job #${widget.booking!.id}'
                              : 'Online • Active Job Chat',
                          style: const TextStyle(fontSize: 11, color: FixKaroDesignSystem.successGreen),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Refresh Chat',
                onPressed: _isLoading ? null : () => _loadMessages(),
                icon: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: FixKaroTheme.softFawn),
                      )
                    : const Icon(Icons.refresh_rounded, color: FixKaroTheme.carbonBlack),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Chat Window Box
          Container(
            height: 480,
            decoration: BoxDecoration(
              color: FixKaroDesignSystem.cardSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: FixKaroDesignSystem.cardBorder),
            ),
            child: Column(
              children: [
                if (_errorMessage != null)
                  Container(
                    margin: const EdgeInsets.all(12),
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
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            child: Text(
                              'Retry',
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
                // Messages list
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator(color: FixKaroTheme.softFawn))
                      : _messages.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.chat_outlined, size: 40, color: FixKaroTheme.mutedText.withValues(alpha: 0.5)),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'No messages yet',
                                    style: TextStyle(fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Coordinate instructions or arrival details with $workerName.',
                                    style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12),
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.all(20),
                              itemCount: _messages.length,
                              itemBuilder: (context, index) {
                                final msg = _messages[index];
                                final isMe = _isMe(msg);
                                final text = _getMessageText(msg);
                                final timeStr = _getMessageTime(msg);

                                return Align(
                                  alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 12),
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    constraints: BoxConstraints(
                                      maxWidth: isMobile ? 260 : 420,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isMe ? FixKaroTheme.softFawn : FixKaroDesignSystem.heroSurface,
                                      borderRadius: BorderRadius.only(
                                        topLeft: const Radius.circular(16),
                                        topRight: const Radius.circular(16),
                                        bottomLeft: Radius.circular(isMe ? 16 : 4),
                                        bottomRight: Radius.circular(isMe ? 4 : 16),
                                      ),
                                      border: Border.all(
                                        color: isMe
                                            ? FixKaroTheme.softFawn.withValues(alpha: 0.4)
                                            : FixKaroDesignSystem.cardBorder,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          text,
                                          style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13, height: 1.4),
                                        ),
                                        if (timeStr.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            timeStr,
                                            style: const TextStyle(
                                              color: FixKaroTheme.mutedText,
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

                // Quick Replies Bar
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.ivoryMist.withValues(alpha: 0.5),
                    border: const Border(top: BorderSide(color: FixKaroDesignSystem.cardBorder)),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        'Please call when you arrive',
                        'I am at home',
                        'Please ring bell',
                        'What is your current ETA?',
                        'Flat / House instructions',
                      ].map((quickText) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ActionChip(
                            label: Text(quickText, style: const TextStyle(fontSize: 11, color: FixKaroTheme.carbonBlack)),
                            backgroundColor: FixKaroDesignSystem.cardSurface,
                            side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                            onPressed: () {
                              _messageController.text = quickText;
                              _sendMessage();
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),

                // Composer bar
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: const BoxDecoration(
                    color: FixKaroDesignSystem.heroSurface,
                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
                    border: Border(top: BorderSide(color: FixKaroDesignSystem.cardBorder)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _messageController,
                          style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 14),
                          decoration: InputDecoration(
                            hintText: 'Type a message to your specialist...',
                            hintStyle: TextStyle(
                              color: FixKaroTheme.mutedText.withValues(alpha: 0.6),
                              fontSize: 13,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                          onSubmitted: (_) => _sendMessage(),
                        ),
                      ),
                      IconButton(
                        onPressed: _isSending ? null : _sendMessage,
                        icon: _isSending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: FixKaroTheme.softFawn),
                              )
                            : const Icon(Icons.send_rounded, color: FixKaroTheme.softFawn),
                        splashRadius: 20,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
