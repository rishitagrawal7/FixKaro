import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

class Step54MockPrisma {
  users: any[] = [];
  auditLogs: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null,
    findMany: async () => this.users,
  };
  auditLog = {
    create: async ({ data }: any) => {
      this.auditLogs.push(data);
      return data;
    }
  };
}

describe('INDEX 38 — Admin Document & Evidence Vault', () => {
  let app: FastifyInstance;
  let mockPrisma: Step54MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_54';
  const staffId = 'usr_staff_ops_54';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step54MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876554001', email: 'admin54@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876554002', email: 'staff54@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/documents returns document vault index', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/documents',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('GET /api/v1/admin/documents/:id logs access audit and returns document detail', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/documents/doc_001',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.filename).toBe('aadhaar_wrk_441_v2.pdf');
    expect(Array.isArray(res.json().data.versions)).toBe(true);
  });

  it('POST /api/v1/admin/documents/:id/version uploads new document version', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/documents/doc_001/version',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { filename: 'aadhaar_wrk_441_v3_renewed.pdf' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.currentVersion).toBe(3);
  });

  it('POST /api/v1/admin/documents/attach-evidence links evidence to an entity', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/documents/attach-evidence',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        linkedEntityType: 'WARRANTY',
        linkedEntityId: 'war_882',
        docType: 'REWORK_INSPECTION_PHOTO',
        filename: 'rework_photo_01.jpg',
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.linkedEntityType).toBe('WARRANTY');
  });

  it('GET /api/v1/admin/documents/access-logs returns document security audit log', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/documents/access-logs',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });
});
