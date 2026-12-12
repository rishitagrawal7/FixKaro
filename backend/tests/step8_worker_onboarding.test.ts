import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';
import { UserRole, VerificationStatus } from '@prisma/client';
import { hashValue } from '../src/utils/crypto.js';

function generateTestUuid(prefix: string): string {
  const hex = crypto.createHash('md5').update(`${prefix}-${Date.now()}-${Math.random()}`).digest('hex');
  return `${hex.substring(0, 8)}-${hex.substring(8, 12)}-4${hex.substring(13, 16)}-8${hex.substring(17, 20)}-${hex.substring(20, 32)}`;
}

class Step8MockPrismaClient {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  otpVerifications: any[] = [];
  refreshTokens: any[] = [];
  auditLogs: any[] = [];
  bookings: any[] = [];

  user = {
    findUnique: async ({ where, include }: any) => {
      const u = this.users.find(x => x.id === where.id || x.phone === where.phone);
      if (!u) return null;
      const res: any = { ...u };
      if (include?.workerProfile) {
        res.workerProfile = this.workerProfiles.find(w => w.userId === u.id) || null;
      }
      if (include?.customerProfile) {
        res.customerProfile = this.customerProfiles.find(c => c.userId === u.id) || null;
      }
      return res;
    },
    create: async ({ data, include }: any) => {
      const u = {
        id: generateTestUuid('usr'),
        phone: data.phone,
        email: data.email || null,
        role: data.role || 'CUSTOMER',
        createdAt: new Date(),
        updatedAt: new Date()
      };
      this.users.push(u);
      const res: any = { ...u };
      if (include?.workerProfile) {
        res.workerProfile = null;
      }
      return res;
    },
    update: async ({ where, data, include }: any) => {
      const u = this.users.find(x => x.id === where.id);
      if (u) {
        if (data.role) u.role = data.role;
        if (data.email !== undefined) u.email = data.email;
        u.updatedAt = new Date();
      }
      const res: any = { ...u };
      if (include?.workerProfile) {
        res.workerProfile = this.workerProfiles.find(w => w.userId === u.id) || null;
      }
      return res;
    }
  };

  otpVerification = {
    findFirst: async ({ where, orderBy }: any) => {
      const matches = this.otpVerifications.filter(o => {
        if (o.phone !== where.phone) return false;
        if (where.isUsed !== undefined && o.isUsed !== where.isUsed) return false;
        if (where.expiresAt?.gt && o.expiresAt <= where.expiresAt.gt) return false;
        return true;
      });
      return matches[matches.length - 1] || null;
    },
    count: async ({ where }: any) => {
      return this.otpVerifications.filter(o => o.phone === where.phone).length;
    },
    create: async ({ data }: any) => {
      const o = {
        id: generateTestUuid('otp'),
        phone: data.phone,
        otpHash: data.otpHash,
        attempts: 0,
        isUsed: false,
        expiresAt: data.expiresAt,
        createdAt: new Date()
      };
      this.otpVerifications.push(o);
      return o;
    },
    update: async ({ where, data }: any) => {
      const o = this.otpVerifications.find(x => x.id === where.id);
      if (o) {
        if (data.attempts?.increment) o.attempts += data.attempts.increment;
        if (data.isUsed !== undefined) o.isUsed = data.isUsed;
      }
      return o;
    },
    updateMany: async ({ where, data }: any) => {
      let count = 0;
      for (const o of this.otpVerifications) {
        if (where.id && o.id !== where.id) continue;
        if (where.isUsed !== undefined && o.isUsed !== where.isUsed) continue;
        if (data.isUsed !== undefined) o.isUsed = data.isUsed;
        count++;
      }
      return { count };
    }
  };

  refreshToken = {
    findMany: async ({ where }: any = {}) => {
      return this.refreshTokens.filter(r => {
        if (where?.userId && r.userId !== where.userId) return false;
        if (where?.isRevoked !== undefined && r.isRevoked !== where.isRevoked) return false;
        if (where?.expiresAt?.gt && r.expiresAt <= where.expiresAt.gt) return false;
        return true;
      });
    },
    create: async ({ data }: any) => {
      const r = { id: generateTestUuid('rt'), ...data, createdAt: new Date() };
      this.refreshTokens.push(r);
      return r;
    },
    updateMany: async ({ where, data }: any = {}) => {
      let count = 0;
      for (const r of this.refreshTokens) {
        if (where?.id?.in && !where.id.in.includes(r.id)) continue;
        Object.assign(r, data);
        count++;
      }
      return { count };
    }
  };

  workerProfile = {
    findUnique: async ({ where }: any) => {
      return this.workerProfiles.find(w => w.id === where.id || w.userId === where.userId) || null;
    },
    create: async ({ data }: any) => {
      const w = {
        id: generateTestUuid('wp'),
        userId: data.userId,
        fullName: data.fullName,
        avatarUrl: data.avatarUrl || null,
        dateOfBirth: data.dateOfBirth || null,
        gender: data.gender || null,
        address: data.address || null,
        city: data.city || null,
        pincode: data.pincode || null,
        selectedServices: data.selectedServices || [],
        verificationStatus: data.verificationStatus || VerificationStatus.PENDING,
        isOnline: data.isOnline || false,
        ratingAvg: 0,
        totalJobs: 0,
        createdAt: new Date(),
        updatedAt: new Date()
      };
      this.workerProfiles.push(w);
      return w;
    },
    update: async ({ where, data }: any) => {
      const w = this.workerProfiles.find(x => x.id === where.id || x.userId === where.userId);
      if (w) {
        if (data.fullName !== undefined) w.fullName = data.fullName;
        if (data.avatarUrl !== undefined) w.avatarUrl = data.avatarUrl;
        if (data.dateOfBirth !== undefined) w.dateOfBirth = data.dateOfBirth;
        if (data.gender !== undefined) w.gender = data.gender;
        if (data.address !== undefined) w.address = data.address;
        if (data.city !== undefined) w.city = data.city;
        if (data.pincode !== undefined) w.pincode = data.pincode;
        if (data.selectedServices !== undefined) w.selectedServices = data.selectedServices;
        if (data.isOnline !== undefined) w.isOnline = data.isOnline;
        w.updatedAt = new Date();
      }
      return w;
    }
  };

  customerProfile = {
    findUnique: async ({ where }: any) => this.customerProfiles.find(c => c.userId === where.userId) || null
  };

  booking = {
    findMany: async () => this.bookings
  };

  auditLog = {
    create: async ({ data }: any) => {
      const al = { id: generateTestUuid('audit'), ...data, createdAt: new Date() };
      this.auditLogs.push(al);
      return al;
    }
  };

  async $transaction(fn: any) {
    return await fn(this);
  }
}

describe('Phase 3 Worker Backend: Auth, Onboarding, Profile & Services Tests', () => {
  let app: FastifyInstance;
  let mockPrisma: Step8MockPrismaClient;
  const testWorkerPhone = '+919876543210';
  const testCustomerPhone = '+919123456789';
  const testOtp = '123456';

  beforeAll(async () => {
    mockPrisma = new Step8MockPrismaClient();
    app = buildApp(mockPrisma as any);
    await app.ready();
  });

  afterAll(async () => {
    if (app) {
      await app.close();
    }
  });

  it('1. Worker Auth: request-otp generates OTP verification record', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/auth/request-otp',
      body: { phone: testWorkerPhone }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.message).toContain('Worker OTP sent');

    // Ensure OTP was created in mock DB
    const otp = mockPrisma.otpVerifications.find(o => o.phone === testWorkerPhone);
    expect(otp).toBeDefined();
    // Manually set known OTP hash for testing verify
    otp.otpHash = hashValue(testOtp);
  });

  it('2. Worker Auth: verify-otp assigns WORKER role server-side and returns token', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/auth/verify-otp',
      body: { phone: testWorkerPhone, otp: testOtp }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.user.role).toBe('WORKER');
    expect(body.data.tokens.accessToken).toBeDefined();
    expect(body.data.isRegistered).toBe(false);

    // Verify User in DB has role WORKER
    const user = mockPrisma.users.find(u => u.phone === testWorkerPhone);
    expect(user).toBeDefined();
    expect(user.role).toBe(UserRole.WORKER);
  });

  it('3. Customer Auth Safety: Customer verify-otp still assigns CUSTOMER role and does not alter Customer behavior', async () => {
    // Seed OTP for customer
    mockPrisma.otpVerifications.push({
      id: generateTestUuid('c_otp'),
      phone: testCustomerPhone,
      otpHash: hashValue(testOtp),
      attempts: 0,
      isUsed: false,
      expiresAt: new Date(Date.now() + 600000),
      createdAt: new Date()
    });

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      body: { phone: testCustomerPhone, otp: testOtp }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.user.role).toBe('CUSTOMER');
  });

  it('4. Role Isolation: Customer token receives 403 Forbidden on Worker onboarding and profile APIs', async () => {
    // Customer logs in
    const custRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      body: { phone: testCustomerPhone, otp: testOtp }
    });
    // Reseed otp for second verify
    mockPrisma.otpVerifications.push({
      id: generateTestUuid('c_otp2'),
      phone: testCustomerPhone,
      otpHash: hashValue(testOtp),
      attempts: 0,
      isUsed: false,
      expiresAt: new Date(Date.now() + 600000),
      createdAt: new Date()
    });
    const custRes2 = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      body: { phone: testCustomerPhone, otp: testOtp }
    });
    const custToken = JSON.parse(custRes2.body).data.tokens.accessToken;

    const onbRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/onboarding',
      headers: { authorization: `Bearer ${custToken}` },
      body: { fullName: 'Hacker Customer' }
    });
    expect(onbRes.statusCode).toBe(403);

    const profRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/profile',
      headers: { authorization: `Bearer ${custToken}` }
    });
    expect(profRes.statusCode).toBe(403);
  });

  it('5. Worker Onboarding: Authenticated worker can complete registration with profile & selected services', async () => {
    // Re-verify worker to get token
    mockPrisma.otpVerifications.push({
      id: generateTestUuid('w_otp2'),
      phone: testWorkerPhone,
      otpHash: hashValue(testOtp),
      attempts: 0,
      isUsed: false,
      expiresAt: new Date(Date.now() + 600000),
      createdAt: new Date()
    });
    const wrkAuth = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/auth/verify-otp',
      body: { phone: testWorkerPhone, otp: testOtp }
    });
    const wrkToken = JSON.parse(wrkAuth.body).data.tokens.accessToken;

    const onbRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/onboarding',
      headers: { authorization: `Bearer ${wrkToken}` },
      body: {
        fullName: 'Ramesh Sharma',
        email: 'ramesh.sharma@fixkaro.test',
        dateOfBirth: '1990-05-15',
        gender: 'Male',
        address: 'House 42, Sector 18',
        city: 'Noida',
        pincode: '201301',
        selectedServices: ['plumbing', 'electrical']
      }
    });

    expect(onbRes.statusCode).toBe(201);
    const body = JSON.parse(onbRes.body);
    expect(body.success).toBe(true);
    expect(body.data.fullName).toBe('Ramesh Sharma');
    expect(body.data.city).toBe('Noida');
    expect(body.data.pincode).toBe('201301');
    expect(body.data.selectedServices).toEqual(['plumbing', 'electrical']);
    expect(body.data.verificationStatus).toBe('PENDING');
  });

  it('6. Worker Profile: GET /api/v1/worker/profile returns the persisted profile & selected services', async () => {
    mockPrisma.otpVerifications.push({
      id: generateTestUuid('w_otp3'),
      phone: testWorkerPhone,
      otpHash: hashValue(testOtp),
      attempts: 0,
      isUsed: false,
      expiresAt: new Date(Date.now() + 600000),
      createdAt: new Date()
    });
    const wrkAuth = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/auth/verify-otp',
      body: { phone: testWorkerPhone, otp: testOtp }
    });
    const wrkToken = JSON.parse(wrkAuth.body).data.tokens.accessToken;

    const profRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/profile',
      headers: { authorization: `Bearer ${wrkToken}` }
    });

    expect(profRes.statusCode).toBe(200);
    const body = JSON.parse(profRes.body);
    expect(body.success).toBe(true);
    expect(body.data.fullName).toBe('Ramesh Sharma');
    expect(body.data.selectedServices).toEqual(['plumbing', 'electrical']);
  });

  it('7. Worker Profile Update: PATCH /api/v1/worker/profile updates selected services and fields', async () => {
    mockPrisma.otpVerifications.push({
      id: generateTestUuid('w_otp4'),
      phone: testWorkerPhone,
      otpHash: hashValue(testOtp),
      attempts: 0,
      isUsed: false,
      expiresAt: new Date(Date.now() + 600000),
      createdAt: new Date()
    });
    const wrkAuth = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/auth/verify-otp',
      body: { phone: testWorkerPhone, otp: testOtp }
    });
    const wrkToken = JSON.parse(wrkAuth.body).data.tokens.accessToken;

    const patchRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/worker/profile',
      headers: { authorization: `Bearer ${wrkToken}` },
      body: {
        fullName: 'Ramesh Kumar Sharma',
        selectedServices: ['plumbing', 'electrical', 'carpentry']
      }
    });

    expect(patchRes.statusCode).toBe(200);
    const body = JSON.parse(patchRes.body);
    expect(body.success).toBe(true);
    expect(body.data.fullName).toBe('Ramesh Kumar Sharma');
    expect(body.data.selectedServices).toEqual(['plumbing', 'electrical', 'carpentry']);
  });

  it('8. Worker Availability: PATCH /api/v1/worker/availability updates online status', async () => {
    mockPrisma.otpVerifications.push({
      id: generateTestUuid('w_otp5'),
      phone: testWorkerPhone,
      otpHash: hashValue(testOtp),
      attempts: 0,
      isUsed: false,
      expiresAt: new Date(Date.now() + 600000),
      createdAt: new Date()
    });
    const wrkAuth = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/auth/verify-otp',
      body: { phone: testWorkerPhone, otp: testOtp }
    });
    const wrkToken = JSON.parse(wrkAuth.body).data.tokens.accessToken;

    // Until FixKaro approves the documents there are no jobs to be online for
    const tooSoon = await app.inject({
      method: 'PATCH',
      url: '/api/v1/worker/availability',
      headers: { authorization: `Bearer ${wrkToken}` },
      body: { isOnline: true }
    });
    expect(tooSoon.statusCode).toBe(403);
    expect(JSON.parse(tooSoon.body).error.code).toBe('KYC_PENDING');
    const workerUser = mockPrisma.users.find(u => u.phone === testWorkerPhone);
    mockPrisma.workerProfiles.find(w => w.userId === workerUser.id).verificationStatus = VerificationStatus.VERIFIED;

    const availRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/worker/availability',
      headers: { authorization: `Bearer ${wrkToken}` },
      body: { isOnline: true }
    });

    expect(availRes.statusCode).toBe(200);
    const body = JSON.parse(availRes.body);
    expect(body.success).toBe(true);
    expect(body.data.isOnline).toBe(true);
  });
});
