import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';
import { DevSmsProvider, getTestOtp } from '../src/services/sms.service.js';
import { requireAuth, requireRole } from '../src/middleware/auth.middleware.js';
import { UserRole } from '@prisma/client';

// In-Memory Mock Prisma Client for Unit & Integration Tests without a live PostgreSQL database
class MockPrismaClient {
  users: any[] = [];
  otpVerifications: any[] = [];
  refreshTokens: any[] = [];
  serviceCategories: any[] = [];
  services: any[] = [];
  serviceAreas: any[] = [];

  user = {
    findUnique: async ({ where }: any) => {
      if (where.phone) return this.users.find(u => u.phone === where.phone) || null;
      if (where.id) return this.users.find(u => u.id === where.id) || null;
      return null;
    },
    create: async ({ data }: any) => {
      const newUser = {
        id: `user-${Date.now()}-${Math.random().toString(36).substring(2, 7)}`,
        phone: data.phone,
        email: data.email || null,
        role: data.role || 'CUSTOMER',
        isActive: data.isActive !== undefined ? data.isActive : true,
        createdAt: new Date(),
        updatedAt: new Date()
      };
      this.users.push(newUser);
      return newUser;
    }
  };

  otpVerification = {
    count: async ({ where }: any) => {
      return this.otpVerifications.filter(o => o.phone === where.phone && o.createdAt >= where.createdAt.gte).length;
    },
    create: async ({ data }: any) => {
      const newOtp = {
        id: `otp-${Date.now()}-${Math.random().toString(36).substring(2, 7)}`,
        phone: data.phone,
        otpHash: data.otpHash,
        attempts: 0,
        isUsed: false,
        expiresAt: data.expiresAt,
        createdAt: new Date()
      };
      this.otpVerifications.push(newOtp);
      return newOtp;
    },
    findFirst: async ({ where }: any) => {
      return this.otpVerifications
        .filter(o => {
          if (where.phone && o.phone !== where.phone) return false;
          if (where.isUsed !== undefined && o.isUsed !== where.isUsed) return false;
          if (where.expiresAt?.gt && o.expiresAt <= where.expiresAt.gt) return false;
          return true;
        })
        .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())[0] || null;
    },
    update: async ({ where, data }: any) => {
      const record = this.otpVerifications.find(o => o.id === where.id);
      if (record) {
        if (data.isUsed !== undefined) record.isUsed = data.isUsed;
        if (data.attempts?.increment) record.attempts += data.attempts.increment;
      }
      return record;
    },
    updateMany: async ({ where, data }: any) => {
      let count = 0;
      for (const o of this.otpVerifications) {
        if (where.phone && o.phone !== where.phone) continue;
        if (where.isUsed !== undefined && o.isUsed !== where.isUsed) continue;
        if (data.isUsed !== undefined) o.isUsed = data.isUsed;
        count++;
      }
      return { count };
    }
  };

  refreshToken = {
    create: async ({ data }: any) => {
      const newToken = {
        id: `token-${Date.now()}-${Math.random().toString(36).substring(2, 7)}`,
        userId: data.userId,
        tokenHash: data.tokenHash,
        isRevoked: false,
        expiresAt: data.expiresAt,
        createdAt: new Date()
      };
      this.refreshTokens.push(newToken);
      return newToken;
    },
    findFirst: async ({ where }: any) => {
      const found = this.refreshTokens.find(t => {
        if (where.tokenHash && t.tokenHash !== where.tokenHash) return false;
        if (where.isRevoked !== undefined && t.isRevoked !== where.isRevoked) return false;
        if (where.expiresAt?.gt && t.expiresAt <= where.expiresAt.gt) return false;
        return true;
      });
      if (found) {
        const user = this.users.find(u => u.id === found.userId);
        return { ...found, user };
      }
      return null;
    },
    update: async ({ where, data }: any) => {
      const record = this.refreshTokens.find(t => t.id === where.id);
      if (record && data.isRevoked !== undefined) {
        record.isRevoked = data.isRevoked;
      }
      return record;
    },
    updateMany: async ({ where, data }: any) => {
      let count = 0;
      this.refreshTokens.forEach(t => {
        if (t.tokenHash === where.tokenHash) {
          if (data.isRevoked !== undefined) t.isRevoked = data.isRevoked;
          count++;
        }
      });
      return { count };
    }
  };

  serviceCategory = {
    findMany: async ({ where }: any = {}) => {
      return this.serviceCategories.filter(c => {
        if (where?.isActive !== undefined && c.isActive !== where.isActive) return false;
        return true;
      });
    }
  };

  service = {
    findMany: async ({ where }: any = {}) => {
      return this.services
        .filter(s => {
          if (where?.isActive !== undefined && s.isActive !== where.isActive) return false;
          if (where?.categoryId && s.categoryId !== where.categoryId) return false;
          return true;
        })
        .map(s => {
          const category = this.serviceCategories.find(c => c.id === s.categoryId);
          return { ...s, category };
        });
    },
    findUnique: async ({ where }: any) => {
      const service = this.services.find(s => s.id === where.id);
      if (service) {
        const category = this.serviceCategories.find(c => c.id === service.categoryId);
        return { ...service, category };
      }
      return null;
    }
  };

  serviceArea = {
    findUnique: async ({ where }: any) => {
      return this.serviceAreas.find(a => a.pincode === where.pincode) || null;
    }
  };

  $queryRaw = async () => [{ '?column?': 1 }];
}

describe('FixKaro Step 2 Suite: Auth & Service Catalog APIs', () => {
  let app: FastifyInstance;
  let mockPrisma: MockPrismaClient;

  beforeAll(async () => {
    mockPrisma = new MockPrismaClient();

    // Populate catalog test seed data
    const catAc = { id: 'a0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11', name: 'AC Service & Repair', slug: 'ac-service-repair', description: 'AC Repair', iconUrl: 'ac.png', isActive: true };
    const catInactive = { id: 'b0eebc99-9c0b-4ef8-bb6d-6bb9bd380a12', name: 'Inactive Category', slug: 'inactive', description: 'Inactive', iconUrl: 'x.png', isActive: false };
    mockPrisma.serviceCategories.push(catAc, catInactive);

    const s1 = {
      id: '550e8400-e29b-41d4-a716-446655440000',
      categoryId: catAc.id,
      title: 'AC Foam Jet Service',
      description: 'Deep AC Foam Cleaning',
      basePricePaise: BigInt(59900), // â‚¹599.00
      taxRateBasisPoints: 1800,
      durationMinutes: 60,
      isActive: true
    };
    const sInactive = {
      id: '550e8400-e29b-41d4-a716-446655440001',
      categoryId: catAc.id,
      title: 'Discontinued Service',
      description: 'Discontinued',
      basePricePaise: BigInt(10000),
      taxRateBasisPoints: 1800,
      durationMinutes: 30,
      isActive: false
    };
    mockPrisma.services.push(s1, sInactive);

    mockPrisma.serviceAreas.push({
      id: 'sa-101',
      cityName: 'Delhi',
      pincode: '110001',
      isServiceable: true
    });

    app = buildApp(mockPrisma as any);

    // Register a test protected route to test requireAuth and requireRole middleware
    app.get('/api/v1/test/protected-customer', { preHandler: [requireAuth] }, async (req, reply) => {
      return reply.send({ success: true, user: req.user });
    });

    app.get('/api/v1/test/protected-worker', { preHandler: [requireAuth, requireRole(UserRole.WORKER)] }, async (req, reply) => {
      return reply.send({ success: true, user: req.user });
    });

    await app.ready();
  });

  afterAll(async () => {
    if (app) await app.close();
  });

  beforeEach(() => {
    DevSmsProvider.clearTestStore();
  });

  // ==========================================
  // AUTHENTICATION TESTS (1-12)
  // ==========================================

  it('1. Invalid phone rejected', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp',
      payload: { phone: '12345' } // Invalid phone
    });

    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('INVALID_INPUT');
  });

  it('2. Request OTP validation (Does NOT expose OTP in response)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp',
      payload: { phone: '9876543210' }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.message).toBeDefined();
    expect(body.data.expiresInSeconds).toBe(300);
    expect(body.data.otp).toBeUndefined(); // Crucial: OTP must NEVER be exposed
  });

  it('3. OTP expiry check', async () => {
    const phone = '+919876543211';
    // Insert an expired OTP record directly
    mockPrisma.otpVerifications.push({
      id: 'otp-expired-1',
      phone,
      otpHash: 'somehash',
      attempts: 0,
      isUsed: false,
      expiresAt: new Date(Date.now() - 10000), // Expired 10s ago
      createdAt: new Date(Date.now() - 300000)
    });

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone: '9876543211', otp: '123456' }
    });

    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('OTP_EXPIRED_OR_INVALID');
  });

  it('4. Invalid OTP rejected', async () => {
    const phone = '+919876543212';
    await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp',
      payload: { phone }
    });

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone, otp: '000000' } // Wrong OTP
    });

    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('INVALID_OTP');
  });

  it('5. Successful OTP verification', async () => {
    const phone = '+919876543213';
    await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp',
      payload: { phone }
    });

    const testOtp = getTestOtp(phone)!;
    expect(testOtp).toBeDefined();

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone, otp: testOtp }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.user.phone).toBe(phone);
    expect(body.data.user.role).toBe('CUSTOMER');
    expect(body.data.tokens.accessToken).toBeDefined();
    expect(body.data.tokens.refreshToken).toBeDefined();
  });

  it('6. OTP cannot be reused', async () => {
    const phone = '+919876543214';
    await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp',
      payload: { phone }
    });

    const testOtp = getTestOtp(phone)!;

    // First verify succeeds
    const res1 = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone, otp: testOtp }
    });
    expect(res1.statusCode).toBe(200);

    // Second verify with same OTP must fail
    const res2 = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone, otp: testOtp }
    });
    expect(res2.statusCode).toBe(400);
    const body2 = JSON.parse(res2.body);
    expect(body2.error.code).toBe('OTP_EXPIRED_OR_INVALID');
  });

  it('7. Access JWT authentication', async () => {
    const phone = '+919876543215';
    await app.inject({ method: 'POST', url: '/api/v1/auth/request-otp', payload: { phone } });
    const testOtp = getTestOtp(phone)!;
    const verifyRes = await app.inject({ method: 'POST', url: '/api/v1/auth/verify-otp', payload: { phone, otp: testOtp } });
    const { accessToken } = JSON.parse(verifyRes.body).data.tokens;

    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/test/protected-customer',
      headers: { authorization: `Bearer ${accessToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.user.role).toBe('CUSTOMER');
  });

  it('8. Invalid JWT rejected', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/test/protected-customer',
      headers: { authorization: 'Bearer invalid.jwt.token' }
    });

    expect(res.statusCode).toBe(401);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('INVALID_TOKEN');
  });

  it('9. Refresh token flow', async () => {
    const phone = '+919876543216';
    await app.inject({ method: 'POST', url: '/api/v1/auth/request-otp', payload: { phone } });
    const testOtp = getTestOtp(phone)!;
    const verifyRes = await app.inject({ method: 'POST', url: '/api/v1/auth/verify-otp', payload: { phone, otp: testOtp } });
    const { refreshToken } = JSON.parse(verifyRes.body).data.tokens;

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/refresh',
      payload: { refreshToken }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.accessToken).toBeDefined();
    expect(body.data.refreshToken).toBeDefined();
  });

  it('10. Logout / revocation', async () => {
    const phone = '+919876543217';
    await app.inject({ method: 'POST', url: '/api/v1/auth/request-otp', payload: { phone } });
    const testOtp = getTestOtp(phone)!;
    const verifyRes = await app.inject({ method: 'POST', url: '/api/v1/auth/verify-otp', payload: { phone, otp: testOtp } });
    const { refreshToken } = JSON.parse(verifyRes.body).data.tokens;

    // Call logout
    const logoutRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/logout',
      payload: { refreshToken }
    });
    expect(logoutRes.statusCode).toBe(200);

    // Attempt refresh after logout should fail
    const refreshRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/refresh',
      payload: { refreshToken }
    });
    expect(refreshRes.statusCode).toBe(401);
    const body = JSON.parse(refreshRes.body);
    expect(body.error.code).toBe('INVALID_REFRESH_TOKEN');
  });

  it('11. Protected endpoint without auth rejected', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/test/protected-customer'
    });

    expect(res.statusCode).toBe(401);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('UNAUTHORIZED');
  });

  it('12. Role authorization check', async () => {
    const phone = '+919876543218';
    await app.inject({ method: 'POST', url: '/api/v1/auth/request-otp', payload: { phone } });
    const testOtp = getTestOtp(phone)!;
    const verifyRes = await app.inject({ method: 'POST', url: '/api/v1/auth/verify-otp', payload: { phone, otp: testOtp } });
    const { accessToken } = JSON.parse(verifyRes.body).data.tokens;

    // CUSTOMER role calling WORKER-only route must return 403 Forbidden
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/test/protected-worker',
      headers: { authorization: `Bearer ${accessToken}` }
    });

    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('FORBIDDEN');
  });

  // ==========================================
  // SERVICE CATALOG TESTS (13-21)
  // ==========================================

  it('13. Categories endpoint', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/categories'
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(Array.isArray(body.data)).toBe(true);
    expect(body.data.length).toBeGreaterThan(0);
  });

  it('14. Active-category filtering (Inactive excluded)', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/categories'
    });

    const body = JSON.parse(res.body);
    const slugs = body.data.map((c: any) => c.slug);
    expect(slugs).toContain('ac-service-repair');
    expect(slugs).not.toContain('inactive');
  });

  it('15. Services endpoint (Price in paise and rupees)', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/services'
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    const service = body.data[0];
    expect(service.basePricePaise).toBe(59900);
    expect(service.basePriceRupees).toBe(599.00);
    expect(service.taxRatePercent).toBe(18.00);
  });

  it('16. Category filtering on services', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/services?categoryId=a0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11'
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.data.length).toBe(1);
    expect(body.data[0].categoryId).toBe('a0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11');
  });

  it('17. Service detail endpoint', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/services/550e8400-e29b-41d4-a716-446655440000'
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.title).toBe('AC Foam Jet Service');
  });

  it('18. Invalid service ID returns 404', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/services/00000000-0000-0000-0000-000000000000'
    });

    expect(res.statusCode).toBe(404);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('NOT_FOUND');
  });

  it('19. Valid PIN serviceability check', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/service-areas/110001'
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.pincode).toBe('110001');
    expect(body.data.cityName).toBe('Delhi');
    expect(body.data.isServiceable).toBe(true);
  });

  it('20. Invalid PIN format rejected', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/service-areas/123'
    });

    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('INVALID_INPUT');
  });

  it('21. Non-serviceable PIN response', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/service-areas/999999'
    });

    expect(res.statusCode).toBe(404);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('NOT_FOUND');
  });
});
