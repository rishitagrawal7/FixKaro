const fs = require('fs');
let content = fs.readFileSync('lib/features/admin/presentation/admin_shell.dart', 'utf8');

const groupReplacement = `String _getSectionGroup(AdminNavSection section) {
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
  }`;

content = content.replace(/String _getSectionGroup\(AdminNavSection section\) \{[\s\S]*?\n  \}/, groupReplacement);

const titleReplacement = `String _getSectionTitle(AdminNavSection section) {
    switch (section) {
      case AdminNavSection.dashboard:
        return 'Operations Dashboard';
      case AdminNavSection.customerAcquisitionEngine:
        return 'Customer Acquisition Engine';
      case AdminNavSection.customerLifecycleAutomation:
        return 'Customer Lifecycle Automation Platform';
      case AdminNavSection.workerSupplyAcquisition:
        return 'Worker Supply Acquisition & Expansion';
      case AdminNavSection.pricingPromotionOptimization:
        return 'Pricing & Promotion Optimization';
      case AdminNavSection.customerWalletLedger:
        return 'Customer Wallet & Stored Value Ledger';
      case AdminNavSection.workerEarningsIncentive:
        return 'Worker Earnings & Incentive Optimization';
      case AdminNavSection.serviceQualityAssurance:
        return 'Customer Service Quality Assurance';
      case AdminNavSection.membershipBenefitsOptimization:
        return 'Membership & Benefits Optimization';
      case AdminNavSection.marketplaceCapacitySimulation:
        return 'Marketplace Capacity & Launch Simulation';
      case AdminNavSection.executiveKpiCommand:
        return 'Executive Business Command & KPI Center';
      default:
        return section.name;
    }
  }`;

content = content.replace(/String _getSectionTitle\(AdminNavSection section\) \{[\s\S]*?\n  \}/, titleReplacement);

fs.writeFileSync('lib/features/admin/presentation/admin_shell.dart', content, 'utf8');
console.log('Successfully updated admin_shell.dart');
