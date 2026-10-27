import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { signJwt } from '../src/utils/crypto.js';
import { buildApp } from '../src/app.js';

const JWT_SECRET = process.env.JWT_SECRET || 'super_secret_change_me_in_production_min_32_chars';
let app: any;
const prisma = new PrismaClient();

function makeJwt(payload: object) {
  return signJwt(payload, JWT_SECRET, 3600);
}

async function post(path: string, body: object, token?: string) {
  const headers: Record<string, string> = { 'content-type': 'application/json' };
  if (token) headers['authorization'] = `Bearer ${token}`;
  const res = await app.inject({ method: 'POST', url: path, headers, payload: body });
  let data: any = {};
  try { data = JSON.parse(res.body); } catch (_) {}
  return { status: res.statusCode, data };
}

async function get(path: string, token?: string) {
  const headers: Record<string, string> = {};
  if (token) headers['authorization'] = `Bearer ${token}`;
  const res = await app.inject({ method: 'GET', url: path, headers });
  let data: any = {};
  try { data = JSON.parse(res.body); } catch (_) {}
  return { status: res.statusCode, data };
}

async function del(path: string, token?: string) {
  const headers: Record<string, string> = {};
  if (token) headers['authorization'] = `Bearer ${token}`;
  const res = await app.inject({ method: 'DELETE', url: path, headers });
  let data: any = {};
  try { data = JSON.parse(res.body); } catch (_) {}
  return { status: res.statusCode, data };
}

const PIN_SERVICEABLE_EXPRESS = '474001';
const PIN_SERVICEABLE_NO_EXPRESS = '474002';
const PIN_UNSERVICEABLE = '999999';

let customerUserId: string;
let customerProfileId: string;
let customerToken: string;
let addressExpressId: string;
let addressNoExpressId: string;
let addressUnserviceableId: string;
let serviceId: string;

const createdUserIds: string[] = [];
const createdAddressIds: string[] = [];
const createdBookingIds: string[] = [];

beforeAll(async () => {
  app = buildApp(prisma);
  await app.ready();

  const phone = `+919777${Math.floor(Math.random() * 900000) + 100000}`;
  const cu = await prisma.user.create({
    data: { phone, role: 'CUSTOMER' }
  });
  customerUserId = cu.id;
  createdUserIds.push(cu.id);

  const cp = await prisma.customerProfile.create({
    data: {
      userId: cu.id,
      fullName: 'Batch 1 Gap Test Customer',
      referralCode: `B1GAP${Math.floor(Math.random() * 90000) + 10000}`
    }
  });
  customerProfileId = cp.id;
  customerToken = makeJwt({ userId: cu.id, role: 'CUSTOMER', phone });

  // 1. Serviceable with Express
  await prisma.serviceArea.upsert({
    where: { pincode: PIN_SERVICEABLE_EXPRESS },
    update: { isServiceable: true, isExpressSupported: true, isEnabled: true },
    create: { pincode: PIN_SERVICEABLE_EXPRESS, cityName: 'Gwalior', isServiceable: true, isExpressSupported: true, isEnabled: true }
  });

  // 2. Serviceable without Express
  await prisma.serviceArea.upsert({
    where: { pincode: PIN_SERVICEABLE_NO_EXPRESS },
    update: { isServiceable: true, isExpressSupported: false, isEnabled: true },
    create: { pincode: PIN_SERVICEABLE_NO_EXPRESS, cityName: 'Gwalior Rural', isServiceable: true, isExpressSupported: false, isEnabled: true }
  });

  // 3. Unserviceable
  await prisma.serviceArea.upsert({
    where: { pincode: PIN_UNSERVICEABLE },
    update: { isServiceable: false, isExpressSupported: false, isEnabled: false },
    create: { pincode: PIN_UNSERVICEABLE, cityName: 'Unserviceable Zone', isServiceable: false, isExpressSupported: false, isEnabled: false }
  });

  // Addresses
  const addr1 = await prisma.address.create({
    data: {
      customerId: customerProfileId,
      houseFlat: '101',
      streetArea: 'Express Ave',
      city: 'Gwalior',
      pincode: PIN_SERVICEABLE_EXPRESS,
      label: 'HOME'
    }
  });
  addressExpressId = addr1.id;
  createdAddressIds.push(addr1.id);

  const addr2 = await prisma.address.create({
    data: {
      customerId: customerProfileId,
      houseFlat: '202',
      streetArea: 'Rural Rd',
      city: 'Gwalior Rural',
      pincode: PIN_SERVICEABLE_NO_EXPRESS,
      label: 'WORK'
    }
  });
  addressNoExpressId = addr2.id;
  createdAddressIds.push(addr2.id);

  const addr3 = await prisma.address.create({
    data: {
      customerId: customerProfileId,
      houseFlat: '999',
      streetArea: 'Remote Outpost',
      city: 'Outer Edge',
      pincode: PIN_UNSERVICEABLE,
      label: 'OTHER'
    }
  });
  addressUnserviceableId = addr3.id;
  createdAddressIds.push(addr3.id);

  const svc = await prisma.service.findFirst({ where: { isActive: true } });
  if (!svc) throw new Error('No active services in test DB');
  serviceId = svc.id;
});

afterAll(async () => {
  for (const bid of createdBookingIds) {
    try {
      await prisma.bookingItem.deleteMany({ where: { bookingId: bid } });
      await prisma.auditLog.deleteMany({ where: { entityId: bid } });
      await prisma.booking.delete({ where: { id: bid } });
    } catch (_) {}
  }
  for (const aid of createdAddressIds) {
    try { await prisma.address.delete({ where: { id: aid } }); } catch (_) {}
  }
  for (const uid of createdUserIds) {
    try {
      await prisma.customerProfile.deleteMany({ where: { userId: uid } });
      await prisma.user.delete({ where: { id: uid } });
    } catch (_) {}
  }
  await prisma.$disconnect();
});

describe('Batch 1: Customer Gap Fill Tests', () => {
  describe('4.3: Authoritative Booking Quote & Pricing Breakdown', () => {
    it('POST /api/v1/bookings/quote returns server-calculated price components', async () => {
      const res = await post(
        '/api/v1/bookings/quote',
        {
          items: [{ serviceId, quantity: 2 }],
          addressId: addressExpressId
        },
        customerToken
      );

      expect(res.status).toBe(200);
      expect(res.data.success).toBe(true);
      expect(res.data.data.subtotalPaise).toBeGreaterThan(0);
      expect(res.data.data.subtotalRupees).toBeGreaterThan(0);
      expect(res.data.data.taxPaise).toBeGreaterThan(0);
      expect(res.data.data.totalRupees).toBe(
        Number(((res.data.data.subtotalPaise + res.data.data.taxPaise) / 100).toFixed(2))
      );
    });
  });

  describe('2.2: Serviceability Blocking', () => {
    it('rejects quote request for unserviceable pincode with AREA_NOT_SERVICEABLE', async () => {
      const res = await post(
        '/api/v1/bookings/quote',
        {
          items: [{ serviceId, quantity: 1 }],
          addressId: addressUnserviceableId
        },
        customerToken
      );

      expect(res.status).toBe(400);
      expect(res.data.success).toBe(false);
      expect(res.data.error.code).toBe('AREA_NOT_SERVICEABLE');
      expect(res.data.error.message).toContain('not serviceable');
    });

    it('rejects booking creation for unserviceable pincode', async () => {
      const res = await post(
        '/api/v1/bookings',
        {
          items: [{ serviceId, quantity: 1 }],
          addressId: addressUnserviceableId,
          scheduledStartTime: new Date(Date.now() + 86400000).toISOString()
        },
        customerToken
      );

      expect([400, 503]).toContain(res.status);
      expect(res.data.success).toBe(false);
      expect(['AREA_NOT_SERVICEABLE', 'AREA_TEMPORARILY_UNAVAILABLE']).toContain(res.data.error.code);
    });
  });

  describe('4.2: Zone-Gated Express Option', () => {
    it('rejects express booking in a zone where isExpressSupported is false', async () => {
      const res = await post(
        '/api/v1/bookings/quote',
        {
          items: [{ serviceId, quantity: 1 }],
          addressId: addressNoExpressId,
          isExpress: true
        },
        customerToken
      );

      expect(res.status).toBe(400);
      expect(res.data.success).toBe(false);
      expect(res.data.error.code).toBe('EXPRESS_NOT_SUPPORTED');
    });

    it('allows express booking in a zone where isExpressSupported is true', async () => {
      const res = await post(
        '/api/v1/bookings/quote',
        {
          items: [{ serviceId, quantity: 1 }],
          addressId: addressExpressId,
          isExpress: true
        },
        customerToken
      );

      expect(res.status).toBe(200);
      expect(res.data.success).toBe(true);
      expect(res.data.data.isExpress).toBe(true);
      expect(res.data.data.expressFeePaise).toBe(10000);
    });
  });

  describe('5.4: Start OTP and Completion PIN on Tracking', () => {
    it('returns startJobOtp and completionPin in tracking response', async () => {
      const createRes = await post(
        '/api/v1/bookings',
        {
          items: [{ serviceId, quantity: 1 }],
          addressId: addressExpressId,
          scheduledStartTime: new Date(Date.now() + 86400000).toISOString()
        },
        customerToken
      );

      expect(createRes.status).toBe(201);
      const bookingId = createRes.data.data.id;
      createdBookingIds.push(bookingId);

      const trackRes = await get(`/api/v1/bookings/${bookingId}/tracking`, customerToken);
      expect(trackRes.status).toBe(200);
      expect(trackRes.data.success).toBe(true);
      expect(trackRes.data.data.startJobOtp).toBeDefined();
      expect(trackRes.data.data.startJobOtp.length).toBe(4);
      expect(trackRes.data.data.completionPin).toBeDefined();
      expect(trackRes.data.data.completionPin.length).toBe(4);
    });
  });

  describe('8.1: FCM Token Deregistration', () => {
    it('registers and then deregisters customer FCM device token', async () => {
      const tokenVal = 'fcm_test_device_token_xyz_123';
      const regRes = await post(
        '/api/v1/customer/notifications/fcm-token',
        { token: tokenVal },
        customerToken
      );
      expect(regRes.status).toBe(200);
      expect(regRes.data.success).toBe(true);

      const delRes = await del('/api/v1/customer/notifications/fcm-token', customerToken);
      expect(delRes.status).toBe(200);
      expect(delRes.data.success).toBe(true);

      const record = await prisma.deviceFcmToken.findUnique({
        where: { userId: customerUserId }
      });
      expect(record).toBeNull();
    });
  });
});
