import crypto from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { STEP_UP_FLAG, issueProof } from '../src/services/step-up.service.js';
import { consumeDbRateLimit } from '../src/services/rate-limit.service.js';
import { eraseAccount } from '../src/services/account-erasure.service.js';
import { cleanupCreatedPhones, uniquePhone } from './helpers/unique-values.js';

/** Backend pilot 2: step-up is not spent by a refused request, cash routes honour Idempotency-Key, the limiter counts atomically. */
describe('backend pilot 2', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  let app: FastifyInstance;
  const userIds: string[] = [];
  const bookingIds: string[] = [];
  const customerIds: string[] = [];
  const profileIds: string[] = [];
  const limiterKeys: string[] = [];
  const jwt = (payload: Record<string, unknown>) => signJwt(payload as any, getEnv().JWT_SECRET, 3600);
  const ip = () => `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.${crypto.randomInt(1, 255)}`;
  const call = (method: 'GET' | 'POST', url: string, token: string, payload?: object, headers: Record<string, string> = {}) =>
    app.inject({ method, url, payload, headers: { 'x-forwarded-for': ip(), authorization: `Bearer ${token}`, ...headers } });
  const setFlag = (key: string, enabled: boolean) =>
    prisma.featureFlag.upsert({ where: { key }, update: { enabled }, create: { key, enabled, label: key, category: 'FEATURE' } });

  /** A professional with a phone-app session. */
  const makeWorker = async () => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role: 'WORKER' } });
    userIds.push(user.id);
    const profile = await prisma.workerProfile.create({ data: { userId: user.id, fullName: `Pilot2 Worker ${tag}`, verificationStatus: 'VERIFIED' } });
    profileIds.push(profile.id);
    const sid = crypto.randomUUID();
    await prisma.refreshToken.create({ data: { userId: user.id, tokenHash: crypto.randomBytes(16).toString('hex'), expiresAt: new Date(Date.now() + 86400_000), sessionId: sid, clientKind: 'app' } });
    return { userId: user.id, profileId: profile.id, sid, token: jwt({ userId: user.id, role: 'WORKER', sid, ck: 'app' }) };
  };

  /** A completed booking for 500 rupees, assigned to the worker, awaiting cash. */
  const makeCompletedBooking = async (workerProfileId: string) => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role: 'CUSTOMER' } });
    userIds.push(user.id);
    const customer = await prisma.customerProfile.create({ data: { userId: user.id, fullName: 'Pilot2 Customer', referralCode: `P2${tag}${userIds.length}`.slice(0, 20) } });
    customerIds.push(customer.id);
    const address = await prisma.address.create({ data: { customerId: customer.id, houseFlat: '1', streetArea: 'Pilot Road', city: 'Gwalior', pincode: '474001' } });
    const booking = await prisma.booking.create({
      data: {
        bookingReference: `P2-${tag}-${bookingIds.length}`, customerId: customer.id, addressId: address.id, workerId: workerProfileId, status: 'COMPLETED',
        scheduledStartTime: new Date(), scheduledEndTime: new Date(Date.now() + 3600000), subtotalPaise: 50000n, totalPaise: 50000n,
      },
    });
    bookingIds.push(booking.id);
    return booking.id;
  };

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
  }, 60000);

  beforeEach(async () => {
    await prisma.featureFlag.deleteMany({ where: { key: STEP_UP_FLAG } });
  });

  afterAll(async () => {
    const addresses = (await prisma.address.findMany({ where: { customerId: { in: customerIds } }, select: { id: true } })).map((a) => a.id);
    for (const table of ['cashCollection', 'financialLedger', 'payment', 'bookingItem', 'bookingTimeline'] as const) {
      await (prisma as any)[table]?.deleteMany?.({ where: { bookingId: { in: bookingIds } } }).catch(() => {});
    }
    await prisma.cashSettlement.deleteMany({ where: { workerId: { in: profileIds } } });
    await prisma.auditLog.deleteMany({ where: { OR: [{ entityId: { in: [...bookingIds, ...userIds] } }, { actorId: { in: userIds } }] } });
    await prisma.booking.deleteMany({ where: { id: { in: bookingIds } } });
    await prisma.idempotencyRecord.deleteMany({ where: { userId: { in: userIds } } });
    await prisma.workerPaymentMethod.deleteMany({ where: { workerId: { in: userIds } } });
    await prisma.stepUpProof.deleteMany({ where: { userId: { in: userIds } } });
    await prisma.refreshToken.deleteMany({ where: { userId: { in: userIds } } });
    await prisma.address.deleteMany({ where: { id: { in: addresses } } });
    await prisma.workerProfile.deleteMany({ where: { id: { in: profileIds } } });
    await prisma.customerProfile.deleteMany({ where: { id: { in: customerIds } } });
    await prisma.rateLimitRecord.deleteMany({ where: { key: { in: limiterKeys } } });
    await prisma.user.deleteMany({ where: { id: { in: userIds } } }).catch(() => {});
    await cleanupCreatedPhones(prisma);
    await app.close();
    await prisma.$disconnect();
  });

  describe('step-up proof is spent only by a request that was not refused as invalid', () => {
    const bank = '/api/v1/worker/payments/methods';
    const proofRow = (raw: string) => prisma.stepUpProof.findUniqueOrThrow({ where: { tokenHash: crypto.createHash('sha256').update(raw).digest('hex') } });

    it('a typo (400) keeps the proof; the corrected request uses it; it never works twice', async () => {
      const worker = await makeWorker();
      await setFlag(STEP_UP_FLAG, true);
      const proof = await issueProof(prisma, { userId: worker.userId, sessionId: worker.sid, purpose: 'BANK', method: 'OTP' });
      const h = { 'x-step-up-proof': proof };

      const typo = await call('POST', bank, worker.token, { type: 'UPI', details: 'no-at-sign' }, h);
      expect([typo.statusCode, typo.json().error?.code]).toEqual([400, 'INVALID_UPI']);
      expect((await proofRow(proof)).consumedAt).toBeNull();

      const fixed = await call('POST', bank, worker.token, { type: 'UPI', details: `ok${tag}@upi` }, h);
      expect(fixed.statusCode, fixed.body).toBeLessThan(300);
      expect((await proofRow(proof)).consumedAt).not.toBeNull();

      const again = await call('POST', bank, worker.token, { type: 'UPI', details: `two${tag}@upi` }, h);
      expect([again.statusCode, again.json().error?.code]).toEqual([403, 'STEP_UP_INVALID']);
      expect(await prisma.workerPaymentMethod.count({ where: { workerId: worker.userId } })).toBe(1);
    });

    it('two valid requests with one proof at once: exactly one goes through', async () => {
      const worker = await makeWorker();
      await setFlag(STEP_UP_FLAG, true);
      const proof = await issueProof(prisma, { userId: worker.userId, sessionId: worker.sid, purpose: 'BANK', method: 'OTP' });
      const results = await Promise.all([0, 1, 2].map((i) => call('POST', bank, worker.token, { type: 'UPI', details: `par${i}${tag}@upi` }, { 'x-step-up-proof': proof })));
      expect(results.filter((r) => r.statusCode < 300)).toHaveLength(1);
      expect(results.filter((r) => r.statusCode === 403)).toHaveLength(2);
      expect(await prisma.workerPaymentMethod.count({ where: { workerId: worker.userId } })).toBe(1);
    });

    it('a proof for another purpose, another session or none is still refused and unspent', async () => {
      const worker = await makeWorker();
      await setFlag(STEP_UP_FLAG, true);
      const wrong = await issueProof(prisma, { userId: worker.userId, sessionId: worker.sid, purpose: 'PAYOUT', method: 'OTP' });
      const refused = await call('POST', bank, worker.token, { type: 'UPI', details: `x${tag}@upi` }, { 'x-step-up-proof': wrong });
      expect(refused.statusCode).toBe(403);
      expect((await proofRow(wrong)).consumedAt).toBeNull();
      expect((await call('POST', bank, worker.token, { type: 'UPI', details: `x${tag}@upi` })).json().error.code).toBe('STEP_UP_REQUIRED');
    });
  });

  describe('cash routes honour Idempotency-Key', () => {
    it('confirm: a repeat with the same key returns the first answer, once-only effects', async () => {
      const worker = await makeWorker();
      const bookingId = await makeCompletedBooking(worker.profileId);
      const key = `cash-${crypto.randomUUID()}`;
      const first = await call('POST', '/api/v1/cash-collections/confirm', worker.token, { bookingId }, { 'idempotency-key': key });
      expect(first.statusCode, first.body).toBe(200);
      const second = await call('POST', '/api/v1/cash-collections/confirm', worker.token, { bookingId }, { 'idempotency-key': key });
      expect(second.statusCode).toBe(200);
      expect(second.body).toBe(first.body);
      expect(second.headers['idempotent-replay']).toBe('true');
      expect(first.json().data.alreadyConfirmed).toBeUndefined();
      expect(await prisma.cashCollection.count({ where: { bookingId } })).toBe(1);
      expect(await prisma.auditLog.count({ where: { entityId: bookingId, action: 'WORKER_CONFIRMED_CASH_COLLECTION' } })).toBe(1);
    });

    it('confirm: five copies at once give one result and one record', async () => {
      const worker = await makeWorker();
      const bookingId = await makeCompletedBooking(worker.profileId);
      const key = `cash-${crypto.randomUUID()}`;
      const all = await Promise.all([1, 2, 3, 4, 5].map(() => call('POST', '/api/v1/cash-collections/confirm', worker.token, { bookingId }, { 'x-idempotency-key': key })));
      expect(all.map((r) => r.statusCode)).toEqual([200, 200, 200, 200, 200]);
      expect(new Set(all.map((r) => r.body)).size).toBe(1);
      expect(all[0].json().data.alreadyConfirmed).toBeUndefined();
      expect(await prisma.auditLog.count({ where: { entityId: bookingId, action: 'WORKER_CONFIRMED_CASH_COLLECTION' } })).toBe(1);
    });

    it('a key belongs to its caller and its body: another worker or another booking is not replayed', async () => {
      const a = await makeWorker();
      const b = await makeWorker();
      const bookA = await makeCompletedBooking(a.profileId);
      const bookB = await makeCompletedBooking(b.profileId);
      const key = `shared-${crypto.randomUUID()}`;
      const one = await call('POST', '/api/v1/cash-collections/confirm', a.token, { bookingId: bookA }, { 'idempotency-key': key });
      const two = await call('POST', '/api/v1/cash-collections/confirm', b.token, { bookingId: bookB }, { 'idempotency-key': key });
      expect([one.statusCode, two.statusCode]).toEqual([200, 200]);
      expect(two.json().data.bookingId).toBe(bookB);
      expect(await prisma.cashCollection.count({ where: { bookingId: { in: [bookA, bookB] }, status: 'CONFIRMED' } })).toBe(2);
    });

    it('a refused request does not hold its key: the same key works once the problem is fixed', async () => {
      const worker = await makeWorker();
      const bookingId = await makeCompletedBooking(worker.profileId);
      await prisma.booking.update({ where: { id: bookingId }, data: { status: 'ASSIGNED' } });
      const key = `retry-${crypto.randomUUID()}`;
      const early = await call('POST', '/api/v1/cash-collections/confirm', worker.token, { bookingId }, { 'idempotency-key': key });
      expect(early.statusCode).toBe(400);
      await prisma.booking.update({ where: { id: bookingId }, data: { status: 'COMPLETED' } });
      const later = await call('POST', '/api/v1/cash-collections/confirm', worker.token, { bookingId }, { 'idempotency-key': key });
      expect(later.statusCode, later.body).toBe(200);
    });

    it('admin settlement: the header key is enough, a repeat or a race settles once', async () => {
      const worker = await makeWorker();
      const bookingId = await makeCompletedBooking(worker.profileId);
      expect((await call('POST', '/api/v1/cash-collections/confirm', worker.token, { bookingId })).statusCode).toBe(200);
      const admin = await prisma.user.create({ data: { phone: uniquePhone(), role: 'ADMIN', isActive: true } });
      userIds.push(admin.id);
      const adminToken = jwt({ userId: admin.id, role: 'ADMIN', name: 'Pilot2 Admin', isSuperAdmin: true });
      const key = `settle-${crypto.randomUUID()}`;
      const body = { workerId: worker.profileId, amountPaise: 20000, method: 'CASH_DEPOSIT', reason: 'pilot2 test' };
      const all = await Promise.all([1, 2, 3, 4].map(() => call('POST', '/api/v1/admin/cash-collection/settle', adminToken, body, { 'idempotency-key': key })));
      expect(all.map((r) => r.statusCode), all.map((r) => r.body).join(' | ')).toEqual(expect.not.arrayContaining([500, 400]));
      const ids = new Set(all.filter((r) => r.statusCode < 300).map((r) => r.json().data.id));
      expect(ids.size).toBe(1);
      expect(await prisma.cashSettlement.count({ where: { workerId: worker.profileId } })).toBe(1);
      const repeat = await call('POST', '/api/v1/admin/cash-collection/settle', adminToken, body, { 'idempotency-key': key });
      expect(repeat.statusCode).toBeLessThan(300);
      expect(await prisma.cashSettlement.count({ where: { workerId: worker.profileId } })).toBe(1);
    });
  });

  describe('the rate limiter counts atomically', () => {
    it('40 parallel requests against a limit of 5 let exactly 5 through', async () => {
      const key = `pilot2:limit:${tag}:${crypto.randomUUID()}`;
      limiterKeys.push(key);
      const results = await Promise.all(Array.from({ length: 40 }, () => consumeDbRateLimit(prisma, key, 5, 60_000)));
      expect(results.filter((r) => r.allowed)).toHaveLength(5);
      expect(results.filter((r) => !r.allowed).every((r) => r.retryAfter >= 1)).toBe(true);
    });

    it('a window that has ended starts again from one', async () => {
      const key = `pilot2:window:${tag}:${crypto.randomUUID()}`;
      limiterKeys.push(key);
      expect((await consumeDbRateLimit(prisma, key, 1, 60_000)).allowed).toBe(true);
      expect((await consumeDbRateLimit(prisma, key, 1, 60_000)).allowed).toBe(false);
      await prisma.rateLimitRecord.update({ where: { key }, data: { expireAt: new Date(Date.now() - 1000) } });
      expect((await consumeDbRateLimit(prisma, key, 1, 60_000)).allowed).toBe(true);
    });
  });

  describe('account erasure: leftovers found in the audit', () => {
    it('worker adjustments lose the name, and the sign-up consent loses its IP', async () => {
      const worker = await makeWorker();
      const user = await prisma.user.findUniqueOrThrow({ where: { id: worker.userId } });
      const adj = await prisma.workerAdjustment.create({
        data: { workerId: worker.userId, workerName: `Pilot2 Worker ${tag}`, type: 'BONUS', amountPaise: 1000n, reasonCode: 'TEST', reason: 'test', status: 'APPROVED', idempotencyKey: `adj-${tag}-${crypto.randomUUID()}` } as any,
      });
      await prisma.auditLog.create({ data: { action: 'WORKER_BONUS_CREATED', entityType: 'WorkerAdjustment', entityId: adj.id, newState: { workerName: `Pilot2 Worker ${tag}` } } });
      const consentRow = await prisma.auditLog.create({ data: { action: 'TERMS_CONSENT', entityType: 'User', newState: { phone: user.phone, consentTimestamp: new Date().toISOString(), ipAddress: '203.0.113.9' } } });
      const result = await eraseAccount(prisma, worker.userId);
      expect(result.ok).toBe(true);
      expect((await prisma.workerAdjustment.findUniqueOrThrow({ where: { id: adj.id } })).workerName).toBe('Deleted Professional');
      const audit = await prisma.auditLog.findFirstOrThrow({ where: { entityId: adj.id } });
      expect(JSON.stringify(audit.newState ?? null)).not.toContain('Pilot2 Worker');
      const consent = await prisma.auditLog.findUniqueOrThrow({ where: { id: consentRow.id } });
      expect(JSON.stringify(consent.newState ?? null)).not.toContain('203.0.113.9');
      expect(JSON.stringify(consent.newState ?? null)).not.toContain(user.phone);
      await prisma.workerAdjustment.deleteMany({ where: { id: adj.id } });
      await prisma.auditLog.deleteMany({ where: { id: { in: [consentRow.id] } } });
      await prisma.auditLog.deleteMany({ where: { entityId: adj.id } });
    });
  });
});
