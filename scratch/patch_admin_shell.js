const fs = require('fs');
const path = require('path');

const filePath = path.join(__dirname, '..', 'lib', 'features', 'admin', 'presentation', 'admin_shell.dart');
let content = fs.readFileSync(filePath, 'utf8').replace(/\r\n/g, '\n');

// 0. Remove obsolete login screen imports and references
content = content.replace("import 'admin_login_screen.dart';\n", '');
content = content.replace("import '../../../core/config/startup_auth_config.dart';\n", '');

// Replace conditional restoreSession
content = content.replace(
  /if \(!ENABLE_STARTUP_AUTH_PROMPT \|\| !\(_repository\.currentAdminNotifier\.value\?\.hasAdminAccess \?\? false\)\) \{\s*_repository\.restoreSession\(\);\s*\}/,
  '_repository.restoreSession();'
);

// Replace _handleLogout
content = content.replace(
  /Future<void> _handleLogout\(\) async \{\s*await _repository\.logout\(\);\s*if \(!mounted\) return;\s*Navigator\.of\(context\)\.pushReplacement\(\s*MaterialPageRoute\(builder: \(_\) => const AdminLoginScreen\(\)\),\s*\);\s*\}/,
  'Future<void> _handleLogout() async {\n    await _repository.logout();\n    if (!mounted) return;\n    if (mounted) setState(() {});\n  }'
);

// Remove login gate in build()
content = content.replace(
  /final hasAdminAccess = admin\?\.hasAdminAccess \?\? false;\s*if \(ENABLE_STARTUP_AUTH_PROMPT && !hasAdminAccess\) \{\s*return const AdminLoginScreen\(\);\s*\}/,
  ''
);

// 1. Ensure imports
if (!content.includes('admin_feature_flags.dart')) {
  content = content.replace(
    "import '../../../core/design_system/admin_editorial_theme.dart';",
    "import '../../../core/config/admin_feature_flags.dart';\nimport '../../../core/design_system/admin_editorial_theme.dart';\nimport 'widgets/admin_not_found_view.dart';"
  );
}

// 2. Ensure new enum values in AdminNavSection
const enumNewEntries = [
  'tasksApprovals',
  'issuesEscalations',
  'cashCollection',
  'coupons',
  'reviews',
  'notifications',
  'banners',
];

for (const entry of enumNewEntries) {
  if (!content.includes(`  ${entry},`)) {
    content = content.replace('firstCityGoliveCommand,', `firstCityGoliveCommand,\n  ${entry},`);
  }
}

// 3. Update _checkFragment
const oldFragCheck = `            (frag == 'attendance' && s == AdminNavSection.attendance) ||
            (frag.contains('audit') && s == AdminNavSection.auditLogs)) {`;

const newFragCheck = `            (frag == 'attendance' && s == AdminNavSection.attendance) ||
            (frag.contains('task') && s == AdminNavSection.tasksApprovals) ||
            (frag.contains('approval') && s == AdminNavSection.tasksApprovals) ||
            (frag.contains('issue') && s == AdminNavSection.issuesEscalations) ||
            (frag.contains('escalat') && s == AdminNavSection.issuesEscalations) ||
            (frag.contains('cash') && s == AdminNavSection.cashCollection) ||
            (frag.contains('coupon') && s == AdminNavSection.coupons) ||
            (frag.contains('promo') && s == AdminNavSection.coupons) ||
            (frag.contains('review') && s == AdminNavSection.reviews) ||
            (frag.contains('rating') && s == AdminNavSection.reviews) ||
            (frag.contains('notif') && s == AdminNavSection.notifications) ||
            (frag.contains('banner') && s == AdminNavSection.banners) ||
            (frag.contains('audit') && s == AdminNavSection.auditLogs)) {`;

if (content.includes(oldFragCheck)) {
  content = content.replace(oldFragCheck, newFragCheck);
}

// 4. Role declaration in build()
if (!content.includes('final isOps = role ==')) {
  content = content.replace(
    '        final screenWidth = MediaQuery.of(context).size.width;',
    `        final role = (admin?.role ?? 'ADMIN').toUpperCase();
        final isOps = role == 'OPS' || role == 'STAFF';
        final isFinance = role == 'FINANCE';
        final isAdmin = role == 'ADMIN' || (!isOps && !isFinance);

        final screenWidth = MediaQuery.of(context).size.width;`
  );
}

// 5. Replace Navigation Groups ListView with Lean 6-Group Sidebar
const navGroupsStartMarker = '// Navigation Groups';
const navGroupsEndMarker = '// Footer Profile & Logout';

const idxStart = content.indexOf(navGroupsStartMarker);
const idxEnd = content.indexOf(navGroupsEndMarker);

if (idxStart !== -1 && idxEnd !== -1) {
  const newSidebarList = `// Navigation Groups (6 Launch Groups with Role-Based Access)
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    children: [
                      // ── 1. OPERATIONS ──
                      if (isAdmin || isOps) ...[
                        _buildGroupHeader('OPERATIONS', isCollapsed),
                        _buildNavItem(AdminNavSection.dashboard, 'Dashboard', Icons.dashboard_rounded, isCollapsed),
                        _buildNavItem(AdminNavSection.bookings, 'Live Bookings', Icons.assignment_rounded, isCollapsed),
                        _buildNavItem(AdminNavSection.dispatchBoard, 'Dispatch Board', Icons.alt_route_rounded, isCollapsed),
                        _buildNavItem(AdminNavSection.tasksApprovals, 'Tasks & Approvals', Icons.task_alt_rounded, isCollapsed),
                        _buildNavItem(AdminNavSection.issuesEscalations, 'Issues & Escalations', Icons.report_problem_rounded, isCollapsed),
                      ] else if (isFinance) ...[
                        _buildGroupHeader('OPERATIONS', isCollapsed),
                        _buildNavItem(AdminNavSection.dashboard, 'Dashboard (Read-only)', Icons.dashboard_rounded, isCollapsed),
                      ],

                      // ── 2. PEOPLE ──
                      if (isAdmin || isOps) ...[
                        _buildGroupHeader('PEOPLE', isCollapsed),
                        _buildNavItem(AdminNavSection.workers, 'Workers', Icons.engineering_rounded, isCollapsed),
                        _buildNavItem(AdminNavSection.customers, 'Customers', Icons.people_alt_rounded, isCollapsed),
                      ],

                      // ── 3. MONEY ──
                      if (isAdmin || isFinance) ...[
                        _buildGroupHeader('MONEY', isCollapsed),
                        _buildNavItem(AdminNavSection.payments, 'Payments & Ledger', Icons.receipt_long_rounded, isCollapsed),
                        _buildNavItem(AdminNavSection.payouts, 'Worker Payouts', Icons.account_balance_wallet_rounded, isCollapsed),
                        _buildNavItem(AdminNavSection.cashCollection, 'Cash Collection', Icons.payments_rounded, isCollapsed),
                        _buildNavItem(AdminNavSection.coupons, 'Coupons & Promos', Icons.confirmation_number_rounded, isCollapsed),
                      ],

                      // ── 4. CATALOG ──
                      if (isAdmin || isOps) ...[
                        _buildGroupHeader('CATALOG', isCollapsed),
                        _buildNavItem(AdminNavSection.services, isOps ? 'Services (Read-only)' : 'Services', Icons.category_rounded, isCollapsed),
                        _buildNavItem(AdminNavSection.serviceAreas, 'Service Areas', Icons.map_rounded, isCollapsed),
                      ],

                      // ── 5. ENGAGEMENT ──
                      if (isAdmin || isOps) ...[
                        _buildGroupHeader('ENGAGEMENT', isCollapsed),
                        _buildNavItem(AdminNavSection.supportInbox, 'Support Inbox', Icons.support_agent_rounded, isCollapsed),
                        _buildNavItem(AdminNavSection.reviews, 'Reviews & Ratings', Icons.star_rate_rounded, isCollapsed),
                        _buildNavItem(AdminNavSection.notifications, 'Notifications', Icons.notifications_active_rounded, isCollapsed),
                        _buildNavItem(AdminNavSection.banners, 'Banners & Content', Icons.view_carousel_rounded, isCollapsed),
                      ],

                      // ── 6. SYSTEM ──
                      if (isAdmin) ...[
                        _buildGroupHeader('SYSTEM', isCollapsed),
                        _buildNavItem(AdminNavSection.settings, 'Settings', Icons.tune_rounded, isCollapsed),
                        _buildNavItem(AdminNavSection.staff, 'Staff & Roles', Icons.security_rounded, isCollapsed),
                        _buildNavItem(AdminNavSection.auditLogs, 'Audit Logs', Icons.history_edu_rounded, isCollapsed),
                      ] else if (isFinance) ...[
                        _buildGroupHeader('SYSTEM', isCollapsed),
                        _buildNavItem(AdminNavSection.auditLogs, 'Financial Audit Logs', Icons.history_edu_rounded, isCollapsed),
                      ],
                    ],
                  ),
                ),

                `;

  content = content.slice(0, idxStart) + newSidebarList + content.slice(idxEnd);
  console.log('Sidebar Navigation Groups replaced successfully.');
} else {
  console.error('Could not find sidebar nav groups markers!');
}

// 6. Add Helper Methods before _getSectionGroup: _buildPlaceholderView and _isPostponedSection
if (!content.includes('bool _isPostponedSection(')) {
  const helperMethods = `  Widget _buildPlaceholderView(String title, String subtitle) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 500),
        margin: const EdgeInsets.all(32),
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: AdminEditorialTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AdminEditorialTheme.cardBorder),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AdminEditorialTheme.accentGold.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.hourglass_top_rounded,
                size: 40,
                color: AdminEditorialTheme.accentGold,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              style: const TextStyle(
                color: AdminEditorialTheme.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              subtitle,
              style: const TextStyle(
                color: AdminEditorialTheme.textSecondary,
                fontSize: 13,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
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
      case AdminNavSection.enterpriseB2b:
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
      case AdminNavSection.featureFlags:
      case AdminNavSection.integrationControl:
      case AdminNavSection.developerPortal:
      case AdminNavSection.apiTrafficRateLimit:
      case AdminNavSection.apiVersioningCompatibility:
      case AdminNavSection.webhookEvent:
      case AdminNavSection.documentVault:
      case AdminNavSection.knowledgeSop:
      case AdminNavSection.inventory:
      case AdminNavSection.inventoryOps:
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
      case AdminNavSection.serviceQualityAssurance:
      case AdminNavSection.membershipBenefitsOptimization:
      case AdminNavSection.marketplaceCapacitySimulation:
      case AdminNavSection.marketplaceIntelligence:
      case AdminNavSection.executiveKpiCommand:
      case AdminNavSection.pricingEconomics:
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
      case AdminNavSection.launchCityCommand:
      case AdminNavSection.selfServiceAutomation:
      case AdminNavSection.marketingAttributionGrowth:
      case AdminNavSection.pricingPromotionOptimization:
      case AdminNavSection.auditLogIntegrityCenter:
      case AdminNavSection.opsCommand:
      case AdminNavSection.refundPolicy:
      case AdminNavSection.announcements:
      case AdminNavSection.reports:
      case AdminNavSection.supplierVendor:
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

  String _getSectionGroup(AdminNavSection section) {`;

  content = content.replace('  String _getSectionGroup(AdminNavSection section) {', helperMethods);
  console.log('Helper methods inserted.');
}

// 7. Update _getSectionGroup for new sections
if (!content.includes('case AdminNavSection.tasksApprovals:')) {
  content = content.replace(
    '      case AdminNavSection.dashboard:\n      case AdminNavSection.queue:',
    `      case AdminNavSection.tasksApprovals:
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
      case AdminNavSection.queue:`
  );
}

// 8. Update _getSectionTitle for new sections
if (!content.includes("case AdminNavSection.tasksApprovals: return 'Tasks & Approvals';")) {
  content = content.replace(
    "      case AdminNavSection.dashboard: return 'Analytics Dashboard';",
    `      case AdminNavSection.tasksApprovals: return 'Tasks & Approvals';
      case AdminNavSection.issuesEscalations: return 'Issues & Escalations';
      case AdminNavSection.cashCollection: return 'Cash Collection';
      case AdminNavSection.coupons: return 'Coupons & Promos';
      case AdminNavSection.reviews: return 'Reviews & Ratings';
      case AdminNavSection.notifications: return 'Notifications';
      case AdminNavSection.banners: return 'Banners & Content';
      case AdminNavSection.dashboard: return 'Dashboard';`
  );
}

// 9. Update _buildSectionContent with 404 guard and new section cases
const buildSectionContentStart = `  Widget _buildSectionContent(AdminNavSection section) {
    switch (section) {`;

const newBuildSectionContent = `  Widget _buildSectionContent(AdminNavSection section) {
    final role = (_repository.currentAdminNotifier.value?.role ?? 'ADMIN').toUpperCase();
    final isOps = role == 'OPS' || role == 'STAFF';
    final isFinance = role == 'FINANCE';

    // 1. Postponed modules guard (404 Not Found)
    if (_isPostponedSection(section) && !kAdvancedModules) {
      return AdminNotFoundView(
        moduleName: _getSectionTitle(section),
        onBackToDashboard: () => setState(() => _selectedSection = AdminNavSection.dashboard),
      );
    }

    // 2. Role-based forbidden access check
    if (isOps && (section == AdminNavSection.payments ||
                  section == AdminNavSection.payouts ||
                  section == AdminNavSection.cashCollection ||
                  section == AdminNavSection.coupons ||
                  section == AdminNavSection.settings ||
                  section == AdminNavSection.staff ||
                  section == AdminNavSection.auditLogs)) {
      return AdminNotFoundView(
        moduleName: 'Access Denied: Role OPS is restricted from Money, Settings, Staff, and Audit Logs.',
        onBackToDashboard: () => setState(() => _selectedSection = AdminNavSection.dashboard),
      );
    }

    if (isFinance && (section != AdminNavSection.dashboard &&
                      section != AdminNavSection.payments &&
                      section != AdminNavSection.payouts &&
                      section != AdminNavSection.cashCollection &&
                      section != AdminNavSection.coupons &&
                      section != AdminNavSection.auditLogs)) {
      return AdminNotFoundView(
        moduleName: 'Access Denied: Role FINANCE is restricted from Operations, People, Catalog, and Settings.',
        onBackToDashboard: () => setState(() => _selectedSection = AdminNavSection.dashboard),
      );
    }

    switch (section) {
      case AdminNavSection.tasksApprovals:
        return const AdminApprovalEngineView();
      case AdminNavSection.issuesEscalations:
        return const AdminDisputesIncidentsView();
      case AdminNavSection.cashCollection:
        return _buildPlaceholderView('Cash Collection', 'Per-worker cash in hand, settlements and ledger tracking.');
      case AdminNavSection.coupons:
        return _buildPlaceholderView('Coupons & Promos', 'Discount codes, usage limits and promotional campaigns.');
      case AdminNavSection.reviews:
        return _buildPlaceholderView('Reviews & Ratings', 'Customer feedback, star ratings, and worker performance scores.');
      case AdminNavSection.notifications:
        return _buildPlaceholderView('Notifications', 'Lifecycle message templates and Push/SMS/WhatsApp channel controls.');
      case AdminNavSection.banners:
        return _buildPlaceholderView('Banners & Content', 'App homepage banners, scheduling, and promotional carousel controls.');`;

if (content.includes(buildSectionContentStart)) {
  content = content.replace(buildSectionContentStart, newBuildSectionContent);
  console.log('_buildSectionContent updated with 404 guard and new cases.');
}

fs.writeFileSync(filePath, content, 'utf8');
console.log('Successfully patched admin_shell.dart!');
