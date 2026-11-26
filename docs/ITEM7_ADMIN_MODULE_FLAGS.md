# Item 7: Admin Modules Inventory & Runtime Feature Flags (Steps 42-87 & B12-B17)

All **Pilot-Critical** modules are always enabled. All **Non-Critical** modules default to **OFF (`false`)** in both the Flutter Admin UI (`AdminFeatureFlags`) and the Backend API (`KNOWN_FLAG_KEYS` + `adminModuleFlagGuard` returning `403 FEATURE_NOT_ENABLED`).

## 1. Pilot-Critical Modules (Always ON)

| Module | Source | UI Section (`AdminNavSection`) | API Prefix |
|---|---|---|---|
| Operations Dashboard | Core / Step 42 | `dashboard` | `/api/v1/admin/dashboard` |
| Live Bookings | Step 42 / B3 | `bookings` | `/api/v1/admin/bookings` |
| Dispatch Board | Step 50 / B12 | `dispatchBoard` | `/api/v1/admin/dispatch` |
| Tasks & Approvals | B12 | `tasksApprovals` | `/api/v1/admin/b12/tasks` |
| Issues & Escalations | B12 | `issuesEscalations` | `/api/v1/admin/b12/issues` |
| Workers & KYC | Step 42 / B12 | `workers` | `/api/v1/admin/workers`, `/api/v1/admin/kyc` |
| Customers | Step 42 / B12 | `customers` | `/api/v1/admin/customers` |
| Payments & Ledger | Step 42 / B11 | `payments` | `/api/v1/admin/payments`, `/api/v1/admin/refunds` |
| Worker Payouts | Step 42 / B11 | `payouts` | `/api/v1/admin/payouts` |
| Cash Collection | B13 | `cashCollection` | `/api/v1/admin/cash-collection` |
| Coupons & Promos | B13 | `coupons` | `/api/v1/admin/coupons` |
| Services & Categories | Step 42 | `services` | `/api/v1/admin/services`, `/api/v1/admin/categories` |
| Service Areas | Step 42 | `serviceAreas` | `/api/v1/admin/service-areas` |
| Support Inbox | Step 42 / B13 | `supportInbox` | `/api/v1/admin/support` |
| Reviews & Ratings | B13 | `reviews` | `/api/v1/admin/reviews` |
| Notifications | B13 | `notifications` | `/api/v1/admin/notifications` |
| Banners & Content | B13 | `banners` | `/api/v1/admin/banners` |
| Settings & Controls | Step 46 / B16 | `settings`, `appControlPanel` | `/api/v1/admin/controls`, `/api/v1/admin/business-config` |
| Feature Flags | Step 46 | `featureFlags` | `/api/v1/admin/feature-flags` |
| Staff & Roles | Step 45 | `staff` | `/api/v1/admin/staff`, `/api/v1/admin/permissions` |
| Audit Logs | Step 44 | `auditLogs` | `/api/v1/admin/audit-logs` |
| City Launch & Incident Banners | B16 | `cityLaunchManager`, `incidentBannerManager` | `/api/v1/admin/b16/cities`, `/api/v1/admin/b16/incident-banners` |

## 2. Non-Critical Modules (Runtime Feature Flag, Default OFF)

| Module Group (Steps 42-87 & B14-B17) | Feature Flag Key | Default | UI Sections Hidden | API Prefix Rejected (`403 FEATURE_NOT_ENABLED`) |
|---|---|---|---|---|
| Loyalty & Rewards Center | `admin_module_loyalty` | `false` | `loyaltyCenter` | `/api/v1/admin/loyalty` |
| Referrals & Growth | `admin_module_referrals_growth` | `false` | `referralsGrowth`, `marketingAttributionGrowth` | `/api/v1/admin/referrals` |
| Inventory & Equipment | `admin_module_inventory` | `false` | `inventory`, `inventoryOps`, `workerAssetEquipment` | `/api/v1/admin/inventory` |
| Warranty & Damage Claims | `admin_module_warranty` | `false` | `warranty`, `damageClaimsQueue` | `/api/v1/admin/warranty` |
| AI Copilot & Platform Intelligence | `admin_module_ai_copilot` | `false` | `aiCopilot`, `platformIntelligenceDecision`, `executiveKpiCommand` | `/api/v1/admin/ai-copilot` |
| Enterprise B2B & Contracts | `admin_module_enterprise_b2b` | `false` | `enterpriseB2b`, `contracts`, `partnerAccounts`, `externalPartner`, `supplierVendor` | `/api/v1/admin/enterprise-b2b` |
| AMC & Subscriptions | `admin_module_subscriptions` | `false` | `amcSubscriptions`, `subscriptionManagement`, `membershipBenefitsOptimization` | `/api/v1/admin/subscriptions` |
| Business Intelligence & Forecasting | `admin_module_bi_forecasting` | `false` | `businessIntelligence`, `businessForecasting`, `marketplaceIntelligence`, `marketplaceCapacitySimulation` | `/api/v1/admin/bi` |
| Data Pipeline, Import & Quality | `admin_module_data_pipeline` | `false` | `dataPipeline`, `dataImport`, `dataGovernance`, `dataQualityIntegrity`, `dataMigrationSeeding`, `databaseMigration` | `/api/v1/admin/data-pipeline` |
| Developer Portal & Webhooks | `admin_module_developer_portal` | `false` | `developerPortal`, `webhookEvent`, `integrationControl`, `apiTrafficRateLimit`, `apiVersioningCompatibility` | `/api/v1/admin/developer-portal` |
| Infra, Cloud Cost, Cache & DB Perf | `admin_module_infra_ops` | `false` | `databasePerformanceCenter`, `cacheQueueManagement`, `searchPerformanceIndex`, `cloudCostOptimization`, `environmentSecrets`, `backupRestoreVerification`, `loadStressTesting` | `/api/v1/admin/cache-queue` |
| Launch & Go-Live Runbooks (Steps 72-87) | `admin_module_golive_runbooks` | `false` | `productionServerDeployment`, `postgresRedisActivation`, `paymentActivationWorkflow`, `communicationActivationWorkflow`, `mapsActivationWorkflow`, `domainDnsSslGolive`, `realDeviceSmokeTesting`, `securityAssessmentPentest`, `firstCityGoliveCommand`, `releaseGovernance`, `releaseValidation`, `productionLaunchControl`, `legalRegulatoryLaunch`, `mobileAppStoreRelease` | `/api/v1/admin/golive` |
| Retention, Churn & Lifecycle Automation | `admin_module_growth_automation` | `false` | `customerAcquisitionEngine`, `customerChurnIntelligence`, `customerLifecycleAutomation`, `customerCrm`, `customerWalletLedger`, `workerRecruitment`, `workerTraining`, `workerIncentives`, `workerRetentionPerformance`, `workerSupplyAcquisition`, `workerEarningsIncentive`, `onboardingOptimization`, `providerActivationCertification`, `selfServiceAutomation` | `/api/v1/admin/growth-automation` |
| B16 Advanced App Control (CMS/SEO, Integrity, Leakage) | `admin_module_b16_advanced` | `false` | `appCoverage`, `cmsAndSeo`, `workerConductLadder`, `deviceIntegrity`, `eventTracking`, `leakageDetection`, `viewAsUser`, `workerOnboardingConfig` | `/api/v1/admin/b16/cms`, `/api/v1/admin/b16/device-integrity`, `/api/v1/admin/b16/leakage` |
| B17 Extended App Control | `admin_module_b17_extended` | `false` | `checkoutBookingFlags`, `trustDisplayRules`, `jobOfferEngine`, `earningsWithdrawals`, `workerSafetyConfig`, `workerContent`, `integrationsHealth`, `schedulerJobs`, `configLifecycle`, `discoveryAndRobots` | `/api/v1/admin/b17` |
| Misc Operations Automation & Compliance | `admin_module_ops_advanced` | `false` | `operationsAutomation`, `approvalEngine`, `slaEscalations`, `taskWorkflow`, `revenueLeakage`, `multiCityBranch`, `disasterRecovery`, `changeManagement`, `workforceCapacity`, `operationalCostPlanning`, `procurementCost`, `serviceRecovery`, `localization`, `trustVerification`, `taxReconciliation`, `serviceWaitlist`, `intelligentDispatch`, `omnichannelCommunication`, `financialSettlement`, `customerSafetySos`, `incidentResponse`, `incidentAlertAutomation`, `domainSslGateway`, `unitEconomicsControl`, `pricingPromotionOptimization`, `documentVault`, `fileSecurityScanning`, `securityRisk`, `securityAuditCompliance`, `attendance`, `announcements`, `reports`, `qualityIntelligence`, `kyc`, `dispatch`, `communicationCampaign`, `queue`, `health`, `disputes`, `incidents` | `/api/v1/admin/ops-advanced` |
