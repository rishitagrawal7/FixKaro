import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../../core/config/admin_feature_flags.dart';
import '../../../core/design_system/admin_editorial_theme.dart';
import 'admin_login_view.dart';
import 'admin_notification_bell_dialog.dart';
import 'admin_b15_ops_views.dart';
import 'admin_b17_ops_views.dart';
import 'admin_b17_platform_views.dart';
import 'widgets/admin_not_found_view.dart';
import 'admin_production_server_deployment_view.dart';
import 'admin_postgres_redis_activation_view.dart';
import 'admin_payment_activation_workflow_view.dart';
import 'admin_communication_activation_workflow_view.dart';
import 'admin_maps_activation_workflow_view.dart';
import 'admin_domain_dns_ssl_golive_view.dart';
import 'admin_real_device_smoke_testing_view.dart';
import 'admin_security_assessment_pentest_view.dart';
import 'admin_first_city_golive_command_view.dart';

import 'admin_data_migration_seeding_view.dart';
import 'admin_database_performance_view.dart';
import 'admin_api_traffic_rate_limit_view.dart';
import 'admin_data_quality_integrity_view.dart';
import 'admin_cache_queue_management_view.dart';
import 'admin_api_versioning_compatibility_view.dart';
import 'admin_search_performance_index_view.dart';
import 'admin_file_security_scanning_view.dart';
import 'admin_cloud_cost_optimization_view.dart';

import 'admin_service_waitlist_view.dart';
import 'admin_intelligent_dispatch_view.dart';
import 'admin_customer_safety_sos_view.dart';
import 'admin_omnichannel_communication_view.dart';
import 'admin_financial_settlement_view.dart';
import 'admin_platform_intelligence_decision_view.dart';
import 'admin_worker_asset_equipment_view.dart';
import 'admin_tax_reconciliation_view.dart';
import 'admin_contracts_view.dart';
import 'admin_developer_portal_view.dart';
import 'admin_localization_view.dart';
import 'admin_referrals_growth_view.dart';
import 'admin_amc_subscriptions_view.dart';
import 'admin_marketplace_intelligence_view.dart';
import 'admin_trust_verification_view.dart';
import 'admin_release_governance_view.dart';
import 'admin_ai_copilot_view.dart';
import 'admin_data_pipeline_view.dart';
import 'admin_incident_response_view.dart';
import 'admin_environment_secrets_view.dart';
import 'admin_database_migration_view.dart';
import 'admin_backup_restore_verification_view.dart';
import 'admin_load_stress_testing_view.dart';
import 'admin_security_audit_compliance_view.dart';
import 'admin_domain_ssl_gateway_view.dart';
import 'admin_release_validation_view.dart';
import 'admin_incident_alert_automation_view.dart';
import 'admin_production_launch_control_view.dart';
import 'admin_legal_regulatory_launch_view.dart';
import 'admin_mobile_appstore_release_view.dart';
import 'admin_provider_activation_certification_view.dart';
import 'admin_onboarding_optimization_view.dart';
import 'admin_unit_economics_control_view.dart';
import 'admin_customer_churn_intelligence_view.dart';
import 'admin_worker_retention_performance_view.dart';
import 'admin_self_service_automation_view.dart';
import 'admin_customer_acquisition_engine_view.dart';
import 'admin_customer_lifecycle_automation_view.dart';
import 'admin_worker_supply_acquisition_view.dart';
import 'admin_pricing_promotion_optimization_view.dart';
import 'admin_customer_wallet_ledger_view.dart';
import 'admin_worker_earnings_incentive_view.dart';
import 'admin_membership_benefits_optimization_view.dart';
import 'admin_marketplace_capacity_simulation_view.dart';
import 'admin_executive_kpi_command_view.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_logo.dart';
import '../data/admin_repository.dart';

import 'admin_tasks_approvals_view.dart';
import 'admin_issues_escalations_view.dart';
import 'admin_workers_hub_view.dart';
import 'admin_customers_hub_view.dart';
import 'admin_services_hub_view.dart';
import 'admin_settings_hub_view.dart';
import 'admin_announcements_view.dart';
import 'admin_approval_engine_view.dart';
import 'admin_audit_logs_view.dart';
import 'admin_automation_view.dart';
import 'admin_bookings_center_view.dart';
import 'admin_customer_crm_view.dart';
import 'admin_money_hub_view.dart';
import 'admin_dashboard_view.dart';
import 'admin_disputes_incidents_view.dart';
import 'admin_kyc_review_view.dart';
import 'admin_live_dispatch_board_view.dart';
import 'admin_loyalty_center_view.dart';
import 'admin_operations_queue_view.dart';
import 'admin_quality_intelligence_view.dart';
import 'admin_report_export_view.dart';
import 'admin_security_risk_view.dart';
import 'admin_attendance_view.dart';
import 'admin_service_area_view.dart';
import 'admin_staff_view.dart';
import 'admin_support_inbox_view.dart';
import 'admin_system_health_view.dart';
import 'admin_warranty_view.dart';
import 'admin_business_intelligence_view.dart';
import 'admin_workforce_capacity_view.dart';
import 'admin_review_moderation_view.dart';
import 'admin_communications_view.dart';
import 'admin_content_manager_view.dart';
import 'admin_data_governance_view.dart';
import 'admin_feature_flags_view.dart';
import 'admin_b16_app_control_view.dart';
import 'admin_app_coverage_view.dart';
import 'admin_view_as_preview_view.dart';
import 'admin_sla_escalation_view.dart';
import 'admin_revenue_leakage_view.dart';
import 'admin_task_workflow_view.dart';
import 'admin_integration_control_view.dart';
import 'admin_webhook_event_view.dart';
import 'admin_communication_campaign_view.dart';
import 'admin_document_vault_view.dart';
import 'admin_business_forecasting_view.dart';
import 'admin_partner_accounts_view.dart';
import 'admin_disaster_recovery_view.dart';
import 'admin_subscription_management_view.dart';
import 'admin_worker_recruitment_view.dart';
import 'admin_worker_training_view.dart';
import 'admin_procurement_cost_view.dart';
import 'admin_multi_city_branch_view.dart';
import 'admin_recovery_view.dart';
import 'admin_worker_incentives_view.dart';
import 'admin_external_partner_view.dart';
import 'admin_data_import_view.dart';
import 'admin_change_management_view.dart';
import 'admin_cost_planning_view.dart';

enum AdminNavSection {
  dashboard,
  queue,
  health,
  dispatchBoard,
  supportInbox,
  announcements,
  reports,
  loyaltyCenter,
  operationsAutomation,
  customerCrm,
  supplierVendor,
  qualityIntelligence,
  approvalEngine,
  workers,
  kyc,
  bookings,
  dispatch,
  payments,
  payouts,
  customers,
  disputes,
  incidents,
  services,
  staff,
  inventory,
  inventoryOps,
  attendance,
  warranty,
  serviceAreas,
  auditLogs,
  settings,
  securityRisk,
  businessIntelligence,
  workforceCapacity,
  pricingEconomics,
  dataGovernance,
  featureFlags,
  slaEscalations,
  revenueLeakage,
  taskWorkflow,
  integrationControl,
  webhookEvent,
  communicationCampaign,
  refundPolicy,
  documentVault,
  opsCommand,
  businessForecasting,
  partnerAccounts,
  disasterRecovery,
  subscriptionManagement,
  workerRecruitment,
  workerTraining,
  procurementCost,
  multiCityBranch,
  serviceRecovery,
  workerIncentives,
  externalPartner,
  dataImport,
  changeManagement,
  operationalCostPlanning,
  knowledgeSop,
  aiCopilot,
  dataPipeline,
  incidentResponse,
  contracts,
  developerPortal,
  localization,
  referralsGrowth,
  amcSubscriptions,
  marketplaceIntelligence,
  trustVerification,
  releaseGovernance,
  taxReconciliation,
  serviceWaitlist,
  intelligentDispatch,
  customerSafetySos,
  omnichannelCommunication,
  financialSettlement,
  enterpriseB2b,
  platformIntelligenceDecision,
  workerAssetEquipment,
  environmentSecrets,
  databaseMigration,
  backupRestoreVerification,
  loadStressTesting,
  securityAuditCompliance,
  domainSslGateway,
  releaseValidation,
  incidentAlertAutomation,
  productionLaunchControl,
  legalRegulatoryLaunch,
  mobileAppStoreRelease,
  providerActivationCertification,
  onboardingOptimization,
  unitEconomicsControl,
  launchCityCommand,
  customerChurnIntelligence,
  workerRetentionPerformance,
  selfServiceAutomation,
  marketingAttributionGrowth,

  customerAcquisitionEngine,
  customerLifecycleAutomation,
  workerSupplyAcquisition,
  pricingPromotionOptimization,
  customerWalletLedger,
  workerEarningsIncentive,
  serviceQualityAssurance,
  membershipBenefitsOptimization,
  marketplaceCapacitySimulation,
  executiveKpiCommand,

  dataMigrationSeeding,
  databasePerformanceCenter,
  apiTrafficRateLimit,
  dataQualityIntegrity,
  cacheQueueManagement,
  apiVersioningCompatibility,
  searchPerformanceIndex,
  fileSecurityScanning,
  auditLogIntegrityCenter,
  cloudCostOptimization,

  productionServerDeployment,
  postgresRedisActivation,
  paymentActivationWorkflow,
  communicationActivationWorkflow,
  mapsActivationWorkflow,
  domainDnsSslGolive,
  realDeviceSmokeTesting,
  securityAssessmentPentest,
  firstCityGoliveCommand,
  banners,
  notifications,
  reviews,
  coupons,
  cashCollection,
  issuesEscalations,
  tasksApprovals,

  // B16 App Control
  appCoverage,
  appControlPanel,
  versionsAndPlatforms,
  cmsAndSeo,
  workerConductLadder,
  deviceIntegrity,
  eventTracking,
  leakageDetection,
  cityLaunchManager,
  incidentBannerManager,
  damageClaimsQueue,
  viewAsUser,
  workerOnboardingConfig,
  // B17 Extended App Control
  checkoutBookingFlags,
  trustDisplayRules,
  jobOfferEngine,
  earningsWithdrawals,
  workerSafetyConfig,
  workerContent,
  integrationsHealth,
  schedulerJobs,
  configLifecycle,
  discoveryAndRobots,
}

class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  final AdminRepository _repository = AdminRepository.instance;
  AdminNavSection _selectedSection = AdminNavSection.dashboard;
  bool _sidebarCollapsed = false;
  final TextEditingController _searchController = TextEditingController();
  Timer? _routeCheckTimer;
  String _lastFrag = '';

  void _checkFragment() {
    final rawFrag = Uri.base.fragment;
    if (rawFrag == _lastFrag) return;
    _lastFrag = rawFrag;
    final frag = rawFrag.toLowerCase().replaceAll('-', '_').replaceAll('/', '');
    if (frag.isNotEmpty) {
      for (final s in AdminNavSection.values) {
        final sName = s.name.toLowerCase();
        if (sName == frag ||
            sName == frag.replaceAll('_', '') ||
            (frag.contains('cost') &&
                s == AdminNavSection.operationalCostPlanning) ||
            (frag.contains('pipeline') && s == AdminNavSection.dataPipeline) ||
            (frag == 'kyc' && s == AdminNavSection.kyc) ||
            (frag == 'bookings' && s == AdminNavSection.bookings) ||
            (frag == 'payments' && s == AdminNavSection.payments) ||
            (frag == 'customers' && s == AdminNavSection.customers) ||
            (frag == 'inventory' && s == AdminNavSection.inventory) ||
            (frag == 'attendance' && s == AdminNavSection.attendance) ||
            (frag.contains('task') && s == AdminNavSection.tasksApprovals) ||
            (frag.contains('approval') &&
                s == AdminNavSection.tasksApprovals) ||
            (frag.contains('issue') &&
                s == AdminNavSection.issuesEscalations) ||
            (frag.contains('escalat') &&
                s == AdminNavSection.issuesEscalations) ||
            (frag.contains('cash') && s == AdminNavSection.cashCollection) ||
            (frag.contains('coupon') && s == AdminNavSection.coupons) ||
            (frag.contains('promo') && s == AdminNavSection.coupons) ||
            (frag.contains('review') && s == AdminNavSection.reviews) ||
            (frag.contains('rating') && s == AdminNavSection.reviews) ||
            (frag.contains('notif') && s == AdminNavSection.notifications) ||
            (frag.contains('banner') && s == AdminNavSection.banners) ||
            (frag.contains('audit') && s == AdminNavSection.auditLogs)) {
          if (_selectedSection != s && mounted) {
            setState(() => _selectedSection = s);
          }
          break;
        }
      }
    }
  }

  void _onAdminCtxChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _repository.adminContextNotifier.addListener(_onAdminCtxChanged);
    _checkFragment();
    if (kIsWeb) {
      _routeCheckTimer = Timer.periodic(
        const Duration(milliseconds: 200),
        (_) => _checkFragment(),
      );
    }
    _repository.restoreSession();
  }

  @override
  void dispose() {
    _repository.adminContextNotifier.removeListener(_onAdminCtxChanged);
    _routeCheckTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleLogout() async {
    await _repository.logout();
    if (!mounted) return;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AdminUser?>(
      valueListenable: _repository.currentAdminNotifier,
      builder: (context, admin, _) {
        if (!_repository.isAuthenticatedNotifier.value && admin == null) {
          return const AdminLoginView();
        }

        final role = (admin?.role ?? 'ADMIN').toUpperCase();
        final adminCtx = _repository.adminContextNotifier.value;
        final perms = Set<String>.from(adminCtx?.permissions ?? []);
        final isSuper = adminCtx?.isSuperAdmin == true || role == 'SUPER_ADMIN';

        bool canAccess(String module) {
          if (isSuper || perms.contains('*')) return true;
          if (perms.contains('$module:view') ||
              perms.contains('$module:create') ||
              perms.contains('$module:edit') ||
              perms.contains('$module:approve') ||
              perms.contains('$module:export')) {
            return true;
          }
          // Legacy mappings
          if (module == 'dashboard' &&
              (perms.isNotEmpty ||
                  role == 'FINANCE' ||
                  role == 'OPS' ||
                  role == 'SUPPORT' ||
                  role == 'CONTENT' ||
                  role == 'ADMIN'))
            return true;
          if (module == 'bookings' &&
              (perms.contains('bookings:view') || role == 'OPS'))
            return true;
          if (module == 'dispatch' &&
              (perms.contains('bookings:assign') || role == 'OPS'))
            return true;
          if (module == 'workers' &&
              (perms.contains('workers:view') || role == 'OPS'))
            return true;
          if (module == 'customers' &&
              (perms.contains('customers:view') || role == 'OPS'))
            return true;
          if (module == 'services' &&
              (perms.contains('services:manage') ||
                  role == 'OPS' ||
                  role == 'CONTENT'))
            return true;
          if (module == 'payments' &&
              (role == 'FINANCE' || perms.contains('payments:view')))
            return true;
          if (module == 'payouts' &&
              (role == 'FINANCE' || perms.contains('workers:payouts')))
            return true;
          if (module == 'cash_collection' && (role == 'FINANCE')) return true;
          if (module == 'coupons' && (role == 'FINANCE')) return true;
          if (module == 'support' && (role == 'SUPPORT' || role == 'OPS'))
            return true;
          if (module == 'reviews' && (role == 'SUPPORT' || role == 'OPS'))
            return true;
          if (module == 'notifications' && (role == 'CONTENT' || role == 'OPS'))
            return true;
          if (module == 'banners' && (role == 'CONTENT')) return true;
          if (module == 'audit_logs' &&
              (role == 'FINANCE' || perms.contains('audit:view')))
            return true;
          if (module == 'staff' && (role == 'ADMIN' || isSuper)) return true;
          if (module == 'settings' && (role == 'ADMIN' || isSuper)) return true;
          return role == 'ADMIN';
        }

        final screenWidth = MediaQuery.of(context).size.width;
        final isAutoCollapsed = screenWidth < 700;
        final isCollapsed = _sidebarCollapsed || isAutoCollapsed;

        return Theme(
          data: AdminEditorialTheme.darkTheme,
          child: Scaffold(
            backgroundColor: const Color(0xFF08080A),
            body: Row(
              children: [
                // ─── LEFT SIDEBAR ──────────────────────────────────────────
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: isCollapsed ? 72 : 260,
                  decoration: const BoxDecoration(
                    color: Color(0xFF0D0E12),
                    border: Border(right: BorderSide(color: Color(0xFF1E1F24))),
                  ),
                  child: Column(
                    children: [
                      // Brand Header
                      Container(
                        height: 74,
                        padding: EdgeInsets.symmetric(
                          horizontal: isCollapsed ? 12 : 18,
                        ),
                        alignment: Alignment.centerLeft,
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: Color(0xFF1E1F24)),
                          ),
                        ),
                        child: Row(
                          children: [
                            const FixKaroLogo.squircle(height: 38, width: 38),
                            if (!isCollapsed) ...[
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      'FixKaro Admin',
                                      style: TextStyle(
                                        color: Color(0xFFD5B572),
                                        fontWeight: FontWeight.w900,
                                        fontSize: 14,
                                        letterSpacing: 1.2,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      'Operations Console',
                                      style: TextStyle(
                                        color: Color(0xFF71717A),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 1.0,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                key: const Key('admin_sidebar_collapse_btn'),
                                icon: const Icon(
                                  Icons.menu_open_rounded,
                                  color: Color(0xFF71717A),
                                  size: 18,
                                ),
                                tooltip: 'Collapse Sidebar',
                                onPressed: () => setState(
                                  () => _sidebarCollapsed = !_sidebarCollapsed,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      // Navigation Groups (6 Launch Groups with Role-Based Access)
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          children: [
                            // ── Granular Access Permission Checks ──
                            // Operations
                            if (canAccess('dashboard') ||
                                canAccess('bookings') ||
                                canAccess('dispatch')) ...[
                              _buildGroupHeader('OPERATIONS', isCollapsed),
                              if (canAccess('dashboard'))
                                _buildNavItem(
                                  AdminNavSection.dashboard,
                                  'Dashboard',
                                  Icons.dashboard_rounded,
                                  isCollapsed,
                                ),
                              if (canAccess('bookings'))
                                _buildNavItem(
                                  AdminNavSection.bookings,
                                  'Live Bookings',
                                  Icons.assignment_rounded,
                                  isCollapsed,
                                ),
                              if (canAccess('dispatch'))
                                _buildNavItem(
                                  AdminNavSection.dispatchBoard,
                                  'Dispatch Board',
                                  Icons.alt_route_rounded,
                                  isCollapsed,
                                ),
                              if (canAccess('bookings'))
                                _buildNavItem(
                                  AdminNavSection.tasksApprovals,
                                  'Tasks & Approvals',
                                  Icons.task_alt_rounded,
                                  isCollapsed,
                                ),
                              if (canAccess('disputes'))
                                _buildNavItem(
                                  AdminNavSection.issuesEscalations,
                                  'Issues & Escalations',
                                  Icons.report_problem_rounded,
                                  isCollapsed,
                                ),
                            ],

                            // People
                            if (canAccess('workers') ||
                                canAccess('customers')) ...[
                              _buildGroupHeader('PEOPLE', isCollapsed),
                              if (canAccess('workers'))
                                _buildNavItem(
                                  AdminNavSection.workers,
                                  'Workers',
                                  Icons.engineering_rounded,
                                  isCollapsed,
                                ),
                              if (canAccess('customers'))
                                _buildNavItem(
                                  AdminNavSection.customers,
                                  'Customers',
                                  Icons.people_alt_rounded,
                                  isCollapsed,
                                ),
                            ],

                            // Money
                            if (canAccess('payments') ||
                                canAccess('payouts') ||
                                canAccess('cash_collection') ||
                                canAccess('coupons')) ...[
                              _buildGroupHeader('MONEY', isCollapsed),
                              if (canAccess('payments'))
                                _buildNavItem(
                                  AdminNavSection.payments,
                                  'Payments & Ledger',
                                  Icons.receipt_long_rounded,
                                  isCollapsed,
                                ),
                              if (canAccess('payouts'))
                                _buildNavItem(
                                  AdminNavSection.payouts,
                                  'Worker Payouts',
                                  Icons.account_balance_wallet_rounded,
                                  isCollapsed,
                                ),
                              if (canAccess('cash_collection'))
                                _buildNavItem(
                                  AdminNavSection.cashCollection,
                                  'Cash Collection',
                                  Icons.payments_rounded,
                                  isCollapsed,
                                ),
                              if (canAccess('coupons'))
                                _buildNavItem(
                                  AdminNavSection.coupons,
                                  'Coupons & Promos',
                                  Icons.confirmation_number_rounded,
                                  isCollapsed,
                                ),
                            ],

                            // Catalog
                            if (canAccess('services')) ...[
                              _buildGroupHeader('CATALOG', isCollapsed),
                              _buildNavItem(
                                AdminNavSection.services,
                                'Services',
                                Icons.category_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.serviceAreas,
                                'Service Areas',
                                Icons.map_rounded,
                                isCollapsed,
                              ),
                            ],

                            // Engagement
                            if (canAccess('support') ||
                                canAccess('reviews') ||
                                canAccess('notifications') ||
                                canAccess('banners')) ...[
                              _buildGroupHeader('ENGAGEMENT', isCollapsed),
                              if (canAccess('support'))
                                _buildNavItem(
                                  AdminNavSection.supportInbox,
                                  'Support Inbox',
                                  Icons.support_agent_rounded,
                                  isCollapsed,
                                ),
                              if (canAccess('reviews'))
                                _buildNavItem(
                                  AdminNavSection.reviews,
                                  'Reviews & Ratings',
                                  Icons.star_rate_rounded,
                                  isCollapsed,
                                ),
                              if (canAccess('notifications'))
                                _buildNavItem(
                                  AdminNavSection.notifications,
                                  'Notifications',
                                  Icons.notifications_active_rounded,
                                  isCollapsed,
                                ),
                              if (canAccess('banners'))
                                _buildNavItem(
                                  AdminNavSection.banners,
                                  'Banners & Content',
                                  Icons.view_carousel_rounded,
                                  isCollapsed,
                                ),
                            ],

                            // App Control (B16)
                            if (canAccess('app_config') ||
                                canAccess('settings')) ...[
                              _buildGroupHeader('APP CONTROL', isCollapsed),
                              _buildNavItem(
                                AdminNavSection.appCoverage,
                                'App Coverage Map',
                                Icons.fact_check_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.appControlPanel,
                                'App Control Panel',
                                Icons.tune_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.versionsAndPlatforms,
                                'Versions & Platforms',
                                Icons.system_update_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.cmsAndSeo,
                                'CMS & SEO',
                                Icons.article_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.workerConductLadder,
                                'Conduct Ladder',
                                Icons.gavel_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.deviceIntegrity,
                                'Device Integrity',
                                Icons.phonelink_lock_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.eventTracking,
                                'Event Tracking',
                                Icons.analytics_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.leakageDetection,
                                'Leakage Detection',
                                Icons.shield_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.cityLaunchManager,
                                'City Launch',
                                Icons.location_city_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.incidentBannerManager,
                                'Incident Banners',
                                Icons.campaign_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.damageClaimsQueue,
                                'Damage Claims',
                                Icons.assignment_late_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.viewAsUser,
                                'View As User',
                                Icons.visibility_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.workerOnboardingConfig,
                                'Worker Onboarding Config',
                                Icons.how_to_reg_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.checkoutBookingFlags,
                                'Checkout & Booking Rules',
                                Icons.rule_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.trustDisplayRules,
                                'Trust Display Rules',
                                Icons.verified_user_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.jobOfferEngine,
                                'Job Offer Engine',
                                Icons.work_history_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.earningsWithdrawals,
                                'Earnings & Withdrawals',
                                Icons.account_balance_wallet_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.workerSafetyConfig,
                                'Worker Safety & SOS',
                                Icons.health_and_safety_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.workerContent,
                                'Worker Content & SOPs',
                                Icons.video_library_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.integrationsHealth,
                                'Integrations Health',
                                Icons.hub_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.schedulerJobs,
                                'Scheduler Jobs',
                                Icons.schedule_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.configLifecycle,
                                'Config Lifecycle',
                                Icons.published_with_changes_rounded,
                                isCollapsed,
                              ),
                              _buildNavItem(
                                AdminNavSection.discoveryAndRobots,
                                'Discovery & Robots',
                                Icons.travel_explore_rounded,
                                isCollapsed,
                              ),
                            ],

                            // System
                            if (canAccess('settings') ||
                                canAccess('staff') ||
                                canAccess('roles') ||
                                canAccess('audit_logs')) ...[
                              _buildGroupHeader('SYSTEM', isCollapsed),
                              if (canAccess('settings')) ...[
                                _buildNavItem(
                                  AdminNavSection.settings,
                                  'Settings',
                                  Icons.tune_rounded,
                                  isCollapsed,
                                ),
                                _buildNavItem(
                                  AdminNavSection.featureFlags,
                                  'Feature Flags',
                                  Icons.flag_rounded,
                                  isCollapsed,
                                ),
                              ],
                              if (canAccess('staff') || canAccess('roles'))
                                _buildNavItem(
                                  AdminNavSection.staff,
                                  'Staff & Roles',
                                  Icons.security_rounded,
                                  isCollapsed,
                                ),
                              if (canAccess('audit_logs'))
                                _buildNavItem(
                                  AdminNavSection.auditLogs,
                                  'Audit Logs',
                                  Icons.history_edu_rounded,
                                  isCollapsed,
                                ),
                            ],
                          ],
                        ),
                      ),

                      // Footer Profile & Logout
                      Container(
                        padding: EdgeInsets.all(isCollapsed ? 12 : 16),
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: Color(0xFF1F2937)),
                          ),
                        ),
                        child: () {
                          final ctx = _repository.adminContextNotifier.value;
                          final displayName =
                              (ctx?.fullName ??
                              ctx?.name ??
                              admin?.name ??
                              'Admin');
                          final displayRole =
                              (ctx?.isSuperAdmin == true ||
                                  admin?.isSuperAdmin == true)
                              ? 'SUPER_ADMIN'
                              : (ctx?.role ?? admin?.role ?? 'ADMIN');
                          final initial = displayName.isNotEmpty
                              ? displayName[0].toUpperCase()
                              : 'A';
                          return Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1E293B),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: const Color(0xFF334155),
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    initial,
                                    style: const TextStyle(
                                      color: Color(0xFF60A5FA),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              ),
                              if (!isCollapsed) ...[
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        displayName,
                                        key: const Key(
                                          'admin_sidebar_profile_name',
                                        ),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Container(
                                        margin: const EdgeInsets.only(top: 2),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1,
                                        ),
                                        key: const Key(
                                          'admin_sidebar_role_badge',
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF1E293B),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          displayRole,
                                          style: const TextStyle(
                                            color: Color(0xFF94A3B8),
                                            fontSize: 9,
                                            fontWeight: FontWeight.bold,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  key: const Key('admin_sidebar_logout_btn'),
                                  icon: const Icon(
                                    Icons.logout_rounded,
                                    color: Color(0xFF94A3B8),
                                    size: 18,
                                  ),
                                  tooltip: 'Sign Out',
                                  onPressed: _handleLogout,
                                ),
                              ],
                            ],
                          );
                        }(),
                      ),
                    ],
                  ),
                ),

                // ─── MAIN CONTENT ──────────────────────────────────────────
                Expanded(
                  child: Column(
                    children: [
                      // Top App Bar
                      Container(
                        height: 70,
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        decoration: const BoxDecoration(
                          color: Color(0xFF111827),
                          border: Border(
                            bottom: BorderSide(color: Color(0xFF1F2937)),
                          ),
                        ),
                        child: Row(
                          children: [
                            if (isCollapsed && !isAutoCollapsed)
                              IconButton(
                                icon: const Icon(
                                  Icons.menu_rounded,
                                  color: Color(0xFF9CA3AF),
                                  size: 20,
                                ),
                                tooltip: 'Expand Sidebar',
                                onPressed: () =>
                                    setState(() => _sidebarCollapsed = false),
                              ),
                            Expanded(
                              child: ClipRect(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Text(
                                            'FixKaro',
                                            style: TextStyle(
                                              color: Color(0xFF6B7280),
                                              fontSize: 12,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          const Icon(
                                            Icons.chevron_right_rounded,
                                            color: Color(0xFF4B5563),
                                            size: 14,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            _getSectionGroup(_selectedSection),
                                            style: const TextStyle(
                                              color: Color(0xFF9CA3AF),
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _getSectionTitle(_selectedSection),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),

                            // Global Search Input
                            if (screenWidth > 900)
                              Container(
                                width: 240,
                                height: 36,
                                margin: const EdgeInsets.only(right: 16),
                                child: TextField(
                                  controller: _searchController,
                                  onSubmitted: (q) => _handleGlobalSearch(q),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'Search console...',
                                    hintStyle: const TextStyle(
                                      color: Color(0xFF6B7280),
                                      fontSize: 12,
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                      color: Color(0xFF6B7280),
                                      size: 16,
                                    ),
                                    filled: true,
                                    fillColor: const Color(0xFF1F2937),
                                    contentPadding: EdgeInsets.zero,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                ),
                              ),
                            if (screenWidth > 600 && screenWidth <= 900)
                              IconButton(
                                tooltip: 'Search console',
                                icon: const Icon(
                                  Icons.search_rounded,
                                  color: Color(0xFF9CA3AF),
                                ),
                                onPressed: _promptGlobalSearch,
                              ),

                            // Notification Bell for Alerts
                            AdminNotificationBellButton(
                              repository: _repository,
                              onNavigate: (sec, _filter) {
                                setState(() {
                                  if (sec == 'bookings')
                                    _selectedSection = AdminNavSection.bookings;
                                  else if (sec == 'payments')
                                    _selectedSection = AdminNavSection.payments;
                                  else if (sec == 'reviews')
                                    _selectedSection = AdminNavSection.reviews;
                                  else if (sec == 'cashCollection')
                                    _selectedSection =
                                        AdminNavSection.cashCollection;
                                  else if (sec == 'kyc')
                                    _selectedSection = AdminNavSection.kyc;
                                  else if (sec == 'payouts')
                                    _selectedSection = AdminNavSection.payouts;
                                  else
                                    _selectedSection =
                                        AdminNavSection.issuesEscalations;
                                });
                              },
                            ),

                            // Backend Status Indicator
                            if (screenWidth > 1050)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFF10B981,
                                  ).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: const Color(
                                      0xFF10B981,
                                    ).withValues(alpha: 0.25),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CircleAvatar(
                                      radius: 3.5,
                                      backgroundColor: Color(0xFF10B981),
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      'Backend Active',
                                      style: TextStyle(
                                        color: Color(0xFF34D399),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              Tooltip(
                                message: 'Backend Active',
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFF10B981,
                                    ).withValues(alpha: 0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const CircleAvatar(
                                    radius: 4,
                                    backgroundColor: Color(0xFF10B981),
                                  ),
                                ),
                              ),
                            const SizedBox(width: 8),

                            // View-As Mode Toggle Button (SUPER_ADMIN only)
                            ValueListenableBuilder<AdminContext?>(
                              valueListenable:
                                  AdminRepository.instance.adminContextNotifier,
                              builder: (context, adminCtx, _) {
                                final isSuperAdmin =
                                    adminCtx?.isSuperAdmin ?? true;
                                if (!isSuperAdmin)
                                  return const SizedBox.shrink();

                                return ValueListenableBuilder<
                                  Map<String, dynamic>?
                                >(
                                  valueListenable:
                                      AdminRepository.instance.viewAsNotifier,
                                  builder: (context, activeSession, _) {
                                    final isInPreview = activeSession != null;
                                    final icon = Icon(
                                      isInPreview
                                          ? Icons.visibility_off_rounded
                                          : Icons.visibility_rounded,
                                      size: 14,
                                      color: isInPreview
                                          ? const Color(0xFFFBBF24)
                                          : const Color(0xFF60A5FA),
                                    );
                                    if (screenWidth <= 1050) {
                                      return IconButton(
                                        tooltip: isInPreview
                                            ? 'Exit Preview'
                                            : 'View As (Preview)',
                                        icon: icon,
                                        onPressed: () async {
                                          if (isInPreview) {
                                            await AdminRepository.instance
                                                .endViewAs();
                                          } else {
                                            await AdminRepository.instance
                                                .startViewAs(
                                                  targetRole: 'CUSTOMER',
                                                );
                                          }
                                        },
                                      );
                                    }
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: OutlinedButton.icon(
                                        onPressed: () async {
                                          if (isInPreview) {
                                            await AdminRepository.instance
                                                .endViewAs();
                                          } else {
                                            await AdminRepository.instance
                                                .startViewAs(
                                                  targetRole: 'CUSTOMER',
                                                );
                                          }
                                        },
                                        icon: icon,
                                        label: Text(
                                          isInPreview
                                              ? 'Exit Preview'
                                              : 'View As (Preview)',
                                          style: TextStyle(
                                            color: isInPreview
                                                ? const Color(0xFFFBBF24)
                                                : const Color(0xFF60A5FA),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          side: BorderSide(
                                            color: isInPreview
                                                ? const Color(0xFFD97706)
                                                : const Color(
                                                    0xFF2563EB,
                                                  ).withValues(alpha: 0.5),
                                          ),
                                          backgroundColor: isInPreview
                                              ? const Color(
                                                  0xFFD97706,
                                                ).withValues(alpha: 0.15)
                                              : const Color(
                                                  0xFF2563EB,
                                                ).withValues(alpha: 0.1),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 8,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                            ),

                            // Exit Admin Mode Button
                            if (Navigator.of(context).canPop())
                              if (screenWidth <= 1050)
                                IconButton(
                                  tooltip: 'Exit Admin Mode',
                                  icon: const Icon(
                                    Icons.arrow_back_rounded,
                                    size: 16,
                                    color: Color(0xFFD5B572),
                                  ),
                                  onPressed: () => Navigator.of(context).pop(),
                                )
                              else
                                OutlinedButton.icon(
                                  onPressed: () => Navigator.of(context).pop(),
                                  icon: const Icon(
                                    Icons.arrow_back_rounded,
                                    size: 14,
                                    color: Color(0xFFD5B572),
                                  ),
                                  label: const Text(
                                    'Exit Admin Mode',
                                    style: TextStyle(
                                      color: Color(0xFFD5B572),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(
                                      color: Color(0x44D5B572),
                                    ),
                                    backgroundColor: const Color(0x1AD5B572),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                ),
                          ],
                        ),
                      ),

                      // Selected Section View Container or View-As Mode
                      Expanded(
                        child: Container(
                          color: const Color(0xFF0B0F19),
                          child: ValueListenableBuilder<Map<String, dynamic>?>(
                            valueListenable:
                                AdminRepository.instance.viewAsNotifier,
                            builder: (context, viewAsSession, _) {
                              if (viewAsSession != null) {
                                return const AdminViewAsPreviewView();
                              }
                              return _buildSectionContent(_selectedSection);
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildGroupHeader(String title, bool isCollapsed) {
    if (isCollapsed) return const SizedBox(height: 12);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
      child: Text(
        title,
        style: const TextStyle(
          color: Color(0xFF71717A),
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.5,
        ),
      ),
    );
  }

  Widget _buildNavItem(
    AdminNavSection section,
    String title,
    IconData icon,
    bool isCollapsed,
  ) {
    if (!_isSectionEnabled(section)) {
      return const SizedBox.shrink();
    }
    final isSelected = _selectedSection == section;
    final item = Container(
      margin: EdgeInsets.symmetric(
        horizontal: isCollapsed ? 8 : 10,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: isSelected ? const Color(0xFF18191E) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: isSelected
            ? Border.all(color: const Color(0xFFD5B572).withValues(alpha: 0.4))
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          hoverColor: const Color(0xFF18191E).withValues(alpha: 0.5),
          onTap: () => setState(() => _selectedSection = section),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isCollapsed ? 12 : 12,
              vertical: 9,
            ),
            child: Row(
              mainAxisAlignment: isCollapsed
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                Icon(
                  icon,
                  color: isSelected
                      ? const Color(0xFFD5B572)
                      : const Color(0xFF71717A),
                  size: 17,
                ),
                if (!isCollapsed) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: isSelected
                            ? const Color(0xFFFAFAFA)
                            : const Color(0xFFA1A1AA),
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        fontSize: 12.5,
                        letterSpacing: isSelected ? -0.1 : 0.0,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    if (isCollapsed) {
      return Tooltip(message: title, preferBelow: false, child: item);
    }
    return item;
  }

  String? _flagKeyForSection(AdminNavSection s) {
    switch (s) {
      case AdminNavSection.loyaltyCenter:
        return 'admin_module_loyalty';
      case AdminNavSection.referralsGrowth:
      case AdminNavSection.marketingAttributionGrowth:
        return 'admin_module_referrals_growth';
      case AdminNavSection.inventory:
      case AdminNavSection.inventoryOps:
      case AdminNavSection.workerAssetEquipment:
        return 'admin_module_inventory';
      case AdminNavSection.warranty:
      case AdminNavSection.damageClaimsQueue:
        return 'admin_module_warranty';
      case AdminNavSection.aiCopilot:
      case AdminNavSection.platformIntelligenceDecision:
      case AdminNavSection.executiveKpiCommand:
        return 'admin_module_ai_copilot';
      case AdminNavSection.enterpriseB2b:
      case AdminNavSection.contracts:
      case AdminNavSection.partnerAccounts:
      case AdminNavSection.externalPartner:
      case AdminNavSection.supplierVendor:
        return 'admin_module_enterprise_b2b';
      case AdminNavSection.amcSubscriptions:
      case AdminNavSection.subscriptionManagement:
      case AdminNavSection.membershipBenefitsOptimization:
        return 'admin_module_subscriptions';
      case AdminNavSection.businessIntelligence:
      case AdminNavSection.businessForecasting:
      case AdminNavSection.marketplaceIntelligence:
      case AdminNavSection.marketplaceCapacitySimulation:
        return 'admin_module_bi_forecasting';
      case AdminNavSection.dataPipeline:
      case AdminNavSection.dataImport:
      case AdminNavSection.dataGovernance:
      case AdminNavSection.dataQualityIntegrity:
      case AdminNavSection.dataMigrationSeeding:
      case AdminNavSection.databaseMigration:
        return 'admin_module_data_pipeline';
      case AdminNavSection.developerPortal:
      case AdminNavSection.webhookEvent:
      case AdminNavSection.integrationControl:
      case AdminNavSection.apiTrafficRateLimit:
      case AdminNavSection.apiVersioningCompatibility:
        return 'admin_module_developer_portal';
      case AdminNavSection.databasePerformanceCenter:
      case AdminNavSection.cacheQueueManagement:
      case AdminNavSection.searchPerformanceIndex:
      case AdminNavSection.cloudCostOptimization:
      case AdminNavSection.environmentSecrets:
      case AdminNavSection.backupRestoreVerification:
      case AdminNavSection.loadStressTesting:
        return 'admin_module_infra_ops';
      case AdminNavSection.productionServerDeployment:
      case AdminNavSection.postgresRedisActivation:
      case AdminNavSection.paymentActivationWorkflow:
      case AdminNavSection.communicationActivationWorkflow:
      case AdminNavSection.mapsActivationWorkflow:
      case AdminNavSection.domainDnsSslGolive:
      case AdminNavSection.realDeviceSmokeTesting:
      case AdminNavSection.securityAssessmentPentest:
      case AdminNavSection.firstCityGoliveCommand:
      case AdminNavSection.releaseGovernance:
      case AdminNavSection.releaseValidation:
      case AdminNavSection.productionLaunchControl:
      case AdminNavSection.legalRegulatoryLaunch:
      case AdminNavSection.mobileAppStoreRelease:
        return 'admin_module_golive_runbooks';
      case AdminNavSection.customerAcquisitionEngine:
      case AdminNavSection.customerChurnIntelligence:
      case AdminNavSection.customerLifecycleAutomation:
      case AdminNavSection.customerCrm:
      case AdminNavSection.customerWalletLedger:
      case AdminNavSection.workerRecruitment:
      case AdminNavSection.workerTraining:
      case AdminNavSection.workerIncentives:
      case AdminNavSection.workerRetentionPerformance:
      case AdminNavSection.workerSupplyAcquisition:
      case AdminNavSection.workerEarningsIncentive:
      case AdminNavSection.onboardingOptimization:
      case AdminNavSection.providerActivationCertification:
      case AdminNavSection.selfServiceAutomation:
        return 'admin_module_growth_automation';
      case AdminNavSection.appCoverage:
      case AdminNavSection.cmsAndSeo:
      case AdminNavSection.workerConductLadder:
      case AdminNavSection.deviceIntegrity:
      case AdminNavSection.eventTracking:
      case AdminNavSection.leakageDetection:
      case AdminNavSection.viewAsUser:
      case AdminNavSection.workerOnboardingConfig:
        return 'admin_module_b16_advanced';
      case AdminNavSection.checkoutBookingFlags:
      case AdminNavSection.trustDisplayRules:
      case AdminNavSection.jobOfferEngine:
      case AdminNavSection.earningsWithdrawals:
      case AdminNavSection.workerSafetyConfig:
      case AdminNavSection.workerContent:
      case AdminNavSection.integrationsHealth:
      case AdminNavSection.schedulerJobs:
      case AdminNavSection.configLifecycle:
      case AdminNavSection.discoveryAndRobots:
        return 'admin_module_b17_extended';
      default:
        if (_isPostponedSection(s)) return 'admin_module_ops_advanced';
        return null;
    }
  }

  bool _isSectionEnabled(AdminNavSection s) {
    final key = _flagKeyForSection(s);
    if (key == null) return true;
    return AdminFeatureFlags.instance.isModuleEnabled(key);
  }

  bool _isPostponedSection(AdminNavSection s) {
    switch (s) {
      case AdminNavSection.aiCopilot:
      case AdminNavSection.operationsAutomation:
      case AdminNavSection.businessForecasting:
      case AdminNavSection.businessIntelligence:
      case AdminNavSection.revenueLeakage:
      case AdminNavSection.multiCityBranch:
      case AdminNavSection.partnerAccounts:
      case AdminNavSection.externalPartner:
      case AdminNavSection.subscriptionManagement:
      case AdminNavSection.amcSubscriptions:
      case AdminNavSection.disasterRecovery:
      case AdminNavSection.changeManagement:
      case AdminNavSection.dataPipeline:
      case AdminNavSection.dataImport:
      case AdminNavSection.dataMigrationSeeding:
      case AdminNavSection.databaseMigration:
      case AdminNavSection.dataGovernance:
      case AdminNavSection.dataQualityIntegrity:
      case AdminNavSection.integrationControl:
      case AdminNavSection.developerPortal:
      case AdminNavSection.apiTrafficRateLimit:
      case AdminNavSection.apiVersioningCompatibility:
      case AdminNavSection.webhookEvent:
      case AdminNavSection.documentVault:
      case AdminNavSection.inventory:
      case AdminNavSection.warranty:
      case AdminNavSection.loyaltyCenter:
      case AdminNavSection.referralsGrowth:
      case AdminNavSection.securityRisk:
      case AdminNavSection.securityAuditCompliance:
      case AdminNavSection.securityAssessmentPentest:
      case AdminNavSection.fileSecurityScanning:
      case AdminNavSection.health:
      case AdminNavSection.databasePerformanceCenter:
      case AdminNavSection.cacheQueueManagement:
      case AdminNavSection.searchPerformanceIndex:
      case AdminNavSection.cloudCostOptimization:
      case AdminNavSection.productionServerDeployment:
      case AdminNavSection.postgresRedisActivation:
      case AdminNavSection.paymentActivationWorkflow:
      case AdminNavSection.communicationActivationWorkflow:
      case AdminNavSection.mapsActivationWorkflow:
      case AdminNavSection.domainDnsSslGolive:
      case AdminNavSection.realDeviceSmokeTesting:
      case AdminNavSection.firstCityGoliveCommand:
      case AdminNavSection.slaEscalations:
      case AdminNavSection.taskWorkflow:
      case AdminNavSection.queue:
      case AdminNavSection.approvalEngine:
      case AdminNavSection.disputes:
      case AdminNavSection.incidents:
      case AdminNavSection.customerCrm:
      case AdminNavSection.attendance:
      case AdminNavSection.workerTraining:
      case AdminNavSection.workerIncentives:
      case AdminNavSection.workerRecruitment:
      case AdminNavSection.workerRetentionPerformance:
      case AdminNavSection.workerSupplyAcquisition:
      case AdminNavSection.workerEarningsIncentive:
      case AdminNavSection.workerAssetEquipment:
      case AdminNavSection.customerAcquisitionEngine:
      case AdminNavSection.customerChurnIntelligence:
      case AdminNavSection.customerLifecycleAutomation:
      case AdminNavSection.customerSafetySos:
      case AdminNavSection.customerWalletLedger:
      case AdminNavSection.membershipBenefitsOptimization:
      case AdminNavSection.marketplaceCapacitySimulation:
      case AdminNavSection.marketplaceIntelligence:
      case AdminNavSection.executiveKpiCommand:
      case AdminNavSection.workforceCapacity:
      case AdminNavSection.operationalCostPlanning:
      case AdminNavSection.procurementCost:
      case AdminNavSection.serviceRecovery:
      case AdminNavSection.contracts:
      case AdminNavSection.localization:
      case AdminNavSection.trustVerification:
      case AdminNavSection.releaseGovernance:
      case AdminNavSection.taxReconciliation:
      case AdminNavSection.serviceWaitlist:
      case AdminNavSection.intelligentDispatch:
      case AdminNavSection.omnichannelCommunication:
      case AdminNavSection.financialSettlement:
      case AdminNavSection.platformIntelligenceDecision:
      case AdminNavSection.environmentSecrets:
      case AdminNavSection.backupRestoreVerification:
      case AdminNavSection.loadStressTesting:
      case AdminNavSection.domainSslGateway:
      case AdminNavSection.releaseValidation:
      case AdminNavSection.incidentAlertAutomation:
      case AdminNavSection.productionLaunchControl:
      case AdminNavSection.legalRegulatoryLaunch:
      case AdminNavSection.mobileAppStoreRelease:
      case AdminNavSection.providerActivationCertification:
      case AdminNavSection.onboardingOptimization:
      case AdminNavSection.unitEconomicsControl:
      case AdminNavSection.selfServiceAutomation:
      case AdminNavSection.pricingPromotionOptimization:
      case AdminNavSection.announcements:
      case AdminNavSection.reports:
      case AdminNavSection.qualityIntelligence:
      case AdminNavSection.kyc:
      case AdminNavSection.dispatch:
      case AdminNavSection.communicationCampaign:
      case AdminNavSection.incidentResponse:
        return true;
      default:
        return false;
    }
  }

  String _getSectionGroup(AdminNavSection section) {
    switch (section) {
      case AdminNavSection.tasksApprovals:
      case AdminNavSection.issuesEscalations:
        return 'Operations';
      case AdminNavSection.cashCollection:
      case AdminNavSection.coupons:
        return 'Money';
      case AdminNavSection.reviews:
      case AdminNavSection.notifications:
      case AdminNavSection.banners:
        return 'Engagement';
      case AdminNavSection.dashboard:
      case AdminNavSection.queue:
      case AdminNavSection.health:
      case AdminNavSection.dispatchBoard:
      case AdminNavSection.operationsAutomation:
      case AdminNavSection.approvalEngine:
      case AdminNavSection.opsCommand:
        return 'Overview';
      case AdminNavSection.supportInbox:
      case AdminNavSection.disputes:
      case AdminNavSection.incidents:
      case AdminNavSection.customerSafetySos:
      case AdminNavSection.omnichannelCommunication:
      case AdminNavSection.serviceRecovery:
      case AdminNavSection.knowledgeSop:
        return 'Support & Safety';
      case AdminNavSection.workers:
      case AdminNavSection.kyc:
      case AdminNavSection.attendance:
      case AdminNavSection.workerRecruitment:
      case AdminNavSection.workerTraining:
      case AdminNavSection.workerIncentives:
      case AdminNavSection.workerAssetEquipment:
      case AdminNavSection.workerRetentionPerformance:
      case AdminNavSection.providerActivationCertification:
      case AdminNavSection.onboardingOptimization:
      case AdminNavSection.workerSupplyAcquisition:
      case AdminNavSection.workerEarningsIncentive:
        return 'Workforce & Partners';
      case AdminNavSection.customers:
      case AdminNavSection.loyaltyCenter:
      case AdminNavSection.customerCrm:
      case AdminNavSection.referralsGrowth:
      case AdminNavSection.marketingAttributionGrowth:
      case AdminNavSection.customerChurnIntelligence:
      case AdminNavSection.selfServiceAutomation:
      case AdminNavSection.customerAcquisitionEngine:
      case AdminNavSection.customerLifecycleAutomation:
      case AdminNavSection.customerWalletLedger:
      case AdminNavSection.membershipBenefitsOptimization:
        return 'Customers & Growth';
      case AdminNavSection.bookings:
      case AdminNavSection.dispatch:
      case AdminNavSection.serviceAreas:
      case AdminNavSection.inventory:
      case AdminNavSection.inventoryOps:
      case AdminNavSection.warranty:
      case AdminNavSection.workforceCapacity:
      case AdminNavSection.slaEscalations:
      case AdminNavSection.intelligentDispatch:
      case AdminNavSection.serviceWaitlist:
      case AdminNavSection.launchCityCommand:
      case AdminNavSection.marketplaceCapacitySimulation:
      case AdminNavSection.serviceQualityAssurance:
        return 'Operations';
      case AdminNavSection.payments:
      case AdminNavSection.payouts:
      case AdminNavSection.pricingEconomics:
      case AdminNavSection.revenueLeakage:
      case AdminNavSection.refundPolicy:
      case AdminNavSection.procurementCost:
      case AdminNavSection.operationalCostPlanning:
      case AdminNavSection.taxReconciliation:
      case AdminNavSection.financialSettlement:
      case AdminNavSection.unitEconomicsControl:
      case AdminNavSection.pricingPromotionOptimization:
        return 'Finance & Economics';
      case AdminNavSection.services:
      case AdminNavSection.subscriptionManagement:
      case AdminNavSection.amcSubscriptions:
      case AdminNavSection.enterpriseB2b:
        return 'Services & Subscriptions';
      case AdminNavSection.supplierVendor:
      case AdminNavSection.partnerAccounts:
      case AdminNavSection.externalPartner:
        return 'Vendors & Partners';
      case AdminNavSection.reports:
      case AdminNavSection.businessIntelligence:
      case AdminNavSection.businessForecasting:
      case AdminNavSection.marketplaceIntelligence:
      case AdminNavSection.platformIntelligenceDecision:
      case AdminNavSection.executiveKpiCommand:
        return 'Analytics & BI';
      default:
        return 'Governance & System Infrastructure';
    }
  }

  String _getSectionTitle(AdminNavSection section) {
    switch (section) {
      case AdminNavSection.tasksApprovals:
        return 'Tasks & Approvals';
      case AdminNavSection.issuesEscalations:
        return 'Issues & Escalations';
      case AdminNavSection.cashCollection:
        return 'Cash Collection';
      case AdminNavSection.coupons:
        return 'Coupons & Promos';
      case AdminNavSection.reviews:
        return 'Reviews & Ratings';
      case AdminNavSection.notifications:
        return 'Notifications';
      case AdminNavSection.banners:
        return 'Banners & Content';
      case AdminNavSection.dashboard:
        return 'Dashboard';
      case AdminNavSection.queue:
        return 'Action Queue';
      case AdminNavSection.health:
        return 'System Health Monitor';
      case AdminNavSection.dispatchBoard:
        return 'Live Dispatch Board';
      case AdminNavSection.operationsAutomation:
        return 'Operations Automation';
      case AdminNavSection.approvalEngine:
        return 'Approval Engine';
      case AdminNavSection.opsCommand:
        return 'Operations Command Center';
      case AdminNavSection.supportInbox:
        return 'Support Inbox';
      case AdminNavSection.customerCrm:
        return 'Customer CRM';
      case AdminNavSection.loyaltyCenter:
        return 'Loyalty & Growth Center';
      case AdminNavSection.announcements:
        return 'Announcements';
      case AdminNavSection.reports:
        return 'Data Export Center';
      case AdminNavSection.supplierVendor:
        return 'Suppliers & Vendors';
      case AdminNavSection.qualityIntelligence:
        return 'Quality Intelligence';
      case AdminNavSection.workers:
        return 'Workers & Partners';
      case AdminNavSection.kyc:
        return 'KYC Approvals';
      case AdminNavSection.bookings:
        return 'Live Bookings';
      case AdminNavSection.dispatch:
        return 'Booking Dispatch';
      case AdminNavSection.payments:
        return 'Payments & Ledger';
      case AdminNavSection.payouts:
        return 'Worker Payouts';
      case AdminNavSection.customers:
        return 'Customers Directory';
      case AdminNavSection.disputes:
        return 'Disputes & Incidents';
      case AdminNavSection.incidents:
        return 'Incidents';
      case AdminNavSection.services:
        return 'Service Catalog';
      case AdminNavSection.staff:
        return 'Staff & Roles';
      case AdminNavSection.inventory:
        return 'Inventory';
      case AdminNavSection.inventoryOps:
        return 'Inventory Stock';
      case AdminNavSection.attendance:
        return 'Worker Shifts & Attendance';
      case AdminNavSection.warranty:
        return 'Service Warranty';
      case AdminNavSection.serviceAreas:
        return 'Service Areas & Pincodes';
      case AdminNavSection.auditLogs:
        return 'Audit Logs';
      case AdminNavSection.settings:
        return 'Platform Settings';
      case AdminNavSection.securityRisk:
        return 'Security & Risk';
      case AdminNavSection.businessIntelligence:
        return 'Business Intelligence';
      case AdminNavSection.workforceCapacity:
        return 'Workforce Capacity';
      case AdminNavSection.pricingEconomics:
        return 'Pricing & Unit Economics';
      case AdminNavSection.dataGovernance:
        return 'Data Governance';
      case AdminNavSection.featureFlags:
        return 'Feature Flags';
      case AdminNavSection.slaEscalations:
        return 'SLA & Escalations';
      case AdminNavSection.revenueLeakage:
        return 'Revenue Leakage Detector';
      case AdminNavSection.taskWorkflow:
        return 'Admin Tasks & Workflows';
      case AdminNavSection.integrationControl:
        return 'API Integrations';
      case AdminNavSection.webhookEvent:
        return 'Webhooks & Events';
      case AdminNavSection.communicationCampaign:
        return 'Communication Campaigns';
      case AdminNavSection.refundPolicy:
        return 'Refund Policies & Adjustments';
      case AdminNavSection.documentVault:
        return 'Document Vault';
      case AdminNavSection.businessForecasting:
        return 'Forecasting & Planning';
      case AdminNavSection.partnerAccounts:
        return 'B2B Partner Accounts';
      case AdminNavSection.disasterRecovery:
        return 'Disaster Recovery';
      case AdminNavSection.subscriptionManagement:
        return 'Subscription Management';
      case AdminNavSection.workerRecruitment:
        return 'Worker Recruitment';
      case AdminNavSection.workerTraining:
        return 'Worker Training Academy';
      case AdminNavSection.procurementCost:
        return 'Procurement & Cost';
      case AdminNavSection.multiCityBranch:
        return 'Multi-City & Branches';
      case AdminNavSection.serviceRecovery:
        return 'Service Recovery';
      case AdminNavSection.workerIncentives:
        return 'Worker Incentives';
      case AdminNavSection.externalPartner:
        return 'External Partners';
      case AdminNavSection.dataImport:
        return 'Data Import & Migration';
      case AdminNavSection.changeManagement:
        return 'Change Management';
      case AdminNavSection.operationalCostPlanning:
        return 'Cost & Resource Planning';
      case AdminNavSection.knowledgeSop:
        return 'Knowledge Base & SOPs';
      case AdminNavSection.aiCopilot:
        return 'AI Operations Copilot';
      case AdminNavSection.dataPipeline:
        return 'Data Pipeline Control';
      case AdminNavSection.incidentResponse:
        return 'Incident Management';
      case AdminNavSection.contracts:
        return 'Contracts';
      case AdminNavSection.developerPortal:
        return 'Developer Portal';
      case AdminNavSection.localization:
        return 'Localization';
      case AdminNavSection.referralsGrowth:
        return 'Referrals & Growth';
      case AdminNavSection.amcSubscriptions:
        return 'AMC Subscriptions';
      case AdminNavSection.marketplaceIntelligence:
        return 'Marketplace Intelligence';
      case AdminNavSection.trustVerification:
        return 'Trust & Verification';
      case AdminNavSection.taxReconciliation:
        return 'Tax Reconciliation';
      case AdminNavSection.releaseGovernance:
        return 'Release Governance';
      case AdminNavSection.serviceWaitlist:
        return 'Service Waitlist';
      case AdminNavSection.intelligentDispatch:
        return 'Intelligent Dispatch';
      case AdminNavSection.customerSafetySos:
        return 'Customer Safety & SOS';
      case AdminNavSection.omnichannelCommunication:
        return 'Omnichannel Communication';
      case AdminNavSection.financialSettlement:
        return 'Financial Settlement';
      case AdminNavSection.enterpriseB2b:
        return 'Enterprise B2B';
      case AdminNavSection.platformIntelligenceDecision:
        return 'Platform Intelligence';
      case AdminNavSection.workerAssetEquipment:
        return 'Worker Assets & Equipment';
      case AdminNavSection.environmentSecrets:
        return 'Environment & Secrets';
      case AdminNavSection.databaseMigration:
        return 'Database Migrations';
      case AdminNavSection.backupRestoreVerification:
        return 'Backup & Restore Verification';
      case AdminNavSection.loadStressTesting:
        return 'Load & Stress Testing';
      case AdminNavSection.securityAuditCompliance:
        return 'Security Audit & Compliance';
      case AdminNavSection.domainSslGateway:
        return 'Domain, SSL & Gateway';
      case AdminNavSection.releaseValidation:
        return 'Release Validation';
      case AdminNavSection.incidentAlertAutomation:
        return 'Incident Alert Automation';
      case AdminNavSection.productionLaunchControl:
        return 'Production Launch Control';
      case AdminNavSection.legalRegulatoryLaunch:
        return 'Legal & Regulatory';
      case AdminNavSection.mobileAppStoreRelease:
        return 'Mobile App Store Release';
      case AdminNavSection.providerActivationCertification:
        return 'Provider Activation & Certification';
      case AdminNavSection.onboardingOptimization:
        return 'Onboarding Optimization';
      case AdminNavSection.unitEconomicsControl:
        return 'Unit Economics Control';
      case AdminNavSection.launchCityCommand:
        return 'Launch City Command';
      case AdminNavSection.customerChurnIntelligence:
        return 'Customer Churn Intelligence';
      case AdminNavSection.workerRetentionPerformance:
        return 'Worker Retention & Performance';
      case AdminNavSection.selfServiceAutomation:
        return 'Self-Service Automation';
      case AdminNavSection.marketingAttributionGrowth:
        return 'Marketing Attribution & Growth';
      case AdminNavSection.customerAcquisitionEngine:
        return 'Customer Acquisition Engine';
      case AdminNavSection.customerLifecycleAutomation:
        return 'Customer Lifecycle Automation';
      case AdminNavSection.workerSupplyAcquisition:
        return 'Worker Supply Acquisition';
      case AdminNavSection.pricingPromotionOptimization:
        return 'Pricing & Promotion Optimization';
      case AdminNavSection.customerWalletLedger:
        return 'Customer Wallet & Ledger';
      case AdminNavSection.workerEarningsIncentive:
        return 'Worker Earnings & Incentives';
      case AdminNavSection.serviceQualityAssurance:
        return 'Service Quality Assurance';
      case AdminNavSection.membershipBenefitsOptimization:
        return 'Membership & Benefits';
      case AdminNavSection.marketplaceCapacitySimulation:
        return 'Marketplace Capacity Simulation';
      case AdminNavSection.executiveKpiCommand:
        return 'Executive KPI Command';
      case AdminNavSection.dataMigrationSeeding:
        return 'Data Migration & Seeding';
      case AdminNavSection.databasePerformanceCenter:
        return 'Database Performance Center';
      case AdminNavSection.apiTrafficRateLimit:
        return 'API Traffic & Rate Limits';
      case AdminNavSection.dataQualityIntegrity:
        return 'Data Quality & Integrity';
      case AdminNavSection.cacheQueueManagement:
        return 'Cache & Queue Management';
      case AdminNavSection.apiVersioningCompatibility:
        return 'API Versioning & Compatibility';
      case AdminNavSection.searchPerformanceIndex:
        return 'Search Performance Index';
      case AdminNavSection.fileSecurityScanning:
        return 'File Security Scanning';
      case AdminNavSection.auditLogIntegrityCenter:
        return 'Audit Log Integrity Center';
      case AdminNavSection.cloudCostOptimization:
        return 'Cloud Cost Optimization';
      case AdminNavSection.productionServerDeployment:
        return 'Production Server Deployment';
      case AdminNavSection.postgresRedisActivation:
        return 'PostgreSQL & Redis Activation';
      case AdminNavSection.paymentActivationWorkflow:
        return 'Payment Gateway Activation';
      case AdminNavSection.communicationActivationWorkflow:
        return 'Communication Activation';
      case AdminNavSection.mapsActivationWorkflow:
        return 'Maps & Location Activation';
      case AdminNavSection.domainDnsSslGolive:
        return 'Domain, DNS & SSL Go-Live';
      case AdminNavSection.realDeviceSmokeTesting:
        return 'Real Device Smoke Testing';
      case AdminNavSection.securityAssessmentPentest:
        return 'Security Assessment & Pentest';
      case AdminNavSection.firstCityGoliveCommand:
        return 'First City Go-Live Command';

      // B16
      case AdminNavSection.appCoverage:
        return 'App Coverage Map';
      case AdminNavSection.appControlPanel:
        return 'App Control Panel';
      case AdminNavSection.versionsAndPlatforms:
        return 'Versions & Platforms';
      case AdminNavSection.cmsAndSeo:
        return 'CMS & SEO';
      case AdminNavSection.workerConductLadder:
        return 'Worker Conduct Ladder';
      case AdminNavSection.deviceIntegrity:
        return 'Device Integrity';
      case AdminNavSection.eventTracking:
        return 'Event Tracking';
      case AdminNavSection.leakageDetection:
        return 'Leakage Detection';
      case AdminNavSection.cityLaunchManager:
        return 'City Launch Manager';
      case AdminNavSection.incidentBannerManager:
        return 'Incident Banners';
      case AdminNavSection.damageClaimsQueue:
        return 'Damage Claims';
      case AdminNavSection.viewAsUser:
        return 'View As User';
      case AdminNavSection.workerOnboardingConfig:
        return 'Worker Onboarding Config';
      // B17
      case AdminNavSection.checkoutBookingFlags:
        return 'Checkout, Booking & Flags';
      case AdminNavSection.trustDisplayRules:
        return 'Trust Display Rules';
      case AdminNavSection.jobOfferEngine:
        return 'Job Offer Engine';
      case AdminNavSection.earningsWithdrawals:
        return 'Earnings & Withdrawals';
      case AdminNavSection.workerSafetyConfig:
        return 'Worker Safety Config';
      case AdminNavSection.workerContent:
        return 'Worker Content';
      case AdminNavSection.integrationsHealth:
        return 'Integrations Health';
      case AdminNavSection.schedulerJobs:
        return 'Scheduler Jobs';
      case AdminNavSection.configLifecycle:
        return 'Config Lifecycle';
      case AdminNavSection.discoveryAndRobots:
        return 'Discovery & Robots';
    }
  }

  Future<void> _handleGlobalSearch(String q) async {
    final query = q.trim();
    if (query.isEmpty) return;
    try {
      final res = await _repository.globalSearch(query);
      if (!mounted) return;
      final bookings = (res?['bookings'] as List?) ?? [];
      final customers = (res?['customers'] as List?) ?? [];
      final workers = (res?['workers'] as List?) ?? [];
      final tickets = (res?['tickets'] as List?) ?? [];
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF14151A),
          title: Text(
            'Search Results for "$query"',
            style: const TextStyle(color: Colors.white, fontSize: 15),
          ),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bookings (${bookings.length})',
                    style: const TextStyle(
                      color: Color(0xFFD5B572),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  ...bookings
                      .take(5)
                      .map(
                        (b) => ListTile(
                          dense: true,
                          title: Text(
                            '${b['bookingReference'] ?? b['id']}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(
                              () => _selectedSection = AdminNavSection.bookings,
                            );
                          },
                        ),
                      ),
                  const SizedBox(height: 8),
                  Text(
                    'Customers (${customers.length})',
                    style: const TextStyle(
                      color: Color(0xFFD5B572),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  ...customers
                      .take(5)
                      .map(
                        (c) => ListTile(
                          dense: true,
                          title: Text(
                            '${c['fullName'] ?? c['id']}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                          subtitle: Text(
                            '${c['phone'] ?? ''}',
                            style: const TextStyle(
                              color: Color(0xFF9CA3AF),
                              fontSize: 11,
                            ),
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(
                              () =>
                                  _selectedSection = AdminNavSection.customers,
                            );
                          },
                        ),
                      ),
                  const SizedBox(height: 8),
                  Text(
                    'Workers (${workers.length})',
                    style: const TextStyle(
                      color: Color(0xFFD5B572),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  ...workers
                      .take(5)
                      .map(
                        (w) => ListTile(
                          dense: true,
                          title: Text(
                            '${w['fullName'] ?? w['id']}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                          subtitle: Text(
                            '${w['phone'] ?? ''}',
                            style: const TextStyle(
                              color: Color(0xFF9CA3AF),
                              fontSize: 11,
                            ),
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(
                              () => _selectedSection = AdminNavSection.workers,
                            );
                          },
                        ),
                      ),
                  const SizedBox(height: 8),
                  Text(
                    'Support tickets (${tickets.length})',
                    style: const TextStyle(
                      color: Color(0xFFD5B572),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  ...tickets
                      .take(5)
                      .map(
                        (t) => ListTile(
                          dense: true,
                          title: Text(
                            '${t['subject'] ?? t['id']}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                          subtitle: Text(
                            '${t['id']} · ${t['status']}',
                            style: const TextStyle(
                              color: Color(0xFF9CA3AF),
                              fontSize: 11,
                            ),
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(
                              () => _selectedSection =
                                  AdminNavSection.supportInbox,
                            );
                          },
                        ),
                      ),
                  if (bookings.isEmpty &&
                      customers.isEmpty &&
                      workers.isEmpty &&
                      tickets.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'No matching records found.',
                        style: TextStyle(color: Color(0xFF9CA3AF)),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Search failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _promptGlobalSearch() async {
    final controller = TextEditingController();
    final query = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF14151A),
        title: const Text(
          'Search console',
          style: TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Booking, customer, worker, or ticket',
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Search'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (query != null) await _handleGlobalSearch(query);
  }

  Widget _buildSectionContent(AdminNavSection section) {
    final role = (_repository.currentAdminNotifier.value?.role ?? 'ADMIN')
        .toUpperCase();
    final isOps = role == 'OPS' || role == 'STAFF';
    final isFinance = role == 'FINANCE';

    // 1. Runtime feature-flag / postponed modules guard (404 Not Found)
    if (!_isSectionEnabled(section)) {
      return AdminNotFoundView(
        moduleName: _getSectionTitle(section),
        onBackToDashboard: () =>
            setState(() => _selectedSection = AdminNavSection.dashboard),
      );
    }

    // 2. Role-based forbidden access check
    if (isOps &&
        (section == AdminNavSection.payments ||
            section == AdminNavSection.payouts ||
            section == AdminNavSection.cashCollection ||
            section == AdminNavSection.coupons ||
            section == AdminNavSection.settings ||
            section == AdminNavSection.staff ||
            section == AdminNavSection.auditLogs)) {
      return AdminNotFoundView(
        moduleName:
            'Access Denied: Role OPS is restricted from Money, Settings, Staff, and Audit Logs.',
        onBackToDashboard: () =>
            setState(() => _selectedSection = AdminNavSection.dashboard),
      );
    }

    if (isFinance &&
        (section != AdminNavSection.dashboard &&
            section != AdminNavSection.payments &&
            section != AdminNavSection.payouts &&
            section != AdminNavSection.cashCollection &&
            section != AdminNavSection.coupons &&
            section != AdminNavSection.auditLogs)) {
      return AdminNotFoundView(
        moduleName:
            'Access Denied: Role FINANCE is restricted from Operations, People, Catalog, and Settings.',
        onBackToDashboard: () =>
            setState(() => _selectedSection = AdminNavSection.dashboard),
      );
    }

    switch (section) {
      case AdminNavSection.tasksApprovals:
        return const AdminTasksApprovalsView();
      case AdminNavSection.issuesEscalations:
        return const AdminIssuesEscalationsView();
      case AdminNavSection.cashCollection:
        return const AdminMoneyHubView(initialTab: 4);
      case AdminNavSection.coupons:
        return const AdminMoneyHubView(initialTab: 7);
      case AdminNavSection.reviews:
        return const AdminReviewModerationView();
      case AdminNavSection.notifications:
        return const AdminCommunicationsView();
      case AdminNavSection.banners:
        return const AdminContentManagerView();
      case AdminNavSection.dashboard:
        return AdminDashboardView(
          onNavigate: (s) => setState(() => _selectedSection = s),
        );
      case AdminNavSection.queue:
        return const AdminOperationsQueueView();
      case AdminNavSection.health:
        return const AdminSystemHealthView();
      case AdminNavSection.dispatchBoard:
        return const AdminLiveDispatchBoardView();
      case AdminNavSection.supportInbox:
        return const AdminSupportInboxView();
      case AdminNavSection.loyaltyCenter:
        return const AdminLoyaltyCenterView();
      case AdminNavSection.operationsAutomation:
        return const AdminAutomationView();
      case AdminNavSection.customerCrm:
        return const AdminCustomerCrmView();
      case AdminNavSection.supplierVendor:
        return AdminBusinessOpsLightView(
          repository: _repository,
          initialTab: 1,
        );
      case AdminNavSection.qualityIntelligence:
        return const AdminQualityIntelligenceView();
      case AdminNavSection.approvalEngine:
        return const AdminApprovalEngineView();
      case AdminNavSection.announcements:
        return const AdminAnnouncementsView();
      case AdminNavSection.reports:
        return const AdminReportExportView();
      case AdminNavSection.settings:
        return const AdminSettingsHubView();
      case AdminNavSection.workers:
        return const AdminWorkersHubView();
      case AdminNavSection.kyc:
        return const AdminKycReviewView();
      case AdminNavSection.bookings:
        return const AdminBookingsCenterView();
      case AdminNavSection.dispatch:
        return const AdminLiveDispatchBoardView();
      case AdminNavSection.payments:
        return const AdminMoneyHubView(initialTab: 1);
      case AdminNavSection.payouts:
        return const AdminMoneyHubView(initialTab: 3);
      case AdminNavSection.customers:
        return const AdminCustomersHubView();
      case AdminNavSection.disputes:
      case AdminNavSection.incidents:
        return const AdminDisputesIncidentsView();
      case AdminNavSection.services:
        return AdminServicesHubView(isReadOnly: isOps);
      case AdminNavSection.serviceAreas:
        return const AdminServiceAreaView();
      case AdminNavSection.staff:
        return const AdminStaffView();
      case AdminNavSection.inventory:
      case AdminNavSection.inventoryOps:
        return AdminBusinessOpsLightView(
          repository: _repository,
          initialTab: 0,
        );
      case AdminNavSection.attendance:
        return const AdminAttendanceView();
      case AdminNavSection.warranty:
        return const AdminWarrantyView();
      case AdminNavSection.auditLogs:
        return const AdminAuditLogsView();
      case AdminNavSection.securityRisk:
        return const AdminSecurityRiskView();
      case AdminNavSection.businessIntelligence:
        return const AdminBusinessIntelligenceView();
      case AdminNavSection.workforceCapacity:
        return const AdminWorkforceCapacityView();
      case AdminNavSection.pricingEconomics:
        return AdminPricingToolsView(repository: _repository);
      case AdminNavSection.dataGovernance:
        return const AdminDataGovernanceView();
      case AdminNavSection.featureFlags:
        return const AdminFeatureFlagsView();
      case AdminNavSection.slaEscalations:
        return const AdminSlaEscalationView();
      case AdminNavSection.revenueLeakage:
        return const AdminRevenueLeakageView();
      case AdminNavSection.taskWorkflow:
        return const AdminTaskWorkflowView();
      case AdminNavSection.integrationControl:
        return const AdminIntegrationControlView();
      case AdminNavSection.webhookEvent:
        return const AdminWebhookEventView();
      case AdminNavSection.communicationCampaign:
        return const AdminCommunicationCampaignView();
      case AdminNavSection.refundPolicy:
        return AdminCancellationPolicyView(repository: _repository);
      case AdminNavSection.documentVault:
        return const AdminDocumentVaultView();
      case AdminNavSection.opsCommand:
        return AdminLiveOpsWallView(repository: _repository);
      case AdminNavSection.businessForecasting:
        return const AdminBusinessForecastingView();
      case AdminNavSection.partnerAccounts:
        return const AdminPartnerAccountsView();
      case AdminNavSection.disasterRecovery:
        return const AdminDisasterRecoveryView();
      case AdminNavSection.subscriptionManagement:
        return const AdminSubscriptionManagementView();
      case AdminNavSection.workerRecruitment:
        return const AdminWorkerRecruitmentView();
      case AdminNavSection.workerTraining:
        return const AdminWorkerTrainingView();
      case AdminNavSection.procurementCost:
        return const AdminProcurementCostView();
      case AdminNavSection.multiCityBranch:
        return const AdminMultiCityBranchView();
      case AdminNavSection.serviceRecovery:
        return const AdminRecoveryView();
      case AdminNavSection.workerIncentives:
        return const AdminWorkerIncentivesView();
      case AdminNavSection.externalPartner:
        return const AdminExternalPartnerView();
      case AdminNavSection.dataImport:
        return const AdminDataImportView();
      case AdminNavSection.changeManagement:
        return const AdminChangeManagementView();
      case AdminNavSection.operationalCostPlanning:
        return const AdminCostPlanningView();
      case AdminNavSection.knowledgeSop:
        return AdminOnboardingHelpView(repository: _repository);
      case AdminNavSection.aiCopilot:
        return const AdminAiCopilotView();
      case AdminNavSection.dataPipeline:
        return const AdminDataPipelineView();
      case AdminNavSection.incidentResponse:
        return const AdminIncidentResponseView();
      case AdminNavSection.contracts:
        return const AdminContractsView();
      case AdminNavSection.developerPortal:
        return const AdminDeveloperPortalView();
      case AdminNavSection.localization:
        return const AdminLocalizationView();
      case AdminNavSection.referralsGrowth:
        return const AdminReferralsGrowthView();
      case AdminNavSection.amcSubscriptions:
        return const AdminAmcSubscriptionsView();
      case AdminNavSection.marketplaceIntelligence:
        return const AdminMarketplaceIntelligenceView();
      case AdminNavSection.trustVerification:
        return const AdminTrustVerificationView();
      case AdminNavSection.taxReconciliation:
        return const AdminTaxReconciliationView();
      case AdminNavSection.releaseGovernance:
        return const AdminReleaseGovernanceView();
      case AdminNavSection.serviceWaitlist:
        return const AdminServiceWaitlistView();
      case AdminNavSection.intelligentDispatch:
        return const AdminIntelligentDispatchView();
      case AdminNavSection.customerSafetySos:
        return const AdminCustomerSafetySosView();
      case AdminNavSection.omnichannelCommunication:
        return const AdminOmnichannelCommunicationView();
      case AdminNavSection.financialSettlement:
        return const AdminFinancialSettlementView();
      case AdminNavSection.enterpriseB2b:
        return AdminBusinessOpsLightView(
          repository: _repository,
          initialTab: 3,
        );
      case AdminNavSection.platformIntelligenceDecision:
        return const AdminPlatformIntelligenceDecisionView();
      case AdminNavSection.workerAssetEquipment:
        return const AdminWorkerAssetEquipmentView();
      case AdminNavSection.environmentSecrets:
        return AdminEnvironmentSecretsView(repository: _repository);
      case AdminNavSection.databaseMigration:
        return AdminDatabaseMigrationView(repository: _repository);
      case AdminNavSection.backupRestoreVerification:
        return AdminBackupRestoreVerificationView(repository: _repository);
      case AdminNavSection.loadStressTesting:
        return AdminLoadStressTestingView(repository: _repository);
      case AdminNavSection.securityAuditCompliance:
        return AdminSecurityAuditComplianceView(repository: _repository);
      case AdminNavSection.domainSslGateway:
        return AdminDomainSslGatewayView(repository: _repository);
      case AdminNavSection.releaseValidation:
        return AdminReleaseValidationView(repository: _repository);
      case AdminNavSection.incidentAlertAutomation:
        return AdminIncidentAlertAutomationView(repository: _repository);
      case AdminNavSection.productionLaunchControl:
        return AdminProductionLaunchControlView(repository: _repository);
      case AdminNavSection.legalRegulatoryLaunch:
        return AdminLegalRegulatoryLaunchView(repository: _repository);
      case AdminNavSection.mobileAppStoreRelease:
        return AdminMobileAppStoreReleaseView(repository: _repository);
      case AdminNavSection.providerActivationCertification:
        return AdminProviderActivationCertificationView(
          repository: _repository,
        );
      case AdminNavSection.onboardingOptimization:
        return AdminOnboardingOptimizationView(repository: _repository);
      case AdminNavSection.unitEconomicsControl:
        return AdminUnitEconomicsControlView(repository: _repository);
      case AdminNavSection.launchCityCommand:
        return AdminServiceAreaOpsView(repository: _repository);
      case AdminNavSection.customerChurnIntelligence:
        return AdminCustomerChurnIntelligenceView(repository: _repository);
      case AdminNavSection.workerRetentionPerformance:
        return AdminWorkerRetentionPerformanceView(repository: _repository);
      case AdminNavSection.selfServiceAutomation:
        return AdminSelfServiceAutomationView(repository: _repository);
      case AdminNavSection.customerAcquisitionEngine:
        return AdminCustomerAcquisitionEngineView(repository: _repository);
      case AdminNavSection.customerLifecycleAutomation:
        return AdminCustomerLifecycleAutomationView(repository: _repository);
      case AdminNavSection.workerSupplyAcquisition:
        return AdminWorkerSupplyAcquisitionView(repository: _repository);
      case AdminNavSection.pricingPromotionOptimization:
        return AdminPricingPromotionOptimizationView(repository: _repository);
      case AdminNavSection.customerWalletLedger:
        return AdminCustomerWalletLedgerView(repository: _repository);
      case AdminNavSection.workerEarningsIncentive:
        return AdminWorkerEarningsIncentiveView(repository: _repository);
      case AdminNavSection.serviceQualityAssurance:
        return AdminServiceQualityOpsView(repository: _repository);
      case AdminNavSection.membershipBenefitsOptimization:
        return AdminMembershipBenefitsOptimizationView(repository: _repository);
      case AdminNavSection.marketplaceCapacitySimulation:
        return AdminMarketplaceCapacitySimulationView(repository: _repository);
      case AdminNavSection.executiveKpiCommand:
        return AdminExecutiveKpiCommandView(repository: _repository);
      case AdminNavSection.marketingAttributionGrowth:
        return AdminBusinessOpsLightView(
          repository: _repository,
          initialTab: 2,
        );

      case AdminNavSection.dataMigrationSeeding:
        return AdminDataMigrationSeedingView(repository: _repository);
      case AdminNavSection.databasePerformanceCenter:
        return AdminDatabasePerformanceView(repository: _repository);
      case AdminNavSection.apiTrafficRateLimit:
        return AdminApiTrafficRateLimitView(repository: _repository);
      case AdminNavSection.dataQualityIntegrity:
        return AdminDataQualityIntegrityView(repository: _repository);
      case AdminNavSection.cacheQueueManagement:
        return AdminCacheQueueManagementView(repository: _repository);
      case AdminNavSection.apiVersioningCompatibility:
        return AdminApiVersioningCompatibilityView(repository: _repository);
      case AdminNavSection.searchPerformanceIndex:
        return AdminSearchPerformanceIndexView(repository: _repository);
      case AdminNavSection.fileSecurityScanning:
        return AdminFileSecurityScanningView(repository: _repository);
      case AdminNavSection.auditLogIntegrityCenter:
        return AdminBusinessOpsLightView(
          repository: _repository,
          initialTab: 4,
        );
      case AdminNavSection.cloudCostOptimization:
        return AdminCloudCostOptimizationView(repository: _repository);

      case AdminNavSection.productionServerDeployment:
        return AdminProductionServerDeploymentView(repository: _repository);
      case AdminNavSection.postgresRedisActivation:
        return AdminPostgresRedisActivationView(repository: _repository);
      case AdminNavSection.paymentActivationWorkflow:
        return AdminPaymentActivationWorkflowView(repository: _repository);
      case AdminNavSection.communicationActivationWorkflow:
        return AdminCommunicationActivationWorkflowView(
          repository: _repository,
        );
      case AdminNavSection.mapsActivationWorkflow:
        return AdminMapsActivationWorkflowView(repository: _repository);
      case AdminNavSection.domainDnsSslGolive:
        return AdminDomainDnsSslGoliveView(repository: _repository);
      case AdminNavSection.realDeviceSmokeTesting:
        return AdminRealDeviceSmokeTestingView(repository: _repository);
      case AdminNavSection.securityAssessmentPentest:
        return AdminSecurityAssessmentPentestView(repository: _repository);
      case AdminNavSection.firstCityGoliveCommand:
        return AdminFirstCityGoliveCommandView(repository: _repository);

      // B16 App Control views
      case AdminNavSection.appCoverage:
        return AdminAppCoverageView(repository: _repository);
      case AdminNavSection.appControlPanel:
        return AdminAppControlPanelView(repository: _repository);
      case AdminNavSection.versionsAndPlatforms:
        return AdminVersionsAndPlatformsView(repository: _repository);
      case AdminNavSection.cmsAndSeo:
        return AdminCmsAndSeoView(repository: _repository);
      case AdminNavSection.workerConductLadder:
        return AdminWorkerConductLadderView(repository: _repository);
      case AdminNavSection.deviceIntegrity:
        return AdminDeviceIntegrityView(repository: _repository);
      case AdminNavSection.eventTracking:
        return AdminEventTrackingView(repository: _repository);
      case AdminNavSection.leakageDetection:
        return AdminLeakageDetectionView(repository: _repository);
      case AdminNavSection.cityLaunchManager:
        return AdminCityLaunchManagerView(repository: _repository);
      case AdminNavSection.incidentBannerManager:
        return AdminIncidentBannerView(repository: _repository);
      case AdminNavSection.damageClaimsQueue:
        return AdminDamageClaimsView(repository: _repository);
      case AdminNavSection.viewAsUser:
        return AdminViewAsView(repository: _repository);
      case AdminNavSection.workerOnboardingConfig:
        return AdminWorkerOnboardingConfigView(repository: _repository);
      // B17 Extended App Control views
      case AdminNavSection.checkoutBookingFlags:
        return AdminCheckoutBookingFlagsView(repository: _repository);
      case AdminNavSection.trustDisplayRules:
        return AdminTrustDisplayRulesView(repository: _repository);
      case AdminNavSection.jobOfferEngine:
        return AdminJobOfferEngineView(repository: _repository);
      case AdminNavSection.earningsWithdrawals:
        return AdminEarningsWithdrawalsView(repository: _repository);
      case AdminNavSection.workerSafetyConfig:
        return AdminWorkerSafetyConfigView(repository: _repository);
      case AdminNavSection.workerContent:
        return AdminWorkerContentView(repository: _repository);
      case AdminNavSection.integrationsHealth:
        return AdminIntegrationsHealthView(repository: _repository);
      case AdminNavSection.schedulerJobs:
        return AdminSchedulerJobsView(repository: _repository);
      case AdminNavSection.configLifecycle:
        return AdminConfigLifecycleView(repository: _repository);
      case AdminNavSection.discoveryAndRobots:
        return AdminDiscoveryAndRobotsView(repository: _repository);
    }
  }
}
