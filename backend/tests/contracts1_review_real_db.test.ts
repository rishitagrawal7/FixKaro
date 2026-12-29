// Payout batches are off in the pilot; these tests cover them switched on
process.env.PAYOUT_BATCHES_ENABLED = 'true';
import crypto from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { deterministicUuid, signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { extractIdempotencyKey } from '../src/services/idempotency.service.js';
import * as gatewayModule from '../src/services/razorpay.service.js';
import { cleanupCreatedPhones, uniquePhone } from './helpers/unique-values.js';

/** Review findings on contracts-1 and journey-1 money paths: each fails without its fix. */
describe('contracts 1 review fixes', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const userIds: string[] = [];
  const bookingIds: string[] = [];
  const serviceIds: string[] = [];
  const approvalIds: string[] = [];
  let app: FastifyInstance;
  let categoryId = '';
  let customerId = '';
  let addressId = '';
  let founder = '';
  let admin = '';
  let seq = 0;

  const call = (method: 'GET' | 'POST' | 'PATCH', url: string, token: string, payload?: object) =>
    app.inject({ method, url, payload, headers: { authorization: `Bearer ${token}`, 'x-forwarded-for': `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.7` } });

  const makeStaff = async (roleName: 'SUPER_ADMIN' | 'ADMIN') => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role: 'ADMIN', isActive: true } });
    userIds.push(user.id);
    const role = await prisma.role.upsert({ where: { name: roleName }, update: {}, create: { name: roleName, description: `${roleName} role` } });
    const profile = await prisma.adminUser.create({ data: { userId: user.id, fullName: `CR ${roleName}`, department: 'CR' } });
    await prisma.adminUserRole.create({ data: { adminUserId: profile.id, roleId: role.id } });
    return signJwt({ userId: user.id, role: roleName, ...(roleName === 'SUPER_ADMIN' ? { isSuperAdmin: true } : {}) } as any, getEnv().JWT_SECRET, 3600);
  };
  const makeService = async (basePricePaise: bigint) => {
    const n = seq++;
    const service = await prisma.service.create({ data: { categoryId, title: `CR ${tag} ${n}`, description: 'cr', basePricePaise, durationMinutes: 60 } as any });
    serviceIds.push(service.id);
    return service.id;
  };
  const makeBooking = async (status: any = 'CONFIRMED') => {
    const booking = await prisma.booking.create({
      data: { bookingReference: `CR-${tag}-${seq++}`, customerId, addressId, scheduledStartTime: new Date(Date.now() + 86400_000),
        scheduledEndTime: new Date(Date.now() + 90000_000), subtotalPaise: 9000000n, totalPaise: 9000000n, status },
    });
    bookingIds.push(booking.id);
    return booking.id;
  };
  const makePayment = (bookingId: string, status: any) =>
    prisma.payment.create({ data: { bookingId, amountPaise: 9000000n, status, gateway: 'RAZORPAY', gatewayOrderId: `cro_${tag}_${seq++}`, gatewayPaymentId: status === 'CAPTURED' ? `crp_${tag}_${seq++}` : null } });
  const makeWorker = async (bookingId: string) => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role: 'WORKER', isActive: true } });
    userIds.push(user.id);
    const worker = await prisma.workerProfile.create({ data: { userId: user.id, fullName: 'CR Worker' } });
    await prisma.booking.update({ where: { id: bookingId }, data: { workerId: worker.id } });
    return worker.id;
  };
  const rowFor = async (id: string) => {
    const list = await call('GET', '/api/v1/admin/approvals/requests', founder);
    return list.json().data.find((r: any) => r.id === id);
  };
  const requested = (res: any) => {
    expect(res.statusCode, res.body).toBe(202);
    const id = res.json().approvalId ?? res.json().data.approvalId;
    approvalIds.push(id);
    return id as string;
  };
  const approve = (id: string, token = founder) => call('POST', `/api/v1/admin/approvals/requests/${id}/process`, token, { decision: 'APPROVED' });

  beforeAll(async () => {
    app = await buildApp(prisma);
    await app.ready();
    categoryId = (await prisma.serviceCategory.create({ data: { name: `CR ${tag}`, slug: `cr-${tag}`, description: 'cr' } as any })).id;
    founder = await makeStaff('SUPER_ADMIN');
    admin = await makeStaff('ADMIN');
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role: 'CUSTOMER', isActive: true } });
    userIds.push(user.id);
    customerId = (await prisma.customerProfile.create({ data: { userId: user.id, fullName: 'CR Customer', referralCode: `CR${tag}` } })).id;
    addressId = (await prisma.address.create({ data: { customerId, houseFlat: '1', streetArea: 'CR Road', city: 'Gwalior', pincode: '474001' } })).id;
  });

  afterAll(async () => {
    vi.restoreAllMocks();
    // UPI rows left behind would use up the sandbox daily limit of the other tests
    for (const table of [prisma.financialLedger, prisma.paymentRefund, prisma.cashRefund, prisma.payment] as any[]) {
      await table.deleteMany({ where: { bookingId: { in: bookingIds } } });
    }
    // Leftover bookings would be picked up by the scheduled jobs of later test runs
    await prisma.booking.deleteMany({ where: { id: { in: bookingIds } } }).catch(() => undefined);
    await prisma.platformRuleDefinition.deleteMany({ where: { ruleId: { in: approvalIds } } });
    await prisma.servicePriceHistory.deleteMany({ where: { serviceId: { in: serviceIds } } });
    await prisma.service.deleteMany({ where: { id: { in: serviceIds } } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await cleanupCreatedPhones(prisma);
    await app.close();
    await prisma.$disconnect();
  });


  const paidWithEarlierRefund = async () => {
    const bookingId = await makeBooking();
    const payment = await makePayment(bookingId, 'CAPTURED');
    await prisma.paymentRefund.create({ data: { paymentId: payment.id, bookingId, customerId, amountPaise: 150000n, reason: 'earlier', status: 'PROCESSED' } });
    return { bookingId, paymentId: payment.id };
  };

  it('split refunds cannot pass the founder limit: direct, adjustment and inbox', async () => {
    const a = await paidWithEarlierRefund();
    const direct = await call('POST', `/api/v1/admin/payments/${a.paymentId}/refund`, admin, { amountPaise: 150000, reason: 'second half' });
    requested(direct);
    const other = await call('POST', `/api/v1/admin/payments/${a.paymentId}/refund`, admin, { amountPaise: 140000, reason: 'another amount' });
    expect(other.statusCode, other.body).toBe(409);

    const b = await paidWithEarlierRefund();
    const adjusted = await call('POST', '/api/v1/admin/financial-adjustments', admin, { bookingId: b.bookingId, paymentId: b.paymentId, type: 'PARTIAL_REFUND', amountPaise: 150000, reason: 'second half' });
    const id = requested(adjusted);
    const denied = await approve(id, await makeStaff('ADMIN'));
    expect(denied.statusCode, denied.body).toBe(403);
    expect(denied.json().error.code).toBe('FOUNDER_APPROVAL_REQUIRED');
  });

  it('override Mark paid cannot stand in for the gateway', async () => {
    const bookingId = await makeBooking('PENDING_PAYMENT');
    const payment = await makePayment(bookingId, 'CREATED');
    const res = await call('POST', `/api/v1/admin/bookings/${bookingId}/override`, founder, { action: 'MARK_PAID', reason: 'cr paid' });
    expect(res.json().error?.code, res.body).toBe('USE_VERIFY_GATEWAY');
    expect((await prisma.payment.findUniqueOrThrow({ where: { id: payment.id } })).status).toBe('CREATED');
  });

  it('small override price changes add up to the founder limit', async () => {
    const bookingId = await makeBooking();
    const change = (newTotalPaise: number) => call('POST', `/api/v1/admin/bookings/${bookingId}/override`, admin, { action: 'ADJUST_PRICE', reason: 'cr step', payload: { newTotalPaise } });
    expect((await change(8700000)).statusCode).toBe(200);
    requested(await change(8400000));
  });

  it('override reassign refuses an unverified or already booked professional', async () => {
    const bookingId = await makeBooking();
    const other = await makeBooking('ASSIGNED');
    const busy = await makeWorker(other);
    const reassign = (workerId: string) => call('POST', `/api/v1/admin/bookings/${bookingId}/override`, founder, { action: 'REASSIGN_WORKER', reason: 'cr move', payload: { workerId } });
    expect((await reassign(busy)).json().error?.code).toBe('WORKER_NOT_ELIGIBLE');
    await prisma.workerProfile.update({ where: { id: busy }, data: { verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE' } });
    expect((await reassign(busy)).json().error?.code).toBe('SCHEDULE_CONFLICT');
    await prisma.booking.update({ where: { id: other }, data: { status: 'COMPLETED' } });
    const res = await reassign(busy);
    expect(res.statusCode, res.body).toBe(200);
    expect((await prisma.booking.findUniqueOrThrow({ where: { id: bookingId } })).status).toBe('ASSIGNED');
  });

  it('a bonus or payout batch over the limit needs the founder', async () => {
    const workerId = await makeWorker(await makeBooking('COMPLETED'));
    const bonus = await call('POST', '/api/v1/admin/money-hub/adjustments', admin, { workerId, workerName: 'CR Worker', type: 'BONUS', amountPaise: 600000, reasonCode: 'CR', reason: 'cr big bonus' });
    expect(bonus.statusCode, bonus.body).toBe(403);
    expect(bonus.json().error.code).toBe('FOUNDER_APPROVAL_REQUIRED');

    await prisma.workerProfile.update({ where: { id: workerId }, data: { verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE' } });
    const batch = await prisma.payoutBatch.create({
      data: { batchNumber: `CR-${tag}`, totalAmountPaise: 6000000n, workerCount: 1, status: 'PENDING_APPROVAL',
        items: { create: { workerId, workerName: 'CR Worker', amountPaise: 6000000n } } },
    });
    const paid = await call('POST', `/api/v1/admin/money-hub/payout-batches/${batch.id}/approve`, admin, { reason: 'cr approve' });
    const status = (await prisma.payoutBatch.findUniqueOrThrow({ where: { id: batch.id } })).status;
    await prisma.payoutBatch.delete({ where: { id: batch.id } });
    expect(paid.statusCode, paid.body).toBe(403);
    expect(status).toBe('PENDING_APPROVAL');
  });

  it('Verify with Gateway says a refund is needed when the booking is cancelled', async () => {
    const bookingId = await makeBooking('CANCELLED');
    const payment = await makePayment(bookingId, 'CREATED');
    vi.spyOn(gatewayModule, 'getPaymentGateway').mockReturnValue({ findCapturedPayment: async () => ({ gatewayPaymentId: `crv_${tag}`, amountPaise: 9000000n }) } as any);
    const res = await call('POST', `/api/v1/admin/money-hub/payments/${payment.id}/verify-gateway`, founder);
    vi.restoreAllMocks();
    expect(res.json().data?.refundRequired, res.body).toBe(true);
  });

  it('Money Hub cannot mark an online payment paid, or a captured one unpaid', async () => {
    const bookingId = await makeBooking('PENDING_PAYMENT');
    const payment = await makePayment(bookingId, 'CREATED');
    const paid = await call('POST', `/api/v1/admin/money-hub/payments/${payment.id}/mark-paid`, founder, { reason: 'cr mark paid' });
    expect(paid.json().error?.code, paid.body).toBe('USE_VERIFY_GATEWAY');

    const captured = await makeBooking();
    await makePayment(captured, 'CAPTURED');
    const unpaid = await call('POST', `/api/v1/admin/bookings/${captured}/override`, founder, { action: 'MARK_UNPAID', reason: 'cr unpaid' });
    expect(unpaid.json().error?.code, unpaid.body).toBe('GATEWAY_PAYMENT_CAPTURED');
  });

  it('Bookings Center cannot mark an online payment paid, nor Money Hub fail a received one', async () => {
    const bookingId = await makeBooking('PENDING_PAYMENT');
    const payment = await makePayment(bookingId, 'CREATED');
    const paid = await call('POST', `/api/v1/admin/bookings-center/${bookingId}/mark-paid`, founder, { reason: 'cr mark paid' });
    expect(paid.json().error?.code, paid.body).toBe('USE_VERIFY_GATEWAY');
    expect((await prisma.payment.findUniqueOrThrow({ where: { id: payment.id } })).status).toBe('CREATED');

    const captured = await makePayment(await makeBooking(), 'CAPTURED');
    const failed = await call('POST', `/api/v1/admin/money-hub/payments/${captured.id}/mark-failed`, founder, { reason: 'cr mark failed' });
    expect(failed.json().error?.code, failed.body).toBe('GATEWAY_PAYMENT_CAPTURED');
  });

  it('a second admin cannot approve a price change that is over the limit in total', async () => {
    const bookingId = await makeBooking();
    const change = (newTotalPaise: number, token = admin) => call('POST', `/api/v1/admin/bookings/${bookingId}/override`, token, { action: 'ADJUST_PRICE', reason: 'cr step', payload: { newTotalPaise } });
    expect((await change(8700000)).statusCode).toBe(200);
    const id = requested(await change(8400000));
    const denied = await approve(id, await makeStaff('ADMIN'));
    expect(denied.statusCode, denied.body).toBe(403);
    // Extra work raised the bill; going back to the original price is still a large change
    await prisma.booking.update({ where: { id: bookingId }, data: { totalPaise: 9800000n } });
    requested(await change(9000000));
  });

  it('Verify can restore a capture that was already in the ledger', async () => {
    const bookingId = await makeBooking('PENDING_PAYMENT');
    const payment = await makePayment(bookingId, 'FAILED');
    await prisma.financialLedger.create({ data: { id: deterministicUuid('payment_capture', payment.id), bookingId, accountType: 'CUSTOMER_PAYMENT', entryType: 'CREDIT', amountPaise: 9000000n, description: 'first capture' } });
    vi.spyOn(gatewayModule, 'getPaymentGateway').mockReturnValue({ findCapturedPayment: async () => ({ gatewayPaymentId: `crw_${tag}`, amountPaise: 9000000n }) } as any);
    const res = await call('POST', `/api/v1/admin/money-hub/payments/${payment.id}/verify-gateway`, founder);
    vi.restoreAllMocks();
    expect(res.statusCode, res.body).toBe(200);
    expect((await prisma.payment.findUniqueOrThrow({ where: { id: payment.id } })).status).toBe('CAPTURED');
  });

  it('a waiting refund approval is not reused for another amount on the customer route', async () => {
    const a = await paidWithEarlierRefund();
    requested(await call('POST', `/api/v1/admin/payments/${a.paymentId}/refund`, admin, { amountPaise: 150000, reason: 'waiting one' }));
    const res = await call('POST', '/api/v1/payments/refund', admin, { bookingId: a.bookingId, amountPaise: 160000, reason: 'another' });
    expect(res.statusCode, res.body).toBe(202);
    expect(res.json().data.amountPaise).toBe(150000);
  });

  it('a manual approval request that cannot be saved is not reported as created', async () => {
    const spy = vi.spyOn(prisma.platformRuleDefinition, 'create').mockRejectedValueOnce(new Error('db down'));
    const res = await call('POST', '/api/v1/admin/approvals/requests', admin, { entityType: 'REFUND', reason: 'cr manual' });
    spy.mockRestore();
    expect(res.statusCode).toBeGreaterThanOrEqual(500);
  });

  it('one idempotency key used on two bookings is two keys', () => {
    const request = (url: string) => ({ headers: { 'idempotency-key': 'same' }, body: {}, user: { userId: 'u1' }, url, routeOptions: { url: '/x/:id' } }) as any;
    expect(extractIdempotencyKey(request('/x/1'))).not.toBe(extractIdempotencyKey(request('/x/2')));
    expect(extractIdempotencyKey(request('/x/1?a=1'))).toBe(extractIdempotencyKey(request('/x/1')));
  });
});
