const fs = require('fs');
let content = fs.readFileSync('lib/features/admin/presentation/admin_shell.dart', 'utf8');

// 1. Add import for new view files
const importInsertPoint = "import 'admin_marketing_attribution_growth_view.dart';";
const newImports = `import 'admin_customer_acquisition_engine_view.dart';
import 'admin_customer_lifecycle_automation_view.dart';
import 'admin_worker_supply_acquisition_view.dart';
import 'admin_pricing_promotion_optimization_view.dart';
import 'admin_customer_wallet_ledger_view.dart';
import 'admin_worker_earnings_incentive_view.dart';
import 'admin_service_quality_assurance_view.dart';
import 'admin_membership_benefits_optimization_view.dart';
import 'admin_marketplace_capacity_simulation_view.dart';
import 'admin_executive_kpi_command_view.dart';`;

if (!content.includes("import 'admin_customer_acquisition_engine_view.dart';")) {
  content = content.replace(importInsertPoint, importInsertPoint + '\n' + newImports);
  console.log('Added imports');
} else {
  console.log('Imports already present');
}

// 2. Add cases to _buildSectionContent switch
const insertBefore = '      case AdminNavSection.marketingAttributionGrowth:\n        return AdminMarketingAttributionGrowthView(repository: _repository);\n    }';
const newCases = `      case AdminNavSection.customerAcquisitionEngine:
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
`;

content = content.replace(insertBefore, newCases + insertBefore);

// 3. Add nav sidebar items in _buildNavItem (sidebar) - look for the list
const navInsertPoint = "AdminNavSection.marketingAttributionGrowth,";
const newNavItems = `AdminNavSection.customerAcquisitionEngine,
    AdminNavSection.customerLifecycleAutomation,
    AdminNavSection.workerSupplyAcquisition,
    AdminNavSection.pricingPromotionOptimization,
    AdminNavSection.customerWalletLedger,
    AdminNavSection.workerEarningsIncentive,
    AdminNavSection.serviceQualityAssurance,
    AdminNavSection.membershipBenefitsOptimization,
    AdminNavSection.marketplaceCapacitySimulation,
    AdminNavSection.executiveKpiCommand,`;

if (!content.includes('AdminNavSection.customerAcquisitionEngine,')) {
  content = content.replace(navInsertPoint, navInsertPoint + '\n    ' + newNavItems);
  console.log('Added nav items');
} else {
  console.log('Nav items already present');
}

fs.writeFileSync('lib/features/admin/presentation/admin_shell.dart', content, 'utf8');
console.log('Done updating admin_shell.dart');
