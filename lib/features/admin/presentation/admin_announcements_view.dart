import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminAnnouncementsView extends StatefulWidget {
  const AdminAnnouncementsView({super.key});

  @override
  State<AdminAnnouncementsView> createState() => _AdminAnnouncementsViewState();
}

class _AdminAnnouncementsViewState extends State<AdminAnnouncementsView> {
  final AdminRepository _repository = AdminRepository.instance;
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _announcements = [];

  String _searchQuery = '';
  String? _statusFilter;
  String? _audienceFilter;

  @override
  void initState() {
    super.initState();
    _loadAnnouncements();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadAnnouncements() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _repository.fetchAnnouncements(
        status: _statusFilter,
        targetAudience: _audienceFilter,
      );
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _announcements = list;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load announcements & notification broadcast history.';
        });
      }
    }
  }

  Future<void> _openCreateAnnouncementModal() async {
    final titleController = TextEditingController();
    final messageController = TextEditingController();
    String priority = 'NORMAL';
    String audience = 'ALL';
    String status = 'PUBLISHED';

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('New Platform Broadcast Announcement'),
          content: SizedBox(
            width: 500,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleController,
                  decoration: const InputDecoration(labelText: 'Announcement Title', hintText: 'e.g. Monsoon Safety Guidelines', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: messageController,
                  decoration: const InputDecoration(labelText: 'Broadcast Message', hintText: 'Enter complete notification content...', border: OutlineInputBorder()),
                  maxLines: 3,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: audience,
                        decoration: const InputDecoration(labelText: 'Target Audience', border: OutlineInputBorder()),
                        items: const [
                          DropdownMenuItem(value: 'ALL', child: Text('All Users')),
                          DropdownMenuItem(value: 'CUSTOMER', child: Text('Customers Only')),
                          DropdownMenuItem(value: 'WORKER', child: Text('Workers/Partners Only')),
                        ],
                        onChanged: (val) {
                          if (val != null) setModalState(() => audience = val);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: priority,
                        decoration: const InputDecoration(labelText: 'Priority Level', border: OutlineInputBorder()),
                        items: const [
                          DropdownMenuItem(value: 'NORMAL', child: Text('Normal Priority')),
                          DropdownMenuItem(value: 'HIGH', child: Text('High Priority')),
                        ],
                        onChanged: (val) {
                          if (val != null) setModalState(() => priority = val);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Publish Mode', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'PUBLISHED', child: Text('Publish Immediately')),
                    DropdownMenuItem(value: 'DRAFT', child: Text('Save as Draft')),
                  ],
                  onChanged: (val) {
                    if (val != null) setModalState(() => status = val);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
              onPressed: () async {
                final t = titleController.text.trim();
                final m = messageController.text.trim();
                if (t.isEmpty || m.isEmpty) return;

                final ok = await _repository.createAnnouncement(
                  title: t,
                  message: m,
                  priority: priority,
                  targetAudience: audience,
                  status: status,
                );
                if (ctx.mounted) Navigator.of(ctx).pop(ok);
              },
              child: Text(status == 'PUBLISHED' ? 'Publish Broadcast' : 'Save Draft'),
            ),
          ],
        ),
      ),
    );

    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Announcement saved and queued for delivery.'),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      _loadAnnouncements();
    }
  }

  Future<void> _handleArchive(String id, String title) async {
    final ok = await _repository.updateAnnouncementStatus(id, 'ARCHIVED');
    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"$title" archived.'), backgroundColor: FixKaroDesignSystem.errorRose),
      );
      _loadAnnouncements();
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = _announcements.where((a) {
      final title = (a['title']?.toString() ?? '').toLowerCase();
      final msg = (a['message']?.toString() ?? '').toLowerCase();
      return query.isEmpty || title.contains(query) || msg.contains(query);
    }).toList();

    return Column(
      children: [
        // Top Action Header
        Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Notification & Announcement Center', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                    const SizedBox(height: 4),
                    Text(
                      'Manage customer and technician broadcast notifications (${_announcements.length} announcements).',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
                onPressed: _openCreateAnnouncementModal,
                icon: const Icon(Icons.campaign_rounded, size: 18),
                label: const Text('Create Announcement'),
              ),
            ],
          ),
        ),

        // Filter Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: const BoxDecoration(
            color: Color(0xFF0D0E12),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search announcements by title or content...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val),
                ),
              ),
              const SizedBox(width: 12),
              ChoiceChip(
                label: const Text('All Status'),
                selected: _statusFilter == null,
                onSelected: (val) {
                  if (val) {
                    setState(() => _statusFilter = null);
                    _loadAnnouncements();
                  }
                },
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Published'),
                selected: _statusFilter == 'PUBLISHED',
                onSelected: (val) {
                  if (val) {
                    setState(() => _statusFilter = 'PUBLISHED');
                    _loadAnnouncements();
                  }
                },
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Drafts'),
                selected: _statusFilter == 'DRAFT',
                onSelected: (val) {
                  if (val) {
                    setState(() => _statusFilter = 'DRAFT');
                    _loadAnnouncements();
                  }
                },
              ),
              const SizedBox(width: 12),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                onPressed: _loadAnnouncements,
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Body List
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
                  ? FixKaroErrorState(message: _errorMessage!, onRetry: _loadAnnouncements)
                  : filtered.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(20),
                          child: FixKaroEmptyState(
                            icon: Icons.campaign_rounded,
                            title: 'No Broadcast Announcements Found',
                            description: 'Click "Create Announcement" above to send or draft broadcast notifications.',
                            action: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFD5B572),
                                foregroundColor: const Color(0xFF08080A),
                              ),
                              icon: const Icon(Icons.campaign_rounded, size: 16),
                              label: const Text('Create Announcement'),
                              onPressed: _openCreateAnnouncementModal,
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(20),
                          itemCount: filtered.length,
                          separatorBuilder: (ctx, idx) => const SizedBox(height: 12),
                          itemBuilder: (ctx, idx) {
                            final a = filtered[idx];
                            final id = a['id']?.toString() ?? '';
                            final title = a['title']?.toString() ?? 'Announcement';
                            final msg = a['message']?.toString() ?? '';
                            final priority = a['priority']?.toString() ?? 'NORMAL';
                            final audience = a['targetAudience']?.toString() ?? 'ALL';
                            final status = a['status']?.toString() ?? 'PUBLISHED';
                            final stats = a['deliveryStats'] as Map<String, dynamic>? ?? {};

                            final targetCount = stats['targetCount'] ?? 0;
                            final deliveredCount = stats['deliveredCount'] ?? 0;
                            final readCount = stats['readCount'] ?? 0;

                            Color statusColor = Colors.amber;
                            if (status == 'PUBLISHED') statusColor = FixKaroDesignSystem.successGreen;
                            if (status == 'ARCHIVED') statusColor = FixKaroTheme.mutedText;

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CircleAvatar(
                                    backgroundColor: statusColor.withValues(alpha: 0.15),
                                    child: Icon(Icons.campaign_rounded, color: statusColor),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                title,
                                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            FixKaroStatusBadge(label: audience, color: audience == 'WORKER' ? const Color(0xFF8B5CF6) : const Color(0xFF2563EB)),
                                            const SizedBox(width: 6),
                                            FixKaroStatusBadge(label: status, color: statusColor),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(msg, style: const TextStyle(fontSize: 13, color: Color(0xFFF4F4F5))),
                                        const SizedBox(height: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            'Delivery Metrics: $deliveredCount/$targetCount Delivered • $readCount Read • Priority: $priority',
                                            style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF), fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (status != 'ARCHIVED') ...[
                                    const SizedBox(width: 12),
                                    IconButton(
                                      icon: const Icon(Icons.archive_rounded, color: Color(0xFF9CA3AF), size: 20),
                                      tooltip: 'Archive Announcement',
                                      onPressed: () => _handleArchive(id, title),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }
}
