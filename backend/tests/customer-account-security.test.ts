import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { hashValue } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { UserRole } from '@prisma/client';

function uuid(prefix: string): string {
  const h = crypto.createHash('md5').update(prefix).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class AccountSecurityMockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  otpVerifications: any[] = [];
  refreshTokens: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find((u) => u.phone === where.phone || u.id === where.id) || null,
    create: async ({ data }: any) => {
      const rec = { id: uuid('usr_' + Date.now()), ...data, createdAt: new Date() };
      this.users.push(rec);
      return rec;
    },
  };

  customerProfile = {
    create: async ({ data }: any) => {
      const rec = { id: uuid('cp_' + Date.now()), ...data };
      this.customerProfiles.push(rec);
      return rec;
    },
  };

  otpVerification = {
    findFirst: async ({ where }: any) => {
      return this.otpVerifications
        .filter((o) => {
          if (o.phone !== where.phone) return false;
          if (where.isUsed !== undefined && o.isUsed !== where.isUsed) return false;
          if (where.expiresAt?.gt && o.expiresAt <= where.expiresAt.gt) return false;
          return true;
        })
        .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())[0] || null;
    },
    count: async ({ where }: any) => {
      return this.otpVerifications.filter((o) => o.phone === where.phone && o.createdAt >= where.createdAt.gte).length;
    },
    create: async ({ data }: any) => {
      const rec = { id: uuid('otp_' + Date.now()), attempts: 0, isUsed: false, ...data, createdAt: new Date() };
      this.otpVerifications.push(rec);
      return rec;
    },
    update: async ({ where, data }: any) => {
      const idx = this.otpVerifications.findIndex((o) => o.id === where.id);
      if (idx >= 0) {
        if (data.attempts?.increment) {
          this.otpVerifications[idx].attempts += data.attempts.increment;
        } else if (typeof data.attempts === 'number') {
          this.otpVerifications[idx].attempts = data.attempts;
        }
        if (data.isUsed !== undefined) {
          this.otpVerifications[idx].isUsed = data.isUsed;
        }
        return this.otpVerifications[idx];
      }
      throw new Error('OTP not found');
    },
    updateMany: async ({ where, data }: any) => {
      let count = 0;
      for (const o of this.otpVerifications) {
        if ((!where.id || o.id === where.id) && (!where.phone || o.phone === where.phone) && (where.isUsed === undefined || o.isUsed === where.isUsed)) {
          Object.assign(o, data);
          count++;
        }
      }
      return { count };
    },
  };

  refreshToken = {
    findMany: async ({ where }: any = {}) => {
      return this.refreshTokens.filter((r) => {
        if (where?.userId && r.userId !== where.userId) return false;
        if (where?.isRevoked !== undefined && r.isRevoked !== where.isRevoked) return false;
        if (where?.expiresAt?.gt && r.expiresAt <= where.expiresAt.gt) return false;
        return true;
      });
    },
    findFirst: async ({ where, include }: any) => {
      const rec = this.refreshTokens.find((r) => {
        if (r.tokenHash !== where.tokenHash) return false;
        if (where.isRevoked !== undefined && r.isRevoked !== where.isRevoked) return false;
        if (where.expiresAt?.gt && r.expiresAt <= where.expiresAt.gt) return false;
        return true;
      });
      if (!rec) return null;
      const user = include?.user ? this.users.find((u) => u.id === rec.userId) : undefined;
      return { ...rec, user };
    },
    create: async ({ data }: any) => {
      const rec = { id: uuid('rt_' + Date.now()), isRevoked: false, ...data, createdAt: new Date() };
      this.refreshTokens.push(rec);
      return rec;
    },
    update: async ({ where, data }: any) => {
      const idx = this.refreshTokens.findIndex((r) => r.id === where.id);
      if (idx >= 0) {
        Object.assign(this.refreshTokens[idx], data);
        return this.refreshTokens[idx];
      }
      throw new Error('Token not found');
    },
    updateMany: async ({ where, data }: any) => {
      let count = 0;
      for (const r of this.refreshTokens) {
        if ((!where.userId || r.userId === where.userId) && (!where.tokenHash || r.tokenHash === where.tokenHash)) {
          Object.assign(r, data);
          count++;
        }
      }
      return { count };
    },
  };

  async $transaction(fn: any) {
    return fn(this);
  }
}

describe('FixKaro — Customer Account Takeover & Authentication Hardening', () => {
  let app: FastifyInstance;
  let mockPrisma: AccountSecurityMockPrisma;

  const testPhone = '+919988776655';
  const testPhoneB = '+919988776656';

  beforeAll(async () => {
    mockPrisma = new AccountSecurityMockPrisma();
    app = await buildApp(mockPrisma as any);
  });

  afterAll(async () => {
    await app.close();
  });

  it('generates OTP and invalidates previous unverified OTPs for the same phone', async () => {
    // First OTP
    await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp',
      payload: { phone: testPhone },
    });
    expect(mockPrisma.otpVerifications.length).toBe(1);
    expect(mockPrisma.otpVerifications[0].isUsed).toBe(false);

    // Second OTP (simulate cooldown passing)
    if (mockPrisma.otpVerifications[0]) {
      mockPrisma.otpVerifications[0].createdAt = new Date(Date.now() - 65000);
    }
    await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp',
      payload: { phone: testPhone },
    });
    expect(mockPrisma.otpVerifications.length).toBe(2);
    // First OTP is now invalidated (isUsed = true)
    expect(mockPrisma.otpVerifications[0].isUsed).toBe(true);
    expect(mockPrisma.otpVerifications[1].isUsed).toBe(false);
  });

  it('rejects verification when OTP is expired (400)', async () => {
    const expiredPhone = '+919111222333';
    mockPrisma.otpVerifications.push({
      id: uuid('otp_expired'),
      phone: expiredPhone,
      otpHash: hashValue('123456'),
      attempts: 0,
      isUsed: false,
      expiresAt: new Date(Date.now() - 60000), // 1 minute ago
      createdAt: new Date(Date.now() - 120000),
    });

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone: expiredPhone, otp: '123456' },
    });

    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('OTP_EXPIRED_OR_INVALID');
  });

  it('locks out and invalidates OTP after maximum invalid attempts (brute force protection)', async () => {
    const brutePhone = '+919444555666';
    const realOtp = '888999';
    mockPrisma.otpVerifications.push({
      id: uuid('otp_brute'),
      phone: brutePhone,
      otpHash: hashValue(realOtp),
      attempts: 4, // Max attempts in env is 5
      isUsed: false,
      expiresAt: new Date(Date.now() + 300000),
      createdAt: new Date(),
    });

    // 5th attempt with wrong OTP
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone: brutePhone, otp: '000000' },
    });

    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('MAX_ATTEMPTS_EXCEEDED');

    // Attempting again with the correct OTP now fails because OTP is locked out
    const resCorrect = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone: brutePhone, otp: realOtp },
    });
    expect(resCorrect.statusCode).toBe(400);
  });

  it('prevents concurrent OTP verification race conditions (atomic single-use guard)', async () => {
    const racePhone = '+919777888999';
    const correctOtp = '654321';
    const otpId = uuid('otp_race');
    mockPrisma.otpVerifications.push({
      id: otpId,
      phone: racePhone,
      otpHash: hashValue(correctOtp),
      attempts: 0,
      isUsed: false,
      expiresAt: new Date(Date.now() + 300000),
      createdAt: new Date(),
    });

    // Simulate two simultaneous verification requests
    const [res1, res2] = await Promise.all([
      app.inject({
        method: 'POST',
        url: '/api/v1/auth/verify-otp',
        payload: { phone: racePhone, otp: correctOtp },
      }),
      app.inject({
        method: 'POST',
        url: '/api/v1/auth/verify-otp',
        payload: { phone: racePhone, otp: correctOtp },
      }),
    ]);

    const statusCodes = [res1.statusCode, res2.statusCode];
    // Exactly one must succeed (200) and one must be rejected (400)
    expect(statusCodes).toContain(200);
    expect(statusCodes).toContain(400);

    const failRes = res1.statusCode === 400 ? res1 : res2;
    expect(failRes.json().error.code).toMatch(/OTP_ALREADY_USED|OTP_EXPIRED_OR_INVALID/);
  });

  it('detects revoked refresh token replay attack and invalidates all user sessions', async () => {
    const victimUserId = uuid('victim_user');
    mockPrisma.users.push({ id: victimUserId, phone: '+919000111222', role: UserRole.CUSTOMER });

    const stolenRefreshToken = 'stolen_refresh_token_123';
    const validRefreshToken = 'active_session_token_456';

    // Stolen token has been revoked
    mockPrisma.refreshTokens.push({
      id: uuid('rt_stolen'),
      userId: victimUserId,
      tokenHash: hashValue(stolenRefreshToken),
      isRevoked: true,
      expiresAt: new Date(Date.now() + 86400000),
    });

    // User also has another active session
    mockPrisma.refreshTokens.push({
      id: uuid('rt_active'),
      userId: victimUserId,
      tokenHash: hashValue(validRefreshToken),
      isRevoked: false,
      expiresAt: new Date(Date.now() + 86400000),
    });

    // Attacker replays stolen revoked token
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/refresh',
      payload: { refreshToken: stolenRefreshToken },
    });

    expect(res.statusCode).toBe(401);
    expect(res.json().error.code).toBe('INVALID_REFRESH_TOKEN');

    // Security breach response: active session is now ALSO revoked!
    const activeTokenInDb = mockPrisma.refreshTokens.find((r) => r.tokenHash === hashValue(validRefreshToken));
    expect(activeTokenInDb.isRevoked).toBe(true);
  });
});
