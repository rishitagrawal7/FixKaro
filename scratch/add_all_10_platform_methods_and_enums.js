const fs = require('fs');

// 1. Update admin_repository.dart
let repoContent = fs.readFileSync('lib/features/admin/data/admin_repository.dart', 'utf8');

const repoMethodsToAdd = `
  // 1. Customer Acquisition Engine
  Future<Map<String, dynamic>?> fetchCustomerAcquisitionDashboard() async {
    try {
      final res = await ApiClient().get('\${ApiConfig.baseUrl}/api/v1/admin/customer-acquisition/dashboard');
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: fetchCustomerAcquisitionDashboard failed: $e'); }
    return null;
  }
  Future<Map<String, dynamic>?> createAcquisitionCampaign(Map<String, dynamic> payload) async {
    try {
      final res = await ApiClient().post('\${ApiConfig.baseUrl}/api/v1/admin/customer-acquisition/campaigns', data: payload);
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: createAcquisitionCampaign failed: $e'); }
    return null;
  }

  // 2. Customer Lifecycle Automation
  Future<Map<String, dynamic>?> fetchCustomerLifecycleDashboard() async {
    try {
      final res = await ApiClient().get('\${ApiConfig.baseUrl}/api/v1/admin/customer-lifecycle/dashboard');
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: fetchCustomerLifecycleDashboard failed: $e'); }
    return null;
  }
  Future<Map<String, dynamic>?> triggerLifecycleAction(Map<String, dynamic> payload) async {
    try {
      final res = await ApiClient().post('\${ApiConfig.baseUrl}/api/v1/admin/customer-lifecycle/actions', data: payload);
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: triggerLifecycleAction failed: $e'); }
    return null;
  }

  // 3. Worker Supply Acquisition & Expansion
  Future<Map<String, dynamic>?> fetchWorkerSupplyAcquisitionDashboard() async {
    try {
      final res = await ApiClient().get('\${ApiConfig.baseUrl}/api/v1/admin/worker-supply-acquisition/dashboard');
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: fetchWorkerSupplyAcquisitionDashboard failed: $e'); }
    return null;
  }
  Future<Map<String, dynamic>?> createSupplyExpansionPlan(Map<String, dynamic> payload) async {
    try {
      final res = await ApiClient().post('\${ApiConfig.baseUrl}/api/v1/admin/worker-supply-acquisition/expansion-plans', data: payload);
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: createSupplyExpansionPlan failed: $e'); }
    return null;
  }

  // 4. Pricing & Promotion Optimization
  Future<Map<String, dynamic>?> fetchPricingPromotionOptimizationDashboard() async {
    try {
      final res = await ApiClient().get('\${ApiConfig.baseUrl}/api/v1/admin/pricing-promotion-optimization/dashboard');
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: fetchPricingPromotionOptimizationDashboard failed: $e'); }
    return null;
  }
  Future<Map<String, dynamic>?> createPriceExperiment(Map<String, dynamic> payload) async {
    try {
      final res = await ApiClient().post('\${ApiConfig.baseUrl}/api/v1/admin/pricing-promotion-optimization/experiments', data: payload);
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: createPriceExperiment failed: $e'); }
    return null;
  }

  // 5. Customer Wallet & Stored Value Ledger
  Future<Map<String, dynamic>?> fetchCustomerWalletLedgerDashboard() async {
    try {
      final res = await ApiClient().get('\${ApiConfig.baseUrl}/api/v1/admin/customer-wallet/dashboard');
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: fetchCustomerWalletLedgerDashboard failed: $e'); }
    return null;
  }
  Future<Map<String, dynamic>?> recordWalletTransaction(Map<String, dynamic> payload) async {
    try {
      final res = await ApiClient().post('\${ApiConfig.baseUrl}/api/v1/admin/customer-wallet/transactions', data: payload);
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: recordWalletTransaction failed: $e'); }
    return null;
  }

  // 6. Worker Earnings & Incentive Optimization
  Future<Map<String, dynamic>?> fetchWorkerEarningsIncentiveDashboard() async {
    try {
      final res = await ApiClient().get('\${ApiConfig.baseUrl}/api/v1/admin/worker-earnings-incentive/dashboard');
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: fetchWorkerEarningsIncentiveDashboard failed: $e'); }
    return null;
  }
  Future<Map<String, dynamic>?> upsertIncentiveProgram(Map<String, dynamic> payload) async {
    try {
      final res = await ApiClient().post('\${ApiConfig.baseUrl}/api/v1/admin/worker-earnings-incentive/programs', data: payload);
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: upsertIncentiveProgram failed: $e'); }
    return null;
  }

  // 7. Customer Service Quality Assurance
  Future<Map<String, dynamic>?> fetchServiceQualityAssuranceDashboard() async {
    try {
      final res = await ApiClient().get('\${ApiConfig.baseUrl}/api/v1/admin/service-quality-assurance/dashboard');
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: fetchServiceQualityAssuranceDashboard failed: $e'); }
    return null;
  }
  Future<Map<String, dynamic>?> createQualityAudit(Map<String, dynamic> payload) async {
    try {
      final res = await ApiClient().post('\${ApiConfig.baseUrl}/api/v1/admin/service-quality-assurance/audits', data: payload);
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: createQualityAudit failed: $e'); }
    return null;
  }

  // 8. Membership & Benefits Optimization
  Future<Map<String, dynamic>?> fetchMembershipBenefitsOptimizationDashboard() async {
    try {
      final res = await ApiClient().get('\${ApiConfig.baseUrl}/api/v1/admin/membership-benefits-optimization/dashboard');
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: fetchMembershipBenefitsOptimizationDashboard failed: $e'); }
    return null;
  }
  Future<Map<String, dynamic>?> updateBenefitEligibility(Map<String, dynamic> payload) async {
    try {
      final res = await ApiClient().post('\${ApiConfig.baseUrl}/api/v1/admin/membership-benefits-optimization/eligibility', data: payload);
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: updateBenefitEligibility failed: $e'); }
    return null;
  }

  // 9. Marketplace Capacity & Launch Simulation
  Future<Map<String, dynamic>?> fetchMarketplaceCapacitySimulationDashboard() async {
    try {
      final res = await ApiClient().get('\${ApiConfig.baseUrl}/api/v1/admin/marketplace-capacity-simulation/dashboard');
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: fetchMarketplaceCapacitySimulationDashboard failed: $e'); }
    return null;
  }
  Future<Map<String, dynamic>?> runCapacitySimulation(Map<String, dynamic> payload) async {
    try {
      final res = await ApiClient().post('\${ApiConfig.baseUrl}/api/v1/admin/marketplace-capacity-simulation/scenarios', data: payload);
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: runCapacitySimulation failed: $e'); }
    return null;
  }

  // 10. Executive Business Command & KPI Center
  Future<Map<String, dynamic>?> getExecutiveKpiDashboard() async {
    try {
      final res = await ApiClient().get('\${ApiConfig.baseUrl}/api/v1/admin/executive-kpis/dashboard');
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: getExecutiveKpiDashboard failed: $e'); }
    return null;
  }
  Future<List<dynamic>> getKpiTargets() async {
    try {
      final res = await ApiClient().get('\${ApiConfig.baseUrl}/api/v1/admin/executive-kpis/targets');
      if (res != null && res['data'] is List) return res['data'] as List<dynamic>;
    } catch (e) { debugPrint('AdminRepository: getKpiTargets failed: $e'); }
    return [];
  }
  Future<Map<String, dynamic>?> upsertKpiTarget({
    required String kpiKey,
    required String name,
    required String category,
    required String period,
    required double targetValue,
    required double warningThreshold,
    required double criticalThreshold,
    required String unit,
  }) async {
    try {
      final payload = {
        'kpiKey': kpiKey,
        'name': name,
        'category': category,
        'period': period,
        'targetValue': targetValue,
        'warningThreshold': warningThreshold,
        'criticalThreshold': criticalThreshold,
        'unit': unit,
      };
      final res = await ApiClient().post('\${ApiConfig.baseUrl}/api/v1/admin/executive-kpis/targets', data: payload);
      if (res != null && res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
    } catch (e) { debugPrint('AdminRepository: upsertKpiTarget failed: $e'); }
    return null;
  }
`;

const lastClassIndex = repoContent.lastIndexOf('}');
if (lastClassIndex !== -1) {
  repoContent = repoContent.slice(0, lastClassIndex) + repoMethodsToAdd + '\n}\n';
  fs.writeFileSync('lib/features/admin/data/admin_repository.dart', repoContent, 'utf8');
  console.log('Successfully added 10 platform methods to admin_repository.dart');
}

// 2. Update AdminNavSection enum in admin_shell.dart
let shellContent = fs.readFileSync('lib/features/admin/presentation/admin_shell.dart', 'utf8');
const newEnumEntries = `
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
`;

shellContent = shellContent.replace(
  'marketingAttributionGrowth,',
  'marketingAttributionGrowth,\n' + newEnumEntries
);

fs.writeFileSync('lib/features/admin/presentation/admin_shell.dart', shellContent, 'utf8');
console.log('Successfully updated AdminNavSection enum in admin_shell.dart');
