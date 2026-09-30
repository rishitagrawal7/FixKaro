import os

controller_path = r"c:\FixKaro\fixkaro_app\backend\src\controllers\admin.controller.ts"
routes_path = r"c:\FixKaro\fixkaro_app\backend\src\routes\admin.routes.ts"

new_controller_code = '''

// ==========================================
// INDEX 59 - 66: ADMIN ADVANCED CAPABILITIES
// ==========================================

import crypto from 'crypto';

// In-memory data structures for Index 59-66
const inMemoryContracts: any[] = [
  {
    id: 'cnt_101',
    title: 'Acme Vendor Supply Contract',
    contractType: 'VENDOR_AGREEMENT',
    entityName: 'Acme Industrial Solutions',
    entityId: 'sup_1',
    startDate: '2026-01-01',
    endDate: '2026-12-31',
    renewalDate: '2026-11-30',
    status: 'ACTIVE',
    owner: 'admin_legal',
    termsSummary: 'Exclusive spare parts supply for AC repair line at 15% discount.',
    documentRef: 'https://vault.fixkaro.com/contracts/acme_2026.pdf',
    version: 1,
    versions: [
      { version: 1, termsSummary: 'Initial term agreement.', createdAt: '2026-01-01T00:00:00Z', createdBy: 'admin_legal' }
    ],
    approvalStatus: 'APPROVED',
    createdAt: new Date().toISOString()
  }
];

const inMemoryApiApps: any[] = [
  {
    id: 'app_201',
    clientName: 'Partner Logistics Integration',
    ownerEmail: 'dev@partnerlogistics.com',
    environment: 'PRODUCTION',
    apiKeyPrefix: 'fk_live_99',
    hashedSecret: crypto.createHash('sha256').update('secret_raw_12345').digest('hex'),
    scopes: ['read:bookings', 'write:dispatch'],
    rateLimitRpm: 120,
    status: 'ACTIVE',
    totalRequests: 14250,
    totalErrors: 12,
    webhookEndpoint: 'https://api.partnerlogistics.com/webhooks/fixkaro',
    createdAt: new Date().toISOString()
  }
];

const inMemoryLocales: any[] = [
  { code: 'en', name: 'English', isDefault: true, isRtl: false },
  { code: 'hi', name: 'Hindi', isDefault: false, isRtl: false },
  { code: 'mr', name: 'Marathi', isDefault: false, isRtl: false }
];

const inMemoryTranslations: any[] = [
  { id: 'tr_1', key: 'app.welcome', language: 'en', value: 'Welcome to FixKaro', status: 'VERIFIED', version: 1, updatedBy: 'admin_loc', updatedAt: new Date().toISOString() },
  { id: 'tr_2', key: 'app.welcome', language: 'hi', value: 'FixKaro में आपका स्वागत है', status: 'VERIFIED', version: 1, updatedBy: 'admin_loc', updatedAt: new Date().toISOString() }
];

const inMemoryReferralConfig: any = {
  enabled: true,
  inviterRewardRupees: 100,
  inviteeDiscountRupees: 100,
  minBookingValueRupees: 300,
  maxReferralsPerUser: 10,
  qualificationTrigger: 'FIRST_COMPLETED_BOOKING',
  totalReferrals: 1240,
  totalRewardsDisbursedRupees: 124000
};

const inMemoryAmcPlans: any[] = [
  {
    id: 'plan_amc_1',
    name: 'Home AC Comprehensive AMC',
    eligibleServices: ['srv_1'],
    durationMonths: 12,
    pricePaise: 299900,
    includedVisits: 3,
    benefitsSummary: '3 free maintenance visits + 10% off spare parts.',
    isActive: true,
    createdAt: new Date().toISOString()
  }
];

const inMemoryCustomerAmcSubscriptions: any[] = [
  {
    id: 'sub_301',
    customerId: 'cust_10',
    planId: 'plan_amc_1',
    planName: 'Home AC Comprehensive AMC',
    status: 'ACTIVE',
    startDate: '2026-03-01',
    expiryDate: '2027-02-28',
    includedVisitsTotal: 3,
    visitsRemaining: 2,
    redemptions: [
      { bookingId: 'book_1', date: '2026-04-10' }
    ]
  }
];

const inMemoryReleases: any[] = [
  {
    id: 'rel_501',
    appName: 'FixKaro Admin Console',
    version: 'v2.4.0',
    environment: 'PRODUCTION',
    status: 'DEPLOYED',
    deploymentTimestamp: new Date(Date.now() - 172800000).toISOString(),
    owner: 'release_manager',
    changeRef: 'CR-9921',
    checklistComplete: true,
    approvalStatus: 'APPROVED',
    rollbackReference: 'v2.3.9',
    notes: 'Deployed Index 55-58 ops copilot & data pipelines.'
  }
];

// INDEX 59: Contract Management Handlers
export async function getAdminContractsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  return reply.status(200).send({ success: true, data: inMemoryContracts });
}

export async function getAdminContractDetailHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { id } = request.params as any;
  const contract = inMemoryContracts.find(c => c.id === id);
  if (!contract) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Contract record not found.' } });
  return reply.status(200).send({ success: true, data: contract });
}

export async function createAdminContractHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  const { title, contractType, entityName, entityId, startDate, endDate, termsSummary, documentRef } = request.body as any;

  if (!title || !contractType || !entityName) {
    return reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message: 'title, contractType, and entityName are required.' } });
  }

  const contract = {
    id: `cnt_${Date.now()}`,
    title,
    contractType,
    entityName,
    entityId: entityId || null,
    startDate: startDate || new Date().toISOString().split('T')[0],
    endDate: endDate || new Date(Date.now() + 365 * 86400000).toISOString().split('T')[0],
    renewalDate: new Date(Date.now() + 330 * 86400000).toISOString().split('T')[0],
    status: 'ACTIVE',
    owner: request.user!.userId,
    termsSummary: termsSummary || 'Standard agreement terms.',
    documentRef: documentRef || null,
    version: 1,
    versions: [
      { version: 1, termsSummary: termsSummary || 'Initial agreement version.', createdAt: new Date().toISOString(), createdBy: request.user!.userId }
    ],
    approvalStatus: 'PENDING_APPROVAL',
    createdAt: new Date().toISOString()
  };

  inMemoryContracts.push(contract);
  return reply.status(201).send({ success: true, data: contract });
}

export async function createAdminContractVersionHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  const { id } = request.params as any;
  const { termsSummary, documentRef } = request.body as any;

  const contract = inMemoryContracts.find(c => c.id === id);
  if (!contract) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Contract record not found.' } });

  contract.version += 1;
  if (termsSummary) contract.termsSummary = termsSummary;
  if (documentRef) contract.documentRef = documentRef;

  contract.versions.push({
    version: contract.version,
    termsSummary: termsSummary || contract.termsSummary,
    createdAt: new Date().toISOString(),
    createdBy: request.user!.userId
  });

  return reply.status(200).send({ success: true, data: contract });
}

// INDEX 60: Developer & API Partner Portal
export async function getAdminApiApplicationsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  return reply.status(200).send({ success: true, data: inMemoryApiApps });
}

export async function createAdminApiApplicationHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  const { clientName, ownerEmail, environment, scopes, rateLimitRpm, webhookEndpoint } = request.body as any;

  if (!clientName || !ownerEmail) {
    return reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message: 'clientName and ownerEmail are required.' } });
  }

  const rawSecret = `secret_${crypto.randomBytes(16).toString('hex')}`;
  const hashedSecret = crypto.createHash('sha256').update(rawSecret).digest('hex');

  const appRecord = {
    id: `app_${Date.now()}`,
    clientName,
    ownerEmail,
    environment: environment || 'TEST',
    apiKeyPrefix: `fk_${(environment || 'test').toLowerCase()}_${Date.now().toString().slice(-4)}`,
    hashedSecret,
    scopes: scopes || ['read:bookings'],
    rateLimitRpm: rateLimitRpm || 60,
    status: 'ACTIVE',
    totalRequests: 0,
    totalErrors: 0,
    webhookEndpoint: webhookEndpoint || null,
    createdAt: new Date().toISOString()
  };

  inMemoryApiApps.push(appRecord);

  // Expose plaintext rawSecret ONCE to client
  return reply.status(201).send({
    success: true,
    data: {
      ...appRecord,
      plaintextSecretOneTimeView: rawSecret
    }
  });
}

export async function revokeAdminApiKeyHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  const { id } = request.params as any;
  const appRecord = inMemoryApiApps.find(a => a.id === id);
  if (!appRecord) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'API Application not found.' } });

  appRecord.status = 'REVOKED';
  return reply.status(200).send({ success: true, data: appRecord });
}

// INDEX 61: Accessibility & Localization Center
export async function getAdminLocalizationDashboardHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const dashboard = {
    supportedLanguagesCount: inMemoryLocales.length,
    locales: inMemoryLocales,
    totalKeys: inMemoryTranslations.length,
    missingTranslationsCount: 1,
    rtlSupported: false,
    textScalingMax: '200%'
  };
  return reply.status(200).send({ success: true, data: dashboard });
}

export async function getAdminTranslationKeysHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  return reply.status(200).send({ success: true, data: inMemoryTranslations });
}

export async function addOrUpdateTranslationKeyHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { key, language, value } = request.body as any;

  if (!key || !language || !value) {
    return reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message: 'key, language, and value are required.' } });
  }

  let item = inMemoryTranslations.find(t => t.key === key && t.language === language);
  if (item) {
    item.value = value;
    item.version += 1;
    item.updatedBy = request.user!.userId;
    item.updatedAt = new Date().toISOString();
  } else {
    item = {
      id: `tr_${Date.now()}`,
      key,
      language,
      value,
      status: 'VERIFIED',
      version: 1,
      updatedBy: request.user!.userId,
      updatedAt: new Date().toISOString()
    };
    inMemoryTranslations.push(item);
  }

  return reply.status(200).send({ success: true, data: item });
}

// INDEX 62: Referral & Growth Engine
export async function getAdminReferralConfigHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  return reply.status(200).send({ success: true, data: inMemoryReferralConfig });
}

export async function updateAdminReferralConfigHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  const updates = request.body as any;

  Object.assign(inMemoryReferralConfig, updates);
  return reply.status(200).send({ success: true, data: inMemoryReferralConfig });
}

export async function getAdminReferralAnalyticsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const analytics = {
    totalInvitesSent: 3410,
    totalConversions: 1240,
    conversionRatePct: 36.3,
    topReferrers: [
      { customerId: 'cust_99', invites: 45, conversions: 28 }
    ],
    suspiciousReferralsCount: 2
  };
  return reply.status(200).send({ success: true, data: analytics });
}

// INDEX 63: AMC & Service Subscription Management
export async function getAdminAmcPlansHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  return reply.status(200).send({ success: true, data: inMemoryAmcPlans });
}

export async function createAdminAmcPlanHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  const { name, eligibleServices, durationMonths, pricePaise, includedVisits, benefitsSummary } = request.body as any;

  if (!name || !pricePaise) {
    return reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message: 'name and pricePaise are required.' } });
  }

  const plan = {
    id: `plan_amc_${Date.now()}`,
    name,
    eligibleServices: eligibleServices || [],
    durationMonths: durationMonths || 12,
    pricePaise,
    includedVisits: includedVisits || 2,
    benefitsSummary: benefitsSummary || 'Comprehensive AMC Benefits.',
    isActive: true,
    createdAt: new Date().toISOString()
  };

  inMemoryAmcPlans.push(plan);
  return reply.status(201).send({ success: true, data: plan });
}

export async function getAdminAmcSubscriptionsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  return reply.status(200).send({ success: true, data: inMemoryCustomerAmcSubscriptions });
}

export async function redeemAmcVisitHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { id } = request.params as any;
  const { bookingId } = request.body as any;

  const sub = inMemoryCustomerAmcSubscriptions.find(s => s.id === id);
  if (!sub) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'AMC Subscription not found.' } });

  if (sub.visitsRemaining <= 0) {
    return reply.status(400).send({ success: false, error: { code: 'ENTITLEMENT_EXHAUSTED', message: 'No AMC visits remaining on this subscription.' } });
  }

  sub.visitsRemaining -= 1;
  sub.redemptions.push({ bookingId: bookingId || `book_${Date.now()}`, date: new Date().toISOString().split('T')[0] });

  return reply.status(200).send({ success: true, data: sub });
}

// INDEX 64: Marketplace Demand & Supply Intelligence
export async function getAdminMarketplaceIntelligenceHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;

  const intelligence = {
    heatmaps: [
      { pincode: '400001', city: 'Mumbai', serviceName: 'AC Repair', demandCount: 145, availableWorkers: 8, demandSupplyRatio: 18.1, status: 'SEVERE_DEFICIT' },
      { pincode: '110001', city: 'Delhi', serviceName: 'Electrical', demandCount: 88, availableWorkers: 22, demandSupplyRatio: 4.0, status: 'BALANCED' }
    ],
    actionableOpportunities: [
      { title: 'Surge Deficit in PIN 400001', description: 'AC Repair demand high + available workers low in Mumbai 400001.', priority: 'CRITICAL' }
    ]
  };

  return reply.status(200).send({ success: true, data: intelligence });
}

// INDEX 65: Platform Trust & Verification Center
export async function getAdminTrustDashboardHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;

  const trustDashboard = {
    workersTrust: { total: 420, verified: 395, pending: 15, flagged: 10 },
    partnersTrust: { total: 45, verified: 42, pending: 2, flagged: 1 },
    vendorsTrust: { total: 18, verified: 18, pending: 0, flagged: 0 },
    expiringVerificationsCount: 6,
    reviewQueue: [
      { entityId: 'w_99', entityType: 'WORKER', entityName: 'Ramesh Singh', trustScore: 92, lastReviewedAt: '2026-05-10', status: 'VERIFIED' }
    ]
  };

  return reply.status(200).send({ success: true, data: trustDashboard });
}

// INDEX 66: Release & Deployment Governance Center
export async function getAdminReleasesHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  return reply.status(200).send({ success: true, data: inMemoryReleases });
}

export async function createAdminReleaseRecordHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  const { appName, version, environment, changeRef, notes } = request.body as any;

  if (!appName || !version) {
    return reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message: 'appName and version are required.' } });
  }

  const release = {
    id: `rel_${Date.now()}`,
    appName,
    version,
    environment: environment || 'STAGING',
    status: 'DRAFT',
    deploymentTimestamp: null,
    owner: request.user!.userId,
    changeRef: changeRef || 'CR-NEW',
    checklistComplete: false,
    approvalStatus: 'PENDING',
    rollbackReference: null,
    notes: notes || 'Draft release governance record.'
  };

  inMemoryReleases.push(release);
  return reply.status(201).send({ success: true, data: release });
}

export async function updateAdminReleaseStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  const { id } = request.params as any;
  const { status, rollbackReference } = request.body as any;

  const rel = inMemoryReleases.find(r => r.id === id);
  if (!rel) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Release record not found.' } });

  rel.status = status || rel.status;
  if (status === 'DEPLOYED') {
    rel.deploymentTimestamp = new Date().toISOString();
    rel.approvalStatus = 'APPROVED';
  } else if (status === 'ROLLED_BACK') {
    rel.rollbackReference = rollbackReference || 'PREVIOUS_GOOD_TAG';
  }

  return reply.status(200).send({ success: true, data: rel });
}
'''

with open(controller_path, 'r', encoding='utf-8') as f:
    ctrl_content = f.read()

if 'getAdminContractsHandler' not in ctrl_content:
    with open(controller_path, 'w', encoding='utf-8') as f:
        f.write(ctrl_content + "\n" + new_controller_code)
    print("Successfully patched admin.controller.ts for Index 59-66!")
else:
    print("admin.controller.ts already contains Index 59-66 handlers.")

# Routes registration
with open(routes_path, 'r', encoding='utf-8') as f:
    routes_content = f.read()

import_symbols_59_66 = '''
  getAdminContractsHandler,
  getAdminContractDetailHandler,
  createAdminContractHandler,
  createAdminContractVersionHandler,
  getAdminApiApplicationsHandler,
  createAdminApiApplicationHandler,
  revokeAdminApiKeyHandler,
  getAdminLocalizationDashboardHandler,
  getAdminTranslationKeysHandler,
  addOrUpdateTranslationKeyHandler,
  getAdminReferralConfigHandler,
  updateAdminReferralConfigHandler,
  getAdminReferralAnalyticsHandler,
  getAdminAmcPlansHandler,
  createAdminAmcPlanHandler,
  getAdminAmcSubscriptionsHandler,
  redeemAmcVisitHandler,
  getAdminMarketplaceIntelligenceHandler,
  getAdminTrustDashboardHandler,
  getAdminReleasesHandler,
  createAdminReleaseRecordHandler,
  updateAdminReleaseStatusHandler,
'''

routes_registrations_59_66 = '''
  // Index 59: Contract & Legal Agreement Management
  fastify.get('/api/v1/admin/contracts', { preHandler: [requireAuth] }, getAdminContractsHandler);
  fastify.get('/api/v1/admin/contracts/:id', { preHandler: [requireAuth] }, getAdminContractDetailHandler);
  fastify.post('/api/v1/admin/contracts', { preHandler: [requireAuth] }, createAdminContractHandler);
  fastify.patch('/api/v1/admin/contracts/:id/version', { preHandler: [requireAuth] }, createAdminContractVersionHandler);

  // Index 60: Developer & API Partner Portal
  fastify.get('/api/v1/admin/developer/applications', { preHandler: [requireAuth] }, getAdminApiApplicationsHandler);
  fastify.post('/api/v1/admin/developer/applications', { preHandler: [requireAuth] }, createAdminApiApplicationHandler);
  fastify.post('/api/v1/admin/developer/applications/:id/revoke-key', { preHandler: [requireAuth] }, revokeAdminApiKeyHandler);

  // Index 61: Accessibility & Localization Center
  fastify.get('/api/v1/admin/localization/dashboard', { preHandler: [requireAuth] }, getAdminLocalizationDashboardHandler);
  fastify.get('/api/v1/admin/localization/keys', { preHandler: [requireAuth] }, getAdminTranslationKeysHandler);
  fastify.post('/api/v1/admin/localization/keys', { preHandler: [requireAuth] }, addOrUpdateTranslationKeyHandler);

  // Index 62: Referral & Growth Engine
  fastify.get('/api/v1/admin/referrals/program-config', { preHandler: [requireAuth] }, getAdminReferralConfigHandler);
  fastify.post('/api/v1/admin/referrals/program-config', { preHandler: [requireAuth] }, updateAdminReferralConfigHandler);
  fastify.get('/api/v1/admin/referrals/analytics', { preHandler: [requireAuth] }, getAdminReferralAnalyticsHandler);

  // Index 63: AMC & Service Subscriptions
  fastify.get('/api/v1/admin/subscriptions/plans', { preHandler: [requireAuth] }, getAdminAmcPlansHandler);
  fastify.post('/api/v1/admin/subscriptions/plans', { preHandler: [requireAuth] }, createAdminAmcPlanHandler);
  fastify.get('/api/v1/admin/subscriptions/customer-records', { preHandler: [requireAuth] }, getAdminAmcSubscriptionsHandler);
  fastify.post('/api/v1/admin/subscriptions/:id/redeem-visit', { preHandler: [requireAuth] }, redeemAmcVisitHandler);

  // Index 64: Marketplace Demand & Supply Intelligence
  fastify.get('/api/v1/admin/marketplace/intelligence', { preHandler: [requireAuth] }, getAdminMarketplaceIntelligenceHandler);

  // Index 65: Platform Trust & Verification Center
  fastify.get('/api/v1/admin/trust/dashboard', { preHandler: [requireAuth] }, getAdminTrustDashboardHandler);

  // Index 66: Release & Deployment Governance Center
  fastify.get('/api/v1/admin/releases', { preHandler: [requireAuth] }, getAdminReleasesHandler);
  fastify.post('/api/v1/admin/releases', { preHandler: [requireAuth] }, createAdminReleaseRecordHandler);
  fastify.patch('/api/v1/admin/releases/:id/status', { preHandler: [requireAuth] }, updateAdminReleaseStatusHandler);
'''

if 'getAdminContractsHandler' not in routes_content:
    routes_content = routes_content.replace("} from '../controllers/admin.controller.js';", import_symbols_59_66 + "} from '../controllers/admin.controller.js';")
    last_brace_idx = routes_content.rfind('}')
    routes_content = routes_content[:last_brace_idx] + routes_registrations_59_66 + routes_content[last_brace_idx:]
    with open(routes_path, 'w', encoding='utf-8') as f:
        f.write(routes_content)
    print("Successfully patched admin.routes.ts for Index 59-66!")
else:
    print("admin.routes.ts already contains Index 59-66 route registrations.")
