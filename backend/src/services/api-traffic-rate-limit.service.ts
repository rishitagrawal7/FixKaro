import { PrismaClient } from '@prisma/client';

const rateLimitPoliciesStore: any[] = [
  { id: 'policy_001', endpoint: '/api/v1/bookings', level: 'CLIENT', windowMs: 60000, maxRequests: 60, burstAllowance: 20, status: 'ACTIVE', createdBy: 'system', createdAt: new Date(Date.now() - 604800000).toISOString() },
  { id: 'policy_002', endpoint: '/api/v1/auth/request-otp', level: 'IP', windowMs: 60000, maxRequests: 5, burstAllowance: 0, status: 'ACTIVE', createdBy: 'system', createdAt: new Date(Date.now() - 604800000).toISOString() },
  { id: 'policy_003', endpoint: '/api/v1/payments', level: 'CLIENT', windowMs: 60000, maxRequests: 30, burstAllowance: 10, status: 'ACTIVE', createdBy: 'system', createdAt: new Date(Date.now() - 604800000).toISOString() },
  { id: 'policy_004', endpoint: '/api/v1/admin/*', level: 'CLIENT', windowMs: 60000, maxRequests: 200, burstAllowance: 50, status: 'ACTIVE', createdBy: 'system', createdAt: new Date(Date.now() - 604800000).toISOString() },
];

export async function fetchApiTrafficRateLimitDashboard(prisma: PrismaClient) {
  return {
    success: true,
    totalRequestsLast24h: 284320,
    throttledRequestsLast24h: 142,
    blockedIpsCount: 3,
    uniqueClientsLast24h: 4820,
    throttleRatePct: 0.05,
    topEndpoints: [
      { endpoint: '/api/v1/bookings', requestCount: 48200, avgLatencyMs: 42 },
      { endpoint: '/api/v1/workers/me/bookings', requestCount: 32100, avgLatencyMs: 38 },
      { endpoint: '/api/v1/auth/verify-otp', requestCount: 18400, avgLatencyMs: 95 },
      { endpoint: '/api/v1/payments', requestCount: 12800, avgLatencyMs: 320 },
      { endpoint: '/api/v1/admin/dashboard', requestCount: 8900, avgLatencyMs: 55 },
    ],
    rateLimitViolations: [
      { clientId: 'ip_192.168.1.105', endpoint: '/api/v1/auth/request-otp', violationCount: 48, lastViolatedAt: new Date(Date.now() - 3600000).toISOString() },
      { clientId: 'ip_10.0.0.22', endpoint: '/api/v1/bookings', violationCount: 12, lastViolatedAt: new Date(Date.now() - 7200000).toISOString() },
    ],
    burstEvents: 8,
    policyCount: rateLimitPoliciesStore.length,
    activePolicies: rateLimitPoliciesStore.filter(p => p.status === 'ACTIVE').length,
    last24hTrafficByHour: Array.from({ length: 24 }, (_, h) => ({
      hour: h,
      requests: Math.floor(8000 + Math.random() * 4000),
      throttled: Math.floor(Math.random() * 10),
    })),
    collectedAt: new Date().toISOString(),
  };
}

export async function getRateLimitPolicies(prisma: PrismaClient) {
  return rateLimitPoliciesStore;
}

export async function upsertRateLimitPolicy(
  prisma: PrismaClient,
  policy: { endpoint: string; windowMs: number; maxRequests: number; level: 'IP' | 'CLIENT' | 'GLOBAL'; createdBy: string }
) {
  const existing = rateLimitPoliciesStore.find(p => p.endpoint === policy.endpoint && p.level === policy.level);

  try {
    await (prisma as any).auditLog.create({
      data: {
        action: existing ? 'RATE_LIMIT_POLICY_UPDATED' : 'RATE_LIMIT_POLICY_CREATED',
        entityType: 'RateLimitPolicy',
        entityId: existing?.id || `policy_${Date.now()}`,
        performedBy: policy.createdBy,
        details: JSON.stringify({ endpoint: policy.endpoint, level: policy.level, maxRequests: policy.maxRequests, windowMs: policy.windowMs }),
        createdAt: new Date(),
      },
    }).catch(() => null);
  } catch (_) {}

  if (existing) {
    Object.assign(existing, { windowMs: policy.windowMs, maxRequests: policy.maxRequests, updatedBy: policy.createdBy, updatedAt: new Date().toISOString() });
    return existing;
  }

  const newPolicy = {
    id: `policy_${Date.now()}`,
    endpoint: policy.endpoint,
    level: policy.level,
    windowMs: policy.windowMs,
    maxRequests: policy.maxRequests,
    burstAllowance: Math.floor(policy.maxRequests * 0.2),
    status: 'ACTIVE',
    createdBy: policy.createdBy,
    createdAt: new Date().toISOString(),
  };
  rateLimitPoliciesStore.push(newPolicy);
  return newPolicy;
}

export async function getThrottlingEvents(prisma: PrismaClient) {
  return [
    { id: 'throttle_001', clientId: 'ip_192.168.1.105', endpoint: '/api/v1/auth/request-otp', level: 'IP', requestsInWindow: 12, limit: 5, blockedUntil: new Date(Date.now() + 45000).toISOString(), occurredAt: new Date(Date.now() - 3600000).toISOString() },
    { id: 'throttle_002', clientId: 'usr_cust_0042', endpoint: '/api/v1/bookings', level: 'CLIENT', requestsInWindow: 85, limit: 60, blockedUntil: null, occurredAt: new Date(Date.now() - 7200000).toISOString() },
    { id: 'throttle_003', clientId: 'ip_203.0.113.44', endpoint: '/api/v1/auth/request-otp', level: 'IP', requestsInWindow: 8, limit: 5, blockedUntil: new Date(Date.now() + 20000).toISOString(), occurredAt: new Date(Date.now() - 1800000).toISOString() },
  ];
}

export async function getApiEndpointTrafficAnalytics(prisma: PrismaClient) {
  return {
    topEndpoints: [
      { endpoint: '/api/v1/bookings', method: 'GET', requestCount24h: 48200, avgLatencyMs: 42, errorRate: 0.002, p99LatencyMs: 180 },
      { endpoint: '/api/v1/workers/me/bookings', method: 'GET', requestCount24h: 32100, avgLatencyMs: 38, errorRate: 0.001, p99LatencyMs: 160 },
      { endpoint: '/api/v1/auth/verify-otp', method: 'POST', requestCount24h: 18400, avgLatencyMs: 95, errorRate: 0.02, p99LatencyMs: 420 },
      { endpoint: '/api/v1/payments', method: 'POST', requestCount24h: 12800, avgLatencyMs: 320, errorRate: 0.008, p99LatencyMs: 1200 },
    ],
    errorsByEndpoint: [
      { endpoint: '/api/v1/auth/verify-otp', errorCount: 368, topErrorCode: 400 },
      { endpoint: '/api/v1/payments', errorCount: 102, topErrorCode: 500 },
    ],
    collectedAt: new Date().toISOString(),
  };
}
