import 'dart:io';
import '../services/worker_photo_service.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/config/support_config.dart';
import '../../../core/widgets/grievance_officer_section.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../domain/worker_task_model.dart';
import '../../../core/l10n/status_labels.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/network/user_message.dart';

class WorkerSupportScreen extends StatefulWidget {
  const WorkerSupportScreen({super.key, this.repository});

  /// Tests pass their own; the app uses WorkerRepository.instance.
  final WorkerRepository? repository;

  @override
  State<WorkerSupportScreen> createState() => _WorkerSupportScreenState();
}

class _WorkerSupportScreenState extends State<WorkerSupportScreen> {
  late final WorkerRepository _repository = widget.repository ?? WorkerRepository.instance;
  bool _isLoading = false;
  bool _ticketsFailed = false;
  List<Map<String, dynamic>> _tickets = [];

  @override
  void initState() {
    super.initState();
    _loadTickets();
  }

  Future<void> _loadTickets() async {
    setState(() => _isLoading = true);
    var failed = false;
    try {
      _tickets = await _repository.fetchSupportTickets(throwOnError: true);
    } catch (_) {
      failed = true;
    }
    if (mounted) {
      setState(() {
        _isLoading = false;
        _ticketsFailed = failed;
      });
    }
  }

  void _showCreateTicketSheet({String initialCategory = 'PAYMENT'}) {
    String category = initialCategory;
    String priority = 'MEDIUM';
    final subjectController = TextEditingController();
    final descController = TextEditingController();
    String? bookingId;
    final jobs = {
      for (final job in _repository.tasksNotifier.value)
        if (job.status != WorkerTaskStatus.pending && job.status != WorkerTaskStatus.rejected)
          job.id: job.taskNumber,
    };
    final List<XFile> pickedPhotos = [];
    final List<String> uploadedPhotoUrls = [];
    bool isUploadingPhoto = false;
    bool isSubmittingTicket = false;
    String? ticketError;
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
            final XFile? chosen;
            try {
              chosen = await picker.pickImage(
                source: source,
                imageQuality: 75,
                maxWidth: 1280,
                maxHeight: 1280,
              );
            } catch (_) {
              setSheetState(() => uploadError = tr('err_photo_unreadable'));
              return;
            }
            if (chosen == null) return;
            final XFile file = chosen;

            setSheetState(() {
              isUploadingPhoto = true;
              uploadError = null;
              pickedPhotos.add(file);
            });

            try {
              final url = await _repository.api.uploadFile('support', await WorkerPhotoService.bytesForUpload(file));
              setSheetState(() {
                uploadedPhotoUrls.add(url);
                isUploadingPhoto = false;
              });
            } catch (e) {
              setSheetState(() {
                pickedPhotos.removeLast();
                isUploadingPhoto = false;
                uploadError = userMessage(e, fallbackKey: 'worker.support.photo_upload_failed_please');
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
                      title: Text(tr('worker.common.take_photo')),
                      onTap: () {
                        Navigator.pop(ctx);
                        pickAndUpload(ImageSource.camera);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.photo_library_rounded),
                      title: Text(tr('worker.common.choose_from_gallery')),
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
                    tr('worker.support.raise_support_ticket'),
                    style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: InputDecoration(labelText: tr('worker.support.issue_category')),
                    items: [
                      // The server's categories; anything else is stored as OTHER (B-06)
                      DropdownMenuItem(value: 'PAYMENT', child: Text(tr('worker.support.payment_payouts'))),
                      DropdownMenuItem(value: 'JOB_ISSUE', child: Text(tr('worker.support.job_issue'))),
                      DropdownMenuItem(value: 'ACCOUNT', child: Text(tr('worker.support.kyc_account_verification'))),
                      DropdownMenuItem(value: 'TECHNICAL', child: Text(tr('worker.support.app_issue_bug'))),
                      DropdownMenuItem(value: 'OTHER', child: Text(tr('worker.support.other'))),
                    ],
                    onChanged: (val) => setSheetState(() => category = val ?? 'PAYMENT'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: priority,
                    decoration: InputDecoration(labelText: tr('worker.support.priority')),
                    items: [
                      DropdownMenuItem(value: 'LOW', child: Text(tr('worker.support.low'))),
                      DropdownMenuItem(value: 'MEDIUM', child: Text(tr('worker.support.medium'))),
                      DropdownMenuItem(value: 'HIGH', child: Text(tr('worker.support.high_urgent'))),
                    ],
                    onChanged: (val) => setSheetState(() => priority = val ?? 'MEDIUM'),
                  ),
                  const SizedBox(height: 10),
                  if (jobs.isNotEmpty)
                    DropdownButtonFormField<String>(
                      key: const Key('related_worker_job'),
                      isExpanded: true,
                      initialValue: '',
                      decoration: InputDecoration(
                        labelText: tr('worker.support.related_job_reference_optional'),
                      ),
                      items: [
                        DropdownMenuItem(value: '', child: Text(tr('worker.support.no_related_job'))),
                        for (final job in jobs.entries)
                          DropdownMenuItem(value: job.key, child: Text(job.value)),
                      ],
                      onChanged: (value) => setSheetState(() {
                        bookingId = value == '' ? null : value;
                      }),
                    ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('worker_ticket_subject'),
                    controller: subjectController,
                    decoration: InputDecoration(
                      labelText: tr('worker.support.subject'),
                      hintText: tr('worker.support.brief_summary_of_the'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('worker_ticket_description'),
                    controller: descController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: tr('worker.support.description'),
                      hintText: tr('worker.support.detailed_explanation_of_the'),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Attachments Section
                  Text(
                    tr('worker.support.attachments_optional'),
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
                              ? tr('worker.support.max_3_photos_attached')
                              : tr('worker.support.attach_photo_pickedphotos_3', {'pickedPhotos': pickedPhotos.length}),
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
                        Text(tr('worker.common.uploading'), style: TextStyle(fontSize: 12)),
                      ],
                    ],
                  ),

                  if (ticketError != null) ...[
                    const SizedBox(height: 12),
                    Text(ticketError!, key: const Key('worker_ticket_error'),
                        style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 13)),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      key: const Key('worker_ticket_submit'),
                      onPressed: (isUploadingPhoto || isSubmittingTicket)
                          ? null
                          : () async {
                              final subj = subjectController.text.trim();
                              final rawDesc = descController.text.trim();
                              if (subj.isEmpty || rawDesc.isEmpty) {
                                setSheetState(() => ticketError = tr('form.fill_subject_and_details'));
                                return;
                              }

                              setSheetState(() {
                                isSubmittingTicket = true;
                                ticketError = null;
                              });

                              // Append photo URLs cleanly to ticket description so operations staff has direct proof
                              String finalDesc = rawDesc;
                              if (uploadedPhotoUrls.isNotEmpty) {
                                finalDesc = '$rawDesc\n\n--- Attachments ---\n${uploadedPhotoUrls.map((u) => '[Photo Attachment]: $u').join('\n')}';
                              }

                              // Close the sheet only once the ticket is saved: offline, it stays open with what was typed
                              Map<String, dynamic>? created;
                              try {
                                created = await _repository.createSupportTicket(
                                  category: category,
                                  subject: subj,
                                  description: finalDesc,
                                  bookingId: bookingId,
                                  priority: priority,
                                );
                              } catch (_) {
                                created = null;
                              }
                              if (!ctx.mounted) return;
                              if (created == null) {
                                setSheetState(() {
                                  isSubmittingTicket = false;
                                  ticketError = tr('ticket.not_sent');
                                });
                                return;
                              }
                              Navigator.of(ctx).pop();
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('ticket.sent'))));
                              _loadTickets();
                            },
                      child: isSubmittingTicket
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(tr('worker.support.submit_ticket')),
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
      (tr('worker.support.when_will_i_receive'), tr('worker.support.payouts_are_processed_within')),
      (tr('worker.support.how_do_i_settle'), tr('worker.support.use_the_upi_qr')),
      (tr('worker.support.what_if_the_customer'), tr('worker.support.wait_at_the_location')),
      (tr('worker.support.why_is_my_kyc'), tr('worker.support.check_kyc_status_under')),
    ];
    final showCall = !kReleaseMode || SupportConfig.supportPhone.isNotEmpty;
    final showWhatsapp = !kReleaseMode || SupportConfig.supportWhatsapp.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FixKaroSectionCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('worker.support.partner_helpline'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 4),
              const Text(SupportConfig.supportHours, style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
              const SizedBox(height: 12),
              // Release builds: no number published, no button that would do nothing
              Row(
                children: [
                  if (showCall)
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.call_rounded, size: 18),
                        label: Text(tr('worker.support.call_helpline')),
                        onPressed: SupportService.launchCall,
                      ),
                    ),
                  if (showCall && showWhatsapp)
                    const SizedBox(width: 10),
                  if (showWhatsapp)
                    Expanded(
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.chat_rounded, size: 18),
                        label: Text(tr('worker.support.whatsapp')),
                        onPressed: SupportService.launchWhatsapp,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(tr('worker.support.frequently_asked_questions'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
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
            Text(tr('worker.support.support_tickets'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            TextButton.icon(
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(tr('worker.support.new_ticket')),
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
        title: Text(tr('worker.support.partner_support_helpdesk')),
        actions: [
          IconButton(
            key: const Key('report_problem'),
            tooltip: tr('problem.report'),
            icon: const Icon(Icons.bug_report_outlined),
            onPressed: () => _showCreateTicketSheet(initialCategory: 'TECHNICAL'),
          ),
          IconButton(
            icon: const Icon(Icons.add_comment_rounded),
            onPressed: _showCreateTicketSheet,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadTickets,
              child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
              children: [
                _buildQuickHelpAndFaqSection(context),
                if (_tickets.isEmpty && _ticketsFailed)
                  Padding(
                    key: const Key('worker_tickets_error'),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Column(
                      children: [
                        FixKaroEmptyState(
                          title: tr('tickets.load_failed'),
                          description: tr('common.check_internet'),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          key: const Key('worker_tickets_retry'),
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(tr('retry')),
                          onPressed: _loadTickets,
                        ),
                      ],
                    ),
                  )
                else if (_tickets.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Column(
                      children: [
                        FixKaroEmptyState(
                          title: tr('worker.support.no_support_tickets'),
                          description: tr('worker.support.need_assistance_with_a'),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.add_rounded),
                          label: Text(tr('worker.support.raise_a_support_ticket')),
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
                        title: Text(t['subject'] ?? tr('worker.support.support_ticket'), style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(tr('worker.support.category_status', {'category': t['category'] ?? tr('worker.support.general'), 'status': ticketStatusLabel(status.toString())})),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                    );
                  }),
                const UnconfiguredHelpline(),
                const GrievanceOfficerSection(),
              ],
            ),
            ),
    );
  }
}

class WorkerTicketDetailScreen extends StatefulWidget {
  const WorkerTicketDetailScreen({super.key, required this.ticket, this.repository});

  final Map<String, dynamic> ticket;

  /// Tests pass their own; the app uses WorkerRepository.instance.
  final WorkerRepository? repository;

  @override
  State<WorkerTicketDetailScreen> createState() => _WorkerTicketDetailScreenState();
}

class _WorkerTicketDetailScreenState extends State<WorkerTicketDetailScreen> {
  late final WorkerRepository _repository = widget.repository ?? WorkerRepository.instance;
  final TextEditingController _msgController = TextEditingController();
  bool _isLoading = false;
  bool _isSending = false;
  bool _messagesUnavailable = false;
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
      final messages = await _repository.fetchSupportTicketMessages(ticketId);
      if (!mounted) return;
      setState(() {
        _messages = messages;
        _messagesUnavailable = false;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messagesUnavailable = true;
        _isLoading = false;
      });
    }
  }

  Future<void> _sendMessage() async {
    final text = _msgController.text.trim();
    final ticketId = widget.ticket['id']?.toString() ?? '';
    if (text.isEmpty || ticketId.isEmpty || _isSending) return;

    setState(() => _isSending = true);

    var success = false;
    try {
      success = await _repository.addSupportTicketMessage(ticketId, text);
      if (success) {
        // Cleared only once sent, so a failed message is not lost
        _msgController.clear();
        await _loadMessages();
      }
    } catch (_) {
      success = false;
    }
    if (!mounted) return;
    setState(() => _isSending = false);
    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('message.not_sent'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.ticket['status'] ?? 'OPEN';
    final isClosed = status == 'RESOLVED' || status == 'CLOSED';

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.ticket['subject'] ?? tr('worker.support.ticket_discussion')),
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
                    Text(tr('worker.support.category_value', {'category': widget.ticket['category'] ?? tr('worker.support.general')}), style: const TextStyle(fontWeight: FontWeight.w600)),
                    Chip(label: Text(ticketStatusLabel(status.toString()), style: const TextStyle(fontSize: 11))),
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
                : _messagesUnavailable
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(tr('worker.support.messages_unavailable'), textAlign: TextAlign.center),
                            TextButton(onPressed: _loadMessages, child: Text(tr('worker.common.retry'))),
                          ],
                        ),
                      )
                    : _messages.isEmpty
                    ? Center(
                        child: Text(
                          tr('worker.support.no_response_messages_yet'),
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
                                    isStaff ? tr('worker.support.fixkaro_support_staff') : tr('worker.support.you'),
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
                      decoration: InputDecoration(
                        hintText: tr('worker.support.type_response_to_support'),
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
