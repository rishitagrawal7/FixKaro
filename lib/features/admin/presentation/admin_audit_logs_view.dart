import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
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
          _errorMessage = 'Failed to load system audit trails.';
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
      return query.isEmpty || action.contains(query) || actor.contains(query) || entity.contains(query) || entityId.contains(query);
    }).toList();

    return Column(
      children: [
        // Search Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          color: Colors.white,
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search audit records by action, actor, or entity...',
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
                tooltip: 'Refresh',
                onPressed: _loadLogs,
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Logs List Body
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 48),
                          const SizedBox(height: 12),
                          Text(_errorMessage!),
                          const SizedBox(height: 16),
                          ElevatedButton(onPressed: _loadLogs, child: const Text('Retry')),
                        ],
                      ),
                    )
                  : filtered.isEmpty
                      ? const Center(
                          child: FixKaroEmptyState(
                            title: 'No Audit Records',
                            description: 'No immutable platform audit entries matched your query.',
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
                            final actor = l['actorId']?.toString() ?? 'System';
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
                                      color: FixKaroTheme.carbonBlack.withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(Icons.history_rounded, size: 22, color: FixKaroTheme.carbonBlack),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                action.replaceAll('_', ' '),
                                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              timestamp.length >= 19 ? timestamp.substring(0, 19).replaceAll('T', ' ') : timestamp,
                                              style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text('Actor ID: $actor', style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12)),
                                        Text('Target: $entityType ($entityId)', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                                        Text('Audit Log ID: $id', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 11)),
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
