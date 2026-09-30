import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/admin_repository.dart';

class AdminLoyaltyCenterView extends StatefulWidget {
  const AdminLoyaltyCenterView({super.key});

  @override
  State<AdminLoyaltyCenterView> createState() => _AdminLoyaltyCenterViewState();
}

class _AdminLoyaltyCenterViewState extends State<AdminLoyaltyCenterView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _overview;
  List<Map<String, dynamic>> _ledger = [];

  @override
  void initState() {
    super.initState();
    _loadLoyaltyData();
  }

  Future<void> _loadLoyaltyData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final overviewRes = await _repository.fetchLoyaltyOverview();
      final ledgerRes = await _repository.fetchLoyaltyLedger();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _overview = overviewRes;
        _ledger = ledgerRes;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load customer loyalty telemetry.';
        });
      }
    }
  }

  Future<void> _openAdjustPointsModal() async {
    final custCtrl = TextEditingController();
    final pointsCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    bool isCredit = true;

    final adjusted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Admin Loyalty Points Adjustment'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: custCtrl,
                decoration: const InputDecoration(
                  labelText: 'Customer ID / Phone',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Credit (+)'),
                      selected: isCredit,
                      onSelected: (val) => setModalState(() => isCredit = true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Debit (-)'),
                      selected: !isCredit,
                      onSelected: (val) =>
                          setModalState(() => isCredit = false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pointsCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Points Delta',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(
                  labelText: 'Mandatory Audit Reason',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroTheme.carbonBlack,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Apply Points Adjustment'),
            ),
          ],
        ),
      ),
    );

    if (adjusted != true || !mounted) return;

    final cId = custCtrl.text.trim();
    final pts = int.tryParse(pointsCtrl.text.trim()) ?? 0;
    final reason = reasonCtrl.text.trim();
    if (cId.isEmpty || pts <= 0 || reason.isEmpty) return;

    final delta = isCredit ? pts : -pts;
    final ok = await _repository.adjustLoyaltyPoints(
      customerId: cId,
      pointsDelta: delta,
      reason: reason,
    );
    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Loyalty points adjusted & audited.'),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      _loadLoyaltyData();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: FixKaroDesignSystem.errorRose,
              size: 48,
            ),
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              style: const TextStyle(color: Color(0xFFF4F4F5), fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1F2937),
                foregroundColor: Colors.white,
              ),
              onPressed: _loadLoyaltyData,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final o = _overview ?? {};

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 16,
          children: [
            const SizedBox(
              width: 420,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Customer Loyalty & Growth Center',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Server-authoritative points ledger & growth telemetry',
                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                  ),
                ],
              ),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.stars_rounded, size: 18),
              label: const Text('Adjust Points'),
              onPressed: _openAdjustPointsModal,
            ),
          ],
        ),
        const SizedBox(height: 24),

        // KPI Summary Cards
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 900
                ? 4
                : constraints.maxWidth >= 600
                ? 2
                : 1;
            final isSingle = columns == 1;
            return GridView.count(
              crossAxisCount: columns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: isSingle
                  ? (constraints.maxWidth < 400 ? 3.2 : 4.0)
                  : (columns == 2 ? 2.1 : 2.2),
              children: [
                _buildKpiTile(
                  'Total Members',
                  '${o['totalLoyaltyMembers'] ?? 0}',
                  Icons.people_rounded,
                  const Color(0xFF3B82F6),
                ),
                _buildKpiTile(
                  'Points Issued',
                  '${o['totalPointsIssued'] ?? 0}',
                  Icons.generating_tokens_rounded,
                  const Color(0xFF10B981),
                ),
                _buildKpiTile(
                  'Points Redeemed',
                  '${o['totalPointsRedeemed'] ?? 0}',
                  Icons.shopping_bag_rounded,
                  const Color(0xFFF59E0B),
                ),
                _buildKpiTile(
                  'Expiring Points',
                  '${o['expiringPointsThisMonth'] ?? 0}',
                  Icons.timer_rounded,
                  FixKaroDesignSystem.errorRose,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 24),

        const Text(
          'Loyalty Points Movement Ledger',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),

        // Ledger List
        _ledger.isEmpty
            ? Container(
                padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
                decoration: BoxDecoration(
                  color: const Color(0xFF111827),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF1F2937)),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.receipt_long_rounded, color: Color(0xFF71717A), size: 36),
                    SizedBox(height: 12),
                    Text(
                      'Ledger Empty',
                      style: TextStyle(color: Color(0xFFF4F4F5), fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'No loyalty points transactions recorded.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF71717A), fontSize: 12),
                    ),
                  ],
                ),
              )
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _ledger.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 8),
                itemBuilder: (ctx, idx) {
                  final rec = _ledger[idx];
                  final cId = rec['customerId']?.toString() ?? 'Customer';
                  final pts = rec['pointsChange'] ?? 0;
                  final prev = rec['previousBalance'] ?? 0;
                  final newB = rec['newBalance'] ?? 0;
                  final reason = rec['reason']?.toString() ?? '';
                  final time = rec['timestamp']?.toString() ?? '';

                  final isPositive = pts >= 0;

                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor:
                              (isPositive
                                      ? FixKaroDesignSystem.successGreen
                                      : FixKaroDesignSystem.errorRose)
                                  .withValues(alpha: 0.15),
                          child: Icon(
                            isPositive
                                ? Icons.add_rounded
                                : Icons.remove_rounded,
                            color: isPositive
                                ? FixKaroDesignSystem.successGreen
                                : FixKaroDesignSystem.errorRose,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Customer: $cId — $reason',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Balance: $prev → $newB pts • Recorded at: $time',
                                style: const TextStyle(
                                  color: Color(0xFF9CA3AF),
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${isPositive ? '+' : ''}$pts PTS',
                          style: TextStyle(
                            color: isPositive
                                ? FixKaroDesignSystem.successGreen
                                : FixKaroDesignSystem.errorRose,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildKpiTile(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1F2937)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
              ),
              Icon(icon, color: color, size: 16),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 20,
            ),
          ),
        ],
      ),
    );
  }
}
