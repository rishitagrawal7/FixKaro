import 'package:flutter/material.dart';
import '../../../core/l10n/strings_admin_audit.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminAuditLogsView extends StatefulWidget {
  const AdminAuditLogsView({
    super.key,
    this.initialLogs,
  });

  final List<Map<String, dynamic>>? initialLogs;

  @override
  State<AdminAuditLogsView> createState() => _AdminAuditLogsViewState();
}

class _AdminAuditLogsViewState extends State<AdminAuditLogsView> {
  final AdminRepository _repository = AdminRepository.instance;
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _logs = [];
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    FixKaroLocalization.addStrings(adminAuditStrings);
    if (widget.initialLogs != null) {
      _logs = widget.initialLogs!;
      _isLoading = false;
    } else {
      _loadLogs();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadLogs() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _repository.fetchAuditLogs();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _logs = list;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = tr('audit.failed');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = _logs.where((l) {
      final action = (l['action']?.toString() ?? '').toLowerCase();
      final actor = (l['actorId']?.toString() ?? '').toLowerCase();
      final entity = (l['entityType']?.toString() ?? '').toLowerCase();
      final entityId = (l['entityId']?.toString() ?? '').toLowerCase();
      final reason = (l['reason']?.toString() ??
          (l['newState'] is Map ? (l['newState'] as Map)['reason']?.toString() : '') ??
          (l['oldState'] is Map ? (l['oldState'] as Map)['reason']?.toString() : '') ??
          '').toLowerCase();
      return query.isEmpty ||
          action.contains(query) ||
          actor.contains(query) ||
          entity.contains(query) ||
          entityId.contains(query) ||
          reason.contains(query);
    }).toList();

    return Column(
      children: [
        // Search Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: tr('audit.search'),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val),
                ),
              ),
              const SizedBox(width: 12),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: tr('audit.refresh'),
                onPressed: _loadLogs,
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Logs List Body
        Expanded(
          child: _isLoading
              ? const Padding(padding: EdgeInsets.all(16), child: FixKaroListSkeleton())
              : _errorMessage != null
                  ? FixKaroErrorState(
                      message: _errorMessage!,
                      onRetry: _loadLogs,
                    )
                  : filtered.isEmpty
                      ? Center(
                          child: FixKaroEmptyState(
                            title: tr('audit.empty'),
                            description: tr(query.isEmpty ? 'audit.no_entries' : 'audit.no_results'),
                            action: TextButton(
                              onPressed: query.isEmpty ? _loadLogs : () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                              child: Text(tr(query.isEmpty ? 'audit.refresh' : 'clear_search_filters')),
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                          itemCount: filtered.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final l = filtered[index];
                            final id = l['id']?.toString() ?? '';
                            final action = l['action']?.toString() ?? 'SYSTEM_EVENT';
                            final actorName = l['actorName']?.toString();
                            final actorId = l['actorId']?.toString() ?? 'System';
                            final actor = (actorName != null && actorName.isNotEmpty) ? actorName : actorId;
                            final entityType = l['entityType']?.toString() ?? 'Record';
                            final entityId = l['entityId']?.toString() ?? 'N/A';
                            final timestamp = l['createdAt']?.toString() ?? DateTime.now().toIso8601String();

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF4F4F5).withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(Icons.history_rounded, size: 22, color: Color(0xFFF4F4F5)),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          children: [
                                            Text(action.replaceAll('_', ' '),
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                            Text(
                                              timestamp.length >= 19 ? timestamp.substring(0, 19).replaceAll('T', ' ') : timestamp,
                                              style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(tr('audit.actor', {'actor': actor}), style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12)),
                                        Text(tr('audit.target', {'target': '$entityType ($entityId)'}), style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                        Text(tr('audit.id', {'id': id}), style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                                        if ((l['reason']?.toString() ?? (l['newState'] is Map ? (l['newState'] as Map)['reason']?.toString() : null) ?? (l['oldState'] is Map ? (l['oldState'] as Map)['reason']?.toString() : null)) != null) ...[
                                          const SizedBox(height: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF0F172A),
                                              borderRadius: BorderRadius.circular(4),
                                              border: Border.all(color: const Color(0xFF334155), width: 0.5),
                                            ),
                                            child: Text(
                                              'Reason: ${l['reason']?.toString() ?? (l['newState'] is Map ? (l['newState'] as Map)['reason']?.toString() : null) ?? (l['oldState'] is Map ? (l['oldState'] as Map)['reason']?.toString() : '')}',
                                              style: const TextStyle(
                                                color: Color(0xFF38BDF8),
                                                fontSize: 12,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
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
