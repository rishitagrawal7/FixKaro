const fs = require('fs');
let content = fs.readFileSync('lib/features/admin/data/admin_repository.dart', 'utf8');

// Fix all instances of `data: payload` to `body: payload` in lines added after line 4840
const lines = content.split('\n');
const fixedLines = lines.map((line, idx) => {
  if (idx >= 4840 && line.includes(', data: payload)')) {
    return line.replace(', data: payload)', ', body: payload)');
  }
  return line;
});

content = fixedLines.join('\n');
fs.writeFileSync('lib/features/admin/data/admin_repository.dart', content, 'utf8');
console.log('Fixed data: -> body: in added methods');

// Also fix the method names in the view files to match what we added to repo
// admin_customer_acquisition_engine_view.dart uses fetchCustomerAcquisitionEngineDashboard
// but repo has fetchCustomerAcquisitionDashboard
const viewFixes = [
  ['lib/features/admin/presentation/admin_customer_acquisition_engine_view.dart', 
   'fetchCustomerAcquisitionEngineDashboard', 'fetchCustomerAcquisitionDashboard'],
  ['lib/features/admin/presentation/admin_customer_lifecycle_automation_view.dart',
   'fetchCustomerLifecycleAutomationDashboard', 'fetchCustomerLifecycleDashboard'],
  ['lib/features/admin/presentation/admin_pricing_promotion_optimization_view.dart',
   'fetchPricingPromotionDashboard', 'fetchPricingPromotionOptimizationDashboard'],
  ['lib/features/admin/presentation/admin_customer_wallet_ledger_view.dart',
   'fetchCustomerWalletDashboard', 'fetchCustomerWalletLedgerDashboard'],
  ['lib/features/admin/presentation/admin_membership_benefits_optimization_view.dart',
   'fetchMembershipBenefitsDashboard', 'fetchMembershipBenefitsOptimizationDashboard'],
  ['lib/features/admin/presentation/admin_marketplace_capacity_simulation_view.dart',
   'fetchMarketplaceSimulationDashboard', 'fetchMarketplaceCapacitySimulationDashboard'],
];

for (const [file, wrongName, correctName] of viewFixes) {
  try {
    let viewContent = fs.readFileSync(file, 'utf8');
    if (viewContent.includes(wrongName)) {
      viewContent = viewContent.replaceAll(wrongName, correctName);
      fs.writeFileSync(file, viewContent, 'utf8');
      console.log('Fixed', file, wrongName, '->', correctName);
    } else {
      console.log('No fix needed for', file, '(looking for', wrongName + ')');
    }
  } catch(e) {
    console.log('File not found:', file, e.message);
  }
}
