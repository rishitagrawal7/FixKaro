import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getWorkerBalance } from '../src/services/worker-balance.service.js';
import { evaluateCoupon, redeemCoupon } from '../src/controllers/coupon.controller.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

// Real PostgreSQL: the row locks are what is under test.
describe('Cash collection and worker payouts', () => {
  const env = getEnv();
  const prisma = new PrismaClient();
  const run = Date.now();
  const phone = (n: number) => `+918${String(run).slice(-8)}${n}`;

  let app: FastifyInstance;
  let customer: { id: string; profileId: string };
  let addressId: string;
  let adminId: string;
  let worker: { id: string; profileId: string; token: string };
  let otherWorker: { id: string; profileId: string; token: string };
  let adminToken: string;
  let customerToken: string;
  let seq = 0;

  async function createWorker(n: number) {
    const user = await prisma.user.create({
      data: {
        phone: phone(n),
        role: 'WORKER',
        workerProfile: { create: { fullName: `Cash Worker ${n}`, verificationStatus: 'VERIFIED' } }
      },
      include: { workerProfile: true }
    });
    return {
      id: user.id,
      profileId: user.workerProfile!.id,
      token: signJwt({ userId: user.id, role: 'WORKER' }, env.JWT_SECRET)
    };
  }

  async function createBooking(status: 'ASSIGNED' | 'WORK_IN_PROGRESS' | 'COMPLETED', totalPaise = 50000n) {
    const start = new Date(run + ++seq * 1000);
    return prisma.booking.create({
      data: {
        bookingReference: `CSH${run}-${seq}`,
        customerId: customer.profileId,
        addressId,
        workerId: worker.profileId,
        status,
        scheduledStartTime: start,
        scheduledEndTime: new Date(start.getTime() + 3600000),
        subtotalPaise: totalPaise,
        totalPaise
      }
    });
  }

  const earn = (bookingId: string, amountPaise: bigint) =>
    prisma.financialLedger.create({
      data: { bookingId, accountType: 'WORKER_EARNING', entryType: 'CREDIT', amountPaise }
    });

  const post = (url: string, token: string, payload: object = {}) =>
    app.inject({ method: 'POST', url, headers: { authorization: `Bearer ${token}` }, payload });
  const get = (url: string, token: string) =>
    app.inject({ method: 'GET', url, headers: { authorization: `Bearer ${token}` } });
  const collect = (bookingId: string, amountPaise: number, token = worker.token) =>
    post(`/api/v1/worker/jobs/${bookingId}/collect-cash`, token, { amountPaise });
  const settle = (amountPaise: number, key: string, method = 'CASH_DEPOSIT', workerId = worker.profileId) =>
    post('/api/v1/admin/cash-collection/settle', adminToken, {
      workerId, amountPaise, method, idempotencyKey: `${run}-${key}`, reason: 'test'
    });
  const payout = (amountPaise: number) => post('/api/v1/worker/payouts/request', worker.token, { amountPaise });
  const balance = async () => (await get('/api/v1/worker/payments/account', worker.token)).json().data;

  async function reset() {
    if (!customer) return;
    const bookings = await prisma.booking.findMany({ where: { customerId: customer.profileId }, select: { id: true } });
    const ids = bookings.map((b) => b.id);
    await prisma.workerExtraWorkQuote.deleteMany({ where: { bookingId: { in: ids } } });
    const workerIds = [worker.profileId, worker.id, otherWorker.profileId, otherWorker.id];
    await prisma.cashCollection.deleteMany({ where: { bookingId: { in: ids } } });
    const settlements = await prisma.cashSettlement.findMany({ where: { workerId: { in: workerIds } } });
    for (const s of settlements) {
      await prisma.financialLedger.deleteMany({ where: { description: { contains: s.id } } });
      await prisma.auditLog.deleteMany({ where: { entityId: s.id } });
    }
    await prisma.cashSettlement.deleteMany({ where: { workerId: { in: workerIds } } });
    await prisma.workerPayout.deleteMany({ where: { workerId: { in: workerIds } } });
    const ledgers = await prisma.financialLedger.findMany({ where: { bookingId: { in: ids } }, select: { id: true } });
    await prisma.auditLog.deleteMany({ where: { entityId: { in: [...ids, ...ledgers.map((l) => l.id)] } } });
    await prisma.financialLedger.deleteMany({ where: { bookingId: { in: ids } } });
    await prisma.paymentRefund.deleteMany({ where: { bookingId: { in: ids } } });
    await prisma.payment.deleteMany({ where: { bookingId: { in: ids } } });
    await prisma.booking.deleteMany({ where: { id: { in: ids } } });
    await prisma.workerProfile.updateMany({ where: { id: { in: workerIds } }, data: { cashInHandPaise: 0n } });
  }

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const customerUser = await prisma.user.create({
      data: {
        phone: phone(1),
        role: 'CUSTOMER',
        customerProfile: { create: { fullName: 'Cash Customer', referralCode: `CASH${String(run).slice(-8)}` } }
      },
      include: { customerProfile: true }
    });
    customer = { id: customerUser.id, profileId: customerUser.customerProfile!.id };
    customerToken = signJwt({ userId: customer.id, role: 'CUSTOMER' }, env.JWT_SECRET);
    addressId = (await prisma.address.create({
      data: { customerId: customer.profileId, label: 'HOME', houseFlat: '1', streetArea: 'Test', city: 'Gwalior', pincode: '474001' }
    })).id;
    worker = await createWorker(2);
    otherWorker = await createWorker(3);
    const admin = await prisma.user.create({ data: { phone: phone(4), role: 'ADMIN' } });
    adminId = admin.id;
    adminToken = signJwt({ userId: admin.id, role: 'SUPER_ADMIN', isSuperAdmin: true }, env.JWT_SECRET);
    await prisma.workerPaymentMethod.create({
      data: { workerId: worker.id, type: 'UPI', details: 'cash@upi', maskedDetails: 'ca***@upi', isDefault: true }
    });
  });

  beforeEach(reset);

  afterAll(async () => {
    await reset();
    await prisma.workerPaymentMethod.deleteMany({ where: { workerId: worker.id } });
    await prisma.address.deleteMany({ where: { id: addressId } });
    await prisma.auditLog.deleteMany({ where: { actorId: { in: [customer.id, worker.id, otherWorker.id, adminId] } } });
    await prisma.user.deleteMany({ where: { id: { in: [customer.id, worker.id, otherWorker.id, adminId] } } });
    await app.close();
    await prisma.$disconnect();
  });

  describe('Cancellations and refunds', () => {
    const payOnline = (bookingId: string, amountPaise = 50000n) =>
      prisma.payment.create({
        data: {
          bookingId, amountPaise, status: 'CAPTURED', gateway: 'RAZORPAY',
          gatewayOrderId: `order_${run}_${++seq}`, gatewayPaymentId: `pay_${run}_${seq}`
        }
      });
    const log = (bookingId: string, action: string, minutesAgo: number, actorId = worker.id) =>
      prisma.auditLog.create({
        data: { actorId, action, entityType: 'Booking', entityId: bookingId, newState: { distanceMeters: 20 }, createdAt: new Date(Date.now() - minutesAgo * 60_000) }
      });
    const startSlot = (bookingId: string) =>
      prisma.booking.update({ where: { id: bookingId }, data: { scheduledStartTime: new Date(Date.now() - 20 * 60_000) } });
    const noShow = (bookingId: string) => post(`/api/v1/worker/jobs/${bookingId}/no-show-resolve`, worker.token);

    it('refunds the customer in full when the worker cancels', async () => {
      const booking = await createBooking('ASSIGNED');
      const payment = await payOnline(booking.id);
      const res = await post(`/api/v1/worker/jobs/${booking.id}/cancel`, worker.token, { reason: 'Vehicle broke down' });
      expect(res.statusCode).toBe(200);
      expect(await prisma.paymentRefund.findMany({ where: { bookingId: booking.id } }))
        .toEqual([expect.objectContaining({ amountPaise: 50000n, status: 'PROCESSED' })]);
      expect((await prisma.payment.findUnique({ where: { id: payment.id } }))!.status).toBe('REFUNDED');
    });

    it('pays no-show compensation only on recorded evidence', async () => {
      const booking = await createBooking('ASSIGNED');
      expect((await noShow(booking.id)).json().error.code).toBe('ARRIVAL_NOT_MARKED');
      const faked = await log(booking.id, 'WORKER_ARRIVED', 15);
      await prisma.auditLog.update({ where: { id: faked.id }, data: { newState: { distanceMeters: 9000, flaggedForReview: true } } });
      expect((await noShow(booking.id)).json().error.code).toBe('ARRIVAL_NOT_VERIFIED');
      const arrival = await log(booking.id, 'WORKER_ARRIVED', 2);
      expect((await noShow(booking.id)).json().error.code).toBe('WAIT_NOT_OVER');
      await startSlot(booking.id);
      await log(booking.id, 'CUSTOMER_BOOKING_RESCHEDULED', 1, customer.id);
      expect((await noShow(booking.id)).json().error.code).toBe('ARRIVAL_NOT_MARKED');
      await prisma.auditLog.deleteMany({ where: { entityId: booking.id, action: 'CUSTOMER_BOOKING_RESCHEDULED' } });
      await prisma.auditLog.update({ where: { id: arrival.id }, data: { createdAt: new Date(Date.now() - 15 * 60_000) } });
      await log(booking.id, 'NO_SHOW_CONTACT_ATTEMPT', 5);
      await log(booking.id, 'NO_SHOW_CONTACT_ATTEMPT', 5, otherWorker.id);
      expect((await noShow(booking.id)).json().error.code).toBe('MIN_ATTEMPTS_NOT_MET');
      expect(await prisma.financialLedger.count({ where: { bookingId: booking.id } })).toBe(0);
    });

    it('cancels a prepaid no-show, keeping only the cancellation fee', async () => {
      const booking = await createBooking('ASSIGNED');
      await payOnline(booking.id);
      const { cancellationFeePaise } = await prisma.booking.update({
        where: { id: booking.id }, data: { cancellationFeePaise: 9900 }
      });
      await startSlot(booking.id);
      await log(booking.id, 'WORKER_ARRIVED', 15);
      for (const url of [1, 2].map(() => `/api/v1/worker/jobs/${booking.id}/no-show-attempt`)) {
        expect((await post(url, worker.token, { channel: 'CALL' })).statusCode).toBeLessThan(300);
      }
      expect((await noShow(booking.id)).statusCode).toBe(200);
      expect((await prisma.booking.findUnique({ where: { id: booking.id } }))!.status).toBe('CANCELLED');
      const refunds = await prisma.paymentRefund.findMany({ where: { bookingId: booking.id } });
      expect(refunds.map((r) => r.amountPaise)).toEqual([50000n - BigInt(cancellationFeePaise ?? 0)]);
      const earned = await prisma.financialLedger.findMany({ where: { bookingId: booking.id, accountType: 'WORKER_EARNING' } });
      expect(earned.map((e) => e.amountPaise)).toEqual([15000n]);
      expect((await noShow(booking.id)).statusCode).toBe(409);
    });

    it('collects only the balance after extra work on a prepaid job', async () => {
      const booking = await createBooking('WORK_IN_PROGRESS');
      await payOnline(booking.id);
      const sent = await post(`/api/v1/worker/jobs/${booking.id}/extra-work-quotes`, worker.token, {
        title: 'New tap', description: 'Replace tap', partsCostPaise: 10000, laborCostPaise: 5000
      });
      expect(sent.statusCode).toBe(201);
      const url = `/api/v1/bookings/${booking.id}/extra-work-quotes/${sent.json().quote.id}/respond`;
      expect((await post(url, customerToken, { action: 'MAYBE' })).statusCode).toBe(400);
      expect((await post(url, customerToken, { action: 'APPROVE' })).statusCode).toBe(200);
      expect((await get(`/api/v1/bookings/${booking.id}`, customerToken)).json().data.amountDuePaise).toBe(15000);

      const order = await post('/api/v1/payments/create-order', customerToken, { bookingId: booking.id });
      expect(order.json().data.amountPaise).toBe(15000);
      await prisma.booking.update({ where: { id: booking.id }, data: { status: 'COMPLETED' } });
      expect((await collect(booking.id, 65000)).json().error.code).toBe('CASH_AMOUNT_MISMATCH');
      expect((await collect(booking.id, 15000)).statusCode).toBe(200);
      expect((await get(`/api/v1/bookings/${booking.id}`, customerToken)).json().data.amountDuePaise).toBe(0);
    });

    it('refunds every payment when the customer cancels', async () => {
      const booking = await createBooking('ASSIGNED', 60000n);
      await payOnline(booking.id, 10000n);
      await payOnline(booking.id, 50000n);
      const res = await post(`/api/v1/bookings/${booking.id}/cancel`, customerToken, { reason: 'changed plans' });
      expect(res.json().data.refund.amountPaise).toBe(60000);
      const refunds = await prisma.paymentRefund.findMany({ where: { bookingId: booking.id }, orderBy: { amountPaise: 'asc' } });
      expect(refunds.map((r) => [r.amountPaise, r.status])).toEqual([[10000n, 'PROCESSED'], [50000n, 'PROCESSED']]);
    });

    it.each([['cancel', 40100n], ['bulk-actions', 50000n]])('admin command center %s refunds the customer', async (route, refunded) => {
      const booking = await createBooking('ASSIGNED');
      await payOnline(booking.id);
      const res = route === 'cancel'
        ? await post(`/api/v1/admin/bookings-center/${booking.id}/cancel`, adminToken, { applyCancellationFee: true, cancellationFeePaise: 9900, reason: 'test' })
        : await post('/api/v1/admin/bookings-center/bulk-actions', adminToken, { bookingIds: [booking.id], action: 'CANCEL', reason: 'test' });
      expect(res.statusCode).toBe(200);
      expect((await prisma.booking.findUnique({ where: { id: booking.id } }))!.status).toBe('CANCELLED');
      const refunds = await prisma.paymentRefund.findMany({ where: { bookingId: booking.id } });
      expect(refunds.map((r) => [r.amountPaise, r.status])).toEqual([[refunded, 'PROCESSED']]);
      expect((await post(`/api/v1/admin/bookings-center/${booking.id}/cancel`, adminToken, { reason: 'again' })).statusCode).toBe(400);
    });

    it('gives a replaced worker no arrival or no-show rights', async () => {
      const booking = await createBooking('ASSIGNED');
      await log(booking.id, 'WORKER_DISPATCH_ASSIGNED', 60);
      await prisma.booking.update({ where: { id: booking.id }, data: { workerId: otherWorker.profileId } });
      expect((await post(`/api/v1/worker/jobs/${booking.id}/arrive`, worker.token)).statusCode).toBe(403);
      expect((await post(`/api/v1/worker/jobs/${booking.id}/no-show`, worker.token)).statusCode).toBe(403);
      expect((await post(`/api/v1/worker/jobs/${booking.id}/arrive`, otherWorker.token)).statusCode).toBe(200);
    });

    it('pays nothing for extra work once the job is cancelled', async () => {
      const [before, after] = [await createBooking('ASSIGNED'), await createBooking('ASSIGNED')];
      const execute = async (bookingId: string) => {
        const sent = await post(`/api/v1/worker/jobs/${bookingId}/extra-work-quotes`, worker.token, {
          title: 'Parts', description: 'Parts', partsCostPaise: 5000000, laborCostPaise: 0
        });
        const quoteId = sent.json().quote.id;
        await post(`/api/v1/bookings/${bookingId}/extra-work-quotes/${quoteId}/respond`, customerToken, { action: 'APPROVE' });
        return () => app.inject({
          method: 'PATCH', url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
          headers: { authorization: `Bearer ${worker.token}` }, payload: { status: 'EXECUTED' }
        });
      };
      const cancel = (id: string) => post(`/api/v1/worker/jobs/${id}/cancel`, worker.token, { reason: 'Cannot do it' });

      const late = await execute(before.id);
      await cancel(before.id);
      expect((await late()).json().error.code).toBe('BOOKING_CANCELLED');

      const early = await execute(after.id);
      expect((await early()).statusCode).toBe(200);
      await cancel(after.id);
      expect((await balance()).availableBalancePaise ?? 0).toBe(0);
      expect((await getWorkerBalance(prisma, worker.id)).totalEarnedPaise).toBe(0);
    });

    it('takes an expired booking\'s coupon again before it can be paid', async () => {
      const coupon = await prisma.coupon.create({
        data: { code: `EXP${run}`, title: 't', description: 'd', type: 'FLAT', valuePaise: 5000, totalLimit: 1 }
      });
      try {
        const create = async () => {
          const b = await createBooking('ASSIGNED', 45000n);
          return prisma.booking.update({
            where: { id: b.id }, data: { status: 'PAYMENT_FAILED', couponCode: coupon.code, subtotalPaise: 50000n, discountPaise: 5000n }
          });
        };
        const [first, second] = [await create(), await create()];
        expect((await post('/api/v1/payments/create-order', customerToken, { bookingId: first.id })).statusCode).toBeLessThan(300);
        const blocked = await post('/api/v1/payments/create-order', customerToken, { bookingId: second.id });
        expect(blocked.json().error.code).toBe('COUPON_UNAVAILABLE');
      } finally {
        await prisma.couponRedemption.deleteMany({ where: { couponId: coupon.id } });
        await prisma.coupon.delete({ where: { id: coupon.id } });
      }
    });

    it('holds a coupon to its limit under parallel bookings, and 10% means 10%', async () => {
      const coupon = await prisma.coupon.create({
        data: {
          code: `LIM${run}`, title: 't', description: 'd', type: 'PERCENTAGE', valuePaise: 10, minOrderPaise: 0,
          totalLimit: 1, perUserLimit: 5, validFrom: new Date(Date.now() - 1000), validUntil: new Date(Date.now() + 86400000)
        }
      });
      try {
        const ctx = { userId: customer.id, subtotalPaise: 50000, serviceIds: [], pincode: '474001' };
        expect(await evaluateCoupon(prisma, coupon.code.toLowerCase(), ctx)).toMatchObject({ ok: true, discountPaise: 5000 });
        const bookings = [await createBooking('ASSIGNED'), await createBooking('ASSIGNED'), await createBooking('ASSIGNED')];
        const results = await Promise.allSettled(bookings.map((b) => prisma.$transaction((tx) =>
          redeemCoupon(tx, coupon.code, { userId: customer.id, bookingId: b.id, subtotalPaise: 50000, discountPaise: 5000 }))));
        expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
        expect((await prisma.coupon.findUnique({ where: { id: coupon.id } }))!.redemptionCount).toBe(1);
      } finally {
        await prisma.couponRedemption.deleteMany({ where: { couponId: coupon.id } });
        await prisma.coupon.delete({ where: { id: coupon.id } });
      }
    });
  });

  describe('C5: collecting cash', () => {
    it('rejects another worker, a wrong amount, and a job that has not started', async () => {
      const booking = await createBooking('COMPLETED');
      expect((await collect(booking.id, 50000, otherWorker.token)).statusCode).toBe(403);
      const wrong = await collect(booking.id, 100);
      expect(wrong.statusCode).toBe(400);
      expect(wrong.json().error.code).toBe('CASH_AMOUNT_MISMATCH');
      const assigned = await createBooking('ASSIGNED');
      expect((await collect(assigned.id, 50000)).json().error.code).toBe('INVALID_BOOKING_STATE');
      expect(await prisma.cashCollection.count({ where: { bookingId: { in: [booking.id, assigned.id] } } })).toBe(0);
    });

    it('confirms cash the customer had already reported, at the server total', async () => {
      const booking = await createBooking('COMPLETED');
      const req = await post('/api/v1/cash-collections/request', customerToken, { bookingId: booking.id, amountPaise: 1 });
      expect(req.json().data.amountPaise).toBe(50000);

      const res = await post('/api/v1/cash-collections/confirm', worker.token, { bookingId: booking.id });
      expect(res.statusCode).toBe(200);
      expect(await prisma.cashCollection.findUnique({ where: { bookingId: booking.id } }))
        .toMatchObject({ status: 'CONFIRMED', workerId: worker.profileId, amountPaise: 50000 });
    });

    it('records parallel confirmations once', async () => {
      const booking = await createBooking('COMPLETED');
      const results = await Promise.all(Array.from({ length: 5 }, () => collect(booking.id, 50000)));
      expect(results.map((r) => r.statusCode)).toEqual([200, 200, 200, 200, 200]);
      expect(await prisma.auditLog.count({
        where: { entityId: booking.id, action: 'WORKER_CONFIRMED_CASH_COLLECTION' }
      })).toBe(1);
      const profile = await prisma.workerProfile.findUnique({ where: { id: worker.profileId } });
      expect(profile?.cashInHandPaise).toBe(50000n);
    });

    it('records cash against the assigned worker when an admin confirms', async () => {
      const booking = await createBooking('COMPLETED');
      const res = await post('/api/v1/cash-collections/confirm', adminToken, { bookingId: booking.id });
      expect(res.statusCode).toBe(200);
      expect((await prisma.cashCollection.findUnique({ where: { bookingId: booking.id } }))?.workerId).toBe(worker.profileId);
    });

    it('refuses cash for a job already paid online', async () => {
      const booking = await createBooking('COMPLETED');
      await prisma.payment.create({
        data: { bookingId: booking.id, gatewayOrderId: `order_${run}_${seq}`, gatewayPaymentId: `pay_${run}_${seq}`, amountPaise: 50000n, status: 'CAPTURED' }
      });
      expect((await collect(booking.id, 50000)).json().error.code).toBe('ALREADY_PAID_ONLINE');
    });

    it('refuses an online payment for a job already paid in cash', async () => {
      const booking = await createBooking('COMPLETED');
      await collect(booking.id, 50000);
      const res = await post('/api/v1/payments/create-order', customerToken, { bookingId: booking.id });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe('ALREADY_PAID');
    });

    it('gives a double tap one payable order', async () => {
      const booking = await createBooking('COMPLETED');
      const results = await Promise.all(
        [1, 2, 3].map(() => post('/api/v1/payments/create-order', customerToken, { bookingId: booking.id }))
      );
      expect(new Set(results.map((r) => r.json().data.gatewayOrderId)).size).toBe(1);
      expect(await prisma.payment.count({ where: { bookingId: booking.id } })).toBe(1);
    });

    it('tracks cash owed as soon as an unpaid job is completed', async () => {
      const booking = await createBooking('WORK_IN_PROGRESS');
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/worker/jobs/${booking.id}/status`,
        headers: { authorization: `Bearer ${worker.token}` },
        payload: { status: 'COMPLETED' }
      });
      expect(res.statusCode).toBe(200);
      expect(await prisma.cashCollection.findUnique({ where: { bookingId: booking.id } }))
        .toMatchObject({ status: 'PENDING_CONFIRMATION', workerId: worker.profileId, amountPaise: 50000 });
      expect((await get(`/api/v1/worker/jobs/${booking.id}`, worker.token)).json().data)
        .toMatchObject({ paymentStatus: 'CASH_DUE', totalAmountPaise: 50000 });

      // Earned money cannot be withdrawn while the worker still holds the customer's cash
      expect((await balance()).availableBalancePaise).toBe(0);
      await collect(booking.id, 50000);
      expect((await get(`/api/v1/worker/jobs/${booking.id}`, worker.token)).json().data.paymentStatus).toBe('CASH_COLLECTED');
    });

    it('pays the worker for a cash job the customer confirms, and nets the cash', async () => {
      const booking = await createBooking('WORK_IN_PROGRESS');
      await prisma.auditLog.create({
        data: { actorId: worker.id, action: 'WORKER_READY_FOR_COMPLETION', entityType: 'Booking', entityId: booking.id }
      });
      expect((await post(`/api/v1/bookings/${booking.id}/confirm`, customerToken)).statusCode).toBe(200);
      const credits = await prisma.financialLedger.findMany({
        where: { bookingId: booking.id, accountType: 'WORKER_EARNING', entryType: 'CREDIT' }
      });
      expect(credits).toHaveLength(1);
      expect(await balance()).toMatchObject({ cashHeldPaise: 50000, totalEarnedPaise: Number(credits[0].amountPaise) });
    });

    it('charges the worker who completed the job, at the final bill', async () => {
      const booking = await createBooking('WORK_IN_PROGRESS', 80000n);
      await prisma.cashCollection.create({
        data: { bookingId: booking.id, workerId: otherWorker.profileId, amountPaise: 50000, status: 'PENDING_CONFIRMATION' }
      });
      await app.inject({
        method: 'PATCH',
        url: `/api/v1/worker/jobs/${booking.id}/status`,
        headers: { authorization: `Bearer ${worker.token}` },
        payload: { status: 'COMPLETED' }
      });
      expect(await prisma.cashCollection.findUnique({ where: { bookingId: booking.id } }))
        .toMatchObject({ workerId: worker.profileId, amountPaise: 80000 });
    });

    it('does not ask for cash after an online payment is refunded', async () => {
      const booking = await createBooking('COMPLETED');
      await prisma.payment.create({
        data: { bookingId: booking.id, gatewayOrderId: `order_r_${run}_${seq}`, amountPaise: 50000n, status: 'REFUNDED' }
      });
      expect((await get(`/api/v1/worker/jobs/${booking.id}`, worker.token)).json().data.paymentStatus).toBe('PAID_ONLINE');
      expect((await collect(booking.id, 50000)).statusCode).toBe(400);
    });

    it('closes the bill once cash is confirmed', async () => {
      const booking = await createBooking('COMPLETED');
      await collect(booking.id, 50000);
      const quoteId = `EQ-${run}-${seq}`;
      await prisma.workerExtraWorkQuote.create({
        data: { id: quoteId, bookingId: booking.id, workerUserId: worker.id, title: 't', description: 'd', partsCostPaise: 1000n, laborCostPaise: 0n, totalAmountPaise: 1000n }
      });
      const res = await post(`/api/v1/bookings/${booking.id}/extra-work-quotes/${quoteId}/respond`, customerToken, { action: 'APPROVE' });
      expect(res.statusCode).toBe(409);
      expect((await prisma.booking.findUnique({ where: { id: booking.id } }))?.totalPaise).toBe(50000n);
      await prisma.workerExtraWorkQuote.delete({ where: { id: quoteId } });
    });

    it('shows collected cash to admin and settles it', async () => {
      const booking = await createBooking('COMPLETED');
      await collect(booking.id, 50000);
      const list = (await get('/api/v1/admin/cash-collection/workers', adminToken)).json().data;
      expect(list.find((w: any) => w.workerId === worker.profileId)?.cashInHandPaise).toBe(50000);

      expect((await settle(20000, 'a')).statusCode).toBe(201);
      // An id from the older user-id list resolves to the same worker
      expect((await settle(10000, 'b', 'UPI', worker.id)).statusCode).toBe(201);
      const detail = (await get(`/api/v1/admin/cash-collection/workers/${worker.profileId}`, adminToken)).json().data;
      expect(detail.cashInHandPaise).toBe(20000);
      const profile = await prisma.workerProfile.findUnique({ where: { id: worker.profileId } });
      expect(profile?.cashInHandPaise).toBe(20000n);
    });

    it('never settles more than the cash in hand, even in parallel', async () => {
      const booking = await createBooking('COMPLETED');
      await collect(booking.id, 50000);
      const results = await Promise.all([1, 2, 3].map((n) => settle(30000, `p${n}`)));
      expect(results.filter((r) => r.statusCode === 201)).toHaveLength(1);
      expect(results.filter((r) => r.json().error?.code === 'OVER_SETTLEMENT')).toHaveLength(2);
    });
  });

  describe('C6: payouts', () => {
    it('gives a worker with no earnings no balance', async () => {
      expect((await balance()).availableBalancePaise).toBe(0);
      const res = await payout(50000);
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe('INSUFFICIENT_BALANCE');
    });

    it('lets nobody create earnings without the owning customer approving the quote', async () => {
      const booking = await createBooking('WORK_IN_PROGRESS');
      const created = await post(`/api/v1/worker/jobs/${booking.id}/extra-work-quotes`, worker.token, {
        title: 'Fake', description: 'Fake', partsCostPaise: 5000000, laborCostPaise: 0
      });
      const quoteId = created.json().quote.id;
      const setStatus = (status: string) => app.inject({
        method: 'PATCH',
        url: `/api/v1/worker/jobs/${booking.id}/extra-work-quotes/${quoteId}/status`,
        headers: { authorization: `Bearer ${worker.token}` },
        payload: { status }
      });
      expect((await setStatus('APPROVED')).statusCode).toBe(403);
      expect((await setStatus('EXECUTED')).statusCode).toBe(409);

      const stranger = signJwt({ userId: otherWorker.id, role: 'CUSTOMER' }, env.JWT_SECRET);
      const respond = `/api/v1/bookings/${booking.id}/extra-work-quotes/${quoteId}/respond`;
      expect((await post(respond, stranger, { action: 'APPROVE' })).statusCode).toBe(403);
      expect((await balance()).totalEarnedPaise).toBe(0);

      expect((await post(respond, customerToken, { action: 'APPROVE' })).statusCode).toBe(200);
      expect((await setStatus('EXECUTED')).statusCode).toBe(200);
      expect((await balance()).totalEarnedPaise).toBe(5000000);
      await prisma.workerExtraWorkQuote.delete({ where: { id: quoteId } });
    });

    it('requires a real payout destination', async () => {
      const methods = await get('/api/v1/worker/payments/methods', otherWorker.token);
      expect(methods.json().data).toEqual([]);
      const res = await post('/api/v1/worker/payouts/request', otherWorker.token, { amountPaise: 50000 });
      expect(res.json().error.code).toBe('DESTINATION_REQUIRED');
    });

    it('pays real earnings to the saved destination', async () => {
      await earn((await createBooking('COMPLETED')).id, 80000n);
      const res = await payout(50000);
      expect(res.statusCode).toBe(201);
      const method = await prisma.workerPaymentMethod.findFirst({ where: { workerId: worker.id } });
      expect(res.json().data.payoutMethodId).toBe(method!.id);
      expect((await balance()).availableBalancePaise).toBe(30000);
    });

    it('cannot be overdrawn by parallel requests', async () => {
      await earn((await createBooking('COMPLETED')).id, 80000n);
      const results = await Promise.all([50000, 50001, 50002].map(payout));
      expect(results.filter((r) => r.statusCode === 201)).toHaveLength(1);
      expect(await prisma.workerPayout.count({ where: { workerId: worker.id } })).toBe(1);
    });

    it('nets cash held against earnings, before and after an adjustment', async () => {
      const cashJob = await createBooking('COMPLETED', 50000n);
      await earn(cashJob.id, 40000n);
      const onlineJob = await createBooking('COMPLETED', 50000n);
      await earn(onlineJob.id, 40000n);
      await collect(cashJob.id, 50000);
      // Earned 800, holds 500
      expect((await balance()).availableBalancePaise).toBe(30000);
      await settle(50000, 'adj', 'ADJUSTED_AGAINST_PAYOUT');
      expect((await balance()).availableBalancePaise).toBe(30000);
    });

    it('releases the full earnings once the cash is deposited', async () => {
      const job = await createBooking('COMPLETED', 50000n);
      await earn(job.id, 40000n);
      await collect(job.id, 50000);
      expect((await balance()).availableBalancePaise).toBe(0);
      await settle(50000, 'deposit');
      expect((await balance()).availableBalancePaise).toBe(40000);
    });
  });
});
