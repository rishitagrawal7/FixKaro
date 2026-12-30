import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../widgets/customer_web_responsive_container.dart';
import '../widgets/dimensional_3d_card.dart';
import '../../../../core/services/localization_service.dart';
import '../../../../core/utils/visible_poller.dart';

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
  VisiblePoller? _poller;

  List<Map<String, dynamic>> _messages = [];

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _markRead();
    if (widget.booking != null) {
      _poller = VisiblePoller(
        interval: () => const Duration(seconds: 8),
        isVisible: () => mounted && TickerMode.valuesOf(context).enabled,
        onPoll: () => _loadMessages(silent: true),
      )..start();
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

  /// Back from a page that covered this one: catch up now, not one interval later.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) _poller?.wake();
  }

  @override
  void dispose() {
    _poller?.stop();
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
            _errorMessage = tr('web.chat.unable_to_load_chat_messages');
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
            _errorMessage = tr('web.chat.message_failed_to_deliver_please');
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _errorMessage = tr('web.chat.network_error_while_sending_message');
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
    final workerName = widget.booking?.assignedProfessional?.name ?? tr('fixkaro_specialist');

    // Messages belong to a booking: without one there is nobody to send them to
    if (widget.booking == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(tr('web.chat.open_from_booking'), key: const Key('web_chat_no_booking'), textAlign: TextAlign.center),
        ),
      );
    }

    return CustomerWebResponsiveContainer(
      padding: EdgeInsets.symmetric(
        vertical: isMobile ? 16 : 28,
        horizontal: isMobile ? 12 : 20,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Top Header ──────────────────────────────────────────
              Row(
                children: [
                  if (widget.onBack != null) ...[
                    InkWell(
                      onTap: widget.onBack,
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.heroSurface,
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                          border: Border.all(color: FixKaroDesignSystem.cardBorder),
                        ),
                        child: const Icon(
                          Icons.arrow_back_rounded,
                          size: 18,
                          color: FixKaroDesignSystem.brandNavy,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.heroSurface,
                      shape: BoxShape.circle,
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: const Icon(
                      Icons.person_rounded,
                      color: FixKaroDesignSystem.brandNavy,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          workerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: FixKaroDesignSystem.brandNavy,
                            letterSpacing: -0.2,
                          ),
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
                            Expanded(
                              child: Text(
                                widget.booking != null
                                    ? tr('web.chat.booking', {'displayReference': widget.booking!.displayReference})
                                    : tr('web.chat.job_chat'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: FixKaroDesignSystem.successGreen,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: tr('web.chat.refresh_chat'),
                    onPressed: _isLoading ? null : () => _loadMessages(),
                    icon: _isLoading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: FixKaroDesignSystem.brandOrange,
                            ),
                          )
                        : const Icon(Icons.refresh_rounded, color: FixKaroDesignSystem.brandNavy),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // ── 3D Chat Window Box ──────────────────────────────────
              Dimensional3DCard(
                elevation: 3,
                backgroundColor: Colors.white,
                borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusXl),
                padding: EdgeInsets.zero,
                child: SizedBox(
                  height: 480,
                  child: Column(
                    children: [
                      // Error banner inside chat
                      if (_errorMessage != null)
                        Container(
                          margin: const EdgeInsets.all(12),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                            border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.error_outline_rounded, size: 16, color: FixKaroDesignSystem.errorRose),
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
                                    tr('web.chat.retry'),
                                    style: TextStyle(
                                      color: FixKaroDesignSystem.brandNavy,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              GestureDetector(
                                onTap: () => setState(() => _errorMessage = null),
                                child: const Icon(Icons.close_rounded, size: 14, color: FixKaroDesignSystem.errorRose),
                              ),
                            ],
                          ),
                        ),

                      // Messages List
                      Expanded(
                        child: _isLoading
                            ? const Center(
                                child: CircularProgressIndicator(
                                  color: FixKaroDesignSystem.brandOrange,
                                ),
                              )
                            : _messages.isEmpty
                                ? Center(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 24),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(16),
                                            decoration: BoxDecoration(
                                              color: FixKaroDesignSystem.heroSurface,
                                              shape: BoxShape.circle,
                                              border: Border.all(color: FixKaroDesignSystem.cardBorder),
                                            ),
                                            child: const Icon(
                                              Icons.chat_bubble_outline_rounded,
                                              size: 32,
                                              color: FixKaroDesignSystem.brandNavy,
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          Text(
                                            tr('web.chat.no_messages_yet'),
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: FixKaroDesignSystem.brandNavy,
                                              fontSize: 14,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            tr('web.chat.coordinate_instructions_or_arrival_details', {'workerName': workerName}),
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              color: FixKaroDesignSystem.mutedBrown,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                : ListView.builder(
                                    controller: _scrollController,
                                    padding: const EdgeInsets.all(16),
                                    itemCount: _messages.length,
                                    itemBuilder: (context, index) {
                                      final msg = _messages[index];
                                      final isMe = _isMe(msg);
                                      final text = _getMessageText(msg);
                                      final timeStr = _getMessageTime(msg);

                                      return Align(
                                        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                                        child: Container(
                                          margin: const EdgeInsets.only(bottom: 10),
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                          constraints: BoxConstraints(
                                            maxWidth: isMobile ? 220 : 380,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isMe
                                                ? FixKaroDesignSystem.brandNavy
                                                : FixKaroDesignSystem.heroSurface,
                                            borderRadius: BorderRadius.only(
                                              topLeft: const Radius.circular(14),
                                              topRight: const Radius.circular(14),
                                              bottomLeft: Radius.circular(isMe ? 14 : 3),
                                              bottomRight: Radius.circular(isMe ? 3 : 14),
                                            ),
                                            border: Border.all(
                                              color: isMe
                                                  ? FixKaroDesignSystem.brandNavy
                                                  : FixKaroDesignSystem.cardBorder,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: isMe
                                                    ? FixKaroDesignSystem.brandNavy.withValues(alpha: 0.16)
                                                    : Colors.black.withValues(alpha: 0.04),
                                                blurRadius: 6,
                                                offset: const Offset(0, 2),
                                              ),
                                            ],
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                text,
                                                style: TextStyle(
                                                  color: isMe ? Colors.white : FixKaroDesignSystem.brandNavy,
                                                  fontSize: 13,
                                                  height: 1.35,
                                                ),
                                              ),
                                              if (timeStr.isNotEmpty) ...[
                                                const SizedBox(height: 4),
                                                Text(
                                                  timeStr,
                                                  style: TextStyle(
                                                    color: isMe
                                                        ? Colors.white.withValues(alpha: 0.7)
                                                        : FixKaroDesignSystem.mutedBrown,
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

                      // ── Quick Replies Bar ─────────────────────────────────
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.ivoryMist.withValues(alpha: 0.7),
                          border: const Border(
                            top: BorderSide(color: FixKaroDesignSystem.cardBorder),
                          ),
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              tr('web.chat.please_message_when_you_arrive'),
                              tr('web.chat.i_am_at_home'),
                              tr('web.chat.please_ring_bell'),
                              tr('web.chat.what_is_your_current_eta'),
                              tr('web.chat.flat_house_instructions'),
                            ].map((quickText) {
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: InkWell(
                                  onTap: () {
                                    _messageController.text = quickText;
                                    _sendMessage();
                                  },
                                  borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
                                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                                      boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 1),
                                    ),
                                    child: Text(
                                      quickText,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: FixKaroDesignSystem.brandNavy,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),

                      // ── Message Composer Bar ──────────────────────────────
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.heroSurface,
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(FixKaroDesignSystem.radiusXl),
                          ),
                          border: const Border(
                            top: BorderSide(color: FixKaroDesignSystem.cardBorder),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _messageController,
                                style: const TextStyle(
                                  color: FixKaroDesignSystem.brandNavy,
                                  fontSize: 13,
                                ),
                                decoration: InputDecoration(
                                  hintText: tr('web.chat.type_a_message_to_your'),
                                  hintStyle: TextStyle(
                                    color: FixKaroTheme.mutedText.withValues(alpha: 0.6),
                                    fontSize: 13,
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                ),
                                onSubmitted: (_) => _sendMessage(),
                              ),
                            ),
                            InkWell(
                              onTap: _isSending ? null : _sendMessage,
                              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: FixKaroDesignSystem.brandOrange,
                                  borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                                  boxShadow: [
                                    BoxShadow(
                                      color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.35),
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: _isSending
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.send_rounded,
                                        color: Colors.white,
                                        size: 16,
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
