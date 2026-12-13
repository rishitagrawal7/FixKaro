import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { Prisma, PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { hashValue, signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase, requireDatabaseUrl } from '../src/utils/test-db-guard.js';

/**
 * The load-test branch's three fixes, proven on the real database with real Prisma errors
 * rather than mocked ones.
 */
const dbUrl = requireDatabaseUrl();
assertAllowedTestDatabase(dbUrl);
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const withParams = (url: string, params: string) => `${url}${url.includes('?') ? '&' : '?'}${params}`;

describe('Load-test fixes on the real database', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: dbUrl } } });
  const tag = String(Date.now()).slice(-7);
  let app: FastifyInstance;
  const users: string[] = []; const bookings: string[] = [];
  let customerId = ''; let addressId = ''; let customerToken = ''; let customerUserId = '';
  const prevMult = process.env.TEST_RATE_LIMIT_MULTIPLIER;

  beforeAll(async () => {
    // Many requests from one address in a few milliseconds: only possible in a test, on a test DB
    process.env.TEST_RATE_LIMIT_MULTIPLIER = '100';
    app = buildApp(prisma);
    // Routes that make the database fail for real, so the error handler sees Prisma's own errors
    app.get('/__db-failure/:kind', async (request) => {
      const { kind } = request.params as { kind: string };
      if (kind === 'unreachable') {
        const url = new URL(dbUrl);
        url.hostname = '127.0.0.1';
        url.port = '1';
        const down = new PrismaClient({ datasources: { db: { url: url.toString() } } });
        try { await down.$queryRaw`SELECT 1`; } finally { await down.$disconnect(); }
      }
      if (kind === 'pool-timeout') {
        const tiny = new PrismaClient({ datasources: { db: { url: withParams(dbUrl, 'connection_limit=1&pool_timeout=1') } } });
        const hold = tiny.$transaction(async (tx) => { await tx.$queryRaw`SELECT pg_sleep(3)`; }, { timeout: 10000 });
        try {
          await sleep(300);
          await tiny.$queryRaw`SELECT 1`;
        } finally { await hold.catch(() => {}); await tiny.$disconnect(); }
      }
      if (kind === 'transaction-closed') {
        await prisma.$transaction(async (tx) => { await sleep(400); await tx.$queryRaw`SELECT 1`; }, { timeout: 100 });
      }
      if (kind === 'connection-dropped') {
        const one = new PrismaClient({ datasources: { db: { url: withParams(dbUrl, 'connection_limit=1') } } });
        try {
          const [{ pid }] = await one.$queryRaw<{ pid: number }[]>`SELECT pg_backend_pid() AS pid`;
          const slow = one.$queryRaw`SELECT pg_sleep(3)`;
          await sleep(300);
          await prisma.$queryRaw`SELECT pg_terminate_backend(${pid}::int)`;
          await slow;
        } finally { await one.$disconnect(); }
      }
      return { ok: true };
    });
    await app.ready();

    const u = await prisma.user.create({ data: { phone: `+9167${tag}01`, role: 'CUSTOMER' } });
    users.push(u.id);
    customerUserId = u.id;
    customerToken = signJwt({ userId: u.id, role: 'CUSTOMER' }, getEnv().JWT_SECRET, 3600);
    customerId = (await prisma.customerProfile.create({ data: { userId: u.id, fullName: 'Load Customer', referralCode: `LT${tag}` } })).id;
    addressId = (await prisma.address.create({ data: { customerId, label: 'HOME', houseFlat: '1', streetArea: 'Lashkar', city: 'Gwalior', state: 'MP', pincode: '474001' } })).id;
  }, 60000);

  afterAll(async () => {
    if (prevMult === undefined) delete process.env.TEST_RATE_LIMIT_MULTIPLIER; else process.env.TEST_RATE_LIMIT_MULTIPLIER = prevMult;
    const where = { bookingId: { in: bookings } };
    await prisma.paymentRefund.deleteMany({ where });
    await prisma.financialLedger.deleteMany({ where });
    await prisma.payment.deleteMany({ where });
    await prisma.auditLog.deleteMany({ where: { entityId: { in: bookings } } });
    await prisma.booking.deleteMany({ where: { id: { in: bookings } } });
    await prisma.address.deleteMany({ where: { customerId } });
    await prisma.customerProfile.deleteMany({ where: { id: customerId } });
    await prisma.refreshToken.deleteMany({ where: { userId: { in: users } } });
    await prisma.auditLog.deleteMany({ where: { actorId: { in: users } } });
    await prisma.user.deleteMany({ where: { id: { in: users } } });
    await app.close();
    await prisma.$disconnect();
  }, 60000);

  it('six cancels of one paid booking at once: one succeeds, and the customer is refunded once', async () => {
    const at = new Date(Date.now() + 86400000);
    const b = await prisma.booking.create({
      data: { bookingReference: `LTC-${tag}`, customerId, addressId, scheduledStartTime: at, scheduledEndTime: at, subtotalPaise: 59900n, totalPaise: 59900n, status: 'CONFIRMED' }
    });
    bookings.push(b.id);
    const p = await prisma.payment.create({
      data: { bookingId: b.id, amountPaise: 59900n, status: 'CAPTURED', gateway: 'RAZORPAY', gatewayOrderId: `order_lt_${tag}`, gatewayPaymentId: `pay_lt_${tag}` }
    });
    const results = await Promise.all(Array.from({ length: 6 }, (_, i) => app.inject({
      method: 'POST', url: `/api/v1/bookings/${b.id}/cancel`, headers: { authorization: `Bearer ${customerToken}` }, payload: { reason: `Attempt ${i}` }
    })));
    const codes = results.map((r) => r.statusCode).sort();
    expect(codes.filter((c) => c === 200)).toHaveLength(1);
    expect(codes.every((c) => c === 200 || (c >= 400 && c < 500))).toBe(true);
    const refunds = await prisma.paymentRefund.findMany({ where: { paymentId: p.id } });
    expect(refunds.map((r) => [r.status, r.amountPaise])).toEqual([['PROCESSED', 59900n]]);
    expect(await prisma.financialLedger.count({ where: { bookingId: b.id, entryType: 'DEBIT' } })).toBe(1);
    expect((await prisma.payment.findUniqueOrThrow({ where: { id: p.id } })).status).toBe('REFUNDED');
  });

  const refreshAll = async (count: number) => {
    await prisma.refreshToken.deleteMany({ where: { userId: customerUserId } });
    const raws = Array.from({ length: count }, () => crypto.randomBytes(32).toString('hex'));
    await prisma.refreshToken.createMany({
      data: raws.map((raw) => ({ userId: customerUserId, tokenHash: hashValue(raw), expiresAt: new Date(Date.now() + 86400000) }))
    });
    const results = await Promise.all(raws.map((refreshToken) => app.inject({ method: 'POST', url: '/api/v1/auth/refresh', payload: { refreshToken } })));
    const live = await prisma.refreshToken.count({ where: { userId: customerUserId, isRevoked: false, expiresAt: { gt: new Date() } } });
    return { codes: results.map((r) => r.statusCode), errors: results.filter((r) => r.statusCode >= 500).map((r) => r.body), live };
  };

  it('five devices refreshing at the same moment all stay signed in: no deadlock, no false reuse alarm', async () => {
    const { codes, errors, live } = await refreshAll(5);
    expect(errors).toEqual([]);
    expect(codes).toEqual([200, 200, 200, 200, 200]);
    expect(live).toBe(5);
  }, 60000);

  it('more refreshes than the session limit at once: no deadlock, and never more than five live', async () => {
    const { errors, live } = await refreshAll(12);
    expect(errors).toEqual([]);
    expect(live).toBeLessThanOrEqual(5);
  }, 60000);

  it('one refresh token used twice at once is still treated as stolen', async () => {
    await prisma.refreshToken.deleteMany({ where: { userId: customerUserId } });
    const raw = crypto.randomBytes(32).toString('hex');
    await prisma.refreshToken.create({ data: { userId: customerUserId, tokenHash: hashValue(raw), expiresAt: new Date(Date.now() + 86400000) } });
    const results = await Promise.all([0, 1].map(() => app.inject({ method: 'POST', url: '/api/v1/auth/refresh', payload: { refreshToken: raw } })));
    expect(results.map((r) => r.statusCode).sort()).toEqual([200, 401]);
    expect(await prisma.refreshToken.count({ where: { userId: customerUserId, isRevoked: false } })).toBe(0);
  }, 60000);

  for (const [kind, prismaCode] of [
    ['unreachable', 'P1001'], ['pool-timeout', 'P2024'], ['transaction-closed', 'P2028'], ['connection-dropped', '57P01']
  ] as const) {
    it(`a real ${prismaCode} (${kind}) answers 503 DATABASE_UNAVAILABLE, without details`, async () => {
      const res = await app.inject({ method: 'GET', url: `/__db-failure/${kind}` });
      expect(res.statusCode).toBe(503);
      expect(res.json().error.code).toBe('DATABASE_UNAVAILABLE');
      expect(res.body).not.toMatch(/postgres(ql)?:\/\/|127\.0\.0\.1|5432/);
      // and the server is fine afterwards
      expect((await prisma.$queryRaw<{ ok: number }[]>`SELECT 1 AS ok`)[0].ok).toBe(1);
    }, 30000);
  }
});
