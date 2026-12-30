import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/widgets/legal_consent.dart';
import 'widgets/worker_emergency_sheet.dart';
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
import 'worker_accessibility_screen.dart';
import 'worker_reliability_screen.dart';
import 'worker_language_voice_screen.dart';
import 'worker_registration_screen.dart' show uploadWorkerPhoto;
import '../services/worker_photo_service.dart';
import '../services/worker_reliability_service.dart';
import 'worker_tax_document_screen.dart';
import '../../../core/config/admin_feature_flags.dart';

class WorkerProfileView extends StatefulWidget {
  const WorkerProfileView({super.key, required this.onLogout});

  final VoidCallback onLogout;

  @override
  State<WorkerProfileView> createState() => _WorkerProfileViewState();
}

class _WorkerProfileViewState extends State<WorkerProfileView> {
  bool _uploadingPhoto = false;

  /// Picks a photo, uploads it (kind `avatar`) and saves the returned URL on the profile. Says what happened.
  Future<void> _changePhoto(WorkerRepository repository) async {
    if (_uploadingPhoto) return;
    final messenger = ScaffoldMessenger.of(context);
    XFile? file;
    try {
      file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, maxHeight: 800, imageQuality: 85);
    } catch (_) {
      // Permission refused or the gallery failed: say so instead of nothing happening
      messenger.showSnackBar(SnackBar(content: Text(tr('avatar.profile_failed'))));
      return;
    }
    if (file == null || !mounted) return;
    final picked = file;
    setState(() => _uploadingPhoto = true);
    final (url, problem) = await uploadWorkerPhoto(repository, picked.path, (_) => WorkerPhotoService.bytesForUpload(picked, kind: 'avatar'));
    final saved = url != null && await repository.updateProfile(avatarUrl: url);
    if (!mounted) return;
    setState(() => _uploadingPhoto = false);
    // The upload's own reason when it was refused (too large, wrong type, uploads off), else the general one
    final key = saved ? 'avatar.profile_saved' : (problem != null ? '$problem.profile' : 'avatar.profile_failed');
    messenger.showSnackBar(SnackBar(content: Text(tr(key))));
  }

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
                  const SizedBox(height: 12),
                  // PV-03: privacy policy and terms in settings
                  const LegalLinks(),
                  const SizedBox(height: 12),

                  // Logout
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: FixKaroDesignSystem.errorRose,
                      side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.logout_rounded),
                    label: Text(tr('worker.profile.sign_out_from_partner')),
                    onPressed: () => _confirmLogout(context, repository),
                  ),
                  const SizedBox(height: 12),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: FixKaroTheme.mutedText,
                    ),
                    icon: const Icon(Icons.delete_forever_outlined, size: 18),
                    label: Text(tr('worker.profile.request_account_deletion')),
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
                bottom: 0,
                right: 0,
                child: Material(
                  color: FixKaroTheme.softFawn,
                  shape: const CircleBorder(),
                  child: InkWell(
                    key: const Key('worker_profile_photo_btn'),
                    customBorder: const CircleBorder(),
                    onTap: _uploadingPhoto ? null : () => _changePhoto(repository),
                    child: Padding(
                      // 48dp tap target
                      padding: const EdgeInsets.all(12),
                      child: _uploadingPhoto
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Icon(Icons.camera_alt_rounded, size: 18, color: Colors.white, semanticLabel: tr('avatar.change_photo')),
                    ),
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
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.verified_rounded, color: Color(0xFF3B82F6), size: 18),
                  const SizedBox(width: 4),
                  Flexible(child: Text(
                    tr('worker.profile.verified_specialist'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF3B82F6),
                    ),
                  )),
                ],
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
        label: tr('worker.common.select_services'),
        icon: Icons.handyman_outlined,
        onTap: () => _showEditProfileSheet(context, profile, repository),
      ));
    }
    if (profile.currentCity.isEmpty || profile.address.isEmpty) {
      missingItems.add((
        label: tr('worker.common.add_address_city'),
        icon: Icons.home_outlined,
        onTap: () => _showEditProfileSheet(context, profile, repository),
      ));
    }
    if (profile.serviceAreaCount == 0) {
      missingItems.add((
        label: tr('worker.profile.set_operating_areas'),
        icon: Icons.map_outlined,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const WorkerServiceAreasScreen()),
        ),
      ));
    }
    if (profile.verificationStatus != 'VERIFIED') {
      missingItems.add((
        label: tr('worker.profile.kyc_documents'),
        icon: Icons.badge_outlined,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const WorkerKycScreen()),
        ),
      ));
    }

    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tr('worker.common.profile_completion'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              Text(
                tr('worker.common.percent', {'percent': percent}),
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
          Text(
            tr('worker.profile.actionable_steps_to_reach'),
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
              Expanded(child: Text(
                tr('worker.profile.contact_information'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              )),
              TextButton.icon(
                icon: const Icon(Icons.edit_rounded, size: 14),
                label: Text(tr('worker.profile.edit')),
                onPressed: () => _showEditProfileSheet(context, profile, repository),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildInfoRow(
            context,
            Icons.phone_rounded,
            tr('worker.profile.field_phone'),
            profile.phone,
            onAdd: () => _showEditProfileSheet(context, profile, repository),
          ),
          const Divider(height: 20),
          _buildInfoRow(
            context,
            Icons.email_rounded,
            tr('worker.profile.field_email'),
            profile.email,
            onAdd: () => _showEditProfileSheet(context, profile, repository),
          ),
          const Divider(height: 20),
          _buildInfoRow(
            context,
            Icons.location_on_outlined,
            tr('worker.profile.field_address'),
            profile.address,
            onAdd: () => _showEditProfileSheet(context, profile, repository),
          ),
          const Divider(height: 20),
          _buildInfoRow(
            context,
            Icons.location_city_rounded,
            tr('worker.profile.field_city'),
            profile.currentCity,
            onAdd: () => _showEditProfileSheet(context, profile, repository),
          ),
          const Divider(height: 20),
          _buildInfoRow(
            context,
            Icons.pin_drop_outlined,
            tr('worker.profile.field_pincode'),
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
                isEmpty ? tr('worker.profile.not_added') : value,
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
            child: Text(tr('worker.profile.add'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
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
          Expanded(child: Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          )),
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
          _buildCategoryHeader(context, title: tr('worker.profile.professional_qualifications'), icon: Icons.badge_rounded, color: const Color(0xFF3B82F6)),
          _buildMenuTile(
            context,
            icon: Icons.handyman_outlined,
            iconColor: FixKaroTheme.softFawn,
            title: tr('worker.profile.skills_service_offerings'),
            subtitle: tr('worker.profile.selectedservices_registered_service_trades', {'selectedServices': profile.selectedServices.length}),
            onTap: () => _showEditProfileSheet(context, profile, WorkerRepository.instance),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.verified_rounded,
            iconColor: const Color(0xFF0D9488),
            title: tr('worker.profile.certificates'),
            subtitle: tr('worker.profile.trade_licenses_government_certifications'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerCertificatesScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.insights_rounded,
            iconColor: const Color(0xFF0284C7),
            title: tr('worker.profile.performance'),
            subtitle: tr('worker.profile.kpi_scorecard_acceptance_fulfillment'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerPerformanceScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.badge_outlined,
            iconColor: const Color(0xFF10B981),
            title: tr('worker.profile.kyc_identity'),
            subtitle: profile.isRegistrationComplete ? tr('worker.profile.verified_partner_aadhaar_pan') : tr('worker.profile.pending_document_approval'),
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
            title: tr('worker.profile.refer_earn_partner_rewards'),
            subtitle: tr('worker.profile.invite_technicians_and_earn'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerReferralsScreen()),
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
          _buildCategoryHeader(context, title: tr('worker.profile.field_operations_tools'), icon: Icons.build_circle_rounded, color: const Color(0xFF0284C7)),
          _buildMenuTile(
            context,
            icon: Icons.map_outlined,
            iconColor: const Color(0xFF10B981),
            title: tr('worker.common.service_areas'),
            subtitle: tr('worker.profile.operating_cities_localities_serviceable'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerServiceAreasScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.calendar_month_rounded,
            iconColor: const Color(0xFFF59E0B),
            title: tr('worker.profile.schedule'),
            subtitle: tr('worker.profile.manage_working_hours_calendar'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerScheduleCalendarScreen()),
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
          _buildCategoryHeader(context, title: tr('worker.profile.finance_ledger'), icon: Icons.account_balance_wallet_rounded, color: FixKaroDesignSystem.successGreen),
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
                label: Text(tr('worker.profile.view_financial_statement_request'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const WorkerEarningsPayoutScreen()),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (kWorkerTaxDocuments) _buildMenuTile(
            context,
            icon: Icons.receipt_long_rounded,
            iconColor: const Color(0xFF0D9488),
            title: tr('worker.common.tax_gst_document_center'),
            subtitle: tr('worker.profile.monthly_statements_tds_certificates'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerTaxDocumentScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.card_giftcard_rounded,
            iconColor: const Color(0xFFF59E0B),
            title: tr('worker.profile.incentives'),
            subtitle: tr('worker.profile.milestone_target_bonuses_weekly'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerIncentivesScreen()),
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
          _buildCategoryHeader(context, title: tr('worker.profile.account_device_settings'), icon: Icons.tune_rounded, color: const Color(0xFF64748B)),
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
            title: tr('worker.profile.language_voice_recognition'),
            subtitle: tr('worker.profile.regional_speech_commands_voice'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerLanguageVoiceScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.accessibility_new_rounded,
            iconColor: const Color(0xFF0D9488),
            title: tr('worker.profile.accessibility_readability'),
            subtitle: tr('worker.profile.high_contrast_large_fonts'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerAccessibilityScreen()),
            ),
          ),
          const Divider(height: 1),
          if (WorkerReliabilityService.instance.isSupported) ...[
            _buildMenuTile(
              context,
              icon: Icons.notifications_active_rounded,
              iconColor: FixKaroDesignSystem.warningAmber,
              title: tr('worker.reliability.title'),
              subtitle: tr('worker.reliability.profile_subtitle'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const WorkerReliabilityScreen()),
              ),
            ),
            const Divider(height: 1),
          ],
          _buildMenuTile(
            context,
            icon: Icons.security_rounded,
            iconColor: FixKaroDesignSystem.warningAmber,
            title: tr('worker.profile.active_devices_security_sessions'),
            subtitle: tr('worker.profile.manage_signed_in_devices'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerSecuritySessionsScreen()),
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
          _buildCategoryHeader(context, title: tr('worker.profile.support_partner_safety'), icon: Icons.health_and_safety_rounded, color: FixKaroDesignSystem.errorRose),
          _buildMenuTile(
            context,
            icon: Icons.emergency_rounded,
            iconColor: FixKaroDesignSystem.errorRose,
            title: tr('worker.profile.emergency_sos_protocol'),
            subtitle: tr('worker.profile.instant_gps_transmission_to'),
            onTap: () => showWorkerEmergencySheet(context),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.help_outline_rounded,
            iconColor: const Color(0xFF0284C7),
            title: tr('worker.profile.support'),
            subtitle: tr('worker.profile.raise_partner_inquiry_or'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerSupportScreen()),
            ),
          ),
          const Divider(height: 1),
          _buildMenuTile(
            context,
            icon: Icons.star_outline_rounded,
            iconColor: const Color(0xFFF59E0B),
            title: tr('worker.profile.ratings_reviews'),
            subtitle: tr('worker.profile.customer_reviews_ratings_breakdown'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerReviewsScreen()),
            ),
          ),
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
                          FixKaroLocalization.instance.setLanguage(lang, saveToProfile: false);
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
    var savingProfile = false;
    String? profileError;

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
                  tr('worker.profile.edit_profile'),
                  style: Theme.of(bottomCtx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                FixKaroInputField(
                  controller: nameController,
                  label: tr('worker.common.full_name'),
                  hintText: tr('worker.profile.your_legal_name'),
                  validator: WorkerValidators.validateName,
                ),
                const SizedBox(height: 12),
                FixKaroInputField(
                  controller: phoneController,
                  label: tr('worker.common.mobile_number'),
                  hintText: tr('worker.common.10_digit_number'),
                  prefixText: '+91 ',
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
                const SizedBox(height: 12),
                FixKaroInputField(
                  controller: emailController,
                  label: tr('worker.common.email_address'),
                  hintText: tr('worker.common.name_example_com'),
                  keyboardType: TextInputType.emailAddress,
                  validator: WorkerValidators.validateEmail,
                ),
                const SizedBox(height: 12),
                FixKaroInputField(
                  controller: addressController,
                  label: tr('worker.common.address'),
                  hintText: tr('worker.common.house_no_street_locality'),
                ),
                const SizedBox(height: 12),
                FixKaroInputField(
                  controller: cityController,
                  label: tr('worker.common.city'),
                  hintText: tr('worker.profile.service_city'),
                ),
                const SizedBox(height: 12),
                FixKaroInputField(
                  controller: pincodeController,
                  label: tr('worker.common.pincode'),
                  hintText: tr('worker.common.6_digit_pincode'),
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
                const SizedBox(height: 16),
                Text(
                  tr('worker.profile.services'),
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
                if (profileError != null) ...[
                  const SizedBox(height: 12),
                  Text(profileError!, key: const Key('worker_profile_save_error'),
                      style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 13)),
                ],
                const SizedBox(height: 20),
                ElevatedButton(
                  key: const Key('worker_profile_save'),
                  onPressed: savingProfile
                      ? null
                      : () async {
                          final messenger = ScaffoldMessenger.of(context);
                          setSheetState(() {
                            savingProfile = true;
                            profileError = null;
                          });
                          // Wait for the server: "updated" only when it really is
                          final saved = await repository.updateProfile(
                            name: nameController.text.trim(),
                            phone: phoneController.text.trim(),
                            email: emailController.text.trim(),
                            address: addressController.text.trim(),
                            city: cityController.text.trim(),
                            pincode: pincodeController.text.trim(),
                            selectedServices: selectedServices.toList(),
                          );
                          if (!bottomCtx.mounted) return;
                          if (!saved) {
                            setSheetState(() {
                              savingProfile = false;
                              profileError = tr('profile.not_saved_on_server');
                            });
                            return;
                          }
                          Navigator.of(bottomCtx).pop();
                          messenger.showSnackBar(
                            SnackBar(content: Text(tr('worker.profile.profile_updated_successfully'))),
                          );
                        },
                  child: savingProfile
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(tr('worker.profile.save_changes')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmAccountDeletion(BuildContext context, WorkerRepository repository) async {
    final messenger = ScaffoldMessenger.of(context);
    final deleted = await showDialog<bool>(
      context: context,
      builder: (_) => WorkerAccountDeletionDialog(repository: repository),
    );
    if (deleted == true && messenger.mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text(tr('worker.profile.account_deletion_request_submitted'))),
      );
    }
  }

  void _confirmLogout(BuildContext context, WorkerRepository repository) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(tr('worker.profile.confirm_sign_out')),
        content: Text(
          tr('worker.profile.you_will_be_signed'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(tr('worker.common.cancel')),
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
            child: Text(tr('worker.profile.sign_out')),
          ),
        ],
      ),
    );
  }
}



enum _WorkerDeletionStatus {
  none,
  pending,
  cancelled,
  completed;

  static _WorkerDeletionStatus? fromServer(Object? status) => switch (status) {
    'NONE' => none,
    'PENDING' => pending,
    'CANCELLED' => cancelled,
    'COMPLETED' => completed,
    _ => null,
  };
}

class WorkerAccountDeletionDialog extends StatefulWidget {
  const WorkerAccountDeletionDialog({super.key, required this.repository});

  final WorkerRepository repository;

  @override
  State<WorkerAccountDeletionDialog> createState() => _WorkerAccountDeletionDialogState();
}

class _WorkerAccountDeletionDialogState extends State<WorkerAccountDeletionDialog> {
  final _reason = TextEditingController();
  _WorkerDeletionStatus? _status;
  String? _error;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final response = await widget.repository.fetchAccountDeletionStatus();
    if (!mounted) return;
    setState(() {
      _status = _WorkerDeletionStatus.fromServer(response?['status']);
      _loading = false;
    });
  }

  Future<void> _cancelRequest() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final cancelled = await widget.repository.cancelAccountDeletion();
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (cancelled) {
        _status = _WorkerDeletionStatus.cancelled;
      } else {
        _error = tr('worker.profile.deletion_cancel_failed');
      }
    });
  }

  Future<void> _deleteAccount() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final problem = await widget.repository.requestAccountDeletion(reason: _reason.text.trim());
    if (!mounted) return;
    if (problem == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _error = problem.isEmpty ? tr('worker.profile.could_not_submit_deletion') : problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final canDelete = _status == _WorkerDeletionStatus.none || _status == _WorkerDeletionStatus.cancelled;
    final statusText = switch (_status) {
      _WorkerDeletionStatus.pending => tr('worker.profile.deletion_pending'),
      _WorkerDeletionStatus.cancelled => tr('worker.profile.deletion_cancelled'),
      _WorkerDeletionStatus.completed => tr('worker.profile.account_deletion_request_submitted'),
      _ => null,
    };
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: Text(tr('worker.profile.request_account_deletion')),
        scrollable: true,
        content: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_status == null) Text(tr('worker.profile.deletion_status_unavailable')),
                  if (statusText != null) Text(statusText),
                  if (canDelete) ...[
                    Text(tr('worker.profile.account_deletion_is_blocked')),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _reason,
                      enabled: !_saving,
                      decoration: InputDecoration(labelText: tr('worker.profile.reason_optional')),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(_error!, style: const TextStyle(color: FixKaroDesignSystem.errorRose)),
                  ],
                ],
              ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: Text(tr('worker.common.cancel')),
          ),
          if (!_loading && _status == null)
            TextButton(onPressed: _loadStatus, child: Text(tr('worker.common.retry'))),
          if (!_loading && _status == _WorkerDeletionStatus.pending)
            TextButton(
              onPressed: _saving ? null : _cancelRequest,
              child: Text(tr('worker.profile.cancel_deletion_request')),
            ),
          if (!_loading && canDelete)
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose),
              onPressed: _saving ? null : _deleteAccount,
              child: Text(tr('worker.profile.submit_request')),
            ),
        ],
      ),
    );
  }
}
