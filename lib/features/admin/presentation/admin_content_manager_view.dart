import 'widgets/admin_section_tabs.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../core/services/app_config_service.dart';
import '../data/admin_app_config_repository.dart';
import '../data/admin_repository.dart';

// ─────────────────────────────────────────────────────────────
// AdminContentManagerView: Comprehensive Content & App Control Plane
// ─────────────────────────────────────────────────────────────
class AdminContentManagerView extends StatefulWidget {
  final AdminAppConfigRepository? repository;
  final Map<String, dynamic>? initialDraft;

  const AdminContentManagerView({
    super.key,
    this.repository,
    this.initialDraft,
  });

  @override
  State<AdminContentManagerView> createState() => _AdminContentManagerViewState();
}

class _AdminContentManagerViewState extends State<AdminContentManagerView>
    with SingleTickerProviderStateMixin {
  AdminAppConfigRepository get _repo =>
      widget.repository ?? AdminAppConfigRepository.instance;

  String _selectedApp = 'CUSTOMER_APP';
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _record;

  // In-memory draft configuration
  Map<String, dynamic> _draft = {};
  bool _draftDirty = false;

  late TabController _tabController;
  final List<String> _tabs = [
    'Banners',
    'Home Sections',
    'Categories & Services Showcase',
    'Offers & Coupons',
    'Notifications Copy',
    'Support & Contacts',
    'FAQs',
    'Pages',
    'App Settings',
    'Advanced JSON',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    if (widget.initialDraft != null) {
      _isLoading = false;
      _draft = Map<String, dynamic>.from(widget.initialDraft!);
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final r = await _repo.fetchAppConfig(_selectedApp);
      if (!mounted) return;
      final rawDraft = r?['draftConfig'] ?? r?['publishedConfig'];
      final draft = (rawDraft is Map && rawDraft.isNotEmpty)
          ? Map<String, dynamic>.from(rawDraft)
          : Map<String, dynamic>.from(AppConfigService.defaultCustomerConfig);
      setState(() {
        _isLoading = false;
        _record = r;
        _draft = draft;
        _draftDirty = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _markDirty() => setState(() => _draftDirty = true);

  Future<void> _saveDraft({String reason = 'Updated via Admin Console form'}) async {
    try {
      await _repo.saveDraftConfig(
        appTarget: _selectedApp,
        draftConfig: _draft,
        reason: reason,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Draft saved successfully'), backgroundColor: Colors.green),
        );
        setState(() => _draftDirty = false);
      }
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _publishDialog() async {
    final reasonCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E212A),
        title: const Text('Publish Content to Live App', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'You are publishing the draft for ${_getAppLabel(_selectedApp)}.\nAll active changes will be immediately live for users.',
                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: reasonCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Release Reason / Changelog *',
                  labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                  border: OutlineInputBorder(),
                  hintText: 'e.g., Diwali campaign banners & updated support hours',
                  hintStyle: TextStyle(color: Color(0xFF64748B)),
                ),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter a release reason' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF94A3B8))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB)),
            onPressed: () {
              if (formKey.currentState?.validate() == true) {
                Navigator.pop(ctx, true);
              }
            },
            child: const Text('Publish Now', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (ok == true) {
      try {
        await _repo.publishConfig(
          appTarget: _selectedApp,
          reason: reasonCtrl.text.trim(),
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Content published successfully!'), backgroundColor: Colors.green),
          );
        }
        _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Publish failed: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  Widget _buildSafeImage(String url, {double? width, double? height, BoxFit fit = BoxFit.cover, double iconSize = 24}) {
    final clean = url.trim();
    if (clean.isEmpty || clean.contains('example.com') || clean.contains('test') || !clean.startsWith('http')) {
      return Center(child: Icon(Icons.image, color: const Color(0xFF64748B), size: iconSize));
    }
    return Image.network(
      clean,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, _, _) => Center(
        child: Icon(Icons.image, color: const Color(0xFF64748B), size: iconSize),
      ),
    );
  }

  void _showMockPreviewDialog() {
    final banners = (_draft['banners'] as List?)?.where((b) => b['active'] != false && b['softDeleted'] != true).toList() ?? [];
    final sections = (_draft['homeSections'] as List?)?.where((s) => s['visible'] != false).toList() ?? [];
    final support = _draft['support'] as Map? ?? {};

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          width: 380,
          height: 700,
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A),
            borderRadius: BorderRadius.circular(36),
            border: Border.all(color: const Color(0xFF334155), width: 3),
            boxShadow: const [
              BoxShadow(color: Colors.black87, blurRadius: 30, spreadRadius: 4),
            ],
          ),
          child: Column(
            children: [
              // Phone Notch Bar
              Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('9:41', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                    Container(width: 80, height: 18, decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(10))),
                    const Icon(Icons.wifi, color: Colors.white, size: 14),
                  ],
                ),
              ),
              // App Bar Mock
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    const CircleAvatar(radius: 14, backgroundColor: Color(0xFF2563EB), child: Icon(Icons.location_on, size: 14, color: Colors.white)),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Indore, MP', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                          Text('Vijay Nagar, Scheme 54', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10)),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              // Simulated Search Box
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.search, color: Color(0xFF94A3B8), size: 16),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Search for plumber, electrician...',
                        style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              // Scrollable simulated screen
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (banners.isNotEmpty) ...[
                      const Text('Draft Banners', style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 140,
                        child: PageView.builder(
                          itemCount: banners.length,
                          itemBuilder: (_, i) {
                            final b = banners[i];
                            return Container(
                              margin: const EdgeInsets.only(right: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E293B),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFF334155)),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  _buildSafeImage(
                                    (b['imageUrl'] ?? '').toString(),
                                    fit: BoxFit.cover,
                                    iconSize: 36,
                                  ),
                                  Container(
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [Colors.transparent, Colors.black87],
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    bottom: 10,
                                    left: 12,
                                    right: 12,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          b['title'] ?? '',
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        if ((b['subtitle'] ?? '').toString().isNotEmpty)
                                          Text(
                                            b['subtitle'],
                                            style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 10),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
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
                    const SizedBox(height: 16),
                    // Sections Preview
                    const Text('Home Sections', style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    for (final s in sections)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.view_agenda, color: Color(0xFF60A5FA), size: 16),
                            const SizedBox(width: 8),
                            Text(s['title'] ?? s['key'] ?? 'Section', style: const TextStyle(color: Colors.white, fontSize: 12)),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),
                    // Support Card Preview
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Support Contact', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                          const SizedBox(height: 4),
                          Text('Phone: ${(support['phone'] ?? '').isEmpty ? 'Not set' : support['phone']}', style: const TextStyle(color: Colors.white, fontSize: 11)),
                          Text('WhatsApp: ${(support['whatsapp'] ?? '').isEmpty ? 'Not set' : support['whatsapp']}', style: const TextStyle(color: Colors.white, fontSize: 11)),
                          Text('Email: ${support['email'] ?? 'support@fixkaro.in'}', style: const TextStyle(color: Colors.white, fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCopyToOtherAppDialog() {
    String target = _selectedApp == 'CUSTOMER_APP' ? 'CUSTOMER_WEB' : 'CUSTOMER_APP';
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF1E212A),
          title: const Text('Copy Content to Another App', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Copy draft content from ${_getAppLabel(_selectedApp)} to: ', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13)),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: target,
                dropdownColor: const Color(0xFF1E212A),
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: [
                  if (_selectedApp != 'CUSTOMER_APP') const DropdownMenuItem(value: 'CUSTOMER_APP', child: Text('Customer App')),
                  if (_selectedApp != 'CUSTOMER_WEB') const DropdownMenuItem(value: 'CUSTOMER_WEB', child: Text('Customer Web')),
                  if (_selectedApp != 'WORKER_APP') const DropdownMenuItem(value: 'WORKER_APP', child: Text('Worker App')),
                ],
                onChanged: (v) {
                  if (v != null) setDialogState(() => target = v);
                },
              ),
              const SizedBox(height: 12),
              const Text('This will overwrite the target app draft in memory. You can save or publish after copying.', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF94A3B8))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB)),
              onPressed: () async {
                Navigator.pop(ctx);
                setState(() {
                  _selectedApp = target;
                  _draftDirty = true;
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Content copied to ${_getAppLabel(target)}. Don\'t forget to Save Draft.'), backgroundColor: Colors.blue),
                );
              },
              child: const Text('Copy Content', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _resetToDefaultsDialog() async {
    final reasonCtrl = TextEditingController(text: 'Reset content to clean defaults');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E212A),
        title: const Text('Reset Content to Defaults', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'SAFETY NOTICE:\nThis will republish clean factory defaults for ALL apps (Customer App, Customer Web, Worker App).\nAll draft overrides will be cleared.',
              style: TextStyle(color: Color(0xFFF87171), fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Reason for Reset',
                labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF94A3B8))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset to Defaults', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (ok == true) {
      try {
        await _repo.resetDefaults(reason: reasonCtrl.text.trim());
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Content reset to clean defaults successfully'), backgroundColor: Colors.green),
          );
        }
        _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Reset failed: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  String _getAppLabel(String app) {
    switch (app) {
      case 'CUSTOMER_WEB':
        return 'Customer Web';
      case 'WORKER_APP':
        return 'Worker App';
      default:
        return 'Customer App';
    }
  }

  // ─────────────────────────────────────────────
  // Status Computation Helper (Live/Scheduled/Expired/Inactive)
  // ─────────────────────────────────────────────
  String _computeBannerStatus(Map banner) {
    if (banner['active'] == false || banner['softDeleted'] == true) {
      return 'Inactive';
    }
    final now = DateTime.now();
    final startStr = banner['startDate'] as String?;
    final endStr = banner['endDate'] as String?;

    if (startStr != null && startStr.isNotEmpty) {
      final s = DateTime.tryParse(startStr);
      if (s != null && s.isAfter(now)) return 'Scheduled';
    }
    if (endStr != null && endStr.isNotEmpty) {
      final e = DateTime.tryParse(endStr);
      if (e != null && e.isBefore(now)) return 'Expired';
    }
    return 'Live';
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Live':
        return const Color(0xFF10B981);
      case 'Scheduled':
        return const Color(0xFF3B82F6);
      case 'Expired':
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFF6B7280);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return FixKaroErrorState(
        message: _error!,
        onRetry: _load,
      );
    }

    final isSuperAdmin = AdminRepository.instance.adminContextNotifier.value?.isSuperAdmin == true ||
        (AdminRepository.instance.currentAdminNotifier.value?.role ?? '').toUpperCase() == 'SUPER_ADMIN';

    return Scaffold(
      backgroundColor: const Color(0xFF0F1117),
      body: Column(
        children: [
          // ─── TOP TOOLBAR & CONTROLS ────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: const BoxDecoration(
              color: Color(0xFF181B24),
              border: Border(bottom: BorderSide(color: Color(0xFF262A36))),
            ),
            child: Row(
              children: [
                // App Target Switcher
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF222634),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF33384A)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedApp,
                      dropdownColor: const Color(0xFF222634),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                      icon: const Icon(Icons.arrow_drop_down, color: Color(0xFF94A3B8)),
                      items: const [
                        DropdownMenuItem(value: 'CUSTOMER_APP', child: Text('Customer App')),
                        DropdownMenuItem(value: 'CUSTOMER_WEB', child: Text('Customer Web')),
                        DropdownMenuItem(value: 'WORKER_APP', child: Text('Worker App')),
                      ],
                      onChanged: (v) {
                        if (v != null && v != _selectedApp) {
                          setState(() => _selectedApp = v);
                          _load();
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _showCopyToOtherAppDialog,
                  icon: const Icon(Icons.copy_rounded, size: 14, color: Color(0xFF94A3B8)),
                  label: const Text('Copy to other app', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF33384A)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  ),
                ),
                const SizedBox(width: 12),
                if (_draftDirty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD97706).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFFD97706)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(radius: 3, backgroundColor: Color(0xFFF59E0B)),
                        SizedBox(width: 6),
                        Text('Unpublished Changes', style: TextStyle(color: Color(0xFFFBBF24), fontSize: 11, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                const Spacer(),
                // Super Admin Reset button
                if (isSuperAdmin)
                  TextButton.icon(
                    onPressed: _resetToDefaultsDialog,
                    icon: const Icon(Icons.restart_alt, size: 14, color: Color(0xFFF87171)),
                    label: const Text('Reset content to defaults', style: TextStyle(color: Color(0xFFF87171), fontSize: 11)),
                  ),
                const SizedBox(width: 8),
                // Version History Button
                OutlinedButton.icon(
                  onPressed: _showVersionHistoryDialog,
                  icon: const Icon(Icons.history_rounded, size: 14, color: Color(0xFF94A3B8)),
                  label: Text('v${_record?['version'] ?? 1} History', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF33384A)),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                ),
                const SizedBox(width: 8),
                // Preview App Button
                OutlinedButton.icon(
                  onPressed: _showMockPreviewDialog,
                  icon: const Icon(Icons.smartphone, size: 14, color: Color(0xFF60A5FA)),
                  label: const Text('Preview App', style: TextStyle(color: Color(0xFF60A5FA), fontSize: 12, fontWeight: FontWeight.bold)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF2563EB)),
                    backgroundColor: const Color(0xFF2563EB).withValues(alpha: 0.1),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                ),
                const SizedBox(width: 8),
                // Save Draft Button
                ElevatedButton.icon(
                  onPressed: _draftDirty ? () => _saveDraft() : null,
                  icon: const Icon(Icons.save_outlined, size: 14, color: Colors.white),
                  label: const Text('Save Draft', style: TextStyle(fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF334155),
                    disabledBackgroundColor: const Color(0xFF1E293B),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                ),
                const SizedBox(width: 8),
                // Publish Button
                ElevatedButton.icon(
                  onPressed: _publishDialog,
                  icon: const Icon(Icons.cloud_upload_rounded, size: 14, color: Colors.white),
                  label: const Text('Publish', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                ),
              ],
            ),
          ),

          // ─── TABS HEADER ───────────────────────────────────────────
          Container(
            color: const Color(0xFF141720),
            child: AdminSectionTabs(TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorColor: const Color(0xFF3B82F6),
              labelColor: const Color(0xFF60A5FA),
              unselectedLabelColor: const Color(0xFF94A3B8),
              tabs: _tabs.map((t) => Tab(text: t)).toList(),
            )),
          ),

          // ─── TAB VIEWS ─────────────────────────────────────────────
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildBannersTab(),
                _buildHomeSectionsTab(),
                _buildCategoriesServicesShowcaseTab(),
                _buildOffersCouponsTab(),
                _buildNotificationsCopyTab(),
                _buildSupportContactsTab(),
                _buildFaqsTab(),
                _buildPagesTab(),
                _buildAppSettingsTab(),
                _buildAdvancedJsonTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  // 1. BANNERS TAB
  // ═════════════════════════════════════════════════════════════════
  Widget _buildBannersTab() {
    final rawList = _draft['banners'] as List? ?? [];
    final banners = rawList.where((b) => b['softDeleted'] != true).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Banners & Hero Promotions', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text('${banners.length} promotional banners configured for ${_getAppLabel(_selectedApp)}', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                ],
              ),
              const Spacer(),
              // Bulk Actions
              if (banners.isNotEmpty) ...[
                OutlinedButton.icon(
                  onPressed: () {
                    for (final b in banners) {
                      b['active'] = true;
                    }
                    _markDirty();
                  },
                  icon: const Icon(Icons.check_circle_outline, size: 14, color: Color(0xFF10B981)),
                  label: const Text('Activate All', style: TextStyle(color: Color(0xFF10B981), fontSize: 11)),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    for (final b in banners) {
                      b['active'] = false;
                    }
                    _markDirty();
                  },
                  icon: const Icon(Icons.cancel_outlined, size: 14, color: Color(0xFFEF4444)),
                  label: const Text('Deactivate All', style: TextStyle(color: Color(0xFFEF4444), fontSize: 11)),
                ),
                const SizedBox(width: 12),
              ],
              // Add Banner Button (large, always visible)
              ElevatedButton.icon(
                onPressed: () => _showAddEditBannerDialog(),
                icon: const Icon(Icons.add, size: 16, color: Colors.white),
                label: const Text('Add Banner', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          if (banners.isEmpty)
            Center(
              child: Container(
                padding: const EdgeInsets.all(40),
                decoration: BoxDecoration(
                  color: const Color(0xFF181B24),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF262A36)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.view_carousel_outlined, color: Color(0xFF64748B), size: 48),
                    const SizedBox(height: 12),
                    const Text('No Banners Configured', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    const Text('Create promotional banners with image, title, schedule and deep link.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: () => _showAddEditBannerDialog(),
                      icon: const Icon(Icons.add, size: 16, color: Colors.white),
                      label: const Text('Add Banner', style: TextStyle(color: Colors.white)),
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB)),
                    ),
                  ],
                ),
              ),
            )
          else
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: banners.length,
              onReorder: (oldIndex, newIndex) {
                setState(() {
                  if (newIndex > oldIndex) newIndex -= 1;
                  final item = rawList.removeAt(oldIndex);
                  rawList.insert(newIndex, item);
                  for (int i = 0; i < rawList.length; i++) {
                    rawList[i]['order'] = i + 1;
                  }
                  _markDirty();
                });
              },
              itemBuilder: (context, index) {
                final b = banners[index];
                final status = _computeBannerStatus(b);
                final statusColor = _getStatusColor(status);
                final imageUrl = (b['imageUrl'] ?? '').toString();

                return Card(
                  key: ValueKey(b['id'] ?? 'banner_$index'),
                  color: const Color(0xFF181B24),
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: const BorderSide(color: Color(0xFF262A36)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Drag Handle
                        const Icon(Icons.drag_indicator, color: Color(0xFF64748B), size: 20),
                        const SizedBox(width: 12),
                        // Thumbnail Preview
                        Container(
                          width: 90,
                          height: 56,
                          decoration: BoxDecoration(
                            color: const Color(0xFF222634),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFF33384A)),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: _buildSafeImage(imageUrl, fit: BoxFit.cover, iconSize: 24),
                        ),
                        const SizedBox(width: 16),
                        // Details
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    b['title'] ?? 'Untitled Banner',
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: statusColor.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                                    ),
                                    child: Text(
                                      status,
                                      style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  if ((b['placement'] ?? '').toString().isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF334155),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        b['placement'],
                                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                b['subtitle'] ?? 'No subtitle',
                                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  const Icon(Icons.link, size: 12, color: Color(0xFF60A5FA)),
                                  const SizedBox(width: 4),
                                  Text(
                                    (b['deepLink'] ?? '').toString().isEmpty ? 'No link' : b['deepLink'],
                                    style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 11),
                                  ),
                                  const SizedBox(width: 14),
                                  const Icon(Icons.access_time, size: 12, color: Color(0xFF64748B)),
                                  const SizedBox(width: 4),
                                  Text(
                                    _formatSchedule(b),
                                    style: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
                                  ),
                                  const SizedBox(width: 14),
                                  const Icon(Icons.people_outline, size: 12, color: Color(0xFF94A3B8)),
                                  const SizedBox(width: 4),
                                  Text(
                                    b['audience'] ?? 'All Users',
                                    style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        // Active Toggle
                        Switch(
                          value: b['active'] != false,
                          onChanged: (val) {
                            setState(() {
                              b['active'] = val;
                              _markDirty();
                            });
                          },
                          activeThumbColor: const Color(0xFF10B981),
                        ),
                        // Duplicate button
                        IconButton(
                          tooltip: 'Duplicate Banner',
                          icon: const Icon(Icons.copy_rounded, color: Color(0xFF94A3B8), size: 18),
                          onPressed: () {
                            final copy = Map<String, dynamic>.from(b);
                            copy['id'] = 'banner_${DateTime.now().millisecondsSinceEpoch}';
                            copy['title'] = '${b['title'] ?? ''} (Copy)';
                            copy['order'] = rawList.length + 1;
                            setState(() {
                              rawList.add(copy);
                              _markDirty();
                            });
                          },
                        ),
                        // Edit button
                        IconButton(
                          tooltip: 'Edit Banner',
                          icon: const Icon(Icons.edit_outlined, color: Color(0xFF60A5FA), size: 18),
                          onPressed: () => _showAddEditBannerDialog(existing: b, index: index),
                        ),
                        // Delete button
                        IconButton(
                          tooltip: 'Delete Banner',
                          icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444), size: 18),
                          onPressed: () {
                            setState(() {
                              b['softDeleted'] = true;
                              _markDirty();
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  String _formatSchedule(Map b) {
    final s = b['startDate'] as String? ?? '';
    final e = b['endDate'] as String? ?? '';
    if (s.isEmpty && e.isEmpty) return 'Always active';
    if (s.isNotEmpty && e.isEmpty) return 'From $s';
    if (s.isEmpty && e.isNotEmpty) return 'Until $e';
    return '$s -> $e';
  }

  void _showAddEditBannerDialog({Map<String, dynamic>? existing, int? index}) {
    final isNew = existing == null;
    final titleCtrl = TextEditingController(text: existing?['title'] ?? '');
    final subtitleCtrl = TextEditingController(text: existing?['subtitle'] ?? '');
    final imageCtrl = TextEditingController(text: existing?['imageUrl'] ?? '');
    final ctaCtrl = TextEditingController(text: existing?['ctaText'] ?? 'Explore');
    final deepLinkCtrl = TextEditingController(text: existing?['deepLink'] ?? '/services');
    final startCtrl = TextEditingController(text: existing?['startDate'] ?? '');
    final endCtrl = TextEditingController(text: existing?['endDate'] ?? '');
    String linkType = 'services';
    String placement = existing?['placement'] ?? 'home_top';
    String audience = existing?['audience'] ?? 'all';
    bool active = existing?['active'] ?? true;
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: const Color(0xFF1E212A),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            width: 580,
            padding: const EdgeInsets.all(24),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isNew ? 'Create New Banner' : 'Edit Banner',
                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),
                    // Image URL with Live Preview & Aspect Ratio Hint
                    TextFormField(
                      controller: imageCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Image URL * (Aspect ratio 16:9 or 3:1 recommended)',
                        labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                        border: OutlineInputBorder(),
                        hintText: 'https://images.unsplash.com/... or https://cdn.fixkaro.in/...',
                        hintStyle: TextStyle(color: Color(0xFF64748B)),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    if (imageCtrl.text.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        height: 120,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F1117),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF33384A)),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _buildSafeImage(imageCtrl.text, fit: BoxFit.cover, iconSize: 32),
                      ),
                    ],
                    const SizedBox(height: 14),
                    // Title
                    TextFormField(
                      controller: titleCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Title *',
                        labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Title is required' : null,
                    ),
                    const SizedBox(height: 14),
                    // Subtitle
                    TextFormField(
                      controller: subtitleCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Subtitle',
                        labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Deep Link Picker & CTA Text
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: linkType,
                            dropdownColor: const Color(0xFF1E212A),
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(labelText: 'Link Target', labelStyle: TextStyle(color: Color(0xFF94A3B8)), border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: 'services', child: Text('Service Page')),
                              DropdownMenuItem(value: 'categories', child: Text('Category')),
                              DropdownMenuItem(value: 'coupon', child: Text('Coupon / Offer')),
                              DropdownMenuItem(value: 'custom', child: Text('Custom Deep Link')),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setDialogState(() {
                                  linkType = v;
                                  if (v == 'services') deepLinkCtrl.text = '/services/cleaning';
                                  if (v == 'categories') deepLinkCtrl.text = '/categories/plumbing';
                                  if (v == 'coupon') deepLinkCtrl.text = '/coupons/DIWALI20';
                                });
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 3,
                          child: TextFormField(
                            controller: deepLinkCtrl,
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(labelText: 'Deep Link Path', labelStyle: TextStyle(color: Color(0xFF94A3B8)), border: OutlineInputBorder()),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    // Placement & Audience
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: placement,
                            dropdownColor: const Color(0xFF1E212A),
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(labelText: 'Placement', labelStyle: TextStyle(color: Color(0xFF94A3B8)), border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: 'home_top', child: Text('Home Top (Carousel)')),
                              DropdownMenuItem(value: 'home_middle', child: Text('Home Middle Strip')),
                              DropdownMenuItem(value: 'service_page', child: Text('Service Page')),
                              DropdownMenuItem(value: 'checkout', child: Text('Checkout Screen')),
                            ],
                            onChanged: (v) => setDialogState(() => placement = v ?? 'home_top'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: audience,
                            dropdownColor: const Color(0xFF1E212A),
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(labelText: 'Target Audience', labelStyle: TextStyle(color: Color(0xFF94A3B8)), border: OutlineInputBorder()),
                            items: const [
                              DropdownMenuItem(value: 'all', child: Text('All Users')),
                              DropdownMenuItem(value: 'new_users', child: Text('New Users Only')),
                              DropdownMenuItem(value: 'returning', child: Text('Returning Users')),
                              DropdownMenuItem(value: 'indore_south', child: Text('Indore South')),
                              DropdownMenuItem(value: 'indore_central', child: Text('Indore Central')),
                            ],
                            onChanged: (v) => setDialogState(() => audience = v ?? 'all'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    // Schedule Start / End
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: startCtrl,
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(
                              labelText: 'Start Date (YYYY-MM-DD)',
                              labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                              border: OutlineInputBorder(),
                              hintText: 'e.g. 2026-11-01',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: endCtrl,
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(
                              labelText: 'End Date (YYYY-MM-DD)',
                              labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                              border: OutlineInputBorder(),
                              hintText: 'e.g. 2026-12-31',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    // CTA text & Active switch
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: ctaCtrl,
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(labelText: 'CTA Button Text', labelStyle: TextStyle(color: Color(0xFF94A3B8)), border: OutlineInputBorder()),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Row(
                          children: [
                            const Text('Active', style: TextStyle(color: Colors.white)),
                            Switch(
                              value: active,
                              onChanged: (v) => setDialogState(() => active = v),
                              activeThumbColor: const Color(0xFF10B981),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    // Actions
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancel', style: TextStyle(color: Color(0xFF94A3B8))),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB)),
                          onPressed: () {
                            if (formKey.currentState?.validate() == true) {
                              final rawList = (_draft['banners'] as List? ?? []);
                              final bannerObj = {
                                'id': existing?['id'] ?? 'banner_${DateTime.now().millisecondsSinceEpoch}',
                                'title': titleCtrl.text.trim(),
                                'subtitle': subtitleCtrl.text.trim(),
                                'imageUrl': imageCtrl.text.trim(),
                                'deepLink': deepLinkCtrl.text.trim(),
                                'ctaText': ctaCtrl.text.trim(),
                                'placement': placement,
                                'audience': audience,
                                'startDate': startCtrl.text.trim(),
                                'endDate': endCtrl.text.trim(),
                                'order': existing?['order'] ?? (rawList.length + 1),
                                'active': active,
                                'softDeleted': false,
                              };

                              setState(() {
                                if (isNew) {
                                  rawList.add(bannerObj);
                                  _draft['banners'] = rawList;
                                } else if (index != null && index < rawList.length) {
                                  rawList[index] = bannerObj;
                                }
                                _markDirty();
                              });
                              Navigator.pop(ctx);
                            }
                          },
                          child: const Text('Save', style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  // 2. HOME SECTIONS TAB
  // ═════════════════════════════════════════════════════════════════
  Widget _buildHomeSectionsTab() {
    final sections = _draft['homeSections'] as List? ?? [];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Home Screen Sections', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  SizedBox(height: 4),
                  Text('Reorder, show/hide, and adjust item limits of homepage sections', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                ],
              ),
              ElevatedButton.icon(
                onPressed: _showAddHomeSectionDialog,
                icon: const Icon(Icons.add, size: 16, color: Colors.white),
                label: const Text('Add Section', style: TextStyle(color: Colors.white)),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB)),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: sections.length,
            onReorder: (oldIdx, newIdx) {
              setState(() {
                if (newIdx > oldIdx) newIdx -= 1;
                final item = sections.removeAt(oldIdx);
                sections.insert(newIdx, item);
                for (int i = 0; i < sections.length; i++) {
                  sections[i]['order'] = i + 1;
                }
                _markDirty();
              });
            },
            itemBuilder: (ctx, i) {
              final sec = sections[i];
              return Card(
                key: ValueKey(sec['key'] ?? 'sec_$i'),
                color: const Color(0xFF181B24),
                margin: const EdgeInsets.only(bottom: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: const BorderSide(color: Color(0xFF262A36))),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(Icons.drag_handle, color: Color(0xFF64748B)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(sec['title'] ?? sec['key'] ?? 'Section', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                            Text('Key: ${sec['key']} • Max items: ${sec['limit'] ?? 6}', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                          ],
                        ),
                      ),
                      Switch(
                        value: sec['visible'] != false,
                        onChanged: (v) {
                          setState(() {
                            sec['visible'] = v;
                            _markDirty();
                          });
                        },
                        activeThumbColor: const Color(0xFF10B981),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444), size: 18),
                        onPressed: () {
                          setState(() {
                            sections.removeAt(i);
                            _markDirty();
                          });
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  void _showAddHomeSectionDialog() {
    String type = 'banners';
    final titleCtrl = TextEditingController(text: 'Promotions');
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF1E212A),
          title: const Text('Add Home Section', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: type,
                dropdownColor: const Color(0xFF1E212A),
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Section Type', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'banners', child: Text('Banners Carousel')),
                  DropdownMenuItem(value: 'categories', child: Text('Categories Grid')),
                  DropdownMenuItem(value: 'trending', child: Text('Trending Services')),
                  DropdownMenuItem(value: 'offers', child: Text('Offers & Deals Strip')),
                  DropdownMenuItem(value: 'recent_bookings', child: Text('Recent Bookings')),
                  DropdownMenuItem(value: 'referral', child: Text('Referral Banner')),
                  DropdownMenuItem(value: 'testimonials', child: Text('Customer Testimonials')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setDialogState(() {
                      type = v;
                      titleCtrl.text = v.replaceAll('_', ' ').toUpperCase();
                    });
                  }
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: titleCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Section Display Title', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF94A3B8))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB)),
              onPressed: () {
                final sections = (_draft['homeSections'] as List? ?? []);
                setState(() {
                  sections.add({
                    'key': type,
                    'title': titleCtrl.text.trim(),
                    'visible': true,
                    'order': sections.length + 1,
                    'limit': 6,
                  });
                  _draft['homeSections'] = sections;
                  _markDirty();
                });
                Navigator.pop(ctx);
              },
              child: const Text('Add', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  // 3. CATEGORIES & SERVICES SHOWCASE TAB
  // ═════════════════════════════════════════════════════════════════
  Widget _buildCategoriesServicesShowcaseTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Categories & Services Showcase', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text('Curate featured categories and top services displayed on the home page.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
          const SizedBox(height: 20),
          _buildCardContainer(
            title: 'Featured Category Badges',
            subtitle: 'Enable or disable quick category tiles on homepage',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                'Cleaning',
                'Plumbing',
                'Electrical',
                'Appliance Repair',
                'Carpentry',
                'Painting',
              ].map((cat) {
                return FilterChip(
                  label: Text(cat, style: const TextStyle(color: Colors.white, fontSize: 12)),
                  selected: true,
                  onSelected: (val) => _markDirty(),
                  backgroundColor: const Color(0xFF222634),
                  selectedColor: const Color(0xFF2563EB),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  // 4. OFFERS & COUPONS TAB
  // ═════════════════════════════════════════════════════════════════
  Widget _buildOffersCouponsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Offers & Coupons Showcase', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text('Configure promo banners and discount chips displayed across the customer journey.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
          const SizedBox(height: 20),
          _buildCardContainer(
            title: 'Active Deal Callouts',
            subtitle: 'Shown below the hero carousel on Customer App',
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.local_offer, color: Color(0xFF10B981)),
                  title: const Text('Flat 20% Off on First Booking', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  subtitle: const Text('Code: FIXKARO20 • Min booking Rs 499', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                  trailing: Switch(value: true, onChanged: (_) => _markDirty(), activeThumbColor: const Color(0xFF10B981)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  // 5. NOTIFICATIONS COPY TAB
  // ═════════════════════════════════════════════════════════════════
  Widget _buildNotificationsCopyTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Push Notification Templates', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text('Customize customer push notification titles and copy for transactional milestones.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
          const SizedBox(height: 20),
          _buildNotificationTemplateCard('Booking Confirmed', 'Your booking #{booking_id} is confirmed! Professional is preparing to arrive.', '/bookings/{booking_id}'),
          const SizedBox(height: 12),
          _buildNotificationTemplateCard('Professional On The Way', '{worker_name} is on the way to your address.', '/tracking/{booking_id}'),
          const SizedBox(height: 12),
          _buildNotificationTemplateCard('Job Completed', 'Work done! Check your invoice and rate your service experience.', '/rating/{booking_id}'),
        ],
      ),
    );
  }

  Widget _buildNotificationTemplateCard(String title, String body, String link) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF181B24),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF262A36)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
              const Icon(Icons.notifications_active_outlined, color: Color(0xFF60A5FA), size: 18),
            ],
          ),
          const SizedBox(height: 8),
          Text(body, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
          const SizedBox(height: 8),
          Text('Deep Link: $link', style: const TextStyle(color: Color(0xFF64748B), fontSize: 11)),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  // 6. SUPPORT & CONTACTS TAB
  // ═════════════════════════════════════════════════════════════════
  Widget _buildSupportContactsTab() {
    final support = Map<String, dynamic>.from(_draft['support'] as Map? ?? {});
    final phoneCtrl = TextEditingController(text: support['phone'] ?? '');
    final whatsappCtrl = TextEditingController(text: support['whatsapp'] ?? '');
    final emailCtrl = TextEditingController(text: support['email'] ?? 'support@fixkaro.in');
    final hoursCtrl = TextEditingController(text: support['hours'] ?? '8:00 AM - 10:00 PM Daily');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Customer Support & Contacts', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text('Customer-facing helpline, WhatsApp link, and support email displayed in app drawers and help center.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
          const SizedBox(height: 20),
          _buildCardContainer(
            title: 'Contact Channels',
            subtitle: 'Must be verified company channels, never personal numbers.',
            child: Column(
              children: [
                TextField(
                  controller: phoneCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Support Phone (Leave blank if unavailable, e.g. +91 731 XXXXXXX)',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.phone, color: Color(0xFF94A3B8)),
                  ),
                  onChanged: (v) {
                    support['phone'] = v.trim();
                    _draft['support'] = support;
                    _markDirty();
                  },
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: whatsappCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'WhatsApp Helpline (e.g. +91 91090 XXXXX)',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.chat, color: Color(0xFF94A3B8)),
                  ),
                  onChanged: (v) {
                    support['whatsapp'] = v.trim();
                    _draft['support'] = support;
                    _markDirty();
                  },
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: emailCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Support Email Address',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.email, color: Color(0xFF94A3B8)),
                  ),
                  onChanged: (v) {
                    support['email'] = v.trim();
                    _draft['support'] = support;
                    _markDirty();
                  },
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: hoursCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Operating Hours Notice',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.schedule, color: Color(0xFF94A3B8)),
                  ),
                  onChanged: (v) {
                    support['hours'] = v.trim();
                    _draft['support'] = support;
                    _markDirty();
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  // 7. FAQS TAB
  // ═════════════════════════════════════════════════════════════════
  Widget _buildFaqsTab() {
    final faqs = _draft['faqs'] as List? ?? [];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Frequently Asked Questions (FAQs)', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  SizedBox(height: 4),
                  Text('Manage help center questions and customer guidance.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                ],
              ),
              ElevatedButton.icon(
                onPressed: _showAddFaqDialog,
                icon: const Icon(Icons.add, size: 16, color: Colors.white),
                label: const Text('Add FAQ', style: TextStyle(color: Colors.white)),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB)),
              ),
            ],
          ),
          const SizedBox(height: 20),
          for (int i = 0; i < faqs.length; i++)
            Card(
              color: const Color(0xFF181B24),
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: const BorderSide(color: Color(0xFF262A36))),
              child: ExpansionTile(
                title: Text(faqs[i]['question'] ?? '', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                subtitle: Text('Category: ${faqs[i]['category'] ?? 'GENERAL'}', style: const TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(faqs[i]['answer'] ?? '', style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _showAddFaqDialog() {
    final qCtrl = TextEditingController();
    final aCtrl = TextEditingController();
    String cat = 'BOOKINGS';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E212A),
        title: const Text('Add FAQ', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: qCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Question', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: aCtrl, maxLines: 3, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Answer', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: cat,
              dropdownColor: const Color(0xFF1E212A),
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'BOOKINGS', child: Text('Bookings')),
                DropdownMenuItem(value: 'PAYMENTS', child: Text('Payments')),
                DropdownMenuItem(value: 'CANCELLATION', child: Text('Cancellation & Refunds')),
                DropdownMenuItem(value: 'SAFETY', child: Text('Safety & Verification')),
              ],
              onChanged: (v) => cat = v ?? 'BOOKINGS',
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Color(0xFF94A3B8)))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB)),
            onPressed: () {
              final faqs = (_draft['faqs'] as List? ?? []);
              setState(() {
                faqs.add({'question': qCtrl.text.trim(), 'answer': aCtrl.text.trim(), 'category': cat});
                _draft['faqs'] = faqs;
                _markDirty();
              });
              Navigator.pop(ctx);
            },
            child: const Text('Add', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  // 8. PAGES TAB
  // ═════════════════════════════════════════════════════════════════
  Widget _buildPagesTab() {
    final pages = Map<String, dynamic>.from(_draft['staticPages'] as Map? ?? {});

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Static Policy Pages (Markdown)', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text('Rich text & markdown content for Terms of Service, Privacy Policy, About Us, and Refunds.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
          const SizedBox(height: 20),
          for (final key in ['about', 'terms', 'privacy', 'refund'])
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF181B24),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF262A36)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(key.toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(height: 8),
                  TextFormField(
                    initialValue: pages[key] ?? '',
                    maxLines: 4,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                    onChanged: (val) {
                      pages[key] = val;
                      _draft['staticPages'] = pages;
                      _markDirty();
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  // 9. APP SETTINGS TAB
  // ═════════════════════════════════════════════════════════════════
  Widget _buildAppSettingsTab() {
    final forceUpdate = _draft['forceUpdate'] == true;
    final minVer = _draft['minAppVersion'] ?? '1.0.0';
    final maintenance = _draft['maintenanceMode'] == true;
    final maintMsg = _draft['maintenanceMessage'] ?? '';
    final toggles = Map<String, dynamic>.from(_draft['featureToggles'] as Map? ?? {});

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Platform & App Controls', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text('Critical operational controls: force updates, emergency maintenance mode, and feature switches.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
          const SizedBox(height: 20),
          _buildCardContainer(
            title: 'Force Version Update',
            subtitle: 'Blocks app usage if client version is below threshold',
            child: Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: minVer,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Minimum Required Version (SemVer)', border: OutlineInputBorder()),
                    onChanged: (v) {
                      _draft['minAppVersion'] = v.trim();
                      _markDirty();
                    },
                  ),
                ),
                const SizedBox(width: 16),
                const Text('Force Update', style: TextStyle(color: Colors.white)),
                Switch(
                  value: forceUpdate,
                  onChanged: (v) {
                    setState(() {
                      _draft['forceUpdate'] = v;
                      _markDirty();
                    });
                  },
                  activeThumbColor: Colors.amber,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _buildCardContainer(
            title: 'Maintenance Mode',
            subtitle: 'Temporarily pauses bookings across Indore',
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Activate Maintenance Lock', style: TextStyle(color: Colors.white)),
                    Switch(
                      value: maintenance,
                      onChanged: (v) {
                        setState(() {
                          _draft['maintenanceMode'] = v;
                          _markDirty();
                        });
                      },
                      activeThumbColor: Colors.red,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  initialValue: maintMsg,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Customer Maintenance Message', border: OutlineInputBorder(), hintText: 'We are performing scheduled maintenance...'),
                  onChanged: (v) {
                    _draft['maintenanceMessage'] = v.trim();
                    _markDirty();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _buildCardContainer(
            title: 'Feature Toggles',
            subtitle: 'Instant client feature gating',
            child: Wrap(
              spacing: 16,
              runSpacing: 10,
              children: [
                'expressDelivery',
                'cashOnDelivery',
                'instantRefunds',
                'proofUpload',
              ].map((key) {
                final isEnabled = toggles[key] == true;
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(key, style: const TextStyle(color: Colors.white, fontSize: 13)),
                    Switch(
                      value: isEnabled,
                      onChanged: (v) {
                        setState(() {
                          toggles[key] = v;
                          _draft['featureToggles'] = toggles;
                          _markDirty();
                        });
                      },
                      activeThumbColor: const Color(0xFF10B981),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  // 10. ADVANCED JSON TAB (Schema validation & clear error line numbers)
  // ═════════════════════════════════════════════════════════════════
  Widget _buildAdvancedJsonTab() {
    final jsonStr = const JsonEncoder.withIndent('  ').convert(_draft);
    final ctrl = TextEditingController(text: jsonStr);
    String? jsonError;

    return StatefulBuilder(
      builder: (ctx, setJsonState) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Advanced JSON Editor', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                      SizedBox(height: 4),
                      Text('Direct schema inspection and fallback JSON editor with syntax validation', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: jsonError == null
                        ? () {
                            try {
                              final decoded = json.decode(ctrl.text);
                              if (decoded is Map<String, dynamic>) {
                                setState(() {
                                  _draft = decoded;
                                  _markDirty();
                                });
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('JSON draft applied to form UI'), backgroundColor: Colors.green),
                                );
                              }
                            } catch (e) {
                              setJsonState(() => jsonError = e.toString());
                            }
                          }
                        : null,
                    icon: const Icon(Icons.check, size: 16, color: Colors.white),
                    label: const Text('Apply Changes to Forms', style: TextStyle(color: Colors.white)),
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (jsonError != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.red, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          jsonError!,
                          style: const TextStyle(color: Colors.red, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              TextField(
                controller: ctrl,
                maxLines: 28,
                style: const TextStyle(fontFamily: 'monospace', color: Color(0xFFE2E8F0), fontSize: 12),
                decoration: InputDecoration(
                  fillColor: const Color(0xFF0F1117),
                  filled: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF262A36))),
                ),
                onChanged: (val) {
                  try {
                    final d = json.decode(val);
                    if (d is Map<String, dynamic>) {
                      setJsonState(() => jsonError = null);
                      _draft = d;
                      _markDirty();
                    } else {
                      setJsonState(() => jsonError = 'Root must be a JSON object');
                    }
                  } catch (e) {
                    setJsonState(() {
                      final str = e.toString();
                      final match = RegExp(r'line (\d+)').firstMatch(str);
                      jsonError = match != null ? 'JSON error at line ${match.group(1)}: $str' : 'Invalid JSON: $str';
                    });
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  // ═════════════════════════════════════════════════════════════════
  // VERSION HISTORY DIALOG WITH ONE-CLICK ROLLBACK
  // ═════════════════════════════════════════════════════════════════
  void _showVersionHistoryDialog() {
    final histories = (_record?['histories'] as List? ?? []);

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF1E212A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          width: 650,
          constraints: const BoxConstraints(maxHeight: 600),
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Version History & Audit Log (${_getAppLabel(_selectedApp)})', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                  IconButton(icon: const Icon(Icons.close, color: Colors.white70), onPressed: () => Navigator.pop(ctx)),
                ],
              ),
              const SizedBox(height: 16),
              if (histories.isEmpty)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(40),
                    child: Text('No historical releases yet for this app.', style: TextStyle(color: Color(0xFF94A3B8))),
                  ),
                )
              else
                Expanded(
                  child: ListView.builder(
                    itemCount: histories.length,
                    itemBuilder: (ctx, i) {
                      final h = histories[i];
                      final ver = h['version'] ?? (i + 1);
                      final actor = h['actorName'] ?? 'Ops Admin';
                      final date = h['createdAt'] != null ? DateTime.tryParse(h['createdAt'])?.toLocal().toString().split('.')[0] : 'Recently';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF141720),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF262A36)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(color: const Color(0xFF2563EB), borderRadius: BorderRadius.circular(4)),
                              child: Text('v$ver', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(h['reason'] ?? 'Publish release', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 2),
                                  Text('By: $actor • $date', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                                ],
                              ),
                            ),
                            ElevatedButton.icon(
                              onPressed: () async {
                                Navigator.pop(ctx);
                                try {
                                  await _repo.rollbackConfig(
                                    appTarget: _selectedApp,
                                    targetVersion: ver,
                                    reason: 'Rollback to v$ver via Version History',
                                  );
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Successfully rolled back to v$ver'), backgroundColor: Colors.green),
                                    );
                                  }
                                  _load();
                                } catch (e) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Rollback failed: $e'), backgroundColor: Colors.red),
                                    );
                                  }
                                }
                              },
                              icon: const Icon(Icons.undo, size: 12, color: Colors.white),
                              label: const Text('Rollback', style: TextStyle(fontSize: 11)),
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF334155)),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCardContainer({required String title, required String subtitle, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF181B24),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF262A36)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
          const SizedBox(height: 2),
          Text(subtitle, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}
