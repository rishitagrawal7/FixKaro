import crypto from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import * as gatewayModule from '../src/services/razorpay.service.js';
import { cleanupCreatedPhones, uniquePhone } from './helpers/unique-values.js';

/** Contracts 1 (M-03, M-05, M-09, N-02, N-03): each fails on the old code. */
describe('contracts 1', () => {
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
    const profile = await prisma.adminUser.create({ data: { userId: user.id, fullName: `C1 ${roleName}`, department: 'C1' } });
    await prisma.adminUserRole.create({ data: { adminUserId: profile.id, roleId: role.id } });
    return signJwt({ userId: user.id, role: roleName, ...(roleName === 'SUPER_ADMIN' ? { isSuperAdmin: true } : {}) } as any, getEnv().JWT_SECRET, 3600);
  };
  const makeService = async (basePricePaise: bigint) => {
    const n = seq++;
    const service = await prisma.service.create({ data: { categoryId, title: `C1 ${tag} ${n}`, description: 'c1', basePricePaise, durationMinutes: 60 } as any });
    serviceIds.push(service.id);
    return service.id;
  };
  const makeBooking = async (status: any = 'CONFIRMED') => {
    const booking = await prisma.booking.create({
      data: { bookingReference: `C1-${tag}-${seq++}`, customerId, addressId, scheduledStartTime: new Date(Date.now() + 86400_000),
        scheduledEndTime: new Date(Date.now() + 90000_000), subtotalPaise: 9000000n, totalPaise: 9000000n, status },
    });
    bookingIds.push(booking.id);
    return booking.id;
  };
  const makePayment = (bookingId: string, status: any) =>
    prisma.payment.create({ data: { bookingId, amountPaise: 9000000n, status, gateway: 'RAZORPAY', gatewayOrderId: `c1o_${tag}_${seq++}`, gatewayPaymentId: status === 'CAPTURED' ? `c1p_${tag}_${seq++}` : null } });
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
    categoryId = (await prisma.serviceCategory.create({ data: { name: `C1 ${tag}`, slug: `c1-${tag}`, description: 'c1' } as any })).id;
    founder = await makeStaff('SUPER_ADMIN');
    admin = await makeStaff('ADMIN');
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role: 'CUSTOMER', isActive: true } });
    userIds.push(user.id);
    customerId = (await prisma.customerProfile.create({ data: { userId: user.id, fullName: 'C1 Customer', referralCode: `C1${tag}` } })).id;
    addressId = (await prisma.address.create({ data: { customerId, houseFlat: '1', streetArea: 'C1 Road', city: 'Gwalior', pincode: '474001' } })).id;
  });

  afterAll(async () => {
    vi.restoreAllMocks();
    await prisma.platformRuleDefinition.deleteMany({ where: { ruleId: { in: approvalIds } } });
    await prisma.servicePriceHistory.deleteMany({ where: { serviceId: { in: serviceIds } } });
    await prisma.service.deleteMany({ where: { id: { in: serviceIds } } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await cleanupCreatedPhones(prisma);
    await app.close();
    await prisma.$disconnect();
  });

  it('M-05: every kind of real request lists its own paise figure, never 0', async () => {
    const bookingId = await makeBooking();
    const payment = await makePayment(bookingId, 'CAPTURED');
    const single = await makeService(100000n);
    const bulk = [await makeService(100000n), await makeService(200000n)];

    const refund = requested(await call('POST', '/api/v1/admin/financial-adjustments', admin, { bookingId, paymentId: payment.id, type: 'FULL_REFUND', amountPaise: 9000000, reason: 'c1 refund' }));
    const payout = requested(await call('POST', '/api/v1/admin/financial-adjustments', admin, { bookingId, type: 'WORKER_EARNING_ADJUSTMENT', amountPaise: 8000000, reason: 'c1 payout' }));
    const override = requested(await call('POST', `/api/v1/admin/bookings/${bookingId}/override`, admin, { action: 'ADJUST_PRICE', reason: 'c1 adjust', payload: { newTotalPaise: 1000000 } }));
    const price = requested(await call('PATCH', `/api/v1/admin/services/${single}/price`, admin, { newPricePaise: 150000, reason: 'c1 price' }));
    const bulkDown = requested(await call('POST', '/api/v1/admin/services/bulk-price', admin, { serviceIds: bulk, percent: 30, direction: 'DECREASE', reason: 'c1 bulk' }));

    expect((await rowFor(refund)).amountPaise).toBe(9000000);
    expect((await rowFor(payout)).amountPaise).toBe(8000000);
    const o = await rowFor(override);
    expect(o.differencePaise).toBe(8000000);
    expect((await rowFor(price)).diffPaise).toBe(50000);
    expect((await rowFor(bulkDown)).diffPaise).toBe(-90000);
    for (const id of [refund, payout, override, price, bulkDown]) expect((await rowFor(id)).amountRupees).toBe(0);
  });

  it('M-09: a price approval changes the price, only for the founder', async () => {
    const service = await makeService(100000n);
    const id = requested(await call('PATCH', `/api/v1/admin/services/${service}/price`, admin, { newPricePaise: 200000, reason: 'c1 big change' }));
    const other = await makeStaff('ADMIN');
    const denied = await approve(id, other);
    expect(denied.statusCode, denied.body).toBe(403);
    const res = await approve(id);
    expect(res.statusCode, res.body).toBe(200);
    expect(res.json().data).toMatchObject({ status: 'APPROVED', executed: true });
    expect((await prisma.service.findUniqueOrThrow({ where: { id: service } })).basePricePaise).toBe(200000n);
  });

  it('M-09: a price approval that can no longer be applied is not reported as done', async () => {
    const service = await makeService(100000n);
    const id = requested(await call('PATCH', `/api/v1/admin/services/${service}/price`, admin, { newPricePaise: 200000, reason: 'c1 stale' }));
    await prisma.service.update({ where: { id: service }, data: { basePricePaise: 120000n } });
    expect((await approve(id)).json().data).toMatchObject({ status: 'APPROVED_PENDING', executed: false });
    expect((await prisma.service.findUniqueOrThrow({ where: { id: service } })).basePricePaise).toBe(120000n);
  });

  it('N-02: an over-limit refund without a payment ID resolves the captured payment, or is refused', async () => {
    const paid = await makeBooking();
    const payment = await makePayment(paid, 'CAPTURED');
    const id = requested(await call('POST', '/api/v1/admin/financial-adjustments', admin, { bookingId: paid, type: 'FULL_REFUND', amountPaise: 9000000, reason: 'c1 no id' }));
    expect(JSON.parse((await prisma.platformRuleDefinition.findFirstOrThrow({ where: { ruleId: id } })).conditionJson!).paymentId).toBe(payment.id);
    const unpaid = await call('POST', '/api/v1/admin/financial-adjustments', admin, { bookingId: await makeBooking(), type: 'FULL_REFUND', amountPaise: 9000000, reason: 'c1 unpaid' });
    expect(unpaid.statusCode).toBe(400);
    expect(unpaid.json().error.code).toBe('NO_CAPTURED_PAYMENT');
  });

  it('N-03: an approved customer credit goes to the customer wallet', async () => {
    const bookingId = await makeBooking();
    const before = (await prisma.customerProfile.findUniqueOrThrow({ where: { id: customerId } })).walletBalancePaise;
    const id = requested(await call('POST', '/api/v1/admin/financial-adjustments', admin, { bookingId, type: 'CUSTOMER_CREDIT', amountPaise: 9000000, reason: 'c1 credit' }));
    expect((await approve(id)).json().data).toMatchObject({ status: 'APPROVED', executed: true });
    const after = (await prisma.customerProfile.findUniqueOrThrow({ where: { id: customerId } })).walletBalancePaise;
    expect(BigInt(after) - BigInt(before)).toBe(9000000n);
  });

  describe('M-03: Verify with Gateway', () => {
    const verify = (id: string) => call('POST', `/api/v1/admin/money-hub/payments/${id}/verify-gateway`, founder);
    const gatewayAnswers = (answer: () => Promise<any>) =>
      vi.spyOn(gatewayModule, 'getPaymentGateway').mockReturnValue({ findCapturedPayment: answer } as any);
    const unpaidPayment = async () => makePayment(await makeBooking('PENDING_PAYMENT'), 'CREATED');
    const statusOf = async (id: string) => (await prisma.payment.findUniqueOrThrow({ where: { id } })).status;

    it.each([
      ['unreachable', () => Promise.reject(new Error('timeout')), 502, 'GATEWAY_UNVERIFIED'],
      ['not paid', () => Promise.resolve(null), 409, 'GATEWAY_NOT_PAID'],
      ['a different amount', () => Promise.resolve({ gatewayPaymentId: `c1x_${tag}`, amountPaise: 100n }), 409, 'AMOUNT_MISMATCH'],
    ])('stays unpaid when the gateway is %s', async (_name, answer, status, code) => {
      const payment = await unpaidPayment();
      const spy = gatewayAnswers(answer);
      const res = await verify(payment.id);
      spy.mockRestore();
      expect(res.statusCode, res.body).toBe(status);
      expect(res.json().error.code).toBe(code);
      expect(await statusOf(payment.id)).toBe('CREATED');
    });

    it('marks paid once the gateway confirms the capture', async () => {
      const payment = await unpaidPayment();
      const spy = gatewayAnswers(() => Promise.resolve({ gatewayPaymentId: `c1ok_${tag}`, amountPaise: 9000000n }));
      const res = await verify(payment.id);
      spy.mockRestore();
      expect(res.statusCode, res.body).toBe(200);
      expect(await statusOf(payment.id)).toBe('CAPTURED');
      expect(await prisma.financialLedger.count({ where: { bookingId: payment.bookingId, entryType: 'CREDIT' } })).toBe(1);
    });
  });
});
