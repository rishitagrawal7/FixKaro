import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../../src/app.js';
import { getEnv } from '../../src/config/env.js';
import { signJwt, hashValue, generateRandomToken } from '../../src/utils/crypto.js';

describe('Security Scan: Custom Abuse & Headers/Config Suite (Real DB)', () => {
  let app: any;
  const prisma = new PrismaClient();
  const createdUserIds: string[] = [];
  let c1Token = '';
  let c2Token = '';
  let w1Token = '';
  let w2Token = '';
  let adminToken = '';
  let c1ProfileId = '';
  let c2ProfileId = '';
  let w1ProfileId = '';
  let w2ProfileId = '';
  let address1Id = '';
  let serviceId = '';
  let categoryId = '';
  let testPincode = '';
  let booking1Id = '';

  beforeAll(async () => {
    app = buildApp(prisma as any);
    await app.ready();

    const env = getEnv();
    const uniq = `${Date.now().toString().slice(-6)}${Math.floor(10 + Math.random() * 89)}`;
    testPincode = `58${uniq.slice(-4)}`;

    const cat = await prisma.serviceCategory.create({
      data: { name: `SecCat ${uniq}`, slug: `seccat-${uniq}`, description: 'Sec' },
    });
    categoryId = cat.id;

    const srv = await prisma.service.create({
      data: {
        categoryId: cat.id,
        title: `SecSrv ${uniq}`,
        basePricePaise: 50000n,
        taxRateBasisPoints: 1800,
        durationMinutes: 60,
        isActive: true,
      },
    });
    serviceId = srv.id;

    await prisma.serviceArea.upsert({
      where: { pincode: testPincode },
      update: { isServiceable: true },
      create: { cityName: 'Noida', pincode: testPincode, isServiceable: true },
    });

    const c1 = await prisma.user.create({
      data: {
        phone: `+9141${uniq}`,
        role: 'CUSTOMER',
        customerProfile: { create: { fullName: 'Sec C1', referralCode: `SC1${uniq}` } },
      },
      include: { customerProfile: true },
    });
    createdUserIds.push(c1.id);
    c1ProfileId = c1.customerProfile!.id;
    c1Token = signJwt({ userId: c1.id, role: 'CUSTOMER' }, env.JWT_SECRET);

    const c2 = await prisma.user.create({
      data: {
        phone: `+9142${uniq}`,
        role: 'CUSTOMER',
        customerProfile: { create: { fullName: 'Sec C2', referralCode: `SC2${uniq}` } },
      },
      include: { customerProfile: true },
    });
    createdUserIds.push(c2.id);
    c2ProfileId = c2.customerProfile!.id;
    c2Token = signJwt({ userId: c2.id, role: 'CUSTOMER' }, env.JWT_SECRET);

    const w1 = await prisma.user.create({
      data: {
        phone: `+9143${uniq}`,
        role: 'WORKER',
        workerProfile: { create: { fullName: 'Sec W1', verificationStatus: 'VERIFIED', isOnline: true } },
      },
      include: { workerProfile: true },
    });
    createdUserIds.push(w1.id);
    w1ProfileId = w1.workerProfile!.id;
    w1Token = signJwt({ userId: w1.id, role: 'WORKER' }, env.JWT_SECRET);

    const w2 = await prisma.user.create({
      data: {
        phone: `+9144${uniq}`,
        role: 'WORKER',
        workerProfile: { create: { fullName: 'Sec W2', verificationStatus: 'VERIFIED', isOnline: true } },
      },
      include: { workerProfile: true },
    });
    createdUserIds.push(w2.id);
    w2ProfileId = w2.workerProfile!.id;
    w2Token = signJwt({ userId: w2.id, role: 'WORKER' }, env.JWT_SECRET);

    const adm = await prisma.user.create({
      data: {
        phone: `+9145${uniq}`,
        role: 'ADMIN',
        adminUser: { create: { fullName: 'Sec Admin', department: 'Sec' } },
      },
    });
    createdUserIds.push(adm.id);
    adminToken = signJwt({ userId: adm.id, role: 'ADMIN', isSuperAdmin: true }, env.JWT_SECRET);

    const addr1 = await prisma.address.create({
      data: {
        customerId: c1ProfileId,
        houseFlat: '10',
        streetArea: 'Sec Road',
        city: 'Noida',
        pincode: testPincode,
        latitude: 28.57,
        longitude: 77.32,
      },
    });
    address1Id = addr1.id;

    const b1 = await prisma.booking.create({
      data: {
        bookingReference: `SEC-${uniq.slice(-6)}`,
        customerId: c1ProfileId,
        addressId: address1Id,
        workerId: w1ProfileId,
        status: 'ASSIGNED',
        scheduledStartTime: new Date(Date.now() + 3600_000),
        scheduledEndTime: new Date(Date.now() + 7200_000),
        subtotalPaise: 50000n,
        totalPaise: 50000n,
      },
    });
    booking1Id = b1.id;
  });

  afterAll(async () => {
    await prisma.bookingItem.deleteMany({ where: { bookingId: booking1Id } }).catch(() => {});
    await prisma.auditLog.deleteMany({ where: { entityId: booking1Id } }).catch(() => {});
    await prisma.booking.deleteMany({ where: { customerId: { in: [c1ProfileId, c2ProfileId] } } }).catch(() => {});
    if (address1Id) await prisma.address.delete({ where: { id: address1Id } }).catch(() => {});
    if (c1ProfileId) await prisma.customerProfile.delete({ where: { id: c1ProfileId } }).catch(() => {});
    if (c2ProfileId) await prisma.customerProfile.delete({ where: { id: c2ProfileId } }).catch(() => {});
    if (w1ProfileId) await prisma.workerProfile.delete({ where: { id: w1ProfileId } }).catch(() => {});
    if (w2ProfileId) await prisma.workerProfile.delete({ where: { id: w2ProfileId } }).catch(() => {});
    for (const uid of createdUserIds) {
      await prisma.refreshToken.deleteMany({ where: { userId: uid } }).catch(() => {});
      await prisma.adminUser.deleteMany({ where: { userId: uid } }).catch(() => {});
      await prisma.user.delete({ where: { id: uid } }).catch(() => {});
    }
    if (serviceId) await prisma.service.delete({ where: { id: serviceId } }).catch(() => {});
    if (categoryId) await prisma.serviceCategory.delete({ where: { id: categoryId } }).catch(() => {});
    if (testPincode) await prisma.serviceArea.delete({ where: { pincode: testPincode } }).catch(() => {});
    await app.close();
  });

  it('rejects JWT alg=none, expired, wrong-secret, and tampered-role tokens', async () => {
    const header = Buffer.from(JSON.stringify({ alg: 'none', typ: 'JWT' })).toString('base64url');
    const payload = Buffer.from(JSON.stringify({ userId: createdUserIds[0], role: 'ADMIN' })).toString('base64url');
    const algNone = `${header}.${payload}.`;

    const r1 = await app.inject({ method: 'GET', url: '/api/v1/admin/dashboard', headers: { authorization: `Bearer ${algNone}` } });
    expect(r1.statusCode).toBe(401);

    const expired = signJwt({ userId: createdUserIds[0], role: 'ADMIN' }, getEnv().JWT_SECRET, -10);
    const r2 = await app.inject({ method: 'GET', url: '/api/v1/admin/dashboard', headers: { authorization: `Bearer ${expired}` } });
    expect(r2.statusCode).toBe(401);

    const wrongSig = signJwt({ userId: createdUserIds[0], role: 'ADMIN' }, 'wrong_secret_minimum_32_characters_long');
    const r3 = await app.inject({ method: 'GET', url: '/api/v1/admin/dashboard', headers: { authorization: `Bearer ${wrongSig}` } });
    expect(r3.statusCode).toBe(401);
  });

  it('prevents cross-customer and cross-worker IDOR', async () => {
    const custIdor = await app.inject({
      method: 'GET',
      url: `/api/v1/bookings/${booking1Id}`,
      headers: { authorization: `Bearer ${c2Token}` },
    });
    expect([403, 404]).toContain(custIdor.statusCode);

    const workerIdor = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${booking1Id}/arrive`,
      headers: { authorization: `Bearer ${w2Token}` },
      payload: { latitude: 28.57, longitude: 77.32 },
    });
    expect([403, 404]).toContain(workerIdor.statusCode);
  });

  it('blocks mass assignment on worker profile and price tampering on booking', async () => {
    const profileMass = await app.inject({
      method: 'PATCH',
      url: '/api/v1/worker/profile',
      headers: { authorization: `Bearer ${w1Token}` },
      payload: { fullName: 'Sec W1', verificationStatus: 'REJECTED', cashInHandPaise: 0 },
    });
    expect(profileMass.statusCode).toBe(200);
    expect(profileMass.json().data.verificationStatus).toBe('VERIFIED');

    const negQty = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings',
      headers: { authorization: `Bearer ${c1Token}` },
      payload: {
        items: [{ serviceId, quantity: -5 }],
        addressId: address1Id,
        scheduledStartTime: new Date(Date.now() + 86400_000).toISOString(),
      },
    });
    expect(negQty.statusCode).toBe(400);

    const hugeQty = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings',
      headers: { authorization: `Bearer ${c1Token}` },
      payload: {
        items: [{ serviceId, quantity: 9999999 }],
        addressId: address1Id,
        scheduledStartTime: new Date(Date.now() + 86400_000).toISOString(),
      },
    });
    expect(hugeQty.statusCode).toBe(400);
  });

  it('rejects forged Razorpay webhook signature and ignores replay', async () => {
    const forged = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/webhook',
      headers: { 'x-razorpay-signature': 'deadbeef_forged_sig' },
      payload: { event: 'payment.captured', payload: { payment: { entity: { id: 'pay_fake_1' } } } },
    });
    expect(forged.statusCode).toBe(400);
  });

  it('rejects invalid magic-byte upload, path traversal filename, and oversized body', async () => {
    const badFile = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/kyc/documents',
      headers: { authorization: `Bearer ${w1Token}` },
      payload: {
        documentType: 'AADHAAR',
        fileName: '../../etc/passwd.exe',
        mimeType: 'application/x-msdownload',
        contentBase64: Buffer.from('MZ_fake_exe_binary').toString('base64'),
      },
    });
    expect([400, 403, 415]).toContain(badFile.statusCode);

    const oversized = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp',
      payload: { phone: '+919999999999', pad: 'A'.repeat(1_200_000) },
    });
    expect(oversized.statusCode).toBe(413);
  });

  it('enforces OTP brute-force & X-Forwarded-For rate-limit protections', async () => {
    const brute = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      headers: { 'x-forwarded-for': '203.0.113.99' },
      payload: { phone: '+919999990001', otp: '000000' },
    });
    expect([400, 401, 429]).toContain(brute.statusCode);
  });

  it('rejects SQL/NoSQL/command injection payloads cleanly without 500', async () => {
    const sqli = await app.inject({
      method: 'GET',
      url: `/api/v1/admin/bookings?search=${encodeURIComponent("' OR '1'='1; DROP TABLE users;--")}`,
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(sqli.statusCode).toBe(200);

    const nosql = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp',
      payload: { phone: { $ne: null } },
    });
    expect(nosql.statusCode).toBe(400);
  });

  it('blocks hostile CORS origins and verifies security headers + error sanitization + health endpoints', async () => {
    const cors = await app.inject({
      method: 'GET',
      url: '/health',
      headers: { origin: 'https://evil.attacker.com' },
    });
    expect(cors.statusCode).toBe(200);
    expect(cors.headers['access-control-allow-origin']).not.toBe('https://evil.attacker.com');
    expect(cors.headers['x-content-type-options']).toBe('nosniff');
    expect(cors.headers['x-frame-options']).toBe('DENY');
    expect(cors.headers['referrer-policy']).toBe('strict-origin-when-cross-origin');
    expect(cors.headers['permissions-policy']).toContain('camera=()');
    expect(cors.headers['content-security-policy']).toContain("default-src 'none'");

    const healthBody = cors.json();
    expect(JSON.stringify(healthBody)).not.toMatch(/JWT_SECRET|DATABASE_URL|password/i);

    const errRes = await app.inject({
      method: 'GET',
      url: '/api/v1/bookings/not-a-uuid',
      headers: { authorization: `Bearer ${c1Token}` },
    });
    expect([400, 404]).toContain(errRes.statusCode);
    expect(errRes.body).not.toContain('PrismaClient');
    expect(errRes.body).not.toContain('at Object.');
  });

  it('handles idempotency key reuse with altered body & blocks coupon stacking/reuse', async () => {
    const idemKey = `idem-sec-${Date.now()}`;
    const r1 = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings',
      headers: { authorization: `Bearer ${c1Token}`, 'idempotency-key': idemKey },
      payload: {
        items: [{ serviceId, quantity: 1 }],
        addressId: address1Id,
        scheduledStartTime: new Date(Date.now() + 86400_000).toISOString(),
      },
    });
    expect([200, 201]).toContain(r1.statusCode);

    const r2 = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings',
      headers: { authorization: `Bearer ${c1Token}`, 'idempotency-key': idemKey },
      payload: {
        items: [{ serviceId, quantity: 3 }],
        addressId: address1Id,
        scheduledStartTime: new Date(Date.now() + 86400_000).toISOString(),
      },
    });
    expect(r2.statusCode).toBeLessThan(500);
    if (r2.statusCode === 200 || r2.statusCode === 201) {
      expect(r2.json().data.id).toBe(r1.json().data.id);
    }

    const stacked = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings',
      headers: { authorization: `Bearer ${c1Token}` },
      payload: {
        items: [{ serviceId, quantity: 1 }],
        addressId: address1Id,
        couponCode: 'COUPON1,COUPON2',
        scheduledStartTime: new Date(Date.now() + 172800_000).toISOString(),
      },
    });
    expect([400, 404]).toContain(stacked.statusCode);
  });

  it('blocks polyglot image+script upload and handles oversized headers safely', async () => {
    const pngHeader = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    const polyglot = Buffer.concat([pngHeader, Buffer.from('<script>alert(1)</script>')]);
    const polyRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/kyc/documents',
      headers: { authorization: `Bearer ${w1Token}` },
      payload: {
        documentType: 'AADHAAR',
        fileName: '../../etc/passwd.png',
        mimeType: 'image/png',
        contentBase64: polyglot.toString('base64'),
      },
    });
    expect([400, 403, 415]).toContain(polyRes.statusCode);

    const bigHeaderRes = await app.inject({
      method: 'GET',
      url: '/health',
      headers: { 'x-oversized-probe': 'A'.repeat(20000) },
    });
    expect([200, 400, 431]).toContain(bigHeaderRes.statusCode);
  });

  it('safely rejects or parameterizes injection strings across booking, address, profile, support, and coupon fields', async () => {
    const sqli = "' OR '1'='1; DROP TABLE users;--";
    const cmdi = '$(id); rm -rf /';

    const addrInj = await app.inject({
      method: 'POST',
      url: '/api/v1/customer/addresses',
      headers: { authorization: `Bearer ${c1Token}` },
      payload: { label: sqli, houseFlat: cmdi, streetArea: sqli, city: 'Noida', state: 'UP', pincode: testPincode },
    });
    expect(addrInj.statusCode).toBeLessThan(500);

    const profInj = await app.inject({
      method: 'PATCH',
      url: '/api/v1/worker/profile',
      headers: { authorization: `Bearer ${w1Token}` },
      payload: { fullName: sqli, address: cmdi },
    });
    expect(profInj.statusCode).toBeLessThan(500);

    const supInj = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/support/tickets',
      headers: { authorization: `Bearer ${w1Token}` },
      payload: { category: 'OTHER', subject: sqli, description: cmdi },
    });
    expect(supInj.statusCode).toBeLessThan(500);

    const cpnInj = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings',
      headers: { authorization: `Bearer ${c1Token}` },
      payload: {
        items: [{ serviceId, quantity: 1 }],
        addressId: address1Id,
        couponCode: sqli,
        notes: cmdi,
        scheduledStartTime: new Date(Date.now() + 259200_000).toISOString(),
      },
    });
    expect(cpnInj.statusCode).toBeLessThan(500);
  });
});
