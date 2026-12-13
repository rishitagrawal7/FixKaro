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

class CustomerFeaturesMockPrisma {
  customerSupportTicket = { create: async ({ data }: any) => ({ id: 'ticket-susp-1', createdAt: new Date(), ...data }) };
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  bookings: any[] = [];
  services: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find((u) => u.id === where.id) || null,
  };
  workerProfile = {
    findFirst: async ({ where }: any) =>
      this.workerProfiles.find((w) => w.id === where?.OR?.[0]?.id || w.userId === where?.OR?.[1]?.userId) || null,
    findUnique: async ({ where }: any) =>
      this.workerProfiles.find((w) => w.id === where.id || w.userId === where.userId) || null,
  };
  booking = {
    findMany: async ({ where }: any) =>
      this.bookings.filter((b) => b.customerId === where.customerId && b.status === where.status),
    findUnique: async ({ where }: any) => this.bookings.find((b) => b.id === where.id) || null,
  };
  service = {
    findMany: async () => this.services,
  };
}

describe('Customer 5 New Features Fastify Integration Tests', () => {
  let app: FastifyInstance;
  let mockPrisma: CustomerFeaturesMockPrisma;
  let customerToken: string;
  const customerUserId = uuid('c5-cust');
  const workerUserId = uuid('c5-worker');

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new CustomerFeaturesMockPrisma();

    mockPrisma.users.push(
      { id: customerUserId, role: 'CUSTOMER' },
      { id: workerUserId, role: 'WORKER' }
    );

    mockPrisma.workerProfiles.push({
      id: uuid('wp'),
      userId: workerUserId,
      workerCode: 'FK-P101',
      fullName: 'Sunil Verma',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
    });

    mockPrisma.services.push(
      { id: 'srv-1', title: 'AC Filter Clean', pricePaise: BigInt(45000) },
      { id: 'srv-2', title: 'Switch Repair', pricePaise: BigInt(20000) }
    );

    mockPrisma.bookings.push({
      id: 'BK-COMP-01',
      customerId: customerUserId,
      assignedWorkerId: workerUserId,
      status: 'COMPLETED',
      updatedAt: new Date(),
      bookingItems: [
        { serviceId: 'srv-1', service: { title: 'AC Filter Clean' } }
      ],
      address: { line1: 'Flat 101', city: 'Delhi', pincode: '110070' }
    });

    app = await buildApp(mockPrisma as any);
    customerToken = signJwt({ userId: customerUserId, role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('1. Service Maintenance Calendar retrieves completed service cycles and toggles reminder', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/customer/maintenance-calendar',
      headers: { authorization: `Bearer ${customerToken}` },
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.items).toBeInstanceOf(Array);
    expect(body.data.items.length).toBeGreaterThan(0);

    const first = body.data.items[0];
    expect(first.serviceTitle).toBe('AC Filter Clean');
    expect(first.recommendedIntervalDays).toBe(90);
    expect(first.canBookAgain).toBe(true);

    // Toggle reminder
    const toggleRes = await app.inject({
      method: 'POST',
      url: `/api/v1/customer/maintenance-calendar/${first.serviceId}/reminder`,
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { enabled: false },
    });
    expect(toggleRes.statusCode).toBe(200);
    expect(toggleRes.json().data.enabled).toBe(false);
  });

  it('2. Service Passport generates certified property maintenance record', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/customer/service-passport',
      headers: { authorization: `Bearer ${customerToken}` },
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.records).toBeInstanceOf(Array);
    expect(body.data.records.length).toBeGreaterThan(0);

    const record = body.data.records[0];
    expect(record.passportRecordId).toContain('PASS-');
    expect(record.warrantyStatus.hasWarranty).toBe(true);
    expect(record.verifiedStamp).toContain('FIXKARO');
  });

  it('3. Saved Service Bundles creates, retrieves with live catalog prices, and deletes bundle', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: '/api/v1/customer/saved-bundles',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        title: 'Master Bedroom Service Bundle',
        description: 'AC + Electrical switch fixing combo',
        items: [
          { serviceId: 'srv-1', serviceTitle: 'AC Filter Clean', quantity: 2 },
          { serviceId: 'srv-2', serviceTitle: 'Switch Repair', quantity: 1 }
        ]
      },
    });

    expect(createRes.statusCode).toBe(201);
    const bundle = createRes.json().data;
    expect(bundle.id).toBeDefined();

    // Get bundles with live catalog calculation: 2 * 450 + 1 * 200 = 1100
    const listRes = await app.inject({
      method: 'GET',
      url: '/api/v1/customer/saved-bundles',
      headers: { authorization: `Bearer ${customerToken}` },
    });
    expect(listRes.statusCode).toBe(200);
    const list = listRes.json().data;
    expect(list.length).toBeGreaterThan(0);
    const matched = list.find((b: any) => b.id === bundle.id);
    expect(matched.catalogEstimatedTotalRupees).toBe(1100);

    // Delete bundle
    const delRes = await app.inject({
      method: 'DELETE',
      url: `/api/v1/customer/saved-bundles/${bundle.id}`,
      headers: { authorization: `Bearer ${customerToken}` },
    });
    expect(delRes.statusCode).toBe(200);
  });

  it('4. Customer Preference Profile gets and updates household preferences', async () => {
    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/customer/preference-profile',
      headers: { authorization: `Bearer ${customerToken}` },
    });
    expect(getRes.statusCode).toBe(200);

    const updateRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/customer/preference-profile',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        petsAtHome: true,
        petNotes: 'Golden retriever, kept in garden during work',
        parkingAccessNotes: 'Basement Visitor slot 12',
      },
    });
    expect(updateRes.statusCode).toBe(200);
    const updated = updateRes.json().data;
    expect(updated.petsAtHome).toBe(true);
    expect(updated.petNotes).toContain('Golden retriever');
  });

  it('5. Trust & Service Verification Center displays safe public badges and logs suspicious report', async () => {
    const verifyRes = await app.inject({
      method: 'GET',
      url: `/api/v1/customer/verify-worker/${workerUserId}`,
      headers: { authorization: `Bearer ${customerToken}` },
    });

    expect(verifyRes.statusCode).toBe(200);
    const v = verifyRes.json().data;
    expect(v.isIdentityVerified).toBe(true);
    expect(v.displayName).toBe('Sunil Verma');
    expect(v.reliabilityScore).toBe(94);
    // Verifies no private KYC/banking information is exposed
    expect(v.bankDetails).toBeUndefined();
    expect(v.panNumber).toBeUndefined();
    expect(v.aadharNumber).toBeUndefined();

    // Report suspicious profile
    const reportRes = await app.inject({
      method: 'POST',
      url: `/api/v1/customer/verify-worker/${workerUserId}/report-suspicious`,
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        reason: 'ID_MISMATCH',
        description: 'Arrived partner photo does not match digital badge.',
      },
    });
    expect(reportRes.statusCode).toBe(201);
    expect(reportRes.json().data.status).toBe('FLAGGED_FOR_AUDIT');
  });
});
