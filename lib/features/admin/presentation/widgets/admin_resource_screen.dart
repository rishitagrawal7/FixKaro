import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/widgets/fixkaro_widgets.dart';

class AdminResourceColumn {
  final String key;
  final String label;
  final int flex;
  final Widget Function(dynamic value, Map<String, dynamic> row)? customRenderer;

  const AdminResourceColumn({
    required this.key,
    required this.label,
    this.flex = 1,
    this.customRenderer,
  });
}

class AdminResourceFilter {
  final String key;
  final String label;
  final List<String> options;
  final String defaultValue;

  const AdminResourceFilter({
    required this.key,
    required this.label,
    required this.options,
    this.defaultValue = 'ALL',
  });
}

class AdminResourceScreen extends StatefulWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final List<AdminResourceColumn> columns;
  final List<AdminResourceFilter> filters;
  final Future<List<Map<String, dynamic>>> Function({
    required int page,
    required int limit,
    String? search,
    Map<String, dynamic>? filterValues,
  }) onFetchData;
  final Future<void> Function(Map<String, dynamic> body)? onCreate;
  final Future<void> Function(String id, Map<String, dynamic> body)? onUpdate;
  final Future<void> Function(String id, bool active)? onToggle;
  final Future<void> Function(String id, String reason)? onDelete;
  final Widget Function(
    BuildContext context,
    Map<String, dynamic>? initialData,
    Future<void> Function(Map<String, dynamic> data) onSave,
  )? formBuilder;

  const AdminResourceScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.columns,
    this.filters = const [],
    required this.onFetchData,
    this.onCreate,
    this.onUpdate,
    this.onToggle,
    this.onDelete,
    this.formBuilder,
  });

  @override
  State<AdminResourceScreen> createState() => _AdminResourceScreenState();
}

class _AdminResourceScreenState extends State<AdminResourceScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _records = [];
  String _searchQuery = '';
  final Map<String, dynamic> _filterValues = {};
  final int _currentPage = 1;
  final int _pageSize = 20;

  @override
  void initState() {
    super.initState();
    for (final f in widget.filters) {
      _filterValues[f.key] = f.defaultValue;
    }
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await widget.onFetchData(
        page: _currentPage,
        limit: _pageSize,
        search: _searchQuery.trim().isEmpty ? null : _searchQuery.trim(),
        filterValues: _filterValues,
      );
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _records = list;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _openCreateDialog() {
    if (widget.formBuilder != null && widget.onCreate != null) {
      showDialog(
        context: context,
        builder: (ctx) => widget.formBuilder!(ctx, null, (data) async {
          await widget.onCreate!(data);
          if (ctx.mounted) Navigator.pop(ctx);
          _loadData();
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header Toolbar with Search & Action Buttons
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Row(
            children: [
              Icon(widget.icon, color: const Color(0xFF38BDF8), size: 24),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  Text(widget.subtitle, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                ],
              ),
              const Spacer(),
              SizedBox(
                width: 280,
                child: TextField(
                  key: const Key('admin_resource_search_field'),
                  decoration: InputDecoration(
                    hintText: 'Search ${widget.title.toLowerCase()}...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onSubmitted: (v) {
                    setState(() => _searchQuery = v);
                    _loadData();
                  },
                ),
              ),
              const SizedBox(width: 12),
              if (widget.onCreate != null) ...[
                ElevatedButton.icon(
                  key: const Key('admin_resource_add_button'),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text('New ${widget.title}'),
                  onPressed: _openCreateDialog,
                ),
                const SizedBox(width: 8),
              ],
              IconButton(
                key: const Key('admin_resource_refresh_button'),
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Refresh',
                onPressed: _loadData,
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Main List / States
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
                  ? FixKaroErrorState(
                      key: const Key('admin_resource_error_state'),
                      message: _errorMessage!,
                      onRetry: _loadData,
                    )
                  : _records.isEmpty
                      ? Center(
                          child: FixKaroEmptyState(
                            key: const Key('admin_resource_empty_state'),
                            title: 'No ${widget.title} Records',
                            description: 'No entries found matching your query or filter parameters.',
                          ),
                        )
                      : ListView.separated(
                          key: const Key('admin_resource_list_view'),
                          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                          itemCount: _records.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final row = _records[index];
                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  for (final col in widget.columns)
                                    Expanded(
                                      flex: col.flex,
                                      child: col.customRenderer != null
                                          ? col.customRenderer!(row[col.key], row)
                                          : Text(
                                              row[col.key]?.toString() ?? '—',
                                              style: const TextStyle(fontSize: 13),
                                            ),
                                    ),
                                  if (widget.onToggle != null && row['id'] != null) ...[
                                    Switch(
                                      value: row['isActive'] == true || row['status'] == 'ACTIVE',
                                      onChanged: (active) async {
                                        await widget.onToggle!(row['id'].toString(), active);
                                        _loadData();
                                      },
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
