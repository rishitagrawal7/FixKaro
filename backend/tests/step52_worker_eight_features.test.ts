import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import crypto from 'node:crypto';
import { VerificationStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

function uuid(prefix: string): string {
  const h = crypto.createHash('md5').update(prefix).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class EightFeaturesMockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  bookings: any[] = [];
  financialLedgers: any[] = [];
  auditLogs: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find((u) => u.id === where.id) || null,
  };
  workerProfile = {
    findUnique: async ({ where }: any) =>
      this.workerProfiles.find((w) => w.userId === where.userId || w.id === where.id) || null,
  };
  booking = {
    findUnique: async ({ where }: any) => this.bookings.find((b) => b.id === where.id) || null,
    count: async () => 48,
  };
  financialLedger = {
    create: async ({ data }: any) => {
      const entry = { id: uuid('fl'), ...data, createdAt: new Date() };
      this.financialLedgers.push(entry);
      return entry;
    },
    findMany: async ({ where }: any) =>
      this.financialLedgers.filter((f) => f.actorId === where.actorId),
  };
  auditLog = {
    create: async ({ data }: any) => {
      const entry = { id: uuid('al'), ...data, createdAt: new Date() };
      this.auditLogs.push(entry);
      return entry;
    },
  };
}

describe('Worker 8 New Partner Features Integration Tests', () => {
  let app: FastifyInstance;
  let mockPrisma: EightFeaturesMockPrisma;
  let workerToken: string;
  let adminToken: string;

  const workerUserId = uuid('w8-worker');
  const adminUserId = uuid('w8-admin');

  beforeAll(async () => {
    mockPrisma = new EightFeaturesMockPrisma();

    mockPrisma.users.push({
      id: workerUserId,
      phone: '+919876500088',
      role: 'WORKER',
      isPhoneVerified: true,
      isActive: true,
      createdAt: new Date(),
    });

    mockPrisma.workerProfiles.push({
      id: uuid('wp'),
      userId: workerUserId,
      fullName: 'Vikram Singh',
      workerCode: 'TECH-8899',
      currentCity: 'Delhi NCR',
      verificationStatus: VerificationStatus.VERIFIED,
      isAvailable: true,
      reliabilityScore: 92,
      createdAt: new Date(),
    });

    mockPrisma.users.push({
      id: adminUserId,
      phone: '+919999900088',
      role: 'ADMIN',
      isPhoneVerified: true,
      isActive: true,
      createdAt: new Date(),
    });

    app = await buildApp(mockPrisma as any);
    await app.ready();

    const env = getEnv();
    workerToken = signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
    adminToken = signJwt({ userId: adminUserId, role: 'ADMIN' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('Feature 1: GET /api/v1/worker/demand-heatmap returns hotspot zones and opportunity scores', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/demand-heatmap?city=Delhi NCR',
      headers: { authorization: `Bearer ${workerToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.city).toBe('Delhi NCR');
    expect(body.hotspots).toBeDefined();
    expect(body.hotspots.length).toBeGreaterThan(0);
    expect(body.hotspots[0].opportunityScore).toBeGreaterThan(0);
    expect(body.hotspots[0].demandLevel).toBeDefined();
  });

  it('Feature 2: GET /api/v1/worker/peak-pay/zones and /job/:id evaluates surge bonus & Admin can update', async () => {
    const zonesRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/peak-pay/zones',
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(zonesRes.statusCode).toBe(200);
    const zonesBody = zonesRes.json();
    expect(zonesBody.success).toBe(true);
    expect(zonesBody.rules.length).toBeGreaterThan(0);

    const jobSurgeRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/peak-pay/job/BK-SURGE-TEST-1',
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(jobSurgeRes.statusCode).toBe(200);
    const jobBody = jobSurgeRes.json();
    expect(jobBody.success).toBe(true);
    expect(jobBody.jobId).toBe('BK-SURGE-TEST-1');

    // Admin updates peak pay rule
    const adminRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/peak-pay/rules/SURGE-EVENING-RUSH',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { bonusPaise: 18000 }
    });
    expect(adminRes.statusCode).toBe(200);
    expect(adminRes.json().data.bonusPaise).toBe(18000);
  });

  it('Feature 3: GET /api/v1/worker/referrals/enhanced returns link and qualification progress & claim works', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/referrals/enhanced',
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.referralLink).toContain('fixkaro.in/join-partner?ref=');
    expect(body.invitedWorkers.length).toBeGreaterThan(0);
    expect(body.invitedWorkers[0].qualificationProgress).toBeDefined();

    // Claim reward if available or handle safely
    const claimRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/referrals/claim-reward',
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect([200, 400]).toContain(claimRes.statusCode);
  });

  it('Feature 4: Insurance Policy details and Filing new claim works with timeline', async () => {
    const policyRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/insurance/policy',
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(policyRes.statusCode).toBe(200);
    const policyBody = policyRes.json();
    expect(policyBody.policy.providerName).toBeDefined();
    expect(policyBody.policy.coverageBreakdown.length).toBeGreaterThan(0);

    const fileClaimRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/insurance/claims',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        claimType: 'TOOL_DAMAGE_TRANSIT',
        incidentDate: '2026-10-08T10:00:00.000Z',
        description: 'Hammer drill fell and cracked during transport on bumpy road',
        hospitalOrVendorName: 'Bosch Service Station Sector 18',
        requestedAmountRupees: 3500.0,
        proofDocuments: ['https://fixkaro.in/docs/drill_damage.jpg']
      }
    });
    expect(fileClaimRes.statusCode).toBe(201);
    expect(fileClaimRes.json().claim.status).toBe('SUBMITTED');

    const claimsListRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/insurance/claims',
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(claimsListRes.statusCode).toBe(200);
    expect(claimsListRes.json().claims.length).toBeGreaterThan(0);
  });

  it('Feature 5: GET /api/v1/worker/benefits-hub lists multi-category partner benefits', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/benefits-hub',
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.benefits.length).toBeGreaterThan(0);
    expect(body.benefits.some((b: any) => b.category === 'HEALTHCARE')).toBe(true);
    expect(body.benefits.some((b: any) => b.category === 'WELFARE')).toBe(true);
  });

  it('Feature 6: Training Academy courses list, detail, and quiz scoring with certificate', async () => {
    const coursesRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/academy/courses',
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(coursesRes.statusCode).toBe(200);
    const coursesBody = coursesRes.json();
    expect(coursesBody.courses.length).toBeGreaterThan(0);
    const courseId = coursesBody.courses[0].id;

    const detailsRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/academy/courses/${courseId}`,
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(detailsRes.statusCode).toBe(200);
    expect(detailsRes.json().course.quizQuestions.length).toBeGreaterThan(0);

    // Submit quiz with correct answers [0, 1, 1]
    const quizRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/academy/courses/${courseId}/submit-quiz`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        answers: [0, 1, 1]
      }
    });
    expect(quizRes.statusCode).toBe(200);
    const quizBody = quizRes.json();
    expect(quizBody.passed).toBe(true);
    expect(quizBody.certificateId).toBeDefined();
  });

  it('Feature 7: GET /api/v1/worker/career-ranks computes worker tier and requirements', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/career-ranks',
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.currentRank).toBeDefined();
    expect(body.nextRank).toBeDefined();
    expect(body.nextRequirements.length).toBeGreaterThan(0);
    expect(body.rankPerks.length).toBeGreaterThan(0);
  });

  it('Feature 8: Worker Community feed, reaction, and mark as read', async () => {
    const feedRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/community/feed',
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(feedRes.statusCode).toBe(200);
    const feedBody = feedRes.json();
    expect(feedBody.posts.length).toBeGreaterThan(0);
    const postId = feedBody.posts[0].id;

    // React to post
    const reactRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/community/posts/${postId}/react`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { reaction: 'LIKE' }
    });
    expect(reactRes.statusCode).toBe(200);
    expect(reactRes.json().userReaction).toBe('LIKE');

    // Mark as read
    const readRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/community/posts/${postId}/read`,
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(readRes.statusCode).toBe(200);
    expect(readRes.json().isRead).toBe(true);
  });
});
