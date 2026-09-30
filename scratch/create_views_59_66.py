import os

views_dir = r"c:\FixKaro\fixkaro_app\lib\features\admin\presentation"

# 1. admin_contracts_view.dart (Index 59)
contracts_view_code = '''import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminContractsView extends StatefulWidget {
  const AdminContractsView({super.key});

  @override
  State<AdminContractsView> createState() => _AdminContractsViewState();
}

class _AdminContractsViewState extends State<AdminContractsView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _contracts = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final list = await _repository.fetchContracts();
    if (mounted) {
      setState(() {
        _isLoading = false;
        _contracts = list;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Contract & Legal Agreement Management', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                Text('Immutable versioned legal contracts, party records, and renewal alerts.', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh'),
            )
          ],
        ),
        const SizedBox(height: 20),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _contracts.length,
          separatorBuilder: (c, i) => const SizedBox(height: 12),
          itemBuilder: (c, i) {
            final cnt = _contracts[i];
            final title = cnt['title']?.toString() ?? 'Contract';
            final entity = cnt['entityName']?.toString() ?? 'Entity';
            final version = cnt['version'] ?? 1;
            final status = cnt['status']?.toString() ?? 'ACTIVE';

            return FixKaroSectionCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.description_rounded, color: Color(0xFF3B82F6), size: 28),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 4),
                        Text('Party: $entity • Version v$version', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(status, style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 11)),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
'''

# 2. admin_developer_portal_view.dart (Index 60)
dev_portal_view_code = '''import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminDeveloperPortalView extends StatefulWidget {
  const AdminDeveloperPortalView({super.key});

  @override
  State<AdminDeveloperPortalView> createState() => _AdminDeveloperPortalViewState();
}

class _AdminDeveloperPortalViewState extends State<AdminDeveloperPortalView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _applications = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final apps = await _repository.fetchApiApplications();
    if (mounted) {
      setState(() {
        _isLoading = false;
        _applications = apps;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Developer & API Partner Portal', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                Text('Secure API Key provisioning, hashed secret storage, and rate-limit governance.', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _applications.length,
          separatorBuilder: (c, i) => const SizedBox(height: 12),
          itemBuilder: (c, i) {
            final app = _applications[i];
            final name = app['clientName']?.toString() ?? 'API App';
            final env = app['environment']?.toString() ?? 'TEST';
            final prefix = app['apiKeyPrefix']?.toString() ?? 'prefix';

            return FixKaroSectionCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.vpn_key_rounded, color: Color(0xFFF59E0B), size: 28),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 4),
                        Text('Prefix: $prefix • Env: $env', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF3B82F6).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text('ACTIVE', style: TextStyle(color: Color(0xFF3B82F6), fontWeight: FontWeight.bold, fontSize: 11)),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
'''

# 3. admin_localization_view.dart (Index 61)
localization_view_code = '''import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminLocalizationView extends StatefulWidget {
  const AdminLocalizationView({super.key});

  @override
  State<AdminLocalizationView> createState() => _AdminLocalizationViewState();
}

class _AdminLocalizationViewState extends State<AdminLocalizationView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic>? _dashboard;
  List<Map<String, dynamic>> _translationKeys = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final dash = await _repository.fetchLocalizationDashboard();
    final keys = await _repository.fetchTranslationKeys();
    if (mounted) {
      setState(() {
        _isLoading = false;
        _dashboard = dash;
        _translationKeys = keys;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    final totalLangs = _dashboard?['supportedLanguagesCount'] ?? 0;
    final totalKeys = _dashboard?['totalKeys'] ?? 0;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Platform Accessibility & Localization Center', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                Text('Locale management, translation key registry, text scaling & RTL readiness.', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: FixKaroSectionCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text('$totalLangs', style: const TextStyle(color: Color(0xFF10B981), fontSize: 24, fontWeight: FontWeight.bold)),
                    const Text('Supported Languages', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: FixKaroSectionCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text('$totalKeys', style: const TextStyle(color: Color(0xFF3B82F6), fontSize: 24, fontWeight: FontWeight.bold)),
                    const Text('Registered Keys', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _translationKeys.length,
          separatorBuilder: (c, i) => const SizedBox(height: 8),
          itemBuilder: (c, i) {
            final item = _translationKeys[i];
            final keyStr = item['key']?.toString() ?? 'key';
            final lang = item['language']?.toString() ?? 'en';
            final val = item['value']?.toString() ?? '';

            return FixKaroSectionCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFF1F2937), borderRadius: BorderRadius.circular(6)),
                    child: Text(lang.toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(keyStr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                        Text(val, style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                      ],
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
}
'''

# 4. admin_referrals_growth_view.dart (Index 62)
referrals_view_code = '''import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminReferralsGrowthView extends StatefulWidget {
  const AdminReferralsGrowthView({super.key});

  @override
  State<AdminReferralsGrowthView> createState() => _AdminReferralsGrowthViewState();
}

class _AdminReferralsGrowthViewState extends State<AdminReferralsGrowthView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic>? _config;
  Map<String, dynamic>? _analytics;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final cfg = await _repository.fetchReferralConfig();
    final ana = await _repository.fetchReferralAnalytics();
    if (mounted) {
      setState(() {
        _isLoading = false;
        _config = cfg;
        _analytics = ana;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    final inviterReward = _config?['inviterRewardRupees'] ?? 0;
    final totalConversions = _analytics?['totalConversions'] ?? 0;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Customer Referral & Growth Engine', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                Text('Server-authoritative referral rules, qualification limits, and growth analytics.', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        FixKaroSectionCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.card_giftcard_rounded, color: Color(0xFFEC4899), size: 32),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Inviter Reward: ₹$inviterReward', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 2),
                    Text('Total Qualified Conversions: $totalConversions', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFF10B981).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
                child: const Text('PROGRAM ENABLED', style: TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 11)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
'''

# 5. admin_amc_subscriptions_view.dart (Index 63)
amc_view_code = '''import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminAmcSubscriptionsView extends StatefulWidget {
  const AdminAmcSubscriptionsView({super.key});

  @override
  State<AdminAmcSubscriptionsView> createState() => _AdminAmcSubscriptionsViewState();
}

class _AdminAmcSubscriptionsViewState extends State<AdminAmcSubscriptionsView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _plans = [];
  List<Map<String, dynamic>> _subscriptions = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final p = await _repository.fetchAmcPlans();
    final s = await _repository.fetchAmcSubscriptions();
    if (mounted) {
      setState(() {
        _isLoading = false;
        _plans = p;
        _subscriptions = s;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Service Subscription & AMC Management', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                Text('Annual maintenance contract plans, visit allowance entitlements, and redemptions.', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _plans.length,
          separatorBuilder: (c, i) => const SizedBox(height: 12),
          itemBuilder: (c, i) {
            final plan = _plans[i];
            final name = plan['name']?.toString() ?? 'AMC Plan';
            final pricePaise = (plan['pricePaise'] as num?) ?? 0;
            final visits = plan['includedVisits'] ?? 0;

            return FixKaroSectionCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome_motion_rounded, color: Color(0xFF6366F1), size: 28),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 4),
                        Text('Price: ₹${(pricePaise / 100).toStringAsFixed(0)} • $visits Free Maintenance Visits Included', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                      ],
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
}
'''

# 6. admin_marketplace_intelligence_view.dart (Index 64)
marketplace_view_code = '''import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminMarketplaceIntelligenceView extends StatefulWidget {
  const AdminMarketplaceIntelligenceView({super.key});

  @override
  State<AdminMarketplaceIntelligenceView> createState() => _AdminMarketplaceIntelligenceViewState();
}

class _AdminMarketplaceIntelligenceViewState extends State<AdminMarketplaceIntelligenceView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic>? _intelligence;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final intel = await _repository.fetchMarketplaceIntelligence();
    if (mounted) {
      setState(() {
        _isLoading = false;
        _intelligence = intel;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    final heatmaps = (_intelligence?['heatmaps'] as List?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Marketplace Demand & Supply Intelligence', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                Text('Real-time demand vs worker availability ratios, pincode deficit heatmaps, and coverage gaps.', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: heatmaps.length,
          separatorBuilder: (c, i) => const SizedBox(height: 12),
          itemBuilder: (c, i) {
            final h = heatmaps[i];
            final pin = h['pincode']?.toString() ?? '';
            final city = h['city']?.toString() ?? '';
            final service = h['serviceName']?.toString() ?? '';
            final ratio = h['demandSupplyRatio'] ?? 1.0;
            final status = h['status']?.toString() ?? 'BALANCED';

            return FixKaroSectionCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.map_rounded, color: Color(0xFFEF4444), size: 28),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$city ($pin) • $service', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 4),
                        Text('Demand/Supply Ratio: ${ratio.toString()}x', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xFFEF4444).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
                    child: Text(status, style: const TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.bold, fontSize: 11)),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
'''

# 7. admin_trust_verification_view.dart (Index 65)
trust_view_code = '''import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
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

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final dash = await _repository.fetchTrustDashboard();
    if (mounted) {
      setState(() {
        _isLoading = false;
        _dashboard = dash;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    final wVerified = _dashboard?['workersTrust']?['verified'] ?? 0;
    final pVerified = _dashboard?['partnersTrust']?['verified'] ?? 0;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Platform Trust & Verification Center', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                Text('Unified trust status for technicians, partners, vendors, and business accounts.', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: FixKaroSectionCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text('$wVerified', style: const TextStyle(color: Color(0xFF10B981), fontSize: 24, fontWeight: FontWeight.bold)),
                    const Text('Verified Technicians', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: FixKaroSectionCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text('$pVerified', style: const TextStyle(color: Color(0xFF3B82F6), fontSize: 24, fontWeight: FontWeight.bold)),
                    const Text('Verified Service Partners', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
'''

# 8. admin_release_governance_view.dart (Index 66)
release_view_code = '''import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminReleaseGovernanceView extends StatefulWidget {
  const AdminReleaseGovernanceView({super.key});

  @override
  State<AdminReleaseGovernanceView> createState() => _AdminReleaseGovernanceViewState();
}

class _AdminReleaseGovernanceViewState extends State<AdminReleaseGovernanceView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _releases = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final rels = await _repository.fetchReleases();
    if (mounted) {
      setState(() {
        _isLoading = false;
        _releases = rels;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Release & Deployment Governance Center', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                Text('Release records, approval gates, environment governance, and rollback tracking.', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _releases.length,
          separatorBuilder: (c, i) => const SizedBox(height: 12),
          itemBuilder: (c, i) {
            final rel = _releases[i];
            final app = rel['appName']?.toString() ?? 'App';
            final version = rel['version']?.toString() ?? 'v1.0.0';
            final env = rel['environment']?.toString() ?? 'PRODUCTION';
            final status = rel['status']?.toString() ?? 'DEPLOYED';

            return FixKaroSectionCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.rocket_launch_rounded, color: Color(0xFF10B981), size: 28),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$app $version', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 4),
                        Text('Environment: $env', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xFF10B981).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
                    child: Text(status, style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 11)),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
'''

files_dict = {
    "admin_contracts_view.dart": contracts_view_code,
    "admin_developer_portal_view.dart": dev_portal_view_code,
    "admin_localization_view.dart": localization_view_code,
    "admin_referrals_growth_view.dart": referrals_view_code,
    "admin_amc_subscriptions_view.dart": amc_view_code,
    "admin_marketplace_intelligence_view.dart": marketplace_view_code,
    "admin_trust_verification_view.dart": trust_view_code,
    "admin_release_governance_view.dart": release_view_code,
}

for fname, fcontent in files_dict.items():
    fpath = os.path.join(views_dir, fname)
    with open(fpath, "w", encoding="utf-8") as f:
        f.write(fcontent)
    print(f"Created {fname}!")
