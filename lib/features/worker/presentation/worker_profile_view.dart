import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../domain/worker_profile_model.dart';
import '../domain/worker_service_model.dart';
import '../domain/worker_validators.dart';
import 'worker_certificates_screen.dart';
import 'worker_earnings_payout_screen.dart';
import 'worker_incentives_screen.dart';
import 'worker_kyc_screen.dart';
import 'worker_performance_screen.dart';
import 'worker_referrals_screen.dart';
import 'worker_reviews_screen.dart';
import 'worker_schedule_calendar_screen.dart';
import 'worker_security_sessions_screen.dart';
import 'worker_service_areas_screen.dart';
import 'worker_service_selection_grid.dart';
import 'worker_support_screen.dart';





class WorkerProfileView extends StatefulWidget {
  const WorkerProfileView({super.key, required this.onLogout});

  final VoidCallback onLogout;

  @override
  State<WorkerProfileView> createState() => _WorkerProfileViewState();
}

class _WorkerProfileViewState extends State<WorkerProfileView> {
  @override
  void initState() {
    super.initState();
    WorkerRepository.instance.refreshProfileFromBackend();
  }

  @override
  Widget build(BuildContext context) {
    final repository = WorkerRepository.instance;

    return ValueListenableBuilder<WorkerProfile>(
      valueListenable: repository.profileNotifier,
      builder: (context, profile, _) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Profile Avatar + Identity
                  _buildProfileHeader(context, profile, repository),
                  const SizedBox(height: 16),

                  if (profile.profileCompletionPercent < 100) ...[
                    _buildCompletionCard(context, profile),
                    const SizedBox(height: 16),
                  ],

                  _buildPerformanceStats(context, profile),
                  const SizedBox(height: 16),

                  // Availability Toggle
                  _buildAvailabilityCard(context, profile, repository),
                  const SizedBox(height: 16),

                  _buildSkillsCard(context, profile),
                  const SizedBox(height: 16),

                  // Personal Information
                  _buildPersonalInfoCard(context, profile, repository),
                  const SizedBox(height: 16),

                  // App Preferences & Language
                  _buildPreferencesCard(context),
                  const SizedBox(height: 16),

                  // Earnings Summary
                  _buildEarningsCard(context, profile),
                  const SizedBox(height: 24),

                  // Logout
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: FixKaroDesignSystem.errorRose,
                      side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('Sign Out from Partner App'),
                    onPressed: () => _confirmLogout(context, repository),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildProfileHeader(
    BuildContext context,
    WorkerProfile profile,
    WorkerRepository repository,
  ) {
    return FixKaroSectionCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Stack(
            children: [
              CircleAvatar(
                radius: 44,
                backgroundColor: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                backgroundImage: _avatarImage(profile.avatarUrl),
                child: profile.avatarUrl.isEmpty
                    ? Text(
                        profile.name.isNotEmpty ? profile.name[0] : 'S',
                        style: const TextStyle(
                          fontSize: 36,
                          fontWeight: FontWeight.bold,
                          color: FixKaroTheme.softFawn,
                        ),
                      )
                    : null,
              ),
              Positioned(
                bottom: 8,
                right: 8,
                child: InkWell(
                  onTap: () => _showPhotoPicker(context, profile, repository),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(
                      color: FixKaroTheme.softFawn,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.camera_alt_rounded, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            profile.name,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  profile.workerCode,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: FixKaroTheme.softFawn,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.verified_rounded, color: Color(0xFF3B82F6), size: 18),
              const SizedBox(width: 4),
              const Text(
                'Verified Specialist',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF3B82F6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            profile.currentCity,
            style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
          ),
        ],
      ),
    );
  }

  ImageProvider? _avatarImage(String avatarUrl) {
    if (avatarUrl.isEmpty) return null;
    if (avatarUrl.startsWith('http')) return NetworkImage(avatarUrl);
    return FileImage(File(avatarUrl));
  }

  Widget _buildCompletionCard(BuildContext context, WorkerProfile profile) {
    final percent = profile.profileCompletionPercent;
    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Profile Completion',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              Text('$percent%',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, color: FixKaroTheme.softFawn)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: percent / 100,
              minHeight: 6,
              backgroundColor: FixKaroDesignSystem.cardBorder,
              color: FixKaroTheme.softFawn,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPerformanceStats(BuildContext context, WorkerProfile profile) {
    return FixKaroSectionCard(
      child: Row(
        children: [
          _buildStatTile(context,
              label: 'Rating',
              value: '${profile.rating}',
              icon: Icons.star_rounded,
              color: const Color(0xFFF59E0B)),
          _buildStatDivider(),
          _buildStatTile(context,
              label: 'Jobs Done',
              value: '${profile.totalJobsCompleted}',
              icon: Icons.task_alt_rounded,
              color: FixKaroDesignSystem.successGreen),
          _buildStatDivider(),
          _buildStatTile(context,
              label: 'Week Earnings',
              value: '₹${profile.weekEarnings.toStringAsFixed(0)}',
              icon: Icons.currency_rupee_rounded,
              color: const Color(0xFF8B5CF6)),
        ],
      ),
    );
  }

  Widget _buildStatTile(
    BuildContext context, {
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Expanded(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 4),
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
          ),
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
          ),
        ],
      ),
    );
  }

  Widget _buildStatDivider() {
    return Container(
      height: 40,
      width: 1,
      color: FixKaroDesignSystem.cardBorder,
    );
  }

  Widget _buildAvailabilityCard(
    BuildContext context,
    WorkerProfile profile,
    WorkerRepository repository,
  ) {
    return FixKaroSectionCard(
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: (profile.isOnline
                      ? FixKaroDesignSystem.successGreen
                      : FixKaroTheme.mutedText)
                  .withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(
              profile.isOnline ? Icons.wifi_rounded : Icons.wifi_off_rounded,
              color: profile.isOnline
                  ? FixKaroDesignSystem.successGreen
                  : FixKaroTheme.mutedText,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.isOnline ? 'Available for Dispatch' : 'Off Duty (Not Receiving Jobs)',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                Text(
                  profile.isOnline
                      ? 'You will receive new service orders automatically.'
                      : 'Toggle online to start receiving service requests.',
                  style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12),
                ),
              ],
            ),
          ),
          Switch(
            value: profile.isOnline,
            activeThumbColor: FixKaroDesignSystem.successGreen,
            onChanged: (val) {
              repository.toggleAvailability(val);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(val
                      ? 'Status: Online — ready for dispatch!'
                      : 'Status: Offline — new jobs paused.'),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSkillsCard(BuildContext context, WorkerProfile profile) {
    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Selected Services',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 10),
          if (profile.selectedServices.isEmpty)
            Text(
              'No services selected yet.',
              style: TextStyle(fontSize: 13, color: FixKaroTheme.mutedText),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: profile.selectedServices
                  .map(
                    (service) => Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: FixKaroTheme.softFawn.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                            color: FixKaroTheme.softFawn.withValues(alpha: 0.4)),
                      ),
                      child: Text(
                        service,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: FixKaroTheme.softFawn,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildPersonalInfoCard(
    BuildContext context,
    WorkerProfile profile,
    WorkerRepository repository,
  ) {
    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Contact Information',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.edit_rounded, size: 14),
                label: const Text('Edit'),
                onPressed: () => _showEditProfileSheet(context, profile, repository),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildInfoRow(context, Icons.phone_rounded, 'Phone', profile.phone),
          const Divider(height: 20),
          _buildInfoRow(context, Icons.email_rounded, 'Email', profile.email),
          const Divider(height: 20),
          _buildInfoRow(
              context, Icons.location_on_outlined, 'Address', profile.address),
          const Divider(height: 20),
          _buildInfoRow(
              context, Icons.location_city_rounded, 'City', profile.currentCity),
          const Divider(height: 20),
          _buildInfoRow(
              context, Icons.pin_drop_outlined, 'Pincode', profile.pincode),
        ],
      ),
    );
  }

  Widget _buildInfoRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
    return Row(
      children: [
        Icon(icon, size: 18, color: FixKaroTheme.mutedText),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
            Text(value,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ],
        ),
      ],
    );
  }

  Widget _buildEarningsCard(BuildContext context, WorkerProfile profile) {
    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Earnings Summary',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("Today",
                          style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                      const SizedBox(height: 4),
                      Text(
                        '₹${profile.todayEarnings.toStringAsFixed(0)}',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: FixKaroDesignSystem.successGreen,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF8B5CF6).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("This Week",
                          style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                      const SizedBox(height: 4),
                      Text(
                        '₹${profile.weekEarnings.toStringAsFixed(0)}',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF8B5CF6),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("This Month",
                          style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                      const SizedBox(height: 4),
                      FutureBuilder<Map<String, dynamic>?>(
                        future: WorkerRepository.instance.fetchPerformanceDashboard(period: 'month'),
                        builder: (context, snap) {
                          final paise = (snap.data?['netEarningsPaise'] ?? snap.data?['grossEarningsPaise'] ?? 0) as int;
                          return Text(
                            '₹${paise / 100}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF10B981),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("Lifetime / Total",
                          style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                      const SizedBox(height: 4),
                      FutureBuilder<Map<String, dynamic>?>(
                        future: WorkerRepository.instance.fetchPaymentAccount(),
                        builder: (context, snap) {
                          final totalPaise = snap.data?['totalEarnedPaise'] as int? ?? 0;
                          return Text(
                            '₹${(totalPaise / 100).toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFF59E0B),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.account_balance_wallet_rounded, size: 18),
              label: const Text('View Financial Statement & Request Payout'),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const WorkerEarningsPayoutScreen()),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_month_rounded, size: 18),
                  label: const Text('Schedule'),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const WorkerScheduleCalendarScreen()),
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.verified_rounded, size: 18),
                  label: const Text('Certificates'),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const WorkerCertificatesScreen()),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.badge_outlined, size: 18),
                  label: const Text('KYC Identity'),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const WorkerKycScreen()),
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.help_outline_rounded, size: 18),
                  label: const Text('Support'),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const WorkerSupportScreen()),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.star_outline_rounded, size: 18),
                  label: const Text('Ratings & Reviews'),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const WorkerReviewsScreen()),
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('Service Areas'),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const WorkerServiceAreasScreen()),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.insights_rounded, size: 18),
                  label: const Text('Performance'),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const WorkerPerformanceScreen()),
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.card_giftcard_rounded, size: 18),
                  label: const Text('Incentives'),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const WorkerIncentivesScreen()),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.group_add_rounded, size: 18),
              label: const Text('Refer & Earn Partner Rewards'),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const WorkerReferralsScreen()),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.security_rounded, size: 18),
              label: const Text('Active Devices & Security Sessions'),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const WorkerSecuritySessionsScreen()),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreferencesCard(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: FixKaroLocalization.instance.currentLanguageNotifier,
      builder: (context, currentLang, _) {
        return FixKaroSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                FixKaroLocalization.tr('preferences'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.language_rounded, color: FixKaroTheme.softFawn),
                ),
                title: Text(
                  FixKaroLocalization.tr('preferred_language'),
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  currentLang,
                  style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12),
                ),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                onTap: () => _showLanguageBottomSheet(context),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showLanguageBottomSheet(BuildContext context) {
    final currentLang = FixKaroLocalization.instance.currentLanguageNotifier.value;
    final languages = FixKaroLocalization.supportedLanguages;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    FixKaroLocalization.tr('select_language'),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: languages.length,
                    itemBuilder: (context, i) {
                      final lang = languages[i];
                      final isSelected = currentLang == lang || currentLang.toLowerCase().contains(lang.split(' ')[0].toLowerCase());
                      return ListTile(
                        title: Text(
                          lang,
                          style: TextStyle(fontWeight: isSelected ? FontWeight.bold : FontWeight.normal),
                        ),
                        trailing: isSelected
                            ? const Icon(Icons.check_circle_rounded, color: FixKaroTheme.softFawn)
                            : null,
                        onTap: () {
                          FixKaroLocalization.instance.setLanguage(lang);
                          Navigator.of(ctx).pop();
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }





  void _showEditProfileSheet(
    BuildContext context,
    WorkerProfile profile,
    WorkerRepository repository,
  ) {
    final nameController = TextEditingController(text: profile.name);
    final phoneController = TextEditingController(
      text: profile.phone.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^91'), ''),
    );
    final emailController = TextEditingController(text: profile.email);
    final addressController = TextEditingController(text: profile.address);
    final cityController = TextEditingController(text: profile.currentCity);
    final pincodeController = TextEditingController(text: profile.pincode);
    var selectedServices = profile.selectedServices.toSet();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomCtx) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
              16, 16, 16, MediaQuery.of(bottomCtx).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Edit Profile',
                  style: Theme.of(bottomCtx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                FixKaroInputField(
                  controller: nameController,
                  label: 'Full Name',
                  hintText: 'Your legal name',
                  validator: WorkerValidators.validateName,
                ),
                const SizedBox(height: 12),
                FixKaroInputField(
                  controller: phoneController,
                  label: 'Mobile Number',
                  hintText: '10-digit number',
                  prefixText: '+91 ',
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
                const SizedBox(height: 12),
                FixKaroInputField(
                  controller: emailController,
                  label: 'Email Address',
                  hintText: 'name@example.com',
                  keyboardType: TextInputType.emailAddress,
                  validator: WorkerValidators.validateEmail,
                ),
                const SizedBox(height: 12),
                FixKaroInputField(
                  controller: addressController,
                  label: 'Address',
                  hintText: 'House no., street, locality',
                ),
                const SizedBox(height: 12),
                FixKaroInputField(
                  controller: cityController,
                  label: 'City',
                  hintText: 'Service city',
                ),
                const SizedBox(height: 12),
                FixKaroInputField(
                  controller: pincodeController,
                  label: 'Pincode',
                  hintText: '6-digit pincode',
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
                const SizedBox(height: 16),
                Text(
                  'Services',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),
                WorkerServiceSelectionGrid(
                  selectedServiceIds: selectedServices
                      .map((name) =>
                          WorkerServiceCategory.byName(name)?.id ?? name)
                      .toSet(),
                  onChanged: (ids) {
                    setSheetState(() {
                      selectedServices = ids
                          .map((id) =>
                              WorkerServiceCategory.byId(id)?.name ?? id)
                          .toSet();
                    });
                  },
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () {
                    repository.updateProfile(
                      name: nameController.text.trim(),
                      phone: phoneController.text.trim(),
                      email: emailController.text.trim(),
                      address: addressController.text.trim(),
                      city: cityController.text.trim(),
                      pincode: pincodeController.text.trim(),
                      selectedServices: selectedServices.toList(),
                    );
                    Navigator.of(bottomCtx).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Profile updated successfully!')),
                    );
                  },
                  child: const Text('Save Changes'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _confirmLogout(BuildContext context, WorkerRepository repository) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Confirm Sign Out'),
        content: const Text(
          'You will be signed out from the Partner App. Any pending tasks will still be tracked by dispatch.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: FixKaroDesignSystem.errorRose,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.of(dialogCtx).pop();
              await repository.logout();
              widget.onLogout();
            },
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }
}

  void _showPhotoPicker(BuildContext context, WorkerProfile profile, WorkerRepository repository) {
    showModalBottomSheet(context: context, builder: (_) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      ListTile(leading: const Icon(Icons.camera_alt), title: const Text('Take Photo'), onTap: () => Navigator.pop(context)),
      ListTile(leading: const Icon(Icons.photo_library), title: const Text('Choose from Gallery'), onTap: () => Navigator.pop(context)),
      ListTile(leading: const Icon(Icons.delete), title: const Text('Remove Photo'), onTap: () => Navigator.pop(context)),
    ])));
  }
