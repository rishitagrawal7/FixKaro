import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminTrustVerificationView extends StatefulWidget {
  const AdminTrustVerificationView({super.key});

  @override
  State<AdminTrustVerificationView> createState() => _AdminTrustVerificationViewState();
}

class _AdminTrustVerificationViewState extends State<AdminTrustVerificationView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic>? _dashboard;
  List<Map<String, dynamic>> _trustProfiles = [];
  String _searchQuery = '';
  String _selectedEntityType = 'ALL';
  String _selectedVerificationStatus = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadAllData();
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    final dash = await _repository.fetchTrustDashboard();
    final profiles = await _repository.fetchTrustProfiles(
      search: _searchQuery.isEmpty ? null : _searchQuery,
      entityType: _selectedEntityType == 'ALL' ? null : _selectedEntityType,
      verificationStatus: _selectedVerificationStatus == 'ALL' ? null : _selectedVerificationStatus,
    );

    if (mounted) {
      setState(() {
        _isLoading = false;
        _dashboard = dash;
        _trustProfiles = profiles;
      });
    }
  }

  void _showUpdateStatusDialog(Map<String, dynamic> profile) {
    String newStatus = profile['verificationStatus']?.toString() ?? 'VERIFIED';
    final notesCtrl = TextEditingController(text: profile['verificationNotes']?.toString() ?? '');

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: const Text('Update Verification & Trust Profile', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 450,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Entity: ${profile['entityName']} (${profile['entityType']})', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    const SizedBox(height: 12),
                    const Text('Verification Status:', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: ['VERIFIED', 'PENDING_REVIEW', 'EXPIRED', 'REJECTED'].map((st) {
                        final isSel = newStatus == st;
                        return ChoiceChip(
                          label: Text(st, style: TextStyle(color: isSel ? Colors.black : Colors.white, fontSize: 11)),
                          selected: isSel,
                          onSelected: (val) => setDlgState(() => newStatus = st),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 3,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Compliance / Reviewer Notes',
                        labelStyle: TextStyle(color: FixKaroTheme.mutedText),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel', style: TextStyle(color: FixKaroTheme.mutedText)),
                ),
                ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _repository.updatePlatformTrustProfile(
                      profile['id'],
                      verificationStatus: newStatus,
                      notes: notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
                    );
                    _loadAllData();
                  },
                  child: const Text('Save Verification Status'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Scaffold(backgroundColor: Color(0xFF0F172A), body: Center(child: CircularProgressIndicator()));

    final wVerified = _dashboard?['workersTrust']?['verified'] ?? 395;
    final pVerified = _dashboard?['partnersTrust']?['verified'] ?? 42;
    final vVerified = _dashboard?['vendorsTrust']?['verified'] ?? 18;
    final bVerified = _dashboard?['businessAccountsTrust']?['verified'] ?? 30;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Platform Trust & Verification Center', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                    Text('Unified trust profiles for technicians, partners, vendors, and business accounts.', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: _loadAllData,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Refresh Dashboard'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Trust KPIs Across Entity Categories
            Row(
              children: [
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('$wVerified', style: const TextStyle(color: Color(0xFF10B981), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('Technicians Verified', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('$pVerified', style: const TextStyle(color: Color(0xFF3B82F6), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('Partners Verified', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('$vVerified', style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('Vendors Verified', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('$bVerified', style: const TextStyle(color: Color(0xFF8B5CF6), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('B2B Accounts Verified', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Filters
            Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (val) {
                      _searchQuery = val;
                      _loadAllData();
                    },
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Search entity name or ID...',
                      hintStyle: const TextStyle(color: FixKaroTheme.mutedText),
                      prefixIcon: const Icon(Icons.search, color: FixKaroTheme.mutedText),
                      filled: true,
                      fillColor: const Color(0xFF1E293B),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                DropdownButton<String>(
                  value: _selectedEntityType,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white),
                  items: ['ALL', 'WORKER', 'SERVICE_PARTNER', 'VENDOR', 'BUSINESS_ACCOUNT'].map((e) => DropdownMenuItem(value: e, child: Text('Entity: $e'))).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedEntityType = val);
                      _loadAllData();
                    }
                  },
                ),
                const SizedBox(width: 12),
                DropdownButton<String>(
                  value: _selectedVerificationStatus,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white),
                  items: ['ALL', 'VERIFIED', 'PENDING_REVIEW', 'EXPIRED', 'REJECTED'].map((e) => DropdownMenuItem(value: e, child: Text('Status: $e'))).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedVerificationStatus = val);
                      _loadAllData();
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView.separated(
                itemCount: _trustProfiles.length,
                separatorBuilder: (c, i) => const SizedBox(height: 12),
                itemBuilder: (c, i) {
                  final profile = _trustProfiles[i];
                  final name = profile['entityName']?.toString() ?? 'Entity';
                  final type = profile['entityType']?.toString() ?? 'WORKER';
                  final score = profile['overallTrustScore'] ?? 85;
                  final status = profile['verificationStatus']?.toString() ?? 'VERIFIED';
                  final notes = profile['verificationNotes']?.toString() ?? 'No compliance notes';

                  return FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: const Color(0xFF1E293B),
                          child: Text('$score', style: TextStyle(color: score >= 90 ? const Color(0xFF10B981) : const Color(0xFFF59E0B), fontWeight: FontWeight.bold, fontSize: 13)),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(color: const Color(0xFF3B82F6).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
                                    child: Text(type, style: const TextStyle(color: Color(0xFF3B82F6), fontSize: 10, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text('Trust Score: $score / 100 • Compliance Notes: $notes', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: (status == 'VERIFIED' ? Colors.green : Colors.amber).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(status, style: TextStyle(color: status == 'VERIFIED' ? const Color(0xFF10B981) : const Color(0xFFF59E0B), fontWeight: FontWeight.bold, fontSize: 11)),
                        ),
                        const SizedBox(width: 12),
                        IconButton(
                          icon: const Icon(Icons.edit_note_rounded, color: Color(0xFF3B82F6), size: 22),
                          onPressed: () => _showUpdateStatusDialog(profile),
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
    );
  }
}
