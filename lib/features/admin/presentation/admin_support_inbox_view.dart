import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminSupportInboxView extends StatefulWidget {
  const AdminSupportInboxView({super.key});

  @override
  State<AdminSupportInboxView> createState() => _AdminSupportInboxViewState();
}

class _AdminSupportInboxViewState extends State<AdminSupportInboxView> {
  final AdminRepository _repository = AdminRepository.instance;
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _tickets = [];
  Map<String, dynamic>? _selectedTicket;

  String? _statusFilter;
  String? _priorityFilter;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadTickets();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadTickets() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _repository.fetchSupportTickets(
        status: _statusFilter,
        priority: _priorityFilter,
        search: _searchQuery,
      );
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _tickets = list;
        if (_selectedTicket == null && list.isNotEmpty) {
          _selectedTicket = list.first;
        } else if (_selectedTicket != null) {
          final updated = list.firstWhere((t) => t['id'] == _selectedTicket!['id'], orElse: () => list.isNotEmpty ? list.first : {});
          _selectedTicket = updated.isNotEmpty ? updated : null;
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load support & dispute inbox cases.';
        });
      }
    }
  }

  Future<void> _handleAddNote() async {
    if (_selectedTicket == null) return;
    final text = _noteController.text.trim();
    if (text.isEmpty) return;

    final id = _selectedTicket!['id'].toString();
    final ok = await _repository.addSupportTicketNote(id, content: text);
    if (mounted && ok) {
      _noteController.clear();
      _loadTickets();
    }
  }

  Future<void> _handleEscalate() async {
    if (_selectedTicket == null) return;
    final id = _selectedTicket!['id'].toString();
    final ok = await _repository.escalateSupportTicket(id);
    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ticket escalated to URGENT priority.'), backgroundColor: FixKaroDesignSystem.errorRose));
      _loadTickets();
    }
  }

  Future<void> _handleResolve() async {
    if (_selectedTicket == null) return;
    final id = _selectedTicket!['id'].toString();
    final reasonController = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Resolve Support Case'),
        content: TextField(
          controller: reasonController,
          decoration: const InputDecoration(labelText: 'Resolution Reason / Summary', border: OutlineInputBorder()),
          maxLines: 2,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Mark Resolved'),
          ),
        ],
      ),
    );

    if (ok == true && mounted) {
      final success = await _repository.resolveSupportTicket(id, resolutionReason: reasonController.text.trim());
      if (mounted && success) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ticket marked as resolved.'), backgroundColor: FixKaroDesignSystem.successGreen));
        _loadTickets();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header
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
                    const Text('Dedicated Admin Support & Dispute Console', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                    const SizedBox(height: 4),
                    Text('Manage customer & technician tickets with internal notes and SLA tracking (${_tickets.length} cases).', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                  ],
                ),
              ),
              IconButton(icon: const Icon(Icons.refresh_rounded, color: Color(0xFF9CA3AF)), onPressed: _loadTickets),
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
                    hintText: 'Search by Ticket ID, Booking ID, Customer Name...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onChanged: (val) {
                    setState(() => _searchQuery = val);
                    _loadTickets();
                  },
                ),
              ),
              const SizedBox(width: 12),
              ChoiceChip(
                label: const Text('All Status'),
                selected: _statusFilter == null,
                onSelected: (val) {
                  if (val) setState(() => _statusFilter = null);
                  _loadTickets();
                },
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Open'),
                selected: _statusFilter == 'OPEN',
                onSelected: (val) {
                  if (val) setState(() => _statusFilter = 'OPEN');
                  _loadTickets();
                },
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Escalated'),
                selected: _statusFilter == 'ESCALATED',
                onSelected: (val) {
                  if (val) setState(() => _statusFilter = 'ESCALATED');
                  _loadTickets();
                },
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Split Master-Detail Layout
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
                  ? FixKaroErrorState(message: _errorMessage!, onRetry: _loadTickets)
                  : _tickets.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(20),
                      child: FixKaroEmptyState(
                        icon: Icons.support_agent_rounded,
                        title: 'No Support Cases Found',
                        description: 'All customer and technician tickets have been resolved. The inbox is clear.',
                      ),
                    )
                  : Row(
                      children: [
                        // Left Master List
                        SizedBox(
                          width: 380,
                          child: ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: _tickets.length,
                            separatorBuilder: (ctx, idx) => const SizedBox(height: 8),
                            itemBuilder: (ctx, idx) {
                              final t = _tickets[idx];
                              final isSel = _selectedTicket?['id'] == t['id'];
                              final priority = t['priority']?.toString() ?? 'NORMAL';
                              final status = t['status']?.toString() ?? 'OPEN';

                              Color pColor = Colors.blue;
                              if (priority == 'HIGH') pColor = Colors.orange;
                              if (priority == 'URGENT') pColor = FixKaroDesignSystem.errorRose;

                              return InkWell(
                                onTap: () => setState(() => _selectedTicket = t),
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: isSel ? const Color(0xFF1F2937) : const Color(0xFF111827),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: isSel ? const Color(0xFF2563EB) : const Color(0xFF1F2937)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(t['id']?.toString() ?? '', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                                          FixKaroStatusBadge(label: priority, color: pColor),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(t['subject']?.toString() ?? '', style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 13, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                                      const SizedBox(height: 6),
                                      Text('Customer: ${t['customerName']} • Status: $status', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const VerticalDivider(width: 1, color: Color(0xFF1F2937)),

                        // Right Detail Panel
                        Expanded(
                          child: _selectedTicket == null
                              ? const SizedBox()
                              : Container(
                                  padding: const EdgeInsets.all(24),
                                  color: const Color(0xFF0B0F19),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Action Top Bar
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(_selectedTicket!['id'].toString(), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                                              Text('Linked Booking: ${_selectedTicket!['bookingId'] ?? 'N/A'}', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                            ],
                                          ),
                                          Row(
                                            children: [
                                              ElevatedButton.icon(
                                                style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
                                                icon: const Icon(Icons.warning_amber_rounded, size: 16),
                                                label: const Text('Escalate'),
                                                onPressed: _handleEscalate,
                                              ),
                                              const SizedBox(width: 10),
                                              ElevatedButton.icon(
                                                style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.white),
                                                icon: const Icon(Icons.check_circle_rounded, size: 16),
                                                label: const Text('Resolve Case'),
                                                onPressed: _handleResolve,
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 20),

                                      // Subject & Metadata
                                      Text(_selectedTicket!['subject']?.toString() ?? '', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 8),
                                      Text('Category: ${_selectedTicket!['category']} • SLA Remaining: ${_selectedTicket!['slaHoursRemaining']} hours', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                      const Divider(color: Color(0xFF1F2937), height: 24),

                                      // Internal Notes Section
                                      const Text('Internal Staff Notes (Visible ONLY to Admin)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                      const SizedBox(height: 8),
                                      Expanded(
                                        child: ListView(
                                          children: [
                                            ...((_selectedTicket!['internalNotes'] as List? ?? []).map((n) => Container(
                                                  margin: const EdgeInsets.only(bottom: 8),
                                                  padding: const EdgeInsets.all(12),
                                                  decoration: BoxDecoration(color: const Color(0xFF111827), borderRadius: BorderRadius.circular(8)),
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text('${n['author']} • ${n['timestamp']}', style: const TextStyle(color: Color(0xFF6B7280), fontSize: 11)),
                                                      const SizedBox(height: 4),
                                                      Text(n['content']?.toString() ?? '', style: const TextStyle(color: Colors.white, fontSize: 13)),
                                                    ],
                                                  ),
                                                ))),
                                          ],
                                        ),
                                      ),

                                      // Add Note Input
                                      Row(
                                        children: [
                                          Expanded(
                                            child: TextField(
                                              controller: _noteController,
                                              style: const TextStyle(color: Colors.white, fontSize: 13),
                                              decoration: const InputDecoration(
                                                hintText: 'Write internal admin note...',
                                                hintStyle: TextStyle(color: Color(0xFF6B7280)),
                                                filled: true,
                                                fillColor: Color(0xFF111827),
                                                border: OutlineInputBorder(),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          ElevatedButton(
                                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
                                            onPressed: _handleAddNote,
                                            child: const Text('Add Note'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                      ],
                    ),
        ),
      ],
    );
  }
}
