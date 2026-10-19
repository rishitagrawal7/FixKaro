import { PrismaClient } from '@prisma/client';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

const prisma = new PrismaClient();

async function main() {
  const env = getEnv();

  // Ensure test admin exists
  const user = await prisma.user.upsert({
    where: { phone: '+919999999999' },
    update: { role: 'ADMIN' },
    create: { phone: '+919999999999', role: 'ADMIN' }
  });

  await prisma.adminUser.upsert({
    where: { userId: user.id },
    update: { fullName: 'FixKaro Operations Admin', department: 'Operations' },
    create: { userId: user.id, fullName: 'FixKaro Operations Admin', department: 'Operations' }
  });

  // Sign a long-lived token
  const token = signJwt({ userId: user.id, role: 'ADMIN' }, env.JWT_SECRET, 86400);

  // Test dashboard
  const dashRes = await fetch('http://127.0.0.1:3000/api/v1/admin/dashboard', {
    headers: { 'Authorization': `Bearer ${token}` }
  });
  const dashData = await dashRes.json() as any;
  console.log(`[DASHBOARD] HTTP ${dashRes.status}:`, JSON.stringify(dashData).slice(0, 300));

  // Test more endpoints
  const endpoints = [
    { method: 'GET', path: '/api/v1/admin/dashboard' },
    { method: 'GET', path: '/api/v1/admin/bookings?limit=10&page=1' },
    { method: 'GET', path: '/api/v1/admin/workers?limit=10&page=1' },
    { method: 'GET', path: '/api/v1/admin/customers?limit=10&page=1' },
    { method: 'GET', path: '/api/v1/admin/payments?limit=10&page=1' },
    { method: 'GET', path: '/api/v1/admin/kyc/review-queue' },
    { method: 'GET', path: '/api/v1/admin/system/health-monitor' },
    { method: 'GET', path: '/api/v1/admin/health-metrics' },
    { method: 'GET', path: '/api/v1/admin/support/tickets?search=' },
    { method: 'GET', path: '/api/v1/admin/crm/overview' },
    { method: 'GET', path: '/api/v1/admin/exports/history' },
    { method: 'GET', path: '/api/v1/admin/automation/rules' },
    { method: 'GET', path: '/api/v1/admin/automation/logs' },
    { method: 'GET', path: '/api/v1/admin/approvals/pending' },
    { method: 'GET', path: '/api/v1/admin/loyalty/overview' },
    { method: 'GET', path: '/api/v1/admin/loyalty/ledger' },
    { method: 'GET', path: '/api/v1/admin/announcements' },
    { method: 'GET', path: '/api/v1/admin/dispatch/board' },
    { method: 'GET', path: '/api/v1/admin/operations/command-center' },
    { method: 'GET', path: '/api/v1/admin/financial-adjustments' },
    { method: 'GET', path: '/api/v1/admin/disputes/queue' },
    { method: 'GET', path: '/api/v1/admin/service-areas' },
    { method: 'GET', path: '/api/v1/admin/service-cities' },
    { method: 'GET', path: '/api/v1/admin/inventory/dashboard' },
    { method: 'GET', path: '/api/v1/admin/warranty-claims' },
    { method: 'GET', path: '/api/v1/admin/attendance' },
    { method: 'GET', path: '/api/v1/admin/audit-logs' },
  ];

  const results: { path: string; status: number; pass: boolean; error?: string }[] = [];

  for (const ep of endpoints) {
    try {
      const res = await fetch(`http://127.0.0.1:3000${ep.path}`, {
        method: ep.method,
        headers: { 'Authorization': `Bearer ${token}`, 'Content-Type': 'application/json' }
      });
      const data = await res.json().catch(() => null) as any;
      const pass = res.status >= 200 && res.status < 300 && data?.success !== false;
      results.push({ path: ep.path, status: res.status, pass, error: pass ? undefined : JSON.stringify(data?.error).slice(0, 100) });
    } catch (e: any) {
      results.push({ path: ep.path, status: 0, pass: false, error: e.message });
    }
  }

  console.log('\n=== ADMIN API VERIFICATION ===');
  for (const r of results) {
    console.log(`${r.pass ? '[PASS]' : '[FAIL]'} HTTP ${r.status} ${r.path}${r.error ? ' | ' + r.error : ''}`);
  }

  const passed = results.filter(r => r.pass).length;
  const failed = results.filter(r => !r.pass).length;
  console.log(`\nTotal: ${results.length} | Passed: ${passed} | Failed: ${failed}`);
  if (failed > 0) process.exit(1);
}

main()
  .catch(console.error)
  .finally(() => prisma.$disconnect());
