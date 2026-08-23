import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../domain/booking_model.dart';

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.text,
    required this.isCustomer,
    required this.timestamp,
  });

  final String id;
  final String text;
  final bool isCustomer;
  final DateTime timestamp;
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
  final TextEditingController _textController = TextEditingController();
  final List<ChatMessage> _messages = [];

  @override
  void initState() {
    super.initState();
    _initDefaultMessages();
  }

  void _initDefaultMessages() {
    final proName = widget.booking.assignedProfessional?.name ?? 'Technician';
    _messages.addAll([
      ChatMessage(
        id: '1',
        text: 'Hello! I am $proName, your assigned FixKaro specialist.',
        isCustomer: false,
        timestamp: DateTime.now().subtract(const Duration(minutes: 10)),
      ),
      ChatMessage(
        id: '2',
        text: 'I have reviewed your address and instructions. On my way shortly!',
        isCustomer: false,
        timestamp: DateTime.now().subtract(const Duration(minutes: 8)),
      ),
    ]);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _textController.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _messages.add(
        ChatMessage(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          text: text,
          isCustomer: true,
          timestamp: DateTime.now(),
        ),
      );
      _textController.clear();
    });

    // Auto reply simulation for demo
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() {
        _messages.add(
          ChatMessage(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            text: 'Got it! I will arrive at your doorstep as scheduled.',
            isCustomer: false,
            timestamp: DateTime.now(),
          ),
        );
      });
    });
  }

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
                pro?.name.substring(0, 1) ?? 'P',
                style: const TextStyle(color: FixKaroTheme.carbonBlack),
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pro?.name ?? 'Professional',
                  style: const TextStyle(fontSize: 16),
                ),
                Text(
                  'ETA: ${pro?.etaMinutes ?? 15} mins • Active Job',
                  style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                ),
              ],
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final msg = _messages[index];
                  return Align(
                    alignment: msg.isCustomer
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
                        color: msg.isCustomer
                            ? FixKaroTheme.carbonBlack
                            : FixKaroDesignSystem.cardSurface,
                        borderRadius: BorderRadius.circular(
                          FixKaroDesignSystem.radiusMd,
                        ),
                        border: msg.isCustomer
                            ? null
                            : Border.all(color: FixKaroDesignSystem.cardBorder),
                      ),
                      child: Text(
                        msg.text,
                        style: TextStyle(
                          color: msg.isCustomer ? Colors.white : FixKaroTheme.carbonBlack,
                        ),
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
                      decoration: const InputDecoration(
                        hintText: 'Type your message to technician...',
                        border: InputBorder.none,
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.send_rounded, color: FixKaroTheme.softFawn),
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
