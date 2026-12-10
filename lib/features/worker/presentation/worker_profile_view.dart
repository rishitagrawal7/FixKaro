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
import 'worker_shift_tracker_screen.dart';
import 'worker_inventory_screen.dart';
import 'worker_tools_screen.dart';
import 'worker_service_guides_screen.dart';
import 'worker_feedback_screen.dart';
import 'worker_warranty_revisits_screen.dart';
import 'worker_recurring_amc_screen.dart';
import 'worker_portfolio_screen.dart';
import 'worker_digital_id_screen.dart';
import 'worker_privacy_control_screen.dart';
import 'worker_route_planner_screen.dart';
import 'worker_reliability_score_screen.dart';
import 'worker_accessibility_screen.dart';
import 'worker_app_status_screen.dart';
import 'worker_earnings_advance_screen.dart';
import 'worker_language_voice_screen.dart';
import 'worker_tax_document_screen.dart';
import 'worker_tips_screen.dart';
import 'worker_demand_heatmap_screen.dart';
import 'worker_peak_pay_screen.dart';
import 'worker_insurance_claims_screen.dart';
import 'worker_benefits_hub_screen.dart';
import 'worker_training_academy_screen.dart';
import 'worker_career_ranks_screen.dart';
import 'worker_community_screen.dart';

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

                  // Personal Information
                  _buildPersonalInfoCard(context, profile, repository),
                  const SizedBox(height: 16),

                  // Section 1: Professional
                  _buildProfessionalSection(context, profile),
                  const SizedBox(height: 16),

                  // Section 2: Operations
                  _buildOperationsSection(context),
                  const SizedBox(height: 16),

                  // Section 3: Finance
                  _buildFinanceSection(context, profile),
                  const SizedBox(height: 16),

                  // Section 4: Account
                  _buildAccountSection(context),
                  const SizedBox(height: 16),

                  // Section 5: Support & Safety
                  _buildSupportSafetySection(context),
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
                  const SizedBox(height: 12),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: FixKaroTheme.mutedText,
                    ),
                    icon: const Icon(Icons.delete_forever_outlined, size: 18),
                    label: const Text('Request Account Deletion'),
                    onPressed: () => _confirmAccountDeletion(context, repository),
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
    final repository = WorkerRepository.instance;
    final List<({String label, IconData icon, VoidCallback onTap})> missingItems = [];

    if (profile.selectedServices.isEmpty) {
      missingItems.add((
        label: 'Select Services',
        icon: Icons.handyman_outlined,
        onTap: () => _showEditProfileSheet(context, profile, repository),
      ));
    }
    if (profile.currentCity.isEmpty || profile.address.isEmpty) {
      missingItems.add((
        label: 'Add Address & City',
        icon: Icons.home_outlined,
        onTap: () => _showEditProfileSheet(context, profile, repository),
      ));
    }
    if (profile.avatarUrl.isEmpty) {
      missingItems.add((
        label: 'Upload Photo',
        icon: Icons.camera_alt_outlined,
        onTap: () => _showPhotoPicker(context, profile, repository),
      ));
    }
    missingItems.add((
      label: 'Set Operating Areas',
      icon: Icons.map_outlined,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const WorkerServiceAreasScreen()),
      ),
    ));
    missingItems.add((
      label: 'KYC Documents',
      icon: Icons.badge_outlined,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const WorkerKycScreen()),
      ),
    ));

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
              Text(
                '$percent%',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: FixKaroTheme.softFawn,
                ),
              ),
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
          const SizedBox(height: 10),
          const Text(
            'Actionable steps to reach 100% verified status:',
            style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: missingItems.take(4).map((item) {
              return ActionChip(
                avatar: Icon(item.icon, size: 14, color: FixKaroTheme.softFawn),
                label: Text(item.label, style: const TextStyle(fontSize: 11)),
                onPressed: item.onTap,
                side: BorderSide(color: FixKaroTheme.softFawn.withValues(alpha: 0.3)),
              );
            }).toList(),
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
          _buildInfoRow(
            context,
            Icons.phone_rounded,
            'Phone',
            profile.phone,
            onAdd: () => _showEditProfileSheet(context, profile, repository),
          ),
          const Divider(height: 20),
          _buildInfoRow(
            context,
            Icons.email_rounded,
            'Email',
            profile.email,
            onAdd: () => _showEditProfileSheet(context, profile, repository),
          ),
          const Divider(height: 20),
          _buildInfoRow(
            context,
            Icons.location_on_outlined,
            'Address',
            profile.address,
            onAdd: () => _showEditProfileSheet(context, profile, repository),
          ),
          const Divider(height: 20),
          _buildInfoRow(
            context,
            Icons.location_city_rounded,
            'City',
            profile.currentCity,
            onAdd: () => _showEditProfileSheet(context, profile, repository),
          ),
          const Divider(height: 20),
          _buildInfoRow(
            context,
            Icons.pin_drop_outlined,
            'Pincode',
            profile.pincode,
            onAdd: () => _showEditProfileSheet(context, profile, repository),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(
    BuildContext context,
    IconData icon,
    String label,
    String value, {
    VoidCallback? onAdd,
  }) {
    final isEmpty = value.trim().isEmpty;
    return Row(
      children: [
        Icon(icon, size: 18, color: FixKaroTheme.mutedText),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
              Text(
                isEmpty ? 'Not added' : value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isEmpty ? FixKaroTheme.mutedText : FixKaroTheme.carbonBlack,
                  fontStyle: isEmpty ? FontStyle.italic : FontStyle.normal,
                ),
              ),
            ],
          ),
        ),
        if (isEmpty && onAdd != null)
          TextButton(
            onPressed: onAdd,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: const Size(0, 28),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Add', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ),
      ],
    );
  }

  Widget _buildCategoryHeader(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuTile(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    return Material(
      color: Colors.transparent,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 20, color: iconColor),
        ),
        title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
        trailing: trailing ?? const Icon(Icons.chevron_right_rounded, size: 18, color: FixKaroTheme.mutedText),
        onTap: onTap,
      ),
    );
  }

  Widget _buildProfessionalSection(BuildContext context, WorkerProfile profile) {
    return FixKaroSectionCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCategoryHeader(context, title: 'Professional & Qualifications', icon: Icons.badge_rounded, color: const Color(0xFF3B82F6)),
          _buildMenuTile(
            context,
            icon: Icons.badge_rounded,
            iconColor: const Color(0xFFD97706),
            title: 'FixKaro Worker ID',
            subtitle: 'Digital worker pass & verified QR code',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerDigitalIdScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.photo_library_outlined,
            iconColor: const Color(0xFF8B5CF6),
            title: 'My Portfolio',
            subtitle: 'Showcase completed work to customers',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerPortfolioScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.handyman_outlined,
            iconColor: FixKaroTheme.softFawn,
            title: 'Skills & Service Offerings',
            subtitle: '${profile.selectedServices.length} registered service trades',
            onTap: () => _showEditProfileSheet(context, profile, WorkerRepository.instance),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.verified_rounded,
            iconColor: const Color(0xFF0D9488),
            title: 'Certificates',
            subtitle: 'Trade licenses & government certifications',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerCertificatesScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.insights_rounded,
            iconColor: const Color(0xFF0284C7),
            title: 'Performance',
            subtitle: 'KPI scorecard, acceptance & fulfillment stats',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerPerformanceScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.shield_rounded,
            iconColor: FixKaroDesignSystem.successGreen,
            title: 'Reliability Score',
            subtitle: 'Rating and reliability index badge',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerReliabilityScoreScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.badge_outlined,
            iconColor: const Color(0xFF10B981),
            title: 'KYC Identity',
            subtitle: profile.isRegistrationComplete ? 'Verified Partner (Aadhaar & PAN approved)' : 'Pending document approval',
            trailing: profile.isRegistrationComplete
                ? const Icon(Icons.check_circle_rounded, color: FixKaroDesignSystem.successGreen, size: 18)
                : const Icon(Icons.chevron_right_rounded, size: 18, color: FixKaroTheme.mutedText),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerKycScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.group_add_rounded,
            iconColor: const Color(0xFFF59E0B),
            title: 'Refer & Earn Partner Rewards',
            subtitle: 'Invite technicians and earn commission bonuses',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerReferralsScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.military_tech_rounded,
            iconColor: const Color(0xFFF59E0B),
            title: 'Career Ranks & Badges',
            subtitle: 'Bronze/Silver/Gold tier progression and rewards',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerCareerRanksScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.school_rounded,
            iconColor: const Color(0xFF6366F1),
            title: 'Training Academy',
            subtitle: 'Courses, quizzes and verified skill certificates',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerTrainingAcademyScreen()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOperationsSection(BuildContext context) {
    return FixKaroSectionCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCategoryHeader(context, title: 'Field Operations & Tools', icon: Icons.build_circle_rounded, color: const Color(0xFF0284C7)),
          _buildMenuTile(
            context,
            icon: Icons.access_time_filled_rounded,
            iconColor: const Color(0xFF3B82F6),
            title: 'Work Sessions',
            subtitle: 'Shift tracker, clock in/out & attendance logs',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerShiftTrackerScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.alt_route_rounded,
            iconColor: const Color(0xFF0284C7),
            title: 'Route Planner',
            subtitle: 'Optimized multi-stop service navigation map',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerRoutePlannerScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.inventory_2_rounded,
            iconColor: FixKaroTheme.softFawn,
            title: 'My Inventory',
            subtitle: 'Stock on hand, parts used & reorder requests',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerInventoryScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.handyman_rounded,
            iconColor: FixKaroDesignSystem.successGreen,
            title: 'My Tools',
            subtitle: 'Equipment checklist and verification inspection',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerToolsScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.menu_book_rounded,
            iconColor: const Color(0xFF8B5CF6),
            title: 'Service Guides',
            subtitle: 'Standard Operating Procedures (SOP) & tips',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerServiceGuidesScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.map_outlined,
            iconColor: const Color(0xFF10B981),
            title: 'Service Areas',
            subtitle: 'Operating cities, localities & serviceable pincodes',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerServiceAreasScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.calendar_month_rounded,
            iconColor: const Color(0xFFF59E0B),
            title: 'Schedule',
            subtitle: 'Manage working hours, calendar & days off',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerScheduleCalendarScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.local_fire_department_rounded,
            iconColor: FixKaroDesignSystem.errorRose,
            title: 'Demand Heatmap',
            subtitle: 'High-demand clusters, earning range & hotspots',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerDemandHeatmapScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.bolt_rounded,
            iconColor: FixKaroDesignSystem.warningAmber,
            title: 'Peak Pay & Surge',
            subtitle: 'Configurable demand bonuses & active surge slots',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerPeakPayScreen()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFinanceSection(BuildContext context, WorkerProfile profile) {
    return FixKaroSectionCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCategoryHeader(context, title: 'Finance & Ledger', icon: Icons.account_balance_wallet_rounded, color: FixKaroDesignSystem.successGreen),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroDesignSystem.successGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.account_balance_wallet_rounded, size: 18),
                label: const Text('View Financial Statement & Request Payout', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const WorkerEarningsPayoutScreen()),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 6),
          _buildMenuTile(
            context,
            icon: Icons.receipt_long_rounded,
            iconColor: const Color(0xFF0D9488),
            title: 'Tax & GST Document Center',
            subtitle: 'Monthly statements, TDS certificates & GST receipts',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerTaxDocumentScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.request_quote_rounded,
            iconColor: const Color(0xFF3B82F6),
            title: 'Salary & Earnings Advance',
            subtitle: 'Request instant cash advance against unsettled work',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerEarningsAdvanceScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.volunteer_activism_rounded,
            iconColor: const Color(0xFFEC4899),
            title: 'Customer Tips Ledger',
            subtitle: 'View 100% retained customer gratitude tips',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerTipsScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.card_giftcard_rounded,
            iconColor: const Color(0xFFF59E0B),
            title: 'Incentives',
            subtitle: 'Milestone target bonuses & weekly incentives',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerIncentivesScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.repeat_rounded,
            iconColor: const Color(0xFF10B981),
            title: 'Recurring Services',
            subtitle: 'Annual maintenance contracts (AMC) assigned to you',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerRecurringAmcScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.shield_outlined,
            iconColor: const Color(0xFF1976D2),
            title: 'Warranty & Revisits',
            subtitle: 'Inspect and resolve customer warranty claims',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerWarrantyRevisitsScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.health_and_safety_rounded,
            iconColor: FixKaroDesignSystem.successGreen,
            title: 'Insurance & Claims Center',
            subtitle: '₹5L accident policy, emergency cash & claim status',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerInsuranceClaimsScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.card_membership_rounded,
            iconColor: const Color(0xFF2563EB),
            title: 'Partner Benefits Hub',
            subtitle: 'Doctor teleconsult, fuel discounts & welfare grants',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerBenefitsHubScreen()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountSection(BuildContext context) {
    return FixKaroSectionCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCategoryHeader(context, title: 'Account & Device Settings', icon: Icons.tune_rounded, color: const Color(0xFF64748B)),
          ValueListenableBuilder<String>(
            valueListenable: FixKaroLocalization.instance.currentLanguageNotifier,
            builder: (context, currentLang, _) {
              return _buildMenuTile(
                context,
                icon: Icons.language_rounded,
                iconColor: FixKaroTheme.softFawn,
                title: FixKaroLocalization.tr('preferred_language'),
                subtitle: currentLang,
                onTap: () => _showLanguageBottomSheet(context),
              );
            },
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.record_voice_over_rounded,
            iconColor: const Color(0xFF3B82F6),
            title: 'Language & Voice Recognition',
            subtitle: 'Regional speech commands & voice assistant',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerLanguageVoiceScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.accessibility_new_rounded,
            iconColor: const Color(0xFF0D9488),
            title: 'Accessibility & Readability',
            subtitle: 'High contrast, large fonts & outdoor brightness',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerAccessibilityScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.system_update_rounded,
            iconColor: const Color(0xFF8B5CF6),
            title: 'App Updates & System Status',
            subtitle: 'Check app release version and connectivity state',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerAppStatusScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.security_rounded,
            iconColor: FixKaroDesignSystem.warningAmber,
            title: 'Active Devices & Security Sessions',
            subtitle: 'Manage signed-in devices & terminate sessions',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerSecuritySessionsScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.privacy_tip_outlined,
            iconColor: const Color(0xFF6366F1),
            title: 'Privacy & Data Control',
            subtitle: 'Telemetry permissions and background tracking audit',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerPrivacyControlScreen()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSupportSafetySection(BuildContext context) {
    return FixKaroSectionCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCategoryHeader(context, title: 'Support & Partner Safety', icon: Icons.health_and_safety_rounded, color: FixKaroDesignSystem.errorRose),
          _buildMenuTile(
            context,
            icon: Icons.emergency_rounded,
            iconColor: FixKaroDesignSystem.errorRose,
            title: 'Emergency SOS Protocol',
            subtitle: 'Instant GPS transmission to dispatch emergency desk',
            onTap: () => _showSosInfoDialog(context),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.help_outline_rounded,
            iconColor: const Color(0xFF0284C7),
            title: 'Support',
            subtitle: 'Raise partner inquiry or contact operational care',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerSupportScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.star_outline_rounded,
            iconColor: const Color(0xFFF59E0B),
            title: 'Ratings & Reviews',
            subtitle: 'Customer reviews, ratings breakdown & feedback',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerReviewsScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.feedback_rounded,
            iconColor: FixKaroTheme.softFawn,
            title: 'Give Feedback',
            subtitle: 'Submit suggestions & report field issues to operations',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerFeedbackScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.groups_rounded,
            iconColor: FixKaroDesignSystem.successGreen,
            title: 'Partner Community',
            subtitle: 'Official broadcasts, safety tips & partner achievements',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerCommunityScreen()),
            ),
          ),
        ],
      ),
    );
  }

  void _showSosInfoDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.emergency_rounded, color: FixKaroDesignSystem.errorRose),
            SizedBox(width: 8),
            Text('Safety & Emergency SOS'),
          ],
        ),
        content: const Text(
          'In any unsafe situation on-site, tap the red SOS button at the top-right of your screen to transmit your GPS coordinates immediately to our operations command team.\n\nFor police, medical, or fire emergencies, dial 112 immediately.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Understood')),
        ],
      ),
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

  void _confirmAccountDeletion(BuildContext context, WorkerRepository repository) {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Request Account Deletion'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Account deletion is blocked if you have active jobs or unpaid payouts/cash balance.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                labelText: 'Reason (Optional)',
                hintText: 'Tell us why you are leaving',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose),
            onPressed: () async {
              Navigator.of(dialogCtx).pop();
              final res = await repository.requestAccountDeletion(reason: reasonController.text.trim());
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    res != null
                        ? 'Account deletion request submitted for review.'
                        : 'Could not submit deletion request. Ensure no active jobs or pending payouts exist.',
                  ),
                ),
              );
            },
            child: const Text('Submit Request'),
          ),
        ],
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
