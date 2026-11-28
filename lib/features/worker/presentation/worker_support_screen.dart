import 'dart:io';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/config/support_config.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerSupportScreen extends StatefulWidget {
  const WorkerSupportScreen({super.key});

  @override
  State<WorkerSupportScreen> createState() => _WorkerSupportScreenState();
}

class _WorkerSupportScreenState extends State<WorkerSupportScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = false;
  List<Map<String, dynamic>> _tickets = [];

  @override
  void initState() {
    super.initState();
    _loadTickets();
  }

  Future<void> _loadTickets() async {
    setState(() => _isLoading = true);
    try {
      _tickets = await _repository.fetchSupportTickets();
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  void _showCreateTicketSheet() {
    String category = 'JOB_PAYMENT';
    String priority = 'MEDIUM';
    final subjectController = TextEditingController();
    final descController = TextEditingController();
    final bookingIdController = TextEditingController();
    final List<XFile> pickedPhotos = [];
    final List<String> uploadedPhotoUrls = [];
    bool isUploadingPhoto = false;
    bool isSubmittingTicket = false;
    String? uploadError;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> pickAndUpload(ImageSource source) async {
            if (pickedPhotos.length >= 3) return;
            final picker = ImagePicker();
            final XFile? file = await picker.pickImage(
              source: source,
              imageQuality: 75,
              maxWidth: 1280,
            );
            if (file == null) return;

            setSheetState(() {
              isUploadingPhoto = true;
              uploadError = null;
              pickedPhotos.add(file);
            });

            try {
              final workerId = _repository.profileNotifier.value.id.isNotEmpty
                  ? _repository.profileNotifier.value.id
                  : 'worker';
              final storageRef = FirebaseStorage.instance
                  .ref()
                  .child('support-tickets')
                  .child(workerId)
                  .child('${DateTime.now().millisecondsSinceEpoch}.jpg');

              final uploadTask = storageRef.putFile(File(file.path));
              await uploadTask;
              final url = await storageRef.getDownloadURL();
              setSheetState(() {
                uploadedPhotoUrls.add(url);
                isUploadingPhoto = false;
              });
            } catch (e) {
              setSheetState(() {
                pickedPhotos.removeLast();
                isUploadingPhoto = false;
                uploadError = 'Photo upload failed. Please retry.';
              });
            }
          }

          void showSourcePicker() {
            showModalBottomSheet<void>(
              context: ctx,
              builder: (_) => SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.camera_alt_rounded),
                      title: const Text('Take Photo'),
                      onTap: () {
                        Navigator.pop(ctx);
                        pickAndUpload(ImageSource.camera);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.photo_library_rounded),
                      title: const Text('Choose from Gallery'),
                      onTap: () {
                        Navigator.pop(ctx);
                        pickAndUpload(ImageSource.gallery);
                      },
                    ),
                  ],
                ),
              ),
            );
          }

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Raise Support Ticket',
                    style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'Issue Category'),
                    items: const [
                      DropdownMenuItem(value: 'JOB_PAYMENT', child: Text('Payment & Payouts')),
                      DropdownMenuItem(value: 'DISPATCH_ASSIGNMENT', child: Text('Dispatch & Reassignment')),
                      DropdownMenuItem(value: 'CUSTOMER_DISPUTE', child: Text('Customer Behavior / Dispute')),
                      DropdownMenuItem(value: 'TECHNICAL_APP', child: Text('App Issue / Bug')),
                      DropdownMenuItem(value: 'KYC_ACCOUNT', child: Text('KYC / Account Verification')),
                    ],
                    onChanged: (val) => setSheetState(() => category = val ?? 'JOB_PAYMENT'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: priority,
                    decoration: const InputDecoration(labelText: 'Priority'),
                    items: const [
                      DropdownMenuItem(value: 'LOW', child: Text('Low')),
                      DropdownMenuItem(value: 'MEDIUM', child: Text('Medium')),
                      DropdownMenuItem(value: 'HIGH', child: Text('High (Urgent)')),
                    ],
                    onChanged: (val) => setSheetState(() => priority = val ?? 'MEDIUM'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: bookingIdController,
                    decoration: const InputDecoration(
                      labelText: 'Related Job Reference (Optional)',
                      hintText: 'e.g. TSK-1002 or Booking ID',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: subjectController,
                    decoration: const InputDecoration(
                      labelText: 'Subject',
                      hintText: 'Brief summary of the issue',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      hintText: 'Detailed explanation of the issue or concern',
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Attachments Section
                  Text(
                    'Attachments (Optional)',
                    style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),

                  if (pickedPhotos.isNotEmpty) ...[
                    SizedBox(
                      height: 80,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: pickedPhotos.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, i) => Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.file(
                                File(pickedPhotos[i].path),
                                width: 80,
                                height: 80,
                                fit: BoxFit.cover,
                              ),
                            ),
                            Positioned.fill(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: i < uploadedPhotoUrls.length
                                    ? Container(
                                        color: Colors.black26,
                                        child: const Icon(Icons.check_circle, color: Colors.white),
                                      )
                                    : Container(
                                        color: Colors.black38,
                                        child: const Center(
                                          child: SizedBox(
                                            width: 24,
                                            height: 24,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                            if (!isUploadingPhoto)
                              Positioned(
                                top: 2,
                                right: 2,
                                child: GestureDetector(
                                  onTap: () {
                                    setSheetState(() {
                                      if (i < uploadedPhotoUrls.length) {
                                        uploadedPhotoUrls.removeAt(i);
                                      }
                                      pickedPhotos.removeAt(i);
                                    });
                                  },
                                  child: Container(
                                    decoration: const BoxDecoration(
                                      color: Colors.black54,
                                      shape: BoxShape.circle,
                                    ),
                                    padding: const EdgeInsets.all(3),
                                    child: const Icon(Icons.close, color: Colors.white, size: 14),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],

                  if (uploadError != null) ...[
                    Text(
                      uploadError!,
                      style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                  ],

                  Row(
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.attach_file_rounded, size: 16),
                        label: Text(
                          pickedPhotos.length >= 3
                              ? 'Max 3 photos attached'
                              : 'Attach Photo (${pickedPhotos.length}/3)',
                        ),
                        onPressed: (isUploadingPhoto || pickedPhotos.length >= 3)
                            ? null
                            : showSourcePicker,
                      ),
                      if (isUploadingPhoto) ...[
                        const SizedBox(width: 12),
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 6),
                        const Text('Uploading...', style: TextStyle(fontSize: 12)),
                      ],
                    ],
                  ),

                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: (isUploadingPhoto || isSubmittingTicket)
                          ? null
                          : () async {
                              final subj = subjectController.text.trim();
                              final rawDesc = descController.text.trim();
                              if (subj.isEmpty || rawDesc.isEmpty) return;

                              setSheetState(() => isSubmittingTicket = true);

                              // Append photo URLs cleanly to ticket description so operations staff has direct proof
                              String finalDesc = rawDesc;
                              if (uploadedPhotoUrls.isNotEmpty) {
                                finalDesc = '$rawDesc\n\n--- Attachments ---\n${uploadedPhotoUrls.map((u) => '[Photo Attachment]: $u').join('\n')}';
                              }

                              Navigator.of(ctx).pop();
                              await _repository.createSupportTicket(
                                category: category,
                                subject: subj,
                                description: finalDesc,
                                bookingId: bookingIdController.text.trim().isNotEmpty
                                    ? bookingIdController.text.trim()
                                    : null,
                                priority: priority,
                              );
                              _loadTickets();
                            },
                      child: isSubmittingTicket
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Submit Ticket'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildQuickHelpAndFaqSection(BuildContext context) {
    final faqs = [
      ('When will I receive my payout?', 'Payouts are processed within 24–48 hours to your verified UPI or bank account.'),
      ('How do I settle Cash-in-Hand?', 'Use the UPI QR or bank transfer instructions in Earnings > Cash-in-Hand.'),
      ('What if the customer is not reachable?', 'Wait at the location, log call attempts, and submit a Customer No-Show report.'),
      ('Why is my KYC pending or rejected?', 'Check KYC Status under Profile to see the exact rejection reason and re-upload.'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FixKaroSectionCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Partner Helpline', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 4),
              const Text(SupportConfig.supportHours, style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.call_rounded, size: 18),
                      label: const Text('Call Helpline'),
                      onPressed: SupportService.launchCall,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.chat_rounded, size: 18),
                      label: const Text('WhatsApp'),
                      onPressed: SupportService.launchWhatsapp,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text('Frequently Asked Questions', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ...faqs.map((faq) => Card(
          margin: const EdgeInsets.only(bottom: 6),
          child: ExpansionTile(
            title: Text(faq.$1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(faq.$2, style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                ),
              ),
            ],
          ),
        )),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Support Tickets', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            TextButton.icon(
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('New Ticket'),
              onPressed: _showCreateTicketSheet,
            ),
          ],
        ),
        const SizedBox(height: 6),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Partner Support & Helpdesk'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_comment_rounded),
            onPressed: _showCreateTicketSheet,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
              children: [
                _buildQuickHelpAndFaqSection(context),
                if (_tickets.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Column(
                      children: [
                        const FixKaroEmptyState(
                          title: 'No support tickets',
                          description: 'Need assistance with a job, customer dispute, or payout? Raise a ticket and our operations team will help.',
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Raise a Support Ticket'),
                          onPressed: _showCreateTicketSheet,
                        ),
                      ],
                    ),
                  )
                else
                  ..._tickets.map((t) {
                    final status = t['status'] ?? 'OPEN';
                    final isClosed = status == 'RESOLVED' || status == 'CLOSED';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => WorkerTicketDetailScreen(ticket: t),
                            ),
                          ).then((_) => _loadTickets());
                        },
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isClosed
                                ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.15)
                                : FixKaroTheme.softFawn.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            isClosed ? Icons.check_circle_outline_rounded : Icons.support_agent_rounded,
                            color: isClosed ? FixKaroDesignSystem.successGreen : FixKaroTheme.softFawn,
                            size: 20,
                          ),
                        ),
                        title: Text(t['subject'] ?? 'Support Ticket', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${t['category'] ?? 'General'} • Status: $status'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}

class WorkerTicketDetailScreen extends StatefulWidget {
  const WorkerTicketDetailScreen({super.key, required this.ticket});

  final Map<String, dynamic> ticket;

  @override
  State<WorkerTicketDetailScreen> createState() => _WorkerTicketDetailScreenState();
}

class _WorkerTicketDetailScreenState extends State<WorkerTicketDetailScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  final TextEditingController _msgController = TextEditingController();
  bool _isLoading = false;
  bool _isSending = false;
  List<Map<String, dynamic>> _messages = [];

  @override
  void initState() {
    super.initState();
    _loadMessages();
  }

  @override
  void dispose() {
    _msgController.dispose();
    super.dispose();
  }

  Future<void> _loadMessages() async {
    setState(() => _isLoading = true);
    final ticketId = widget.ticket['id']?.toString() ?? '';
    try {
      _messages = await _repository.fetchSupportTicketMessages(ticketId);
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _sendMessage() async {
    final text = _msgController.text.trim();
    final ticketId = widget.ticket['id']?.toString() ?? '';
    if (text.isEmpty || ticketId.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    _msgController.clear();

    try {
      final success = await _repository.addSupportTicketMessage(ticketId, text);
      if (success) {
        await _loadMessages();
      }
    } catch (_) {}
    if (mounted) setState(() => _isSending = false);
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.ticket['status'] ?? 'OPEN';
    final isClosed = status == 'RESOLVED' || status == 'CLOSED';

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.ticket['subject'] ?? 'Ticket Discussion'),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: FixKaroDesignSystem.cardSurface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Category: ${widget.ticket['category'] ?? 'General'}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    Chip(label: Text(status, style: const TextStyle(fontSize: 11))),
                  ],
                ),
                if (widget.ticket['description'] != null) ...[
                  const SizedBox(height: 6),
                  Text(widget.ticket['description'].toString(), style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13)),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? const Center(
                        child: Text(
                          'No response messages yet.\nSupport team will review your inquiry.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: FixKaroTheme.mutedText),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                        itemCount: _messages.length,
                        itemBuilder: (ctx, i) {
                          final m = _messages[i];
                          final isStaff = m['senderRole'] == 'STAFF' || m['senderRole'] == 'ADMIN';
                          return Align(
                            alignment: isStaff ? Alignment.centerLeft : Alignment.centerRight,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                              decoration: BoxDecoration(
                                color: isStaff ? FixKaroTheme.softFawn.withValues(alpha: 0.15) : FixKaroDesignSystem.cardSurface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: FixKaroDesignSystem.cardBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isStaff ? 'FixKaro Support Staff' : 'You',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                      color: isStaff ? FixKaroTheme.softFawn : FixKaroTheme.mutedText,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(m['messageText'] ?? m['content'] ?? '', style: const TextStyle(fontSize: 13)),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
          if (!isClosed)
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
                      controller: _msgController,
                      decoration: const InputDecoration(
                        hintText: 'Type response to support...',
                        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
    );
  }
}
