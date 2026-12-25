import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminReferralGrowthView extends StatefulWidget {
  const AdminReferralGrowthView({super.key});

  @override
  State<AdminReferralGrowthView> createState() => _AdminReferralGrowthViewState();
}

class _AdminReferralGrowthViewState extends State<AdminReferralGrowthView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic>? _config;
  Map<String, dynamic>? _analytics;
  List<Map<String, dynamic>> _referrals = [];
  String _searchQuery = '';
  String _selectedStatus = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadAllData();
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    final cfg = await _repository.fetchReferralConfig();
    final analytics = await _repository.fetchReferralAnalytics();
    final referrals = await _repository.fetchReferralsList(
      search: _searchQuery.isEmpty ? null : _searchQuery,
      status: _selectedStatus == 'ALL' ? null : _selectedStatus,
    );

    if (mounted) {
      setState(() {
        _isLoading = false;
        _config = cfg;
        _analytics = analytics;
        _referrals = referrals;
      });
    }
  }

  void _showConfigDialog() {
    final referrerRewardCtrl = TextEditingController(text: rupeesText((_config?['referrerRewardPaise'] ?? 25000) as num));
    final inviteeRewardCtrl = TextEditingController(text: rupeesText((_config?['refereeRewardPaise'] ?? 15000) as num));
    final minQualifyingCtrl = TextEditingController(text: rupeesText((_config?['minQualifyingAmountPaise'] ?? 50000) as num));
    final maxReferralsCtrl = TextEditingController(text: (_config?['maxReferralsPerUser'] ?? 10).toString());
    bool fraudCheck = _config?['abuseFraudCheckEnabled'] == true;
    bool isActive = _config?['isActive'] == true;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: const Text('Customer Referral Program Controls', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 450,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: referrerRewardCtrl,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Referrer Reward (₹)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: inviteeRewardCtrl,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Invitee Reward (₹)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: minQualifyingCtrl,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Min Qualifying Booking (₹)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: maxReferralsCtrl,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Max Referrals Allowed / User', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      title: const Text('Server-Authoritative Fraud Checks', style: TextStyle(color: Colors.white, fontSize: 13)),
                      value: fraudCheck,
                      onChanged: (val) => setDlgState(() => fraudCheck = val),
                    ),
                    SwitchListTile(
                      title: const Text('Referral Program Active', style: TextStyle(color: Colors.white, fontSize: 13)),
                      value: isActive,
                      onChanged: (val) => setDlgState(() => isActive = val),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel', style: TextStyle(color: Color(0xFF9CA3AF))),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (!adminNumbersOk(context, whole: {'Max referrals': maxReferralsCtrl}, decimal: {'Referrer reward': referrerRewardCtrl, 'Invitee reward': inviteeRewardCtrl, 'Minimum qualifying amount': minQualifyingCtrl})) return;
                    Navigator.pop(ctx);
                    final messenger = ScaffoldMessenger.of(this.context);
                    final saved = await _repository.updateReferralConfig({
                      'referrerRewardPaise': (double.parse(referrerRewardCtrl.text.trim()) * 100).round(),
                      'refereeRewardPaise': (double.parse(inviteeRewardCtrl.text.trim()) * 100).round(),
                      'minQualifyingAmountPaise': (double.parse(minQualifyingCtrl.text.trim()) * 100).round(),
                      'maxReferralsPerUser': int.parse(maxReferralsCtrl.text.trim()),
                      'abuseFraudCheckEnabled': fraudCheck,
                      'isActive': isActive,
                    });
                    if (!saved) {
                      messenger.showSnackBar(const SnackBar(content: Text('Referral settings were not saved. Please try again.')));
                    }
                    if (mounted) _loadAllData();
                  },
                  child: const Text('Save Program Settings'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showFlagAbuseDialog(Map<String, dynamic> record) {
    final reasonCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Flag Referral Abuse / Fraud', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Inviter: ${record['inviterName']} • Code: ${record['referralCode']}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                maxLines: 3,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Abuse Reason / Fraud Signal Details',
                  labelStyle: TextStyle(color: Color(0xFF9CA3AF)),
                  hintText: 'e.g. Self-referral, fake phone number, duplicate device ID',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF9CA3AF))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
              onPressed: () async {
                if (reasonCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                await _repository.flagReferralAbuse(record['id'], reasonCtrl.text.trim());
                _loadAllData();
              },
              child: const Text('Flag & Block Reward'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Scaffold(backgroundColor: Color(0xFF0F172A), body: Center(child: CircularProgressIndicator()));

    final totalInvites = _analytics?['totalInvitesSent'] ?? _referrals.length;
    final conversions = _analytics?['totalConversions'] ?? 0;
    final convRate = _analytics?['conversionRatePct'] ?? 0.0;
    final suspiciousCount = _analytics?['suspiciousReferralsCount'] ?? 0;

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
                    Text('Customer Referral & Growth Engine', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                    Text('Server-authoritative reward qualification, fraud detection & conversion telemetry.', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                  ],
                ),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _showConfigDialog,
                      icon: const Icon(Icons.settings_rounded, size: 16, color: Color(0xFF3B82F6)),
                      label: const Text('Program Controls', style: TextStyle(color: Color(0xFF3B82F6))),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      onPressed: _loadAllData,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Refresh'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Conversion & Growth Metrics
            Row(
              children: [
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('$totalInvites', style: const TextStyle(color: Color(0xFF3B82F6), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('Total Invites Sent', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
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
                        Text('$conversions', style: const TextStyle(color: Color(0xFF10B981), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('Successful Conversions', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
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
                        Text('$convRate%', style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('Conversion Rate', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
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
                        Text('$suspiciousCount', style: TextStyle(color: suspiciousCount > 0 ? const Color(0xFFEF4444) : const Color(0xFF10B981), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('Flagged Fraud / Abuse', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Search & Filters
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
                      hintText: 'Search inviter, invitee or referral code...',
                      hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
                      prefixIcon: const Icon(Icons.search, color: Color(0xFF9CA3AF)),
                      filled: true,
                      fillColor: const Color(0xFF1E293B),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                DropdownButton<String>(
                  value: _selectedStatus,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white),
                  items: ['ALL', 'PENDING', 'QUALIFIED', 'REWARDED', 'FLAGGED_ABUSE'].map((e) => DropdownMenuItem(value: e, child: Text('Status: $e'))).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedStatus = val);
                      _loadAllData();
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView.separated(
                itemCount: _referrals.length,
                separatorBuilder: (c, i) => const SizedBox(height: 12),
                itemBuilder: (c, i) {
                  final ref = _referrals[i];
                  final inviter = ref['inviterName']?.toString() ?? 'Inviter';
                  final invitee = ref['inviteeName']?.toString() ?? 'Invitee';
                  final code = ref['referralCode']?.toString() ?? 'CODE';
                  final status = ref['status']?.toString() ?? 'PENDING';
                  final rewardStatus = ref['rewardStatus']?.toString() ?? 'UNCLAIMED';
                  final rewardRs = (((ref['rewardPaise'] ?? 25000) as num) / 100).toStringAsFixed(0);
                  final fraudReason = ref['fraudFlagReason']?.toString();

                  return FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: status == 'FLAGGED_ABUSE' ? const Color(0xFFEF4444) : const Color(0xFF3B82F6),
                          child: Icon(status == 'FLAGGED_ABUSE' ? Icons.warning_amber_rounded : Icons.card_giftcard_rounded, color: Colors.white, size: 20),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text('$inviter  ➔  $invitee', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(4)),
                                    child: Text('Code: $code', style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 11, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text('Reward Entitlement: ₹$rewardRs • Status: $rewardStatus', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                              if (fraudReason != null) ...[
                                const SizedBox(height: 4),
                                Text('Fraud Signal: $fraudReason', style: const TextStyle(color: Color(0xFFEF4444), fontSize: 11, fontWeight: FontWeight.bold)),
                              ],
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: (status == 'QUALIFIED' || status == 'REWARDED' ? Colors.green : status == 'FLAGGED_ABUSE' ? Colors.red : Colors.amber).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            status,
                            style: TextStyle(
                              color: status == 'QUALIFIED' || status == 'REWARDED' ? const Color(0xFF10B981) : status == 'FLAGGED_ABUSE' ? const Color(0xFFEF4444) : const Color(0xFFF59E0B),
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        if (status != 'FLAGGED_ABUSE') ...[
                          const SizedBox(width: 12),
                          IconButton(
                            icon: const Icon(Icons.shield_outlined, color: Color(0xFFEF4444), size: 20),
                            onPressed: () => _showFlagAbuseDialog(ref),
                          ),
                        ],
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
