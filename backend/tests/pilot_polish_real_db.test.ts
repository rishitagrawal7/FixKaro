import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { LATE_FEE_CASH_FLAG } from '../src/services/late-fee.service.js';
import { deletionBlocker } from '../src/services/account-erasure.service.js';

/** Phone complaints, cash refunds, the cash late fee, the GST setting and the daily CSV, on the real schema. */
describe('Pilot office tools', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const phone = (suffix: string) => `+9155${tag}${suffix}`;
  const users: string[] = [];
  let app: FastifyInstance;
  let admin = ''; let support = ''; let finance = ''; let customer = ''; let worker = '';
  let customerUserId = ''; let customerId = ''; let workerUserId = ''; let workerProfileId = '';
  let addressId = ''; let serviceId = ''; let categoryId = '';
  const pincode = `4${tag.slice(-5)}`;
  const savedConfig = process.env.PILOT_CONFIG_PATH;
  const tempFiles: string[] = [];

  const call = (method: 'GET' | 'POST' | 'PATCH', url: string, token: string, payload?: object) =>
    app.inject({ method, url, headers: { authorization: `Bearer ${token}` }, payload });

  const useGst = (gstPercent: number) => {
    const file = path.join(os.tmpdir(), `fixkaro-gst-${tag}-${gstPercent}.json`);
    fs.writeFileSync(file, JSON.stringify({ gstPercent }));
    tempFiles.push(file);
    process.env.PILOT_CONFIG_PATH = file;
  };

  const flag = async (enabled: boolean) => {
    await prisma.featureFlag.upsert({
      where: { key: LATE_FEE_CASH_FLAG },
      update: { enabled },
      create: { key: LATE_FEE_CASH_FLAG, enabled, label: 'Late fee on cash bookings' }
    });
  };

  let slot = 0;
  const book = async () => {
    const start = new Date(Date.now() + 2 * 86400000 + (slot += 1) * 60000);
    start.setUTCHours(5, 30 + (slot % 20), 0, 0);
    const response = await call('POST', '/api/v1/bookings', customer, {
      items: [{ serviceId, quantity: 1 }], addressId, paymentMethod: 'COD', scheduledStartTime: start.toISOString()
    });
    expect(response.statusCode, response.body).toBe(201);
    return prisma.booking.findUniqueOrThrow({ where: { id: response.json().data.id } });
  };

  const cancelLate = async (bookingId: string) => {
    await prisma.booking.update({ where: { id: bookingId }, data: { status: 'WORKER_EN_ROUTE', workerId: workerProfileId } });
    const response = await call('POST', `/api/v1/bookings/${bookingId}/cancel`, customer, { reason: 'Plans changed' });
    expect(response.statusCode, response.body).toBe(200);
  };

  const newBooking = (data: object) => prisma.booking.create({
    data: {
      bookingReference: `PP${tag}${(slot += 1)}`, customerId, addressId, workerId: workerProfileId, status: 'COMPLETED',
      scheduledStartTime: new Date(), scheduledEndTime: new Date(Date.now() + 3600000),
      subtotalPaise: 50000n, totalPaise: 59000n, ...data
    }
  });

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const user = async (suffix: string, role: 'ADMIN' | 'CUSTOMER' | 'WORKER') => {
      const u = await prisma.user.create({ data: { phone: phone(suffix), role } });
      users.push(u.id);
      return u.id;
    };
    const token = (userId: string, role: string) => signJwt({ userId, role: role as any }, getEnv().JWT_SECRET, 3600);
    const adminUserId = await user('90', 'ADMIN');
    admin = signJwt({ userId: adminUserId, role: 'SUPER_ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET, 3600);
    support = token(await user('91', 'ADMIN'), 'SUPPORT');
    finance = token(await user('92', 'ADMIN'), 'FINANCE');
    customerUserId = await user('01', 'CUSTOMER');
    customer = token(customerUserId, 'CUSTOMER');
    customerId = (await prisma.customerProfile.create({ data: { userId: customerUserId, fullName: 'Polish Customer', referralCode: `PP${tag}` } })).id;
    workerUserId = await user('02', 'WORKER');
    worker = token(workerUserId, 'WORKER');
    workerProfileId = (await prisma.workerProfile.create({ data: { userId: workerUserId, fullName: 'Polish Worker', verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE' } })).id;
    addressId = (await prisma.address.create({ data: { customerId, houseFlat: '1', streetArea: 'Road', city: 'Gwalior', pincode } })).id;
    await prisma.serviceArea.upsert({ where: { pincode }, update: {}, create: { pincode, cityName: 'Gwalior', areaName: 'Test area' } });
    categoryId = (await prisma.serviceCategory.create({ data: { name: `Polish ${tag}`, slug: `polish-${tag}` } as any })).id;
    serviceId = (await prisma.service.create({ data: { categoryId, title: `Polish service ${tag}`, basePricePaise: 50000n, durationMinutes: 60 } as any })).id;
  }, 60000);

  afterAll(async () => {
    if (savedConfig === undefined) delete process.env.PILOT_CONFIG_PATH;
    else process.env.PILOT_CONFIG_PATH = savedConfig;
    tempFiles.forEach((file) => fs.rmSync(file, { force: true }));
    await prisma.featureFlag.deleteMany({ where: { key: LATE_FEE_CASH_FLAG } });
    const bookings = (await prisma.booking.findMany({ where: { customerId }, select: { id: true } })).map((b) => b.id);
    await prisma.cashRefund.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.cashCollection.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.customerFeeDue.deleteMany({ where: { customerId } });
    await prisma.workerRating.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.payment.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.financialLedger.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.customerSupportTicket.deleteMany({ where: { customerId: { in: users } } });
    await prisma.bookingItem.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.booking.deleteMany({ where: { id: { in: bookings } } });
    await prisma.address.deleteMany({ where: { id: addressId } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await prisma.serviceArea.deleteMany({ where: { pincode } });
    await prisma.customerProfile.deleteMany({ where: { id: customerId } });
    await prisma.workerProfile.deleteMany({ where: { id: workerProfileId } });
    await prisma.user.deleteMany({ where: { id: { in: users } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  describe('phone and WhatsApp complaints', () => {
    const complaint = (extra: object = {}) => ({
      raisedBy: 'CUSTOMER', phone: phone('01'), source: 'WHATSAPP', category: 'SOS', priority: 'HIGH',
      subject: 'Stranger came instead', complaint: 'A different person came to the door.', notes: 'Call back before 6', ...extra
    });
    const kpis = async () => ({
      complaints: (await call('GET', '/api/v1/admin/analytics/dashboard-kpis', admin)).json().data.openComplaints as number,
      sos: (await call('GET', '/api/v1/admin/today', admin)).json().data.openSos as number
    });

    it('logs a ticket that shows in the list and the counts, without showing the office notes to the person', async () => {
      const before = await kpis();
      const booking = await newBooking({});
      const sent = await call('POST', '/api/v1/admin/support/complaints', support, complaint({ booking: booking.bookingReference }));
      expect(sent.statusCode, sent.body).toBe(201);
      const id = sent.json().data.id;

      const listed = await call('GET', '/api/v1/admin/support-safety/tickets?limit=100', admin);
      expect(listed.json().data.find((t: any) => t.id === id)).toMatchObject({ source: 'WHATSAPP', bookingId: booking.id, raisedByRole: 'CUSTOMER', agentNotes: 'Call back before 6' });
      expect(await kpis()).toEqual({ complaints: before.complaints + 1, sos: before.sos + 1 });
      expect(await prisma.auditLog.count({ where: { entityId: booking.id, action: 'COMPLAINT_LOGGED' } })).toBe(1);

      const own = await call('GET', '/api/v1/customer/support/tickets', customer);
      expect(own.body).toContain('Stranger came instead');
      expect(own.body).not.toContain('Call back before 6');
      expect((await deletionBlocker(prisma, customerUserId))?.code).toBe('OPEN_COMPLAINT');
    });

    it('works for a worker, and refuses the wrong phone, a booking that is not theirs and the wrong roles', async () => {
      const sent = await call('POST', '/api/v1/admin/support/complaints', admin, complaint({ raisedBy: 'WORKER', phone: phone('02'), source: 'IN_PERSON', category: 'PAYMENT' }));
      expect(sent.statusCode, sent.body).toBe(201);
      expect(sent.json().data).toMatchObject({ customerId: workerUserId, raisedByRole: 'WORKER', source: 'IN_PERSON' });

      expect((await call('POST', '/api/v1/admin/support/complaints', admin, complaint({ phone: phone('02') }))).statusCode).toBe(404);
      expect((await call('POST', '/api/v1/admin/support/complaints', admin, complaint({ booking: '00000000-0000-4000-8000-000000000000' }))).statusCode).toBe(404);
      for (const token of [finance, customer, worker]) {
        expect((await call('POST', '/api/v1/admin/support/complaints', token, complaint())).statusCode).toBe(403);
      }
    });
  });

  describe('cash refunds', () => {
    const owed = (booking: string, amountPaise: number) =>
      call('POST', '/api/v1/admin/money-hub/cash-refunds', finance, { booking, amountPaise, reason: 'Job left half done' });
    const paid = (id: string, extra: object = {}) =>
      call('POST', `/api/v1/admin/money-hub/cash-refunds/${id}/paid`, finance, { paidBy: 'WORKER', paidOn: '2026-01-15', proofNote: 'UPI 4411223344', reimburseWorker: true, ...extra });

    it('is owed up to the cash taken, paid once, and shown on the booking and in Money Hub', async () => {
      const booking = await newBooking({});
      expect((await owed(booking.id, 100)).json().error.code).toBe('NO_CASH_ON_BOOKING');
      const cash = await prisma.cashCollection.create({ data: { bookingId: booking.id, workerId: workerProfileId, amountPaise: 59000, status: 'PENDING_CONFIRMATION' } });
      expect((await owed(booking.id, 100)).json().error.code).toBe('NO_CASH_ON_BOOKING');
      await prisma.cashCollection.update({ where: { id: cash.id }, data: { status: 'CONFIRMED' } });

      const both = await Promise.all([owed(booking.id, 40000), owed(booking.id, 40000)]);
      expect(both.map((r) => r.statusCode).sort()).toEqual([201, 400]);
      const id = both.find((r) => r.statusCode === 201)!.json().data.id;

      const twice = await Promise.all([paid(id), paid(id)]);
      expect(twice.map((r) => r.statusCode).sort(), twice.map((r) => r.body).join()).toEqual([200, 409]);
      expect((await paid(id)).json().error.code).toBe('ALREADY_PAID');
      // The worker gets the money they paid out back exactly once
      expect(await prisma.financialLedger.count({ where: { bookingId: booking.id, description: { contains: id } } })).toBe(1);

      const detail = (await call('GET', `/api/v1/admin/bookings-center/${booking.id}`, admin)).json().data;
      expect(detail.cashRefunds).toMatchObject([{ status: 'PAID', amountPaise: 40000, paidByType: 'WORKER', proofNote: 'UPI 4411223344' }]);
      expect(detail.auditLogs.map((a: any) => a.action)).toEqual(expect.arrayContaining(['CASH_REFUND_OWED', 'CASH_REFUND_PAID']));
      const hub = (await call('GET', '/api/v1/admin/money-hub/cash-refunds?status=PAID', finance)).json().data;
      expect(hub.find((r: any) => r.id === id)).toMatchObject({ bookingReference: booking.bookingReference });
    });

    it('is left out of the worker\'s share on the job receipt', async () => {
      const booking = await newBooking({});
      await prisma.cashCollection.create({ data: { bookingId: booking.id, workerId: workerProfileId, amountPaise: 59000, status: 'CONFIRMED' } });
      await prisma.financialLedger.create({ data: { bookingId: booking.id, accountType: 'WORKER_EARNING', entryType: 'CREDIT', amountPaise: 30000n, description: 'Job earning' } });
      const id = (await owed(booking.id, 10000)).json().data.id;
      expect((await paid(id)).statusCode).toBe(200);
      const receipt = await call('GET', `/api/v1/worker/jobs/${booking.id}/receipt`, worker);
      expect(receipt.statusCode, receipt.body).toBe(200);
      expect(receipt.json().data.itemizedBreakdown.partnerShare).toBe(300);
    });

    it('does not return money to whoever holds the job now if someone else took the cash', async () => {
      const booking = await newBooking({});
      await prisma.cashCollection.create({ data: { bookingId: booking.id, workerId: workerProfileId, amountPaise: 59000, status: 'CONFIRMED' } });
      const id = (await owed(booking.id, 10000)).json().data.id;
      await prisma.booking.update({ where: { id: booking.id }, data: { workerId: null } });
      expect((await paid(id)).json().error?.code).toBe('WORKER_CHANGED');
      expect((await prisma.cashRefund.findUniqueOrThrow({ where: { id } })).status).toBe('OWED');
      expect(await prisma.financialLedger.count({ where: { bookingId: booking.id, description: { contains: id } } })).toBe(0);
    });

    it('keeps the account while a refund is still owed', async () => {
      // A customer of their own, so nothing from the other tests can be the reason
      const user = await prisma.user.create({ data: { phone: phone('03'), role: 'CUSTOMER' } });
      users.push(user.id);
      const profile = await prisma.customerProfile.create({ data: { userId: user.id, fullName: 'Owed Customer', referralCode: `OW${tag}` } });
      const booking = await newBooking({ customerId: profile.id });
      await prisma.cashRefund.create({ data: { bookingId: booking.id, amountPaise: 100n, reason: 'Half done', recordedById: user.id } });
      expect((await deletionBlocker(prisma, user.id))?.code).toBe('REFUND_PENDING');
      await prisma.cashRefund.updateMany({ where: { bookingId: booking.id }, data: { status: 'PAID' } });
      expect((await deletionBlocker(prisma, user.id))?.code).not.toBe('REFUND_PENDING');
      await prisma.cashRefund.deleteMany({ where: { bookingId: booking.id } });
      await prisma.booking.delete({ where: { id: booking.id } });
      await prisma.customerProfile.delete({ where: { id: profile.id } });
    });

    it('is not open to support staff', async () => {
      const response = await call('POST', '/api/v1/admin/money-hub/cash-refunds', support, { booking: 'x', amountPaise: 1, reason: 'Job left half done' });
      expect(response.statusCode).toBe(403);
    });
  });

  describe('late fee on cash bookings', () => {
    const due = async () => (await call('GET', '/api/v1/customer/late-fee', customer)).json().data;

    it('charges nothing while the flag is off', async () => {
      await flag(false);
      const first = await book();
      await cancelLate(first.id);
      expect(await prisma.customerFeeDue.count({ where: { customerId } })).toBe(0);
      expect((await book()).carriedFeePaise).toBe(0n);
      expect(await due()).toMatchObject({ enabled: false, duePaise: 0 });
    });

    it('adds it to the next booking when on, once, and puts it back if that booking is cancelled', async () => {
      await flag(true);
      const first = await book();
      await cancelLate(first.id);
      const fee = Number(first.cancellationFeePaise);
      expect(fee).toBeGreaterThan(0);
      expect(await due()).toMatchObject({ enabled: true, duePaise: fee });

      const next = await book();
      expect(Number(next.carriedFeePaise)).toBe(fee);
      expect(next.totalPaise).toBe(first.totalPaise + BigInt(fee));
      const view = (await call('GET', `/api/v1/bookings/${next.id}`, customer)).json().data;
      expect(view.carriedFeePaise).toBe(fee);
      expect((await book()).carriedFeePaise).toBe(0n);

      await call('POST', `/api/v1/bookings/${next.id}/cancel`, customer, { reason: 'Plans changed' });
      expect(await due()).toMatchObject({ duePaise: fee });
      await flag(false);
    });

    it('stays settled when the office cancels and keeps the online payment', async () => {
      await flag(true);
      const booking = await newBooking({ status: 'CONFIRMED', carriedFeePaise: 9900n });
      const source = await newBooking({ status: 'CANCELLED' });
      const owedFee = await prisma.customerFeeDue.create({ data: { customerId, sourceBookingId: source.id, appliedBookingId: booking.id, amountPaise: 9900n } });
      await prisma.payment.create({ data: { bookingId: booking.id, gatewayOrderId: `order_pp_keep_${tag}`, amountPaise: booking.totalPaise, status: 'CAPTURED' } });

      const response = await call('POST', `/api/v1/admin/bookings-center/${booking.id}/cancel`, admin, { applyCancellationFee: false, refundChoice: 'NONE', reason: 'Customer not at home' });
      expect(response.statusCode, response.body).toBe(200);
      expect((await prisma.customerFeeDue.findUniqueOrThrow({ where: { id: owedFee.id } })).appliedBookingId).toBe(booking.id);
      await flag(false);
    });
  });

  describe('GST from pilot_config.json', () => {
    it.each([[0, 0n, 50000n], [18, 9000n, 59000n]])('at %i%% charges the configured tax', async (percent, tax, total) => {
      useGst(percent);
      // No late fee left over from the tests above may join this bill
      await flag(false);
      const booking = await book();
      expect([booking.taxPaise, booking.totalPaise]).toEqual([tax, total]);
      const config = await app.inject({ method: 'GET', url: '/api/v1/public/pricing-config' });
      expect(config.json().data.gstPercent).toBe(percent);
    });
  });

  describe('daily metrics CSV', () => {
    it('matches what is in the database, by Indian day', async () => {
      // 20:00 UTC on the 9th is already the 10th in India
      const at = new Date('2019-03-09T20:00:00Z');
      const done = await newBooking({ createdAt: at, completedAt: at });
      const gone = await newBooking({ createdAt: at, status: 'CANCELLED', cancelledAt: at });
      await newBooking({ createdAt: at, completedAt: at, isTestBooking: true });
      await prisma.cashCollection.create({ data: { bookingId: done.id, workerId: workerProfileId, amountPaise: 59000, status: 'CONFIRMED', collectedAt: at } });
      const payment = await prisma.payment.create({ data: { bookingId: gone.id, gatewayOrderId: `order_pp_${tag}`, amountPaise: 12345n, status: 'CAPTURED', createdAt: at } });
      await prisma.paymentRefund.create({ data: { paymentId: payment.id, bookingId: gone.id, customerId, amountPaise: 2345n, status: 'PROCESSED', updatedAt: at } });
      await prisma.cashRefund.create({ data: { bookingId: done.id, amountPaise: 1050n, reason: 'Half done', recordedById: customerUserId, status: 'PAID', paidAt: at } });
      await prisma.workerRating.create({ data: { bookingId: done.id, workerId: workerUserId, customerId: customerUserId, score: 4, createdAt: at } });
      await prisma.customerSupportTicket.create({ data: { customerId: customerUserId, subject: 'Old', description: 'Old one', category: 'OTHER', createdAt: at } });

      const csv = await call('GET', '/api/v1/admin/reports/daily-metrics?from=2019-03-09&to=2019-03-10', admin);
      expect(csv.statusCode, csv.body).toBe(200);
      expect(csv.headers['content-type']).toContain('text/csv');
      expect(csv.body.trim().split('\n')).toEqual([
        'date,bookings,completed,cancelled,avg_rating,ratings,cash_collected_rs,online_paid_rs,online_refunds_rs,cash_refunds_rs,complaints',
        '2019-03-09,0,0,0,,0,0.00,0.00,0.00,0.00,0',
        '2019-03-10,2,1,1,4.00,1,590.00,123.45,23.45,10.50,1'
      ]);
      await prisma.paymentRefund.deleteMany({ where: { paymentId: payment.id } });
      expect((await call('GET', '/api/v1/admin/reports/daily-metrics?from=2019-01-01&to=2019-12-31', admin)).statusCode).toBe(400);
      expect((await call('GET', '/api/v1/admin/reports/daily-metrics', support)).statusCode).toBe(403);
    });
  });
});
