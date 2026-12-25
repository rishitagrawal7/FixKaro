import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminWorkerRecruitmentView extends StatefulWidget {
  const AdminWorkerRecruitmentView({super.key});

  @override
  State<AdminWorkerRecruitmentView> createState() => _AdminWorkerRecruitmentViewState();
}

class _AdminWorkerRecruitmentViewState extends State<AdminWorkerRecruitmentView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _candidates = [];

  @override
  void initState() {
    super.initState();
    _loadCandidates();
  }

  Future<void> _loadCandidates() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchRecruitmentCandidates();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _candidates = res;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load recruitment candidates.';
        });
      }
    }
  }

  Future<void> _advanceStage(String id, String stage) async {
    final success = await _repository.updateCandidateStage(id, stage: stage);
    if (success) _loadCandidates();
  }

  Future<void> _convertToWorker(String id) async {
    final success = await _repository.convertCandidateToWorker(id);
    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Candidate onboarded as active Worker.')),
      );
      _loadCandidates();
    }
  }

  Future<void> _openAddCandidateModal() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final skillCtrl = TextEditingController(text: 'AC Servicing & Repair');
    final expCtrl = TextEditingController(text: '3');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Recruitment Candidate'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: skillCtrl, decoration: const InputDecoration(labelText: 'Primary Skill', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: expCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Experience (Years)', border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
            onPressed: () async {
              if (nameCtrl.text.isEmpty || phoneCtrl.text.isEmpty) return;
              if (!adminNumbersOk(context, decimal: {'Experience': expCtrl})) return;
              final ok = await _repository.createRecruitmentCandidate(
                fullName: nameCtrl.text.trim(),
                phone: phoneCtrl.text.trim(),
                primarySkill: skillCtrl.text.trim(),
                experienceYears: num.parse(expCtrl.text.trim()),
              );
              if (ctx.mounted && ok) {
                Navigator.of(ctx).pop();
                _loadCandidates();
              }
            },
            child: const Text('Add Candidate'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 48),
            const SizedBox(height: 12),
            Text(_errorMessage!),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadCandidates, child: const Text('Retry')),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Worker Recruitment & Onboarding Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Technician candidate funnel, interview scoring, stage progression & worker conversion', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              icon: const Icon(Icons.person_add_rounded, size: 18),
              label: const Text('Add Candidate'),
              onPressed: _openAddCandidateModal,
            ),
          ],
        ),
        const SizedBox(height: 24),

        _candidates.isEmpty
            ? const FixKaroEmptyState(title: 'No Candidates', description: 'No technician recruitment candidates.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _candidates.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 12),
                itemBuilder: (ctx, idx) {
                  final cand = _candidates[idx];
                  final name = cand['fullName']?.toString() ?? '';
                  final phone = cand['phone']?.toString() ?? '';
                  final skill = cand['primarySkill']?.toString() ?? '';
                  final exp = cand['experienceYears'] ?? 0;
                  final stage = cand['stage']?.toString() ?? 'APPLIED';

                  Color stageColor = Colors.amber;
                  if (stage == 'APPROVED' || stage == 'ONBOARDED') stageColor = FixKaroDesignSystem.successGreen;
                  if (stage == 'REJECTED') stageColor = FixKaroDesignSystem.errorRose;

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.badge_rounded, color: Color(0xFF60A5FA), size: 24),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                  const SizedBox(width: 8),
                                  FixKaroStatusBadge(label: stage, color: stageColor),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text('Skill: $skill • Exp: ${exp}y • Phone: $phone', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                            ],
                          ),
                        ),
                        if (stage != 'ONBOARDED' && stage != 'REJECTED') ...[
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E293B), foregroundColor: Colors.white),
                            onPressed: () => _advanceStage(cand['id']?.toString() ?? '', 'APPROVED'),
                            child: const Text('Approve Candidate'),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.black),
                            onPressed: () => _convertToWorker(cand['id']?.toString() ?? ''),
                            child: const Text('Convert to Worker'),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }
}
