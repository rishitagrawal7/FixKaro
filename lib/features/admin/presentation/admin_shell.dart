import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../../core/config/startup_auth_config.dart';
import '../../../core/design_system/admin_editorial_theme.dart';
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
import 'admin_audit_log_integrity_view.dart';
import 'admin_cloud_cost_optimization_view.dart';

import 'admin_service_waitlist_view.dart';
import 'admin_intelligent_dispatch_view.dart';
import 'admin_customer_safety_sos_view.dart';
import 'admin_omnichannel_communication_view.dart';
import 'admin_financial_settlement_view.dart';
import 'admin_enterprise_b2b_view.dart';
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
import 'admin_launch_city_command_view.dart';
import 'admin_customer_churn_intelligence_view.dart';
import 'admin_worker_retention_performance_view.dart';
import 'admin_self_service_automation_view.dart';
import 'admin_marketing_attribution_growth_view.dart';
import 'admin_customer_acquisition_engine_view.dart';
import 'admin_customer_lifecycle_automation_view.dart';
import 'admin_worker_supply_acquisition_view.dart';
import 'admin_pricing_promotion_optimization_view.dart';
import 'admin_customer_wallet_ledger_view.dart';
import 'admin_worker_earnings_incentive_view.dart';
import 'admin_service_quality_assurance_view.dart';
import 'admin_membership_benefits_optimization_view.dart';
import 'admin_marketplace_capacity_simulation_view.dart';
import 'admin_executive_kpi_command_view.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_logo.dart';
import '../data/admin_repository.dart';

import 'admin_announcements_view.dart';
import 'admin_approval_engine_view.dart';
import 'admin_audit_logs_view.dart';
import 'admin_automation_view.dart';
import 'admin_bookings_view.dart';
import 'admin_customer_crm_view.dart';
import 'admin_customers_view.dart';
import 'admin_dashboard_view.dart';
import 'admin_disputes_incidents_view.dart';
import 'admin_inventory_ops_view.dart';
import 'admin_kyc_review_view.dart';
import 'admin_live_dispatch_board_view.dart';
import 'admin_login_screen.dart';
import 'admin_loyalty_center_view.dart';
import 'admin_operations_queue_view.dart';
import 'admin_payments_payouts_view.dart';
import 'admin_platform_settings_view.dart';
import 'admin_quality_intelligence_view.dart';
import 'admin_report_export_view.dart';
import 'admin_security_risk_view.dart';
import 'admin_attendance_view.dart';
import 'admin_services_catalog_view.dart';
import 'admin_service_area_view.dart';
import 'admin_staff_view.dart';
import 'admin_supplier_vendor_view.dart';
import 'admin_support_inbox_view.dart';
import 'admin_system_health_view.dart';
import 'admin_warranty_view.dart';
import 'admin_workers_view.dart';
import 'admin_business_intelligence_view.dart';
import 'admin_workforce_capacity_view.dart';
import 'admin_pricing_unit_economics_view.dart';
import 'admin_data_governance_view.dart';
import 'admin_feature_flags_view.dart';
import 'admin_view_as_preview_view.dart';
import 'admin_sla_escalation_view.dart';
import 'admin_revenue_leakage_view.dart';
import 'admin_task_workflow_view.dart';
import 'admin_integration_control_view.dart';
import 'admin_webhook_event_view.dart';
import 'admin_communication_campaign_view.dart';
import 'admin_refund_policy_view.dart';
import 'admin_document_vault_view.dart';
import 'admin_ops_command_view.dart';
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
import 'admin_knowledge_sop_view.dart';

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
            (frag.contains('cost') && s == AdminNavSection.operationalCostPlanning) ||
            (frag.contains('pipeline') && s == AdminNavSection.dataPipeline) ||
            (frag == 'kyc' && s == AdminNavSection.kyc) ||
            (frag == 'bookings' && s == AdminNavSection.bookings) ||
            (frag == 'payments' && s == AdminNavSection.payments) ||
            (frag == 'customers' && s == AdminNavSection.customers) ||
            (frag == 'inventory' && s == AdminNavSection.inventory) ||
            (frag == 'attendance' && s == AdminNavSection.attendance) ||
            (frag.contains('audit') && s == AdminNavSection.auditLogs)) {
          if (_selectedSection != s && mounted) {
            setState(() => _selectedSection = s);
          }
          break;
        }
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _checkFragment();
    if (kIsWeb) {
      _routeCheckTimer = Timer.periodic(
        const Duration(milliseconds: 200),
        (_) => _checkFragment(),
      );
    }
    if (!ENABLE_STARTUP_AUTH_PROMPT || !(_repository.currentAdminNotifier.value?.hasAdminAccess ?? false)) {
      _repository.restoreSession();
    }
  }

  @override
  void dispose() {
    _routeCheckTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleLogout() async {
    await _repository.logout();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const AdminLoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AdminUser?>(
      valueListenable: _repository.currentAdminNotifier,
      builder: (context, admin, _) {
        final hasAdminAccess = admin?.hasAdminAccess ?? false;

        if (ENABLE_STARTUP_AUTH_PROMPT && !hasAdminAccess) {
          return const AdminLoginScreen();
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
                      const FixKaroLogo.squircle(
                        height: 38,
                        width: 38,
                      ),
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

                // Navigation Groups
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    children: [
                      _buildGroupHeader('AI & DECISION SUPPORT', isCollapsed),
                      _buildNavItem(
                        AdminNavSection.aiCopilot,
                        'AI Operations Copilot',
                        Icons.auto_awesome_rounded,
                        isCollapsed,
                      ),
                      _buildGroupHeader('OPERATIONAL CONTROL', isCollapsed),
                      _buildNavItem(
                        AdminNavSection.dashboard,
                        'Analytics Dashboard',
                        Icons.dashboard_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.queue,
                        'Action Queue',
                        Icons.playlist_add_check_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.dispatchBoard,
                        'Live Dispatch Board',
                        Icons.alt_route_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.operationsAutomation,
                        'Ops Automation',
                        Icons.auto_mode_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.approvalEngine,
                        'Approval Engine',
                        Icons.gavel_rounded,
                        isCollapsed,
                      ),

                      _buildGroupHeader('CUSTOMER & ENGAGEMENT', isCollapsed),
                      _buildNavItem(
                        AdminNavSection.supportInbox,
                        'Support Inbox',
                        Icons.support_agent_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.customerCrm,
                        'Customer CRM',
                        Icons.contact_phone_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.loyaltyCenter,
                        'Loyalty & Growth',
                        Icons.stars_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.announcements,
                        'Announcements',
                        Icons.campaign_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.reports,
                        'Data Export Center',
                        Icons.download_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.health,
                        'System Health',
                        Icons.monitor_heart_rounded,
                        isCollapsed,
                      ),

                      _buildGroupHeader('SUPPLIERS & QUALITY', isCollapsed),
                      _buildNavItem(
                        AdminNavSection.supplierVendor,
                        'Suppliers & Vendors',
                        Icons.business_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.qualityIntelligence,
                        'Quality Intelligence',
                        Icons.verified_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.workers,
                        'Workers & Partners',
                        Icons.engineering_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.kyc,
                        'KYC Approvals',
                        Icons.verified_user_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.bookings,
                        'Live Bookings',
                        Icons.assignment_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.payouts,
                        'Worker Payouts',
                        Icons.account_balance_wallet_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.payments,
                        'Payments & Ledger',
                        Icons.receipt_long_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.customers,
                        'Customers Directory',
                        Icons.people_alt_rounded,
                        isCollapsed,
                      ),

                      _buildGroupHeader('CATALOG & COVERAGE', isCollapsed),
                      _buildNavItem(
                        AdminNavSection.services,
                        'Service Catalog',
                        Icons.category_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.serviceAreas,
                        'Service Areas',
                        Icons.map_rounded,
                        isCollapsed,
                      ),

                      _buildGroupHeader(
                        'INTELLIGENCE & GOVERNANCE',
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.businessIntelligence,
                        'Business Intelligence',
                        Icons.insights_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.workforceCapacity,
                        'Workforce Capacity',
                        Icons.people_outline_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.pricingEconomics,
                        'Pricing & Economics',
                        Icons.monetization_on_outlined,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.dataGovernance,
                        'Data Governance',
                        Icons.privacy_tip_outlined,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.featureFlags,
                        'Feature Flags',
                        Icons.flag_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.slaEscalations,
                        'SLA & Escalations',
                        Icons.timer_off_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.revenueLeakage,
                        'Revenue Leakage',
                        Icons.report_problem_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.taskWorkflow,
                        'Admin Tasks',
                        Icons.task_alt_rounded,
                        isCollapsed,
                      ),

                      _buildGroupHeader('API & POLICY CONTROL', isCollapsed),
                      _buildNavItem(
                        AdminNavSection.integrationControl,
                        'API Integrations',
                        Icons.hub_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.webhookEvent,
                        'Webhooks & Events',
                        Icons.webhook_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.communicationCampaign,
                        'Campaigns',
                        Icons.campaign_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.refundPolicy,
                        'Refund Policies',
                        Icons.policy_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.documentVault,
                        'Document Vault',
                        Icons.folder_shared_rounded,
                        isCollapsed,
                      ),

                      _buildGroupHeader(
                        'ADVANCED OPERATIONS & PLANNING',
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.opsCommand,
                        'Ops Command Center',
                        Icons.monitor_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.businessForecasting,
                        'Forecasting & Planning',
                        Icons.trending_up_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.partnerAccounts,
                        'B2B Partner Accounts',
                        Icons.business_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.disasterRecovery,
                        'Disaster Recovery',
                        Icons.backup_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.subscriptionManagement,
                        'Subscriptions',
                        Icons.stars_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.workerRecruitment,
                        'Worker Recruitment',
                        Icons.person_add_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.workerTraining,
                        'Worker Training',
                        Icons.school_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.procurementCost,
                        'Procurement & Cost',
                        Icons.shopping_bag_rounded,
                        isCollapsed,
                      ),

                      _buildGroupHeader(
                        'ENTERPRISE SCALE & GOVERNANCE',
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.multiCityBranch,
                        'Multi-City & Branches',
                        Icons.apartment_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.serviceRecovery,
                        'Service Recovery',
                        Icons.healing_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.workerIncentives,
                        'Worker Incentives',
                        Icons.emoji_events_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.externalPartner,
                        'External Partners',
                        Icons.handshake_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.dataImport,
                        'Data Import & Migration',
                        Icons.cloud_upload_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.changeManagement,
                        'Change Management',
                        Icons.published_with_changes_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.operationalCostPlanning,
                        'Cost & Resource Planning',
                        Icons.account_balance_wallet_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.knowledgeSop,
                        'Knowledge & SOPs',
                        Icons.menu_book_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.dataPipeline,
                        'Data Pipeline Control',
                        Icons.account_tree_rounded,
                        isCollapsed,
                      ),

                      _buildGroupHeader('SYSTEM & OPS', isCollapsed),
                      _buildNavItem(
                        AdminNavSection.securityRisk,
                        'Security & Risk',
                        Icons.shield_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.inventoryOps,
                        'Inventory Stock',
                        Icons.inventory_2_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.settings,
                        'Platform Settings',
                        Icons.tune_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.attendance,
                        'Worker Shifts',
                        Icons.alarm_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.warranty,
                        'Service Warranty',
                        Icons.build_circle_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.staff,
                        'Staff & Roles',
                        Icons.security_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.auditLogs,
                        'Audit Logs',
                        Icons.history_edu_rounded,
                        isCollapsed,
                      ),
                      _buildNavItem(
                        AdminNavSection.incidentResponse,
                        'Incident Management',
                        Icons.error_outline_rounded,
                        isCollapsed,
                      ),
                    ],
                  ),
                ),

                // Footer Profile & Logout
                Container(
                  padding: EdgeInsets.all(isCollapsed ? 12 : 16),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: Color(0xFF1F2937))),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF334155)),
                        ),
                        child: Center(
                          child: Text(
                            ((admin != null && admin.name.isNotEmpty)
                                    ? admin.name[0]
                                    : 'A')
                                .toUpperCase(),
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
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                admin?.name ?? 'Admin',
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
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1E293B),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  admin?.role ?? 'ADMIN',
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
                  ),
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
                                physics: const NeverScrollableScrollPhysics(),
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
                              color: const Color(0xFF10B981).withValues(alpha: 0.12),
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
                        valueListenable: AdminRepository.instance.adminContextNotifier,
                        builder: (context, adminCtx, _) {
                          final isSuperAdmin = adminCtx?.isSuperAdmin ?? true;
                          if (!isSuperAdmin) return const SizedBox.shrink();

                          return ValueListenableBuilder<Map<String, dynamic>?>(
                            valueListenable: AdminRepository.instance.viewAsNotifier,
                            builder: (context, activeSession, _) {
                              final isInPreview = activeSession != null;
                              final icon = Icon(
                                isInPreview ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                                size: 14,
                                color: isInPreview ? const Color(0xFFFBBF24) : const Color(0xFF60A5FA),
                              );
                              if (screenWidth <= 1050) {
                                return IconButton(
                                  tooltip: isInPreview ? 'Exit Preview' : 'View As (Preview)',
                                  icon: icon,
                                  onPressed: () async {
                                    if (isInPreview) {
                                      await AdminRepository.instance.endViewAs();
                                    } else {
                                      await AdminRepository.instance.startViewAs(targetRole: 'CUSTOMER');
                                    }
                                  },
                                );
                              }
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    if (isInPreview) {
                                      await AdminRepository.instance.endViewAs();
                                    } else {
                                      await AdminRepository.instance.startViewAs(targetRole: 'CUSTOMER');
                                    }
                                  },
                                  icon: icon,
                                  label: Text(
                                    isInPreview ? 'Exit Preview' : 'View As (Preview)',
                                    style: TextStyle(
                                      color: isInPreview ? const Color(0xFFFBBF24) : const Color(0xFF60A5FA),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(
                                      color: isInPreview ? const Color(0xFFD97706) : const Color(0xFF2563EB).withValues(alpha: 0.5),
                                    ),
                                    backgroundColor: isInPreview
                                        ? const Color(0xFFD97706).withValues(alpha: 0.15)
                                        : const Color(0xFF2563EB).withValues(alpha: 0.1),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
                            icon: const Icon(Icons.arrow_back_rounded, size: 16, color: Color(0xFFD5B572)),
                            onPressed: () => Navigator.of(context).pop(),
                          )
                        else
                          OutlinedButton.icon(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.arrow_back_rounded, size: 14, color: Color(0xFFD5B572)),
                            label: const Text(
                              'Exit Admin Mode',
                              style: TextStyle(
                                color: Color(0xFFD5B572),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0x44D5B572)),
                              backgroundColor: const Color(0x1AD5B572),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                      valueListenable: AdminRepository.instance.viewAsNotifier,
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

  String _getSectionGroup(AdminNavSection section) {
    switch (section) {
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
      case AdminNavSection.dashboard: return 'Analytics Dashboard';
      case AdminNavSection.queue: return 'Action Queue';
      case AdminNavSection.health: return 'System Health Monitor';
      case AdminNavSection.dispatchBoard: return 'Live Dispatch Board';
      case AdminNavSection.operationsAutomation: return 'Operations Automation';
      case AdminNavSection.approvalEngine: return 'Approval Engine';
      case AdminNavSection.opsCommand: return 'Operations Command Center';
      case AdminNavSection.supportInbox: return 'Support Inbox';
      case AdminNavSection.customerCrm: return 'Customer CRM';
      case AdminNavSection.loyaltyCenter: return 'Loyalty & Growth Center';
      case AdminNavSection.announcements: return 'Announcements';
      case AdminNavSection.reports: return 'Data Export Center';
      case AdminNavSection.supplierVendor: return 'Suppliers & Vendors';
      case AdminNavSection.qualityIntelligence: return 'Quality Intelligence';
      case AdminNavSection.workers: return 'Workers & Partners';
      case AdminNavSection.kyc: return 'KYC Approvals';
      case AdminNavSection.bookings: return 'Live Bookings';
      case AdminNavSection.dispatch: return 'Booking Dispatch';
      case AdminNavSection.payments: return 'Payments & Ledger';
      case AdminNavSection.payouts: return 'Worker Payouts';
      case AdminNavSection.customers: return 'Customers Directory';
      case AdminNavSection.disputes: return 'Disputes & Incidents';
      case AdminNavSection.incidents: return 'Incidents';
      case AdminNavSection.services: return 'Service Catalog';
      case AdminNavSection.staff: return 'Staff & Roles';
      case AdminNavSection.inventory: return 'Inventory';
      case AdminNavSection.inventoryOps: return 'Inventory Stock';
      case AdminNavSection.attendance: return 'Worker Shifts & Attendance';
      case AdminNavSection.warranty: return 'Service Warranty';
      case AdminNavSection.serviceAreas: return 'Service Areas & Pincodes';
      case AdminNavSection.auditLogs: return 'Audit Logs';
      case AdminNavSection.settings: return 'Platform Settings';
      case AdminNavSection.securityRisk: return 'Security & Risk';
      case AdminNavSection.businessIntelligence: return 'Business Intelligence';
      case AdminNavSection.workforceCapacity: return 'Workforce Capacity';
      case AdminNavSection.pricingEconomics: return 'Pricing & Unit Economics';
      case AdminNavSection.dataGovernance: return 'Data Governance';
      case AdminNavSection.featureFlags: return 'Feature Flags';
      case AdminNavSection.slaEscalations: return 'SLA & Escalations';
      case AdminNavSection.revenueLeakage: return 'Revenue Leakage Detector';
      case AdminNavSection.taskWorkflow: return 'Admin Tasks & Workflows';
      case AdminNavSection.integrationControl: return 'API Integrations';
      case AdminNavSection.webhookEvent: return 'Webhooks & Events';
      case AdminNavSection.communicationCampaign: return 'Communication Campaigns';
      case AdminNavSection.refundPolicy: return 'Refund Policies & Adjustments';
      case AdminNavSection.documentVault: return 'Document Vault';
      case AdminNavSection.businessForecasting: return 'Forecasting & Planning';
      case AdminNavSection.partnerAccounts: return 'B2B Partner Accounts';
      case AdminNavSection.disasterRecovery: return 'Disaster Recovery';
      case AdminNavSection.subscriptionManagement: return 'Subscription Management';
      case AdminNavSection.workerRecruitment: return 'Worker Recruitment';
      case AdminNavSection.workerTraining: return 'Worker Training Academy';
      case AdminNavSection.procurementCost: return 'Procurement & Cost';
      case AdminNavSection.multiCityBranch: return 'Multi-City & Branches';
      case AdminNavSection.serviceRecovery: return 'Service Recovery';
      case AdminNavSection.workerIncentives: return 'Worker Incentives';
      case AdminNavSection.externalPartner: return 'External Partners';
      case AdminNavSection.dataImport: return 'Data Import & Migration';
      case AdminNavSection.changeManagement: return 'Change Management';
      case AdminNavSection.operationalCostPlanning: return 'Cost & Resource Planning';
      case AdminNavSection.knowledgeSop: return 'Knowledge Base & SOPs';
      case AdminNavSection.aiCopilot: return 'AI Operations Copilot';
      case AdminNavSection.dataPipeline: return 'Data Pipeline Control';
      case AdminNavSection.incidentResponse: return 'Incident Management';
      case AdminNavSection.contracts: return 'Contracts';
      case AdminNavSection.developerPortal: return 'Developer Portal';
      case AdminNavSection.localization: return 'Localization';
      case AdminNavSection.referralsGrowth: return 'Referrals & Growth';
      case AdminNavSection.amcSubscriptions: return 'AMC Subscriptions';
      case AdminNavSection.marketplaceIntelligence: return 'Marketplace Intelligence';
      case AdminNavSection.trustVerification: return 'Trust & Verification';
      case AdminNavSection.taxReconciliation: return 'Tax Reconciliation';
      case AdminNavSection.releaseGovernance: return 'Release Governance';
      case AdminNavSection.serviceWaitlist: return 'Service Waitlist';
      case AdminNavSection.intelligentDispatch: return 'Intelligent Dispatch';
      case AdminNavSection.customerSafetySos: return 'Customer Safety & SOS';
      case AdminNavSection.omnichannelCommunication: return 'Omnichannel Communication';
      case AdminNavSection.financialSettlement: return 'Financial Settlement';
      case AdminNavSection.enterpriseB2b: return 'Enterprise B2B';
      case AdminNavSection.platformIntelligenceDecision: return 'Platform Intelligence';
      case AdminNavSection.workerAssetEquipment: return 'Worker Assets & Equipment';
      case AdminNavSection.environmentSecrets: return 'Environment & Secrets';
      case AdminNavSection.databaseMigration: return 'Database Migrations';
      case AdminNavSection.backupRestoreVerification: return 'Backup & Restore Verification';
      case AdminNavSection.loadStressTesting: return 'Load & Stress Testing';
      case AdminNavSection.securityAuditCompliance: return 'Security Audit & Compliance';
      case AdminNavSection.domainSslGateway: return 'Domain, SSL & Gateway';
      case AdminNavSection.releaseValidation: return 'Release Validation';
      case AdminNavSection.incidentAlertAutomation: return 'Incident Alert Automation';
      case AdminNavSection.productionLaunchControl: return 'Production Launch Control';
      case AdminNavSection.legalRegulatoryLaunch: return 'Legal & Regulatory';
      case AdminNavSection.mobileAppStoreRelease: return 'Mobile App Store Release';
      case AdminNavSection.providerActivationCertification: return 'Provider Activation & Certification';
      case AdminNavSection.onboardingOptimization: return 'Onboarding Optimization';
      case AdminNavSection.unitEconomicsControl: return 'Unit Economics Control';
      case AdminNavSection.launchCityCommand: return 'Launch City Command';
      case AdminNavSection.customerChurnIntelligence: return 'Customer Churn Intelligence';
      case AdminNavSection.workerRetentionPerformance: return 'Worker Retention & Performance';
      case AdminNavSection.selfServiceAutomation: return 'Self-Service Automation';
      case AdminNavSection.marketingAttributionGrowth: return 'Marketing Attribution & Growth';
      case AdminNavSection.customerAcquisitionEngine: return 'Customer Acquisition Engine';
      case AdminNavSection.customerLifecycleAutomation: return 'Customer Lifecycle Automation';
      case AdminNavSection.workerSupplyAcquisition: return 'Worker Supply Acquisition';
      case AdminNavSection.pricingPromotionOptimization: return 'Pricing & Promotion Optimization';
      case AdminNavSection.customerWalletLedger: return 'Customer Wallet & Ledger';
      case AdminNavSection.workerEarningsIncentive: return 'Worker Earnings & Incentives';
      case AdminNavSection.serviceQualityAssurance: return 'Service Quality Assurance';
      case AdminNavSection.membershipBenefitsOptimization: return 'Membership & Benefits';
      case AdminNavSection.marketplaceCapacitySimulation: return 'Marketplace Capacity Simulation';
      case AdminNavSection.executiveKpiCommand: return 'Executive KPI Command';
      case AdminNavSection.dataMigrationSeeding: return 'Data Migration & Seeding';
      case AdminNavSection.databasePerformanceCenter: return 'Database Performance Center';
      case AdminNavSection.apiTrafficRateLimit: return 'API Traffic & Rate Limits';
      case AdminNavSection.dataQualityIntegrity: return 'Data Quality & Integrity';
      case AdminNavSection.cacheQueueManagement: return 'Cache & Queue Management';
      case AdminNavSection.apiVersioningCompatibility: return 'API Versioning & Compatibility';
      case AdminNavSection.searchPerformanceIndex: return 'Search Performance Index';
      case AdminNavSection.fileSecurityScanning: return 'File Security Scanning';
      case AdminNavSection.auditLogIntegrityCenter: return 'Audit Log Integrity Center';
      case AdminNavSection.cloudCostOptimization: return 'Cloud Cost Optimization';
      case AdminNavSection.productionServerDeployment: return 'Production Server Deployment';
      case AdminNavSection.postgresRedisActivation: return 'PostgreSQL & Redis Activation';
      case AdminNavSection.paymentActivationWorkflow: return 'Payment Gateway Activation';
      case AdminNavSection.communicationActivationWorkflow: return 'Communication Activation';
      case AdminNavSection.mapsActivationWorkflow: return 'Maps & Location Activation';
      case AdminNavSection.domainDnsSslGolive: return 'Domain, DNS & SSL Go-Live';
      case AdminNavSection.realDeviceSmokeTesting: return 'Real Device Smoke Testing';
      case AdminNavSection.securityAssessmentPentest: return 'Security Assessment & Pentest';
      case AdminNavSection.firstCityGoliveCommand: return 'First City Go-Live Command';
    }
  }

  Widget _buildSectionContent(AdminNavSection section) {
    switch (section) {
      case AdminNavSection.dashboard:
        return const AdminDashboardView();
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
        return const AdminSupplierVendorView();
      case AdminNavSection.qualityIntelligence:
        return const AdminQualityIntelligenceView();
      case AdminNavSection.approvalEngine:
        return const AdminApprovalEngineView();
      case AdminNavSection.announcements:
        return const AdminAnnouncementsView();
      case AdminNavSection.reports:
        return const AdminReportExportView();
      case AdminNavSection.settings:
        return const AdminPlatformSettingsView();
      case AdminNavSection.workers:
        return const AdminWorkersView();
      case AdminNavSection.kyc:
        return const AdminKycReviewView();
      case AdminNavSection.bookings:
      case AdminNavSection.dispatch:
        return const AdminBookingsView();
      case AdminNavSection.payments:
      case AdminNavSection.payouts:
        return const AdminPaymentsPayoutsView();
      case AdminNavSection.customers:
        return const AdminCustomersView();
      case AdminNavSection.disputes:
      case AdminNavSection.incidents:
        return const AdminDisputesIncidentsView();
      case AdminNavSection.services:
        return const AdminServicesCatalogView();
      case AdminNavSection.serviceAreas:
        return const AdminServiceAreaView();
      case AdminNavSection.staff:
        return const AdminStaffView();
      case AdminNavSection.inventory:
      case AdminNavSection.inventoryOps:
        return const AdminInventoryOpsView();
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
        return const AdminPricingUnitEconomicsView();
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
        return const AdminRefundPolicyView();
      case AdminNavSection.documentVault:
        return const AdminDocumentVaultView();
      case AdminNavSection.opsCommand:
        return const AdminOpsCommandView();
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
        return const AdminKnowledgeSopView();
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
        return const AdminEnterpriseB2bView();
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
        return AdminLaunchCityCommandView(repository: _repository);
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
        return AdminServiceQualityAssuranceView(repository: _repository);
      case AdminNavSection.membershipBenefitsOptimization:
        return AdminMembershipBenefitsOptimizationView(repository: _repository);
      case AdminNavSection.marketplaceCapacitySimulation:
        return AdminMarketplaceCapacitySimulationView(repository: _repository);
      case AdminNavSection.executiveKpiCommand:
        return AdminExecutiveKpiCommandView(repository: _repository);
      case AdminNavSection.marketingAttributionGrowth:
        return AdminMarketingAttributionGrowthView(repository: _repository);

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
        return AdminAuditLogIntegrityView(repository: _repository);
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
    }
  }
}
