import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { assertAllowedTestDatabase, requireDatabaseUrl } from '../src/utils/test-db-guard.js';

const dbUrl = requireDatabaseUrl();
assertAllowedTestDatabase(dbUrl);

describe('Playwright-discovered Admin root-cause fixes (Real DB)', () => {
  let prisma: PrismaClient;
  let app: FastifyInstance;
  let adminToken: string;
  let adminUserId: string;
  let workerUserId: string;
  let kycDocId: string;
  let ticketId: string;

  beforeAll(async () => {
    process.env.DATABASE_URL = dbUrl;
    prisma = new PrismaClient({ datasources: { db: { url: dbUrl } } });
    await prisma.$connect();

    const tag = Date.now();
    const adm = await prisma.user.create({ data: { phone: `+9193331${String(tag).slice(-5)}`, role: 'ADMIN', isActive: true } });
    adminUserId = adm.id;
    const wrk = await prisma.user.create({ data: { phone: `+9193332${String(tag).slice(-5)}`, role: 'WORKER', isActive: true } });
    workerUserId = wrk.id;

    const kyc = await prisma.workerKycDocument.create({
      data: {
        workerId: workerUserId,
        documentType: 'AADHAAR',
        documentNumber: '999988887777',
        documentUrl: 'https://media.fixkaro.in/kyc/test.jpg',
        status: 'PENDING',
      },
    });
    kycDocId = kyc.id;

    const cust = await prisma.user.create({ data: { phone: `+9193333${String(tag).slice(-5)}`, role: 'CUSTOMER', isActive: true } });
    const tkt = await prisma.customerSupportTicket.create({
      data: {
        customerId: cust.id,
        subject: 'Regression Assign Ticket',
        description: 'Testing null assignedToName',
        category: 'GENERAL',
        status: 'OPEN',
        priority: 'HIGH',
      },
    });
    ticketId = tkt.id;

    app = await buildApp(prisma as any);
    await app.ready();
    adminToken = signJwt({ userId: adminUserId, role: 'ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await prisma.workerKycDocument.deleteMany({ where: { id: kycDocId } }).catch(() => {});
    await prisma.customerSupportTicket.deleteMany({ where: { id: ticketId } }).catch(() => {});
    await prisma.user.deleteMany({ where: { id: { in: [adminUserId, workerUserId] } } }).catch(() => {});
    await app?.close();
    await prisma.$disconnect();
  });

  it('GET /api/v1/admin/kyc/review-queue?status=PENDING matches Prisma WorkerKycDocument.status', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/kyc/review-queue?status=PENDING&page=1',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    const found = (body.data as any[]).find((d) => d.id === kycDocId);
    expect(found).toBeDefined();
    expect(found.verificationStatus).toBe('PENDING');
  });

  it('POST /api/v1/admin/support-safety/tickets/:id/assign accepts null assignedToName', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/support-safety/tickets/${ticketId}/assign`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { assignedTo: 'ops@fixkaro.local', assignedToName: null, reason: 'Regression check' },
    });
    expect(res.statusCode).toBe(200);
    const dbTicket = await prisma.customerSupportTicket.findUnique({ where: { id: ticketId } });
    expect(dbTicket?.assignedTo).toBe('ops@fixkaro.local');
    expect(dbTicket?.status).toBe('IN_PROGRESS');
  });
});
