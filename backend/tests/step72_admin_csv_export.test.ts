import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import fs from 'fs';
import path from 'path';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class MockExportPrisma {
  users: any[] = [];
  bookings: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null,
    findMany: async () => this.users,
  };
  booking = {
    findMany: async () => this.bookings,
  };
}

describe('Admin CSV Export Pipeline & Authenticated Download', () => {
  let app: FastifyInstance;
  let mockPrisma: MockExportPrisma;
  let adminToken: string;
  let customerToken: string;

  const adminId = 'usr_admin_export_test';
  const customerId = 'usr_cust_export_test';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new MockExportPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876543210', email: 'admin@fixkaro.com' });
    mockPrisma.users.push({ id: customerId, role: 'CUSTOMER', phone: '+919876543211', email: 'cust@fixkaro.com' });

    // Seed disposable bookings
    mockPrisma.bookings.push({
      id: 'bkg_disposable_001',
      bookingNumber: 'BK-2026-TEST',
      serviceCategory: 'Plumbing',
      status: 'COMPLETED',
      amountPaise: 49900,
      scheduledTime: '2026-10-20T10:00:00Z',
      createdAt: '2026-10-19T10:00:00Z'
    });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    customerToken = signJwt({ userId: customerId, role: 'CUSTOMER', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('1. POST /reports/export queues export job and returns HTTP 202 with jobId', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/reports/export',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { dataset: 'BOOKINGS', format: 'CSV' }
    });

    expect(res.statusCode).toBe(202);
    const json = JSON.parse(res.payload);
    expect(json.success).toBe(true);
    expect(json.data.jobId).toMatch(/^EXP-/);
    expect(json.data.status).toBe('QUEUED');
  });

  it('2. Status polling confirms background job completed and generated file', async () => {
    const queueRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/reports/export',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { dataset: 'BOOKINGS', format: 'CSV' }
    });
    const jobId = JSON.parse(queueRes.payload).data.jobId;

    // Small delay to let setImmediate execute
    await new Promise(r => setTimeout(r, 100));

    const statusRes = await app.inject({
      method: 'GET',
      url: `/api/v1/admin/reports/export/${jobId}/status`,
      headers: { authorization: `Bearer ${adminToken}` }
    });

    expect(statusRes.statusCode).toBe(200);
    const statusJson = JSON.parse(statusRes.payload);
    expect(statusJson.data.status).toBe('COMPLETED');
    expect(statusJson.data.rowCount).toBeGreaterThanOrEqual(1);
    expect(statusJson.data.downloadUrl).toBe(`/api/v1/admin/reports/export/${jobId}/download`);
  });

  it('3. Authenticated download streams valid CSV with correct headers and rows', async () => {
    const queueRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/reports/export',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { dataset: 'BOOKINGS', format: 'CSV' }
    });
    const jobId = JSON.parse(queueRes.payload).data.jobId;

    await new Promise(r => setTimeout(r, 100));

    const downloadRes = await app.inject({
      method: 'GET',
      url: `/api/v1/admin/reports/export/${jobId}/download`,
      headers: { authorization: `Bearer ${adminToken}` }
    });

    expect(downloadRes.statusCode).toBe(200);
    expect(downloadRes.headers['content-type']).toContain('text/csv');
    expect(downloadRes.headers['content-disposition']).toContain(`export_bookings_${jobId}.csv`);

    const lines = downloadRes.payload.split('\n');
    expect(lines[0]).toBe('Booking ID,Booking Number,Category,Status,Amount (Paise),Scheduled At,Created At');
    expect(lines[1]).toContain('bkg_disposable_001');
    expect(lines[1]).toContain('Plumbing');
    expect(lines[1]).toContain('49900');

    // Confirm physical file on disk exists and is readable
    const diskPath = path.join(process.cwd(), 'exports', `export_bookings_${jobId}.csv`);
    expect(fs.existsSync(diskPath)).toBe(true);
    const diskContent = fs.readFileSync(diskPath, 'utf-8');
    expect(diskContent).toBe(downloadRes.payload);

    // Clean up test file
    try { fs.unlinkSync(diskPath); } catch (_) {}
  });

  it('4. Download requires ADMIN or STAFF authorization (rejects unauthenticated & CUSTOMER role)', async () => {
    const queueRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/reports/export',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { dataset: 'CUSTOMERS', format: 'CSV' }
    });
    const jobId = JSON.parse(queueRes.payload).data.jobId;
    await new Promise(r => setTimeout(r, 100));

    // Unauthenticated
    const unauthRes = await app.inject({
      method: 'GET',
      url: `/api/v1/admin/reports/export/${jobId}/download`
    });
    expect(unauthRes.statusCode).toBe(401);

    // Customer role
    const custRes = await app.inject({
      method: 'GET',
      url: `/api/v1/admin/reports/export/${jobId}/download`,
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect(custRes.statusCode).toBe(403);

    // Clean up test file
    const diskPath = path.join(process.cwd(), 'exports', `export_customers_${jobId}.csv`);
    try { fs.unlinkSync(diskPath); } catch (_) {}
  });

  it('5. GET /reports/export-history returns list of completed jobs', async () => {
    const historyRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/reports/export-history',
      headers: { authorization: `Bearer ${adminToken}` }
    });

    expect(historyRes.statusCode).toBe(200);
    const historyJson = JSON.parse(historyRes.payload);
    expect(Array.isArray(historyJson.data)).toBe(true);
    expect(historyJson.data.length).toBeGreaterThanOrEqual(1);
  });
});
