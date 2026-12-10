import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { PrismaClient } from '@prisma/client';

describe('Admin Durable Persistence & Security Verification', () => {
  let app: FastifyInstance;
  let prisma: PrismaClient;
  let adminToken: string;
  let workerToken: string;
  let expiredToken: string;
  const adminId = 'usr_super_admin_audit';
  const workerId = 'usr_worker_audit';

  const testRuleId = `rule_audit_${Date.now()}`;
  const testBudgetId = `bgt_audit_${Date.now()}`;

  beforeAll(async () => {
    const env = getEnv();
    prisma = new PrismaClient();

    // Ensure test admin exists in DB
    await prisma.user.upsert({
      where: { id: '00000000-0000-4000-a000-000000000001' },
      update: { role: 'ADMIN' },
      create: {
        id: '00000000-0000-4000-a000-000000000001',
        phone: '+919999900001',
        role: 'ADMIN',
      },
    });

    // Ensure test worker exists in DB
    await prisma.user.upsert({
      where: { id: '00000000-0000-4000-a000-000000000002' },
      update: { role: 'WORKER' },
      create: {
        id: '00000000-0000-4000-a000-000000000002',
        phone: '+919999900002',
        role: 'WORKER',
      },
    });

    app = await buildApp(prisma);
    adminToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    workerToken = signJwt({ userId: '00000000-0000-4000-a000-000000000002', role: 'WORKER', isWorker: true }, env.JWT_SECRET, 3600);
    expiredToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'ADMIN', isWorker: false }, env.JWT_SECRET, -3600);
  });

  afterAll(async () => {
    // Clean up test records
    await prisma.platformRuleDefinition.deleteMany({
      where: {
        ruleId: { in: [testRuleId, testBudgetId, 'pipe_003'] },
      },
    });
    await app.close();
    await prisma.$disconnect();
  });

  it('1. Security: Rejects expired token with 401', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/automation/rules',
      headers: { authorization: `Bearer ${expiredToken}` },
    });
    expect(res.statusCode).toBe(401);
  });

  it('2. Security: Rejects invalid malformed token with 401', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/automation/rules',
      headers: { authorization: 'Bearer invalid.garbage.token' },
    });
    expect(res.statusCode).toBe(401);
  });

  it('3. Security: Rejects non-admin role with 403 Forbidden', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/automation/rules',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { ruleName: 'Forbidden Rule' },
    });
    expect(res.statusCode).toBe(403);
  });

  it('4. Persistence: Creates automation rule and commits to PostgreSQL', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/automation/rules',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        ruleId: testRuleId,
        ruleName: 'Auto SLA Escalation Rule',
        category: 'SLA',
        priority: 1,
        conditions: { delayMinutes: 15 },
        actions: { notifyManager: true },
      },
    });
    expect(res.statusCode).toBe(201);

    // Verify row directly in PostgreSQL
    const dbRow = await prisma.platformRuleDefinition.findUnique({
      where: { ruleId: testRuleId },
    });
    expect(dbRow).not.toBeNull();
    expect(dbRow?.ruleName).toBe('Auto SLA Escalation Rule');
  });

  it('5. Persistence: Creates cost budget and commits to PostgreSQL', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/cost-planning/budgets',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        branchId: 'branch_gwalior_central',
        category: 'TOOL_ALLOWANCE',
        allocatedRupees: 180000,
        period: 'Q4-2026',
      },
    });
    expect(res.statusCode).toBe(201);
    const createdId = res.json().data.id;

    // Verify row in PostgreSQL
    const dbBudget = await prisma.platformRuleDefinition.findUnique({
      where: { ruleId: createdId },
    });
    expect(dbBudget).not.toBeNull();
    expect(dbBudget?.category).toBe('COST_BUDGET');

    // Clean up created budget
    await prisma.platformRuleDefinition.deleteMany({
      where: { ruleId: createdId },
    });
  });

  it('6. Persistence: Pipeline status toggles and commits to PostgreSQL', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/data-pipelines/pipe_003/toggle',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('PAUSED');

    // Verify in PostgreSQL
    const dbPipe = await prisma.platformRuleDefinition.findUnique({
      where: { ruleId: 'pipe_003' },
    });
    expect(dbPipe).not.toBeNull();
    const data = JSON.parse(dbPipe!.conditionJson);
    expect(data.status).toBe('PAUSED');
  });

  it('7. Backend Restart Simulation: New app instance loads persisted DB mutations', async () => {
    // Close current server instance
    await app.close();

    // Start a completely fresh backend instance (simulating restart)
    const freshApp = await buildApp(prisma);

    // Verify automation rule survived restart
    const rulesRes = await freshApp.inject({
      method: 'GET',
      url: '/api/v1/admin/automation/rules',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(rulesRes.statusCode).toBe(200);
    const ruleFound = rulesRes.json().data.some((r: any) => r.id === testRuleId);
    expect(ruleFound).toBe(true);

    // Verify pipeline status survived restart
    const pipesRes = await freshApp.inject({
      method: 'GET',
      url: '/api/v1/admin/data-pipelines',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(pipesRes.statusCode).toBe(200);
    const pipe3 = pipesRes.json().data.find((p: any) => p.id === 'pipe_003');
    expect(pipe3.status).toBe('PAUSED');

    await freshApp.close();
  });
});
