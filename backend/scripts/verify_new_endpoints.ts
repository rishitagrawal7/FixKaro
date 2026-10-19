import { PrismaClient } from '@prisma/client';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

const prisma = new PrismaClient();

const BASE = 'http://127.0.0.1:3000';

async function main() {
  const env = getEnv();
  const admin = await prisma.user.findFirst({ where: { role: 'ADMIN' } });
  if (!admin) {
    console.error('ERROR: No admin user found in database');
    process.exit(1);
  }
  const token = signJwt({ userId: admin.id, role: admin.role }, env.JWT_SECRET, 86400);
  console.log('Token generated for admin:', admin.fullName, token.slice(0, 20) + '...');

  const H = { 'Authorization': `Bearer ${token}`, 'Content-Type': 'application/json' };

  const endpoints: Array<{ method: string; url: string; body?: object }> = [
    { method: 'POST', url: '/api/v1/admin/ai-copilot/query', body: { query: 'What alerts need attention today?' } },
    { method: 'GET',  url: '/api/v1/admin/ai-copilot/history' },
    { method: 'GET',  url: '/api/v1/admin/bi/overview' },
    { method: 'GET',  url: '/api/v1/admin/capacity/overview' },
    { method: 'GET',  url: '/api/v1/admin/governance/overview' },
    { method: 'GET',  url: '/api/v1/admin/sla/dashboard' },
    { method: 'GET',  url: '/api/v1/admin/revenue-leakage/exceptions' },
    { method: 'GET',  url: '/api/v1/admin/forecasting/overview' },
    { method: 'POST', url: '/api/v1/admin/forecasting/simulate-scenario', body: { scenarioType: 'HIGH_DEMAND', demandGrowthPercent: 20 } },
    { method: 'GET',  url: '/api/v1/admin/dr/dashboard' },
    { method: 'GET',  url: '/api/v1/admin/dr/history' },
    { method: 'GET',  url: '/api/v1/admin/import/jobs' },
    { method: 'POST', url: '/api/v1/admin/import/preview', body: { datasetType: 'WORKERS', payloadRows: [{ phone: '9876543210', name: 'Test' }] } },
    { method: 'POST', url: '/api/v1/admin/import/execute', body: { datasetType: 'WORKERS', payloadRows: [{ phone: '9876543210', name: 'Test' }] } },
  ];

  let passed = 0, failed = 0;
  for (const ep of endpoints) {
    try {
      const res = await fetch(`${BASE}${ep.url}`, {
        method: ep.method,
        headers: H,
        body: ep.body ? JSON.stringify(ep.body) : undefined,
      });
      const ok = res.status === 200 || res.status === 201;
      if (ok) passed++;
      else failed++;
      const body = await res.json() as any;
      const snippet = body?.data ? JSON.stringify(body.data).slice(0, 60) : JSON.stringify(body).slice(0, 60);
      console.log(`${ok ? 'OK' : 'FAIL'}(${res.status})  ${ep.method} ${ep.url}  → ${snippet}`);
    } catch (e: any) {
      failed++;
      console.log(`ERROR  ${ep.method} ${ep.url}  → ${e.message}`);
    }
  }

  console.log(`\nResult: ${passed} passed, ${failed} failed out of ${endpoints.length} endpoints`);
}

main();
