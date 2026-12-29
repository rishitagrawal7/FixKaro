import crypto from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { hashPassword, signJwt } from '../src/utils/crypto.js';
import { encryptTotpSecret, generateTotpSecret } from '../src/utils/totp.helper.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { istDate } from '../src/utils/ist.js';
import * as gatewayModule from '../src/services/razorpay.service.js';
import { isOutcomeUnknown, RefundOutcomeUnknownError } from '../src/services/refund-outcome.js';
import { getPlatformControls } from '../src/services/platform-control.service.js';
import { totpNow } from './helpers/totp-now.js';
import { cleanupCreatedPhones, uniquePhone } from './helpers/unique-values.js';

/** Backend security 1 (SR-01..SR-07): each fix proven on the real test database; each fails on the old code. */
describe('security 1', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const pincode = `1${tag.slice(-5)}`;
  let app: FastifyInstance;
  const userIds: string[] = [];
  const customerIds: string[] = [];
  const bookingIds: string[] = [];
  const approvalIds: string[] = [];
  let categoryId = '';
  let serviceId = '';
  let seq = 0;
  const secret = () => getEnv().JWT_SECRET;
  const ip = () => `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.${crypto.randomInt(1, 255)}`;
  const call = (method: 'GET' | 'POST' | 'PATCH' | 'DELETE', url: string, token: string, payload?: object, headers: Record<string, string> = {}) =>
    app.inject({ method, url, payload, headers: { 'x-forwarded-for': ip(), authorization: `Bearer ${token}`, ...headers } });

  const roleId = async (name: string) => (await prisma.role.upsert({ where: { name }, update: {}, create: { name, description: `${name} role` } })).id;

  /** An admin or staff sign-in: a real user, an AdminUser row and a role. Token has no session id (admin tokens never do). */
  const makeStaff = async (roleName: 'SUPER_ADMIN' | 'ADMIN' | 'OPS' | 'FINANCE', password?: string) => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role: roleName === 'OPS' || roleName === 'FINANCE' ? 'STAFF' : 'ADMIN', isActive: true } });
    userIds.push(user.id);
    const au = await prisma.adminUser.create({
      data: { userId: user.id, fullName: `Sec1 ${roleName}`, department: 'Sec1', ...(password ? { passwordHash: hashPassword(password), passwordResetRequired: false } : {}) },
    });
    await prisma.adminUserRole.create({ data: { adminUserId: au.id, roleId: await roleId(roleName) } });
    const token = signJwt({ userId: user.id, role: roleName === 'SUPER_ADMIN' ? 'SUPER_ADMIN' : roleName, ...(roleName === 'SUPER_ADMIN' ? { isSuperAdmin: true } : {}) } as any, secret(), 3600);
    return { user, token, adminUserId: au.id };
  };

  const makeCustomer = async () => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role: 'CUSTOMER', isActive: true } });
    userIds.push(user.id);
    const sid = crypto.randomUUID();
    await prisma.refreshToken.create({ data: { userId: user.id, tokenHash: crypto.randomBytes(16).toString('hex'), expiresAt: new Date(Date.now() + 86400_000), sessionId: sid } as any });
    const profile = await prisma.customerProfile.create({ data: { userId: user.id, fullName: 'Sec1 Customer', referralCode: `S1${tag}${userIds.length}`.slice(0, 20) } as any });
    customerIds.push(profile.id);
    const address = await prisma.address.create({ data: { customerId: profile.id, houseFlat: '9', streetArea: 'Sec Road', city: 'Gwalior', pincode } });
    return { user, customerId: profile.id, addressId: address.id, token: signJwt({ userId: user.id, role: 'CUSTOMER', sid, ck: 'app' } as any, secret(), 3600) };
  };

  const makeBooking = async (customer: { customerId: string; addressId: string }, totalPaise = 500000n) => {
    const booking = await prisma.booking.create({
      data: {
        bookingReference: `S1-${tag}-${seq++}`, customerId: customer.customerId, addressId: customer.addressId,
        scheduledStartTime: new Date(Date.now() + 86400_000), scheduledEndTime: new Date(Date.now() + 90000_000),
        subtotalPaise: totalPaise, totalPaise, status: 'CONFIRMED',
      },
    });
    bookingIds.push(booking.id);
    return booking.id;
  };
  const makePayment = (bookingId: string, amountPaise: bigint, opts: { status?: any; gatewayPaymentId?: string | null; gateway?: string } = {}) =>
    prisma.payment.create({
      data: {
        bookingId, amountPaise, status: opts.status ?? 'CAPTURED', gateway: (opts.gateway ?? 'RAZORPAY') as any, gatewayOrderId: `s1o_${tag}_${seq++}`,
        gatewayPaymentId: opts.gatewayPaymentId === undefined ? `s1p_${tag}_${seq++}` : opts.gatewayPaymentId,
      },
    });
  const bookBody = (addressId: string) => ({
    items: [{ serviceId, quantity: 1 }], addressId, paymentMethod: 'COD',
    scheduledStartTime: new Date(`${istDate(new Date(), 1)}T11:00:00+05:30`).toISOString(),
  });
  const makeApproval = async (requester: string, paymentId: string, amountPaise: number) => {
    const id = `APR-REF-S1-${tag}-${seq++}`;
    approvalIds.push(id);
    const payload = { id, entityType: 'PAYMENT_REFUND', entityId: paymentId, amountPaise, reason: 'test refund', requesterId: requester, status: 'PENDING_APPROVAL' };
    await prisma.platformRuleDefinition.create({
      data: { ruleId: id, ruleName: 'Sec1 refund', category: 'APPROVAL_REQUEST', conditionJson: JSON.stringify(payload), valueJson: 'test', priority: 1, isActive: true, approvalStatus: 'PENDING_APPROVAL', approvedBy: requester },
    });
    return id;
  };

  /** Turning the flag on needs every password-holding staff account enrolled; enrol them and give back what was there. */
  const enrolEveryoneElse = async (except: string[] = []) => {
    const staff = await prisma.adminUser.findMany({ where: { passwordHash: { not: null }, user: { isActive: true, role: { in: ['ADMIN', 'STAFF'] } } }, select: { userId: true } });
    const made: string[] = [];
    const reEnabled: string[] = [];
    for (const { userId } of staff) {
      if (except.includes(userId)) continue;
      const row = await prisma.adminTotp.findUnique({ where: { adminUserId: userId } });
      if (!row) { await prisma.adminTotp.create({ data: { adminUserId: userId, secret: encryptTotpSecret(generateTotpSecret(), secret()), isEnabled: true, verifiedAt: new Date() } }); made.push(userId); }
      else if (!row.isEnabled) { await prisma.adminTotp.update({ where: { adminUserId: userId }, data: { isEnabled: true } }); reEnabled.push(userId); }
    }
    return async () => {
      await prisma.adminTotp.deleteMany({ where: { adminUserId: { in: made } } });
      await prisma.adminTotp.updateMany({ where: { adminUserId: { in: reEnabled } }, data: { isEnabled: false } });
    };
  };

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    categoryId = (await prisma.serviceCategory.create({ data: { name: `S1 ${tag}`, slug: `s1-${tag}` } as any })).id;
    serviceId = (await prisma.service.create({ data: { categoryId, title: `S1 service ${tag}`, basePricePaise: 49900n, durationMinutes: 60 } as any })).id;
    await prisma.serviceArea.create({ data: { pincode, cityName: 'Gwalior', areaName: 'Sec area', isExpressSupported: true } });
  }, 60000);

  afterAll(async () => {
    await prisma.featureFlag.deleteMany({ where: { key: 'admin_totp_required' } }).catch(() => {});
    const created = (await prisma.booking.findMany({ where: { customerId: { in: customerIds } }, select: { id: true } })).map((b) => b.id);
    const all = [...new Set([...bookingIds, ...created])];
    await prisma.paymentRefund.deleteMany({ where: { bookingId: { in: all } } });
    for (const table of ['financialLedger', 'payment', 'bookingItem', 'bookingTimeline', 'bookingPriceAdjustment', 'moneyIdempotencyKey'] as const) {
      await (prisma as any)[table]?.deleteMany?.({ where: table === 'moneyIdempotencyKey' ? { entityId: { in: all } } : { bookingId: { in: all } } }).catch(() => {});
    }
    await prisma.auditLog.deleteMany({ where: { OR: [{ entityId: { in: [...all, ...userIds] } }, { actorId: { in: userIds } }] } });
    await prisma.auditLog.deleteMany({ where: { entityId: { in: approvalIds } } }).catch(() => {});
    await prisma.platformRuleDefinition.deleteMany({ where: { OR: [{ ruleId: { in: approvalIds } }, { valueJson: 'sec1 over limit' }] } });
    await prisma.booking.deleteMany({ where: { id: { in: all } } });
    await prisma.idempotencyRecord.deleteMany({ where: { userId: { in: userIds } } });
    await prisma.adminTotp.deleteMany({ where: { adminUserId: { in: userIds } } });
    await prisma.refreshToken.deleteMany({ where: { userId: { in: userIds } } });
    const addresses = (await prisma.address.findMany({ where: { customerId: { in: customerIds } }, select: { id: true } })).map((a) => a.id);
    await prisma.address.deleteMany({ where: { id: { in: addresses } } });
    await prisma.customerProfile.deleteMany({ where: { id: { in: customerIds } } });
    await prisma.adminUser.deleteMany({ where: { userId: { in: userIds } } });
    await prisma.serviceArea.deleteMany({ where: { pincode } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await prisma.user.deleteMany({ where: { id: { in: userIds } } }).catch(() => {});
    await cleanupCreatedPhones(prisma);
    await app.close();
    await prisma.$disconnect();
  });

  // ---- SR-01 ----
  it('SR-01: two customers using the same idempotency key each get their own booking; the same customer replays', async () => {
    const a = await makeCustomer();
    const b = await makeCustomer();
    const key = `shared-${crypto.randomUUID()}`;
    const first = await call('POST', '/api/v1/bookings', a.token, bookBody(a.addressId), { 'idempotency-key': key });
    expect(first.statusCode, first.body).toBeLessThan(300);
    const second = await call('POST', '/api/v1/bookings', b.token, bookBody(b.addressId), { 'idempotency-key': key });
    expect(second.statusCode, second.body).toBeLessThan(300);
    const idOf = (r: any) => r.json().data?.booking?.id ?? r.json().data?.id ?? r.json().data?.bookingId;
    expect(idOf(second)).not.toBe(idOf(first));
    // B's booking really belongs to B
    const owned = await prisma.booking.findUnique({ where: { id: idOf(second) }, select: { customerId: true } });
    expect(owned?.customerId).toBe(b.customerId);
    // The same customer replaying the same key still gets the same booking, and no second one is made
    const replay = await call('POST', '/api/v1/bookings', a.token, bookBody(a.addressId), { 'idempotency-key': key });
    expect(replay.statusCode).toBeLessThan(300);
    expect(idOf(replay)).toBe(idOf(first));
    expect(await prisma.booking.count({ where: { customerId: a.customerId } })).toBe(1);
  }, 60000);

  it('SR-01: a stored answer for one customer is never returned to another who reuses the key on a money route', async () => {
    const a = await makeCustomer();
    const b = await makeCustomer();
    const bookingA = await makeBooking(a, 50000n);
    const key = `cancel-${crypto.randomUUID()}`;
    const cancelA = await call('POST', `/api/v1/bookings/${bookingA}/cancel`, a.token, { reason: 'changed my mind' }, { 'idempotency-key': key });
    expect(cancelA.statusCode, cancelA.body).toBeLessThan(300);
    // B reuses A's key against A's booking: must be refused as B's own request, never A's saved success
    const cancelB = await call('POST', `/api/v1/bookings/${bookingA}/cancel`, b.token, { reason: 'x' }, { 'idempotency-key': key });
    expect(cancelB.statusCode, cancelB.body).toBeGreaterThanOrEqual(400);
    // A replaying their own key still gets the saved answer
    const replayA = await call('POST', `/api/v1/bookings/${bookingA}/cancel`, a.token, { reason: 'changed my mind' }, { 'idempotency-key': key });
    expect(replayA.statusCode).toBeLessThan(300);
  }, 60000);

  // ---- SR-06 ----
  it('SR-06: verify-worker no longer invents a police-cleared worker', async () => {
    const c = await makeCustomer();
    const res = await call('GET', `/api/v1/customer/verify-worker/${crypto.randomUUID()}`, c.token);
    expect(res.statusCode).toBe(501);
    expect(res.json().error.code).toBe('WORKER_VERIFICATION_UNAVAILABLE');
    expect(res.body).not.toContain('POLICE_CLEARED');
    expect(res.body).not.toContain('isIdentityVerified');
  });

  // ---- SR-02 / SR-03 / SR-07 ----
  it('SR-02: /payments/refund over the founder limit is not paid; it waits for approval', async () => {
    const c = await makeCustomer();
    const bookingId = await makeBooking(c, 500000n);
    const payment = await makePayment(bookingId, 500000n);
    const admin = await makeStaff('ADMIN');
    const res = await call('POST', '/api/v1/payments/refund', admin.token, { bookingId, amountPaise: 400000, reason: 'big refund' });
    expect(res.statusCode, res.body).toBe(202);
    expect(res.json().data.status).toBe('PENDING_APPROVAL');
    expect(await prisma.paymentRefund.count({ where: { paymentId: payment.id } })).toBe(0);
    const approval = await prisma.platformRuleDefinition.findFirst({ where: { ruleId: res.json().data.approvalId } });
    expect(approval?.approvalStatus).toBe('PENDING_APPROVAL');
    approvalIds.push(res.json().data.approvalId);
  }, 60000);

  it('SR-02: a refund under the limit still goes through, and a fractional amount is refused', async () => {
    const c = await makeCustomer();
    const bookingId = await makeBooking(c, 500000n);
    await makePayment(bookingId, 500000n);
    const admin = await makeStaff('ADMIN');
    const fractional = await call('POST', '/api/v1/payments/refund', admin.token, { bookingId, amountPaise: 1000.5 });
    expect(fractional.statusCode).toBe(400);
    const small = await call('POST', '/api/v1/payments/refund', admin.token, { bookingId, amountPaise: 100000, reason: 'small refund' });
    expect(small.statusCode, small.body).toBeLessThan(300);
  }, 60000);

  it('SR-07: an over-limit approval needs the founder; another admin cannot approve it (may reject)', async () => {
    const c = await makeCustomer();
    const bookingId = await makeBooking(c, 500000n);
    const payment = await makePayment(bookingId, 500000n);
    const maker = await makeStaff('ADMIN');
    const otherAdmin = await makeStaff('ADMIN');
    const approvalId = await makeApproval(maker.user.id, payment.id, 400000);
    const denied = await call('POST', `/api/v1/admin/approvals/requests/${approvalId}/process`, otherAdmin.token, { decision: 'APPROVED' });
    expect(denied.statusCode, denied.body).toBe(403);
    expect(denied.json().error.code).toBe('FOUNDER_APPROVAL_REQUIRED');
    expect(await prisma.paymentRefund.count({ where: { paymentId: payment.id } })).toBe(0);
    expect((await prisma.platformRuleDefinition.findFirst({ where: { ruleId: approvalId } }))?.approvalStatus).toBe('PENDING_APPROVAL');
    const rejected = await call('POST', `/api/v1/admin/approvals/requests/${approvalId}/process`, otherAdmin.token, { decision: 'REJECTED', rejectionReason: 'no' });
    expect(rejected.statusCode, rejected.body).toBeLessThan(300);
    expect((await prisma.platformRuleDefinition.findFirst({ where: { ruleId: approvalId } }))?.approvalStatus).toBe('REJECTED');
  }, 60000);

  it('SR-02/03: the founder approving really refunds through the gateway, and a second approval cannot pay it again', async () => {
    const c = await makeCustomer();
    const bookingId = await makeBooking(c, 500000n);
    const payment = await makePayment(bookingId, 500000n);
    const maker = await makeStaff('ADMIN');
    const founder = await makeStaff('SUPER_ADMIN');
    const approvalId = await makeApproval(maker.user.id, payment.id, 400000);
    const url = `/api/v1/admin/approvals/requests/${approvalId}/process`;
    // The same approval sent twice at the same moment pays exactly once
    const both = await Promise.all([call('POST', url, founder.token, { decision: 'APPROVED' }), call('POST', url, founder.token, { decision: 'APPROVED' })]);
    expect(both.map((r) => r.statusCode), both.map((r) => r.body).join(' | ')).not.toContain(500);
    const refunds = await prisma.paymentRefund.findMany({ where: { paymentId: payment.id } });
    expect(refunds.length).toBe(1);
    expect(refunds[0].status).toBe('PROCESSED');
    expect(refunds[0].amountPaise).toBe(400000n);
    expect(refunds[0].gatewayRefundId).toBeTruthy();
    expect(refunds[0].gatewayRefundId).not.toMatch(/^appr_rfnd_/);
    const later = await call('POST', url, founder.token, { decision: 'APPROVED' });
    expect(await prisma.paymentRefund.count({ where: { paymentId: payment.id } })).toBe(1);
    expect([200, 409]).toContain(later.statusCode);
    // A rejection after approval is refused: it was already decided
    const rejectAfter = await call('POST', url, founder.token, { decision: 'REJECTED', rejectionReason: 'late' });
    expect(rejectAfter.statusCode).toBe(409);
  }, 60000);

  it('SR-03: an approved refund that cannot be paid stays APPROVED_PENDING and is never written as PROCESSED', async () => {
    const c = await makeCustomer();
    const bookingId = await makeBooking(c, 500000n);
    const payment = await makePayment(bookingId, 500000n, { gatewayPaymentId: null });
    const maker = await makeStaff('ADMIN');
    const founder = await makeStaff('SUPER_ADMIN');
    const approvalId = await makeApproval(maker.user.id, payment.id, 400000);
    const res = await call('POST', `/api/v1/admin/approvals/requests/${approvalId}/process`, founder.token, { decision: 'APPROVED' });
    expect(res.statusCode, res.body).toBeLessThan(300);
    expect(res.json().data.status).toBe('APPROVED_PENDING');
    expect(res.json().data.executed).toBe(false);
    expect(await prisma.paymentRefund.count({ where: { paymentId: payment.id, status: 'PROCESSED' } })).toBe(0);
    expect(await prisma.financialLedger.count({ where: { bookingId, accountType: 'REFUND' } })).toBe(0);
    expect((await prisma.platformRuleDefinition.findFirst({ where: { ruleId: approvalId } }))?.approvalStatus).toBe('APPROVED_PENDING');
  }, 60000);

  // ---- SR-04 ----
  it('SR-04: operations staff cannot mark a booking paid; an admin can, and only a waiting payment', async () => {
    const c = await makeCustomer();
    const bookingId = await makeBooking(c, 100000n);
    const waiting = await makePayment(bookingId, 100000n, { status: 'CREATED', gatewayPaymentId: null, gateway: 'PAY_ON_DELIVERY' });
    const failedBooking = await makeBooking(c, 100000n);
    const failed = await makePayment(failedBooking, 100000n, { status: 'FAILED', gatewayPaymentId: null });
    const ops = await makeStaff('OPS');
    const admin = await makeStaff('ADMIN');
    const asOps = await call('POST', `/api/v1/admin/bookings-center/${bookingId}/mark-paid`, ops.token, { reason: 'cash handed over' });
    expect(asOps.statusCode, asOps.body).toBe(403);
    expect(asOps.json().error.code).toBe('MONEY_APPROVAL_REQUIRED');
    expect((await prisma.payment.findUnique({ where: { id: waiting.id } }))?.status).toBe('CREATED');
    const asAdmin = await call('POST', `/api/v1/admin/bookings-center/${bookingId}/mark-paid`, admin.token, { reason: 'verified bank credit' });
    expect(asAdmin.statusCode, asAdmin.body).toBe(200);
    expect((await prisma.payment.findUnique({ where: { id: waiting.id } }))?.status).toBe('CAPTURED');
    // A failed payment is never turned into a captured one
    const onFailed = await call('POST', `/api/v1/admin/bookings-center/${failedBooking}/mark-paid`, admin.token, { reason: 'verified bank credit' });
    expect(onFailed.statusCode).toBe(409);
    expect((await prisma.payment.findUnique({ where: { id: failed.id } }))?.status).toBe('FAILED');
  }, 60000);

  it('SR-04: operations staff cannot approve a price change; an admin can once, only for its own booking', async () => {
    const c = await makeCustomer();
    const bookingId = await makeBooking(c, 100000n);
    const otherBooking = await makeBooking(c, 100000n);
    const ops = await makeStaff('OPS');
    const admin = await makeStaff('ADMIN');
    const adj = await (prisma as any).bookingPriceAdjustment.create({
      data: { bookingId, originalTotalPaise: 100000n, adjustedTotalPaise: 10n, differencePaise: -99990n, reason: 'sneaky', status: 'PENDING', requestedById: ops.user.id, requestedByName: 'ops' },
    });
    const url = (b: string) => `/api/v1/admin/bookings-center/${b}/price-adjust/${adj.id}/approve`;
    const asOps = await call('POST', url(bookingId), ops.token, {});
    expect(asOps.statusCode, asOps.body).toBe(403);
    expect(Number((await prisma.booking.findUnique({ where: { id: bookingId } }))?.totalPaise)).toBe(100000);
    const wrongBooking = await call('POST', url(otherBooking), admin.token, {});
    expect(wrongBooking.statusCode).toBe(404);
    expect(Number((await prisma.booking.findUnique({ where: { id: otherBooking } }))?.totalPaise)).toBe(100000);
    const ok = await call('POST', url(bookingId), admin.token, {});
    expect(ok.statusCode, ok.body).toBe(200);
    expect(Number((await prisma.booking.findUnique({ where: { id: bookingId } }))?.totalPaise)).toBe(10);
    const again = await call('POST', url(bookingId), admin.token, {});
    expect(again.statusCode).toBe(409);
  }, 60000);

  // ---- SR-05 ----
  it('SR-05: required 2-step login is off by default, refuses to turn on before enrolment, and blocks un-enrolled admins once on', async () => {
    const password = `Pw-${crypto.randomBytes(6).toString('hex')}!aA1`;
    const flagUrl = '/api/v1/admin/feature-flags/admin_totp_required';
    const founder = await makeStaff('SUPER_ADMIN', password);
    const plain = await makeStaff('ADMIN', password);
    const login = (who: { user: { phone: string } }) =>
      app.inject({ method: 'POST', url: '/api/v1/admin/auth/login', payload: { identifier: who.user.phone, password }, headers: { 'x-forwarded-for': ip() } });

    // Off by default: nobody enrolled yet, login works exactly as before
    expect((await login(plain)).statusCode).toBe(200);

    // Refuses to turn on while the founder has not enrolled
    const early = await call('PATCH', flagUrl, founder.token, { enabled: true });
    expect(early.statusCode, early.body).toBe(409);
    expect(early.json().error.code).toBe('TOTP_NOT_ENROLLED');
    expect(await prisma.featureFlag.findUnique({ where: { key: 'admin_totp_required' } })).toBeNull();

    // The founder enrols, then it turns on
    await prisma.adminTotp.create({ data: { adminUserId: founder.user.id, secret: encryptTotpSecret(generateTotpSecret(), secret()), isEnabled: true, verifiedAt: new Date() } });
    // Still refused: an account that can sign in has not enrolled
    const stillOff = await call('PATCH', flagUrl, founder.token, { enabled: true });
    expect(stillOff.statusCode, stillOff.body).toBe(409);
    expect(stillOff.json().error.code).toBe('TOTP_STAFF_NOT_ENROLLED');
    expect(stillOff.json().error.count).toBeGreaterThanOrEqual(1);
    const restore = await enrolEveryoneElse();
    const on = await call('PATCH', flagUrl, founder.token, { enabled: true });
    expect(on.statusCode, on.body).toBe(200);

    // An account made afterwards and not enrolled cannot sign in; the enrolled one is asked for the code
    const late = await makeStaff('ADMIN', password);
    const blocked = await login(late);
    expect(blocked.statusCode, blocked.body).toBe(403);
    expect(blocked.json().error.code).toBe('TOTP_ENROLMENT_REQUIRED');
    const asked = await login(founder);
    expect(asked.statusCode, asked.body).toBe(403);
    expect(asked.json().error.code).toBe('TOTP_REQUIRED');

    // Turning it off restores the old behaviour
    expect((await call('PATCH', flagUrl, founder.token, { enabled: false })).statusCode).toBe(200);
    expect((await login(late)).statusCode).toBe(200);
    await restore();
  }, 60000);

  // ---- QA follow-ups ----
  it('a retried over-limit refund request reuses the waiting approval, and small refunds cannot add up past the limit', async () => {
    const c = await makeCustomer();
    const bookingId = await makeBooking(c, 1000000n);
    const payment = await makePayment(bookingId, 1000000n);
    const admin = await makeStaff('ADMIN');
    const first = await call('POST', '/api/v1/payments/refund', admin.token, { bookingId, amountPaise: 300000, reason: 'r' });
    const retry = await call('POST', '/api/v1/payments/refund', admin.token, { bookingId, amountPaise: 300000, reason: 'r' });
    expect(first.statusCode, first.body).toBe(202);
    expect(retry.statusCode, retry.body).toBe(202);
    expect(retry.json().data.approvalId).toBe(first.json().data.approvalId);
    approvalIds.push(first.json().data.approvalId);
    const waiting = await prisma.platformRuleDefinition.count({ where: { category: 'APPROVAL_REQUEST', conditionJson: { contains: payment.id } } });
    expect(waiting).toBe(1);
    // Rs 1,500 refunded already; another Rs 1,000 would take the payment past the Rs 2,000 limit, so it waits for the founder
    await prisma.paymentRefund.create({ data: { paymentId: payment.id, bookingId, customerId: c.user.id, amountPaise: 150000n, status: 'PROCESSED', reason: 'earlier' } });
    const cumulative = await call('POST', '/api/v1/payments/refund', admin.token, { bookingId, amountPaise: 100000, reason: 'again' });
    expect(cumulative.statusCode, cumulative.body).toBe(202);
    approvalIds.push(cumulative.json().data.approvalId);
  }, 60000);

  it('an over-limit price-change approval needs the founder', async () => {
    const c = await makeCustomer();
    const bookingId = await makeBooking(c, 900000n);
    const maker = await makeStaff('ADMIN');
    const other = await makeStaff('ADMIN');
    const id = `APR-PRICE-S1-${tag}-${seq++}`;
    approvalIds.push(id);
    await prisma.platformRuleDefinition.create({
      data: { ruleId: id, ruleName: 'Sec1 price', category: 'APPROVAL_REQUEST', priority: 1, isActive: true, approvalStatus: 'PENDING_APPROVAL', approvedBy: maker.user.id, valueJson: 'sec1 over limit',
        conditionJson: JSON.stringify({ id, entityType: 'ADJUST_PRICE', entityId: bookingId, bookingId, oldTotalPaise: 900000, newTotalPaise: 10, requesterId: maker.user.id, status: 'PENDING_APPROVAL' }) },
    });
    const res = await call('POST', `/api/v1/admin/approvals/requests/${id}/process`, other.token, { decision: 'APPROVED' });
    expect(res.statusCode, res.body).toBe(403);
    expect(res.json().error.code).toBe('FOUNDER_APPROVAL_REQUIRED');
    expect(Number((await prisma.booking.findUnique({ where: { id: bookingId } }))?.totalPaise)).toBe(900000);
  }, 60000);

  it('a refused mark-paid does not use up its replay key', async () => {
    const c = await makeCustomer();
    const bookingId = await makeBooking(c, 100000n);
    const admin = await makeStaff('ADMIN');
    const key = `mp-${crypto.randomUUID()}`;
    const first = await call('POST', `/api/v1/admin/bookings-center/${bookingId}/mark-paid`, admin.token, { reason: 'bank credit seen', idempotencyKey: key });
    expect(first.statusCode).toBe(409);
    await makePayment(bookingId, 100000n, { status: 'CREATED', gatewayPaymentId: null, gateway: 'PAY_ON_DELIVERY' });
    const second = await call('POST', `/api/v1/admin/bookings-center/${bookingId}/mark-paid`, admin.token, { reason: 'bank credit seen', idempotencyKey: key });
    expect(second.statusCode, second.body).toBe(200);
    expect(second.json().note).toBeUndefined();
    await (prisma as any).moneyIdempotencyKey.deleteMany({ where: { idempotencyKey: key } });
  }, 60000);

  it('while 2-step login is required, nobody can switch off their own 2-step', async () => {
    const founder = await makeStaff('SUPER_ADMIN');
    await prisma.adminTotp.create({ data: { adminUserId: founder.user.id, secret: encryptTotpSecret(generateTotpSecret(), secret()), isEnabled: true, verifiedAt: new Date() } });
    const restore = await enrolEveryoneElse();
    expect((await call('PATCH', '/api/v1/admin/feature-flags/admin_totp_required', founder.token, { enabled: true })).statusCode).toBe(200);
    const del = await app.inject({ method: 'DELETE', url: '/api/v1/admin/governance/totp', payload: { token: '000000' }, headers: { 'x-forwarded-for': ip(), authorization: `Bearer ${founder.token}` } });
    expect(del.statusCode, del.body).toBe(409);
    expect(del.json().error.code).toBe('TOTP_REQUIRED_BY_POLICY');
    expect((await call('PATCH', '/api/v1/admin/feature-flags/admin_totp_required', founder.token, { enabled: false })).statusCode).toBe(200);
    await restore();
  }, 60000);

  // ---- #49 review: R2 ----
  it('every staff role can enrol its own 2-step; a customer cannot', async () => {
    for (const role of ['OPS', 'FINANCE'] as const) {
      const staff = await makeStaff(role);
      const status = await call('GET', '/api/v1/admin/governance/totp/status', staff.token);
      expect(status.statusCode, status.body).toBe(200);
      const setup = await call('POST', '/api/v1/admin/governance/totp/setup', staff.token, {});
      expect(setup.statusCode, setup.body).toBe(201);
      const code = totpNow(setup.json().data.secret);
      const verified = await call('POST', '/api/v1/admin/governance/totp/verify', staff.token, { token: code });
      expect(verified.statusCode, verified.body).toBe(200);
    }
    const c = await makeCustomer();
    expect((await call('POST', '/api/v1/admin/governance/totp/setup', c.token, {})).statusCode).toBe(403);
  }, 60000);

  // ---- #49 review: R1, unknown gateway outcome ----
  const gatewayAnswers = (answer: () => Promise<any>) => vi.spyOn(gatewayModule, 'getPaymentGateway').mockReturnValue({ createRefund: answer } as any);
  const timeout = async () => { throw new RefundOutcomeUnknownError('The operation was aborted due to timeout'); };

  it('a timed-out refund stays pending: never FAILED, never "pay by hand", no second refund, and a re-check settles it once', async () => {
    const c = await makeCustomer();
    const bookingId = await makeBooking(c, 500000n);
    const payment = await makePayment(bookingId, 500000n);
    const admin = await makeStaff('ADMIN');
    const founder = await makeStaff('SUPER_ADMIN');
    const spy = gatewayAnswers(timeout);
    const approvalId = await makeApproval(admin.user.id, payment.id, 400000);
    const res = await call('POST', `/api/v1/admin/approvals/requests/${approvalId}/process`, founder.token, { decision: 'APPROVED' });
    expect(res.json().data.executionDetails.action, res.body).toBe('REFUND_SENT_CONFIRMING');
    expect(res.body).not.toMatch(/bank transfer/i);
    const [row] = await prisma.paymentRefund.findMany({ where: { paymentId: payment.id } });
    expect(row.status).toBe('PENDING');
    expect(row.failureReason).toContain('PENDING_RECONCILE');
    // Every other way of refunding the same money is refused while it is unconfirmed
    const again = await call('POST', '/api/v1/payments/refund', admin.token, { bookingId, amountPaise: 150000, reason: 'retry' });
    expect(again.statusCode, again.body).toBeGreaterThanOrEqual(400);
    const retry = await call('POST', `/api/v1/admin/money-hub/refunds/${row.id}/retry`, founder.token, {});
    expect(retry.statusCode).toBe(409);
    // A re-check that the gateway refuses proves nothing about the first try: still pending
    spy.mockReturnValue({ createRefund: async () => { throw new Error('Razorpay Refund API error (400): fully refunded'); } } as any);
    const stillUnknown = await call('POST', `/api/v1/admin/money-hub/refunds/${row.id}/reconcile`, founder.token, {});
    expect(stillUnknown.statusCode, stillUnknown.body).toBe(409);
    expect((await prisma.paymentRefund.findUnique({ where: { id: row.id } }))?.status).toBe('PENDING');
    // The gateway answers: the same refund (same key) is confirmed once, however often it is re-checked
    const keys: string[] = [];
    spy.mockReturnValue({ createRefund: async (_p: string, _a: bigint, _r: string, key: string) => { keys.push(key); return { gatewayRefundId: `rfnd_${tag}_${row.id.slice(0, 8)}` }; } } as any);
    const url = `/api/v1/admin/money-hub/refunds/${row.id}/reconcile`;
    await Promise.all([call('POST', url, founder.token, {}), call('POST', url, founder.token, {})]);
    await call('POST', url, founder.token, {});
    expect(keys.every((k) => k === row.id)).toBe(true);
    const rows = await prisma.paymentRefund.findMany({ where: { paymentId: payment.id } });
    expect(rows.length).toBe(1);
    expect(rows[0].status).toBe('PROCESSED');
    expect(await prisma.financialLedger.count({ where: { bookingId, description: { contains: rows[0].gatewayRefundId! } } })).toBe(1);
    spy.mockRestore();
  }, 60000);

  it('the direct refund routes report an unconfirmed refund as pending, not failed', async () => {
    const c = await makeCustomer();
    const admin = await makeStaff('ADMIN');
    const spy = gatewayAnswers(timeout);
    for (const url of ['direct', 'admin']) {
      const bookingId = await makeBooking(c, 100000n);
      const payment = await makePayment(bookingId, 100000n);
      const res = url === 'direct'
        ? await call('POST', '/api/v1/payments/refund', admin.token, { bookingId, amountPaise: 100000, reason: 'r' })
        : await call('POST', `/api/v1/admin/payments/${payment.id}/refund`, admin.token, { amountPaise: 100000, reason: 'customer request' });
      expect(res.statusCode, res.body).toBe(409);
      expect(res.json().error.code).toBe('REFUND_PENDING_RECONCILE');
      expect((await prisma.paymentRefund.findFirst({ where: { paymentId: payment.id } }))?.status).toBe('PENDING');
    }
    spy.mockRestore();
  }, 60000);

  it('a refused refund says "Money Hub Retry only", and bank transfer is offered only when the gateway cannot send it', async () => {
    const c = await makeCustomer();
    const founder = await makeStaff('SUPER_ADMIN');
    const spy = gatewayAnswers(async () => { throw new Error('Razorpay Refund API error (400): bad request'); });
    const run = async (opts: { gatewayPaymentId?: string | null; status?: any }) => {
      const bookingId = await makeBooking(c, 500000n);
      const payment = await makePayment(bookingId, 500000n, opts);
      const approvalId = await makeApproval(founder.user.id, payment.id, 400000);
      return (await call('POST', `/api/v1/admin/approvals/requests/${approvalId}/process`, founder.token, { decision: 'APPROVED' })).json().data.executionDetails.next as string;
    };
    expect(await run({})).toMatch(/Money Hub Retry only.*No bank transfer until/);
    expect(await run({ gatewayPaymentId: null })).toMatch(/pay it by bank transfer/);
    expect(await run({ status: 'REFUNDED' })).not.toMatch(/bank transfer/i);
    spy.mockRestore();
  }, 60000);

  it('a customer cancellation whose refund times out keeps it pending, and the webhook books it once', async () => {
    const c = await makeCustomer();
    const bookingId = await makeBooking(c, 100000n);
    const payment = await makePayment(bookingId, 100000n);
    const spy = vi.spyOn(gatewayModule, 'getPaymentGateway').mockReturnValue({ createRefund: timeout, verifyWebhookSignature: () => true } as any);
    const res = await call('POST', `/api/v1/bookings/${bookingId}/cancel`, c.token, { reason: 'changed my mind' });
    expect(res.statusCode, res.body).toBe(409);
    expect(res.json().error.code).toBe('REFUND_PENDING_RECONCILE');
    const [row] = await prisma.paymentRefund.findMany({ where: { paymentId: payment.id } });
    expect(row.status).toBe('PENDING');
    const refundId = `rfnd_wh_${tag}_${row.id.slice(0, 8)}`;
    const hook = () => app.inject({
      method: 'POST', url: '/api/v1/payments/razorpay/webhook',
      headers: { 'x-razorpay-signature': 'sig', 'x-razorpay-event-id': `evt_${row.id}`, 'x-forwarded-for': ip() },
      payload: { event: 'refund.processed', payload: { refund: { entity: { id: refundId, amount: Number(row.amountPaise) } }, payment: { entity: { id: payment.gatewayPaymentId, order_id: payment.gatewayOrderId } } } },
    });
    expect((await hook()).statusCode).toBe(200);
    await hook();
    expect((await prisma.paymentRefund.findUnique({ where: { id: row.id } }))?.status).toBe('PROCESSED');
    expect(await prisma.financialLedger.count({ where: { bookingId, description: { contains: refundId } } })).toBe(1);
    spy.mockRestore();
    await prisma.webhookEventLog.deleteMany({ where: { eventId: `evt_${row.id}` } });
    await prisma.paymentEvent.deleteMany({ where: { paymentId: payment.id } }).catch(() => {});
  }, 60000);

  it('the Razorpay gateway calls only a clear refusal a failure', async () => {
    const gateway = new gatewayModule.RazorpayPaymentGateway();
    const fetchSpy = vi.spyOn(globalThis, 'fetch');
    const outcome = async (...answers: Array<() => Promise<any>>) => {
      fetchSpy.mockReset();
      for (const a of answers) fetchSpy.mockImplementationOnce(a);
      return gateway.createRefund('pay_x', 100n, 'r', 'key').then(() => 'ok', (e) => (isOutcomeUnknown(e) ? 'unknown' : 'refused'));
    };
    const status = (code: number) => async () => new Response('x', { status: code });
    const drop = async () => { throw new Error('timeout'); };
    expect(await outcome(status(400))).toBe('refused');
    expect(await outcome(drop, drop)).toBe('unknown');
    expect(await outcome(status(502), status(502))).toBe('unknown');
    expect(await outcome(drop, status(400))).toBe('unknown');
    expect(await outcome(status(429), status(429))).toBe('unknown');
    fetchSpy.mockRestore();
  });

  it('a Money Hub refund over the limit waits for the founder, and splitting it does not get past the limit', async () => {
    const limit = BigInt((await getPlatformControls(prisma)).refundApprovalLimitPaise);
    const maker = await makeStaff('ADMIN');
    const checker = await makeStaff('ADMIN');
    const founder = await makeStaff('SUPER_ADMIN');
    const c = await makeCustomer();
    const bookingId = await makeBooking(c, limit * 3n);
    const payment = await makePayment(bookingId, limit * 3n);
    let sent = 0;
    const spy = gatewayAnswers(async () => ({ gatewayRefundId: `rfnd_mh_${tag}_${sent++}` }));
    const request = async (amount: bigint) => (await call('POST', '/api/v1/admin/money-hub/refunds/request', maker.token, { bookingId, amountPaise: Number(amount), reason: 'sec1 money hub' })).json().data.id as string;
    const approve = (id: string, token: string) => call('POST', `/api/v1/admin/money-hub/refunds/${id}/approve`, token, { decision: 'APPROVE', reason: 'checked it' });

    const first = await request(limit);
    expect((await approve(first, checker.token)).statusCode).toBe(200);
    const second = await request(100n);
    const refused = await approve(second, checker.token);
    expect(refused.statusCode, refused.body).toBe(403);
    expect(refused.json().error.code).toBe('FOUNDER_APPROVAL_REQUIRED');
    expect((await prisma.paymentRefund.findUnique({ where: { id: second } }))?.status).toBe('PENDING_APPROVAL');
    expect(sent).toBe(1);
    expect((await approve(second, founder.token)).statusCode).toBe(200);
    expect(sent).toBe(2);
    expect((await prisma.paymentRefund.findMany({ where: { paymentId: payment.id, status: 'PROCESSED' } })).length).toBe(2);
    spy.mockRestore();
  }, 60000);

  it('retrying a failed Money Hub refund cannot get past the limit another refund has since used', async () => {
    const limit = BigInt((await getPlatformControls(prisma)).refundApprovalLimitPaise);
    const maker = await makeStaff('ADMIN');
    const checker = await makeStaff('ADMIN');
    const founder = await makeStaff('SUPER_ADMIN');
    const c = await makeCustomer();
    const bookingId = await makeBooking(c, limit * 3n);
    await makePayment(bookingId, limit * 3n);
    const spy = gatewayAnswers(async () => { throw new Error('Razorpay Refund API error (400): refused'); });
    const request = async () => (await call('POST', '/api/v1/admin/money-hub/refunds/request', maker.token, { bookingId, amountPaise: Number(limit), reason: 'sec1 money hub' })).json().data.id as string;
    const approve = (id: string) => call('POST', `/api/v1/admin/money-hub/refunds/${id}/approve`, checker.token, { decision: 'APPROVE', reason: 'checked it' });
    const retry = (id: string, token: string) => call('POST', `/api/v1/admin/money-hub/refunds/${id}/retry`, token, {});

    const first = await request();
    await approve(first);
    expect((await prisma.paymentRefund.findUnique({ where: { id: first } }))?.status).toBe('FAILED');
    let n = 0;
    spy.mockReturnValue({ createRefund: async () => ({ gatewayRefundId: `rfnd_rt_${tag}_${n++}` }) } as any);
    expect((await approve(await request())).statusCode).toBe(200);
    const refused = await retry(first, checker.token);
    expect(refused.statusCode, refused.body).toBe(403);
    expect((await prisma.paymentRefund.findUnique({ where: { id: first } }))?.status).toBe('FAILED');
    expect((await retry(first, founder.token)).statusCode).toBe(200);
    spy.mockRestore();
  }, 60000);

  it('an approved adjustment or price change that cannot be written is never reported as executed', async () => {
    const maker = await makeStaff('ADMIN');
    const founder = await makeStaff('SUPER_ADMIN');
    const c = await makeCustomer();
    const bookingId = await makeBooking(c, 40000n);
    const approval = async (payload: object) => {
      const id = `APR-F-S1-${tag}-${seq++}`;
      approvalIds.push(id);
      await prisma.platformRuleDefinition.create({
        data: { ruleId: id, ruleName: 'Sec1 forced', category: 'APPROVAL_REQUEST', priority: 1, isActive: true, approvalStatus: 'PENDING_APPROVAL', approvedBy: maker.user.id, valueJson: 'test',
          conditionJson: JSON.stringify({ id, bookingId, entityId: bookingId, requesterId: maker.user.id, status: 'PENDING_APPROVAL', ...payload }) },
      });
      return id;
    };
    const approve = async (id: string) => (await call('POST', `/api/v1/admin/approvals/requests/${id}/process`, founder.token, { decision: 'APPROVED' })).json().data;
    const name = `s1_fail_${tag}`;
    await prisma.$executeRawUnsafe(`CREATE OR REPLACE FUNCTION ${name}() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'forced'; END $$`);
    await prisma.$executeRawUnsafe(`CREATE TRIGGER ${name}_l BEFORE INSERT ON financial_ledger FOR EACH ROW WHEN (NEW.booking_id = '${bookingId}') EXECUTE FUNCTION ${name}()`);
    await prisma.$executeRawUnsafe(`CREATE TRIGGER ${name}_b BEFORE UPDATE ON bookings FOR EACH ROW WHEN (NEW.id = '${bookingId}') EXECUTE FUNCTION ${name}()`);
    try {
      for (const payload of [{ entityType: 'FINANCIAL_ADJUSTMENT', amountPaise: 100 }, { entityType: 'PAYOUT_ADJUSTMENT', amountPaise: 100 }, { entityType: 'ADJUST_PRICE', newTotalPaise: 30000 }]) {
        const id = await approval(payload);
        const data = await approve(id);
        expect(data.executed, payload.entityType).toBe(false);
        expect(data.status, payload.entityType).toBe('APPROVED_PENDING');
        expect(data.executionDetails.action).not.toContain('EXECUTED');
        expect((await prisma.platformRuleDefinition.findFirst({ where: { ruleId: id } }))?.approvalStatus).toBe('APPROVED_PENDING');
      }
    } finally {
      await prisma.$executeRawUnsafe(`DROP TRIGGER ${name}_l ON financial_ledger`);
      await prisma.$executeRawUnsafe(`DROP TRIGGER ${name}_b ON bookings`);
      await prisma.$executeRawUnsafe(`DROP FUNCTION ${name}()`);
    }
    const good = await approve(await approval({ entityType: 'ADJUST_PRICE', newTotalPaise: 30000, oldTotalPaise: 40000 }));
    expect(good.executed).toBe(true);
    expect((await prisma.booking.findUnique({ where: { id: bookingId } }))?.totalPaise).toBe(30000n);
  }, 60000);
});
