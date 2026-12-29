import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { checkWorkerFitsBooking, findEligibleWorkersForBooking, reassignBookingToNextCandidate } from '../src/services/worker-dispatch.service.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

/** Defects the pilot end-to-end run found, on the real database. */
describe('Pilot e2e: refunds, admin assignment and worker no-show', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? 'postgresql://localhost/fixkaro_test_b');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  let app: FastifyInstance;
  let maker = ''; let checker = ''; let customer = '';
  const users: string[] = []; const bookings: string[] = [];
  let customerId = ''; let addressId = ''; let categoryId = ''; let otherCategoryId = ''; let serviceId = '';
  let workers: { id: string; userId: string }[] = [];

  const makeBooking = async (data: Record<string, unknown> = {}) => {
    const at = new Date(Date.now() - 3600000);
    const b = await prisma.booking.create({
      data: {
        bookingReference: `E2P-${tag}-${bookings.length}`, customerId, addressId, scheduledStartTime: at, scheduledEndTime: at,
        subtotalPaise: 50000n, totalPaise: 50000n, status: 'CONFIRMED',
        bookingItems: { create: { serviceId, quantity: 1, unitPricePaise: 50000n } }, ...data
      } as any
    });
    bookings.push(b.id);
    return b;
  };
  const pay = (bookingId: string) => prisma.payment.create({
    data: { bookingId, amountPaise: 50000n, status: 'CAPTURED', gateway: 'RAZORPAY', gatewayOrderId: `order_${bookingId}`, gatewayPaymentId: `pay_${bookingId}` }
  });
  const post = (url: string, token: string, payload: object = {}) =>
    app.inject({ method: 'POST', url: `/api/v1${url}`, headers: { authorization: `Bearer ${token}` }, payload });
  const request = (bookingId: string, amountPaise: number, token = maker) =>
    post('/admin/money-hub/refunds/request', token, { bookingId, amountPaise, reason: 'Service not delivered' });
  const decide = (id: string, token = checker, decision = 'APPROVE') =>
    post(`/admin/money-hub/refunds/${id}/approve`, token, { decision, reason: 'Checked with the customer' });

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const user = async (n: number, role: 'ADMIN' | 'CUSTOMER' | 'WORKER') => {
      const u = await prisma.user.create({ data: { phone: `+9164${tag}${String(n).padStart(2, '0')}`, role } });
      users.push(u.id);
      return u.id;
    };
    const sign = (userId: string, role: string, extra = {}) => signJwt({ userId, role, ...extra }, getEnv().JWT_SECRET, 3600);
    maker = sign(await user(1, 'ADMIN'), 'SUPER_ADMIN', { isSuperAdmin: true });
    checker = sign(await user(2, 'ADMIN'), 'SUPER_ADMIN', { isSuperAdmin: true });
    const cu = await user(3, 'CUSTOMER');
    customer = sign(cu, 'CUSTOMER');
    customerId = (await prisma.customerProfile.create({ data: { userId: cu, fullName: 'E2E Customer', referralCode: `E2P${tag}` } })).id;
    const pincode = `8${tag.slice(-5)}`;
    addressId = (await prisma.address.create({ data: { customerId, label: 'HOME', houseFlat: '1', streetArea: 'Lashkar', city: 'Gwalior', state: 'MP', pincode } })).id;
    const category = (name: string) => prisma.serviceCategory.create({ data: { name: `${name} ${tag}`, slug: `${name}-${tag}`.toLowerCase() } });
    categoryId = (await category('E2pAc')).id;
    otherCategoryId = (await category('E2pPaint')).id;
    serviceId = (await prisma.service.create({ data: { categoryId, title: `E2P Fix ${tag}`, basePricePaise: 50000n, taxRateBasisPoints: 0 } })).id;
    workers = await Promise.all([categoryId, otherCategoryId].map(async (skill, i) => prisma.workerProfile.create({
      data: {
        userId: await user(10 + i, 'WORKER'), fullName: `E2P Worker ${i}`, verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE',
        isOnline: false, selectedServices: [skill]
      }
    })));
  }, 60000);

  afterAll(async () => {
    const where = { bookingId: { in: bookings } };
    await prisma.paymentRefund.deleteMany({ where });
    await prisma.financialLedger.deleteMany({ where });
    await prisma.payment.deleteMany({ where });
    await prisma.bookingItem.deleteMany({ where });
    await prisma.booking.deleteMany({ where: { id: { in: bookings } } });
    await prisma.address.deleteMany({ where: { customerId } });
    await prisma.workerProfile.deleteMany({ where: { userId: { in: users } } });
    await prisma.customerProfile.deleteMany({ where: { id: customerId } });
    await prisma.auditLog.deleteMany({ where: { OR: [{ actorId: { in: users } }, { entityId: { in: bookings } }] } });
    await prisma.user.deleteMany({ where: { id: { in: users } } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.serviceCategory.deleteMany({ where: { id: { in: [categoryId, otherCategoryId] } } });
    await app.close();
    await prisma.$disconnect();
  }, 60000);

  it('a refund requested by booking reference is paid out on approval, once', async () => {
    const b = await makeBooking();
    const p = await pay(b.id);
    const req = await request(b.bookingReference, 20000);
    expect(req.statusCode).toBe(201);
    const refundId = req.json().data.id;
    expect(await prisma.paymentRefund.findUnique({ where: { id: refundId } })).toMatchObject({ paymentId: p.id, customerId, bookingId: b.id });

    expect((await decide(refundId, maker)).statusCode).toBe(403); // the maker cannot approve
    const [first, second] = await Promise.all([decide(refundId), decide(refundId)]);
    expect([first.statusCode, second.statusCode].sort()).toEqual([200, 409]);
    expect((await decide(refundId, checker, 'REJECT')).statusCode).toBe(409); // already paid

    const row = await prisma.paymentRefund.findUniqueOrThrow({ where: { id: refundId } });
    expect(row).toMatchObject({ status: 'PROCESSED', amountPaise: 20000n });
    expect(row.gatewayRefundId).toBeTruthy();
    const ledger = await prisma.financialLedger.findMany({ where: { bookingId: b.id, entryType: 'DEBIT' } });
    expect(ledger.map((l) => l.amountPaise)).toEqual([20000n]);
    expect((await prisma.payment.findUniqueOrThrow({ where: { id: p.id } })).status).toBe('CAPTURED');

    // The rest closes the payment; nothing more can be asked for
    const rest = await request(b.id, 30000);
    expect((await decide(rest.json().data.id)).statusCode).toBe(200);
    expect((await prisma.payment.findUniqueOrThrow({ where: { id: p.id } })).status).toBe('REFUNDED');
    expect((await request(b.id, 1)).statusCode).toBe(400);
  });

  it('refuses a refund that is more than was paid, or on a booking with no online payment', async () => {
    const b = await makeBooking();
    expect((await request(b.id, 100)).json().error.code).toBe('NO_CAPTURED_PAYMENT');
    await pay(b.id);
    expect((await request(b.id, 50001)).json().error.code).toBe('OVER_REFUND');
    const results = await Promise.all([request(b.id, 30000), request(b.id, 30000)]);
    expect(results.map((r) => r.statusCode).sort()).toEqual([201, 400]);
    const id = results.find((r) => r.statusCode === 201)!.json().data.id;
    expect((await decide(id, checker, 'REJECT')).statusCode).toBe(200);
    expect(await prisma.financialLedger.count({ where: { bookingId: b.id } })).toBe(0);
    expect((await request(b.id, 50000)).statusCode).toBe(201); // a rejected request frees the amount
    expect((await request('NO-SUCH-REF', 100)).json().error.code).toBe('BOOKING_NOT_FOUND');
  });

  it('assigns a worker whose skill is a category, and refuses one with another skill', async () => {
    const b = await makeBooking();
    const assign = (workerId: string) => post(`/admin/bookings-center/${b.id}/reassign`, maker, { workerId, reason: 'Pilot assign' });
    expect((await assign(workers[1].id)).json().error.code).toBe('WORKER_SERVICE_MISMATCH');
    expect((await assign(workers[0].id)).statusCode).toBe(200);
    expect(await prisma.booking.findUnique({ where: { id: b.id } })).toMatchObject({ status: 'ASSIGNED', workerId: workers[0].id });
  });

  it('a no-show by a worker already on the way frees the booking for another', async () => {
    const b = await makeBooking({ status: 'WORKER_EN_ROUTE', workerId: workers[0].id });
    const res = await post(`/bookings/${b.id}/worker-no-show`, customer);
    expect(res.statusCode).toBe(200);
    const after = await prisma.booking.findUniqueOrThrow({ where: { id: b.id } });
    expect(after.workerId).not.toBe(workers[0].id);
    expect(after.status).toBe(after.workerId ? 'ASSIGNED' : 'ASSIGNING_WORKER');
  });

  it('the dispatch board lists jobs at every stage, with a short list of workers for each', async () => {
    // The board lists a limited number, oldest slot first: an old slot keeps these on it whatever else the database holds
    const past = new Date('2000-01-01T00:00:00.000Z');
    const waiting = await makeBooking();
    const made = [waiting];
    for (const status of ['ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS', 'COMPLETED']) {
      made.push(await makeBooking({ status, workerId: workers[0].id, scheduledStartTime: past }));
    }
    const res = await app.inject({ method: 'GET', url: '/api/v1/admin/dispatch/board', headers: { authorization: `Bearer ${maker}` } });
    expect(res.statusCode).toBe(200);
    const board = res.json().data;
    const queues = ['unassignedQueue', 'assignedQueue', 'enRouteQueue', 'inProgressQueue', 'completedTodayQueue'];
    queues.forEach((q, i) => expect(board[q].map((b: any) => b.id), q).toContain(made[i].id));
    expect(board.issuesQueue.map((b: any) => b.id)).toEqual(expect.arrayContaining([made[0].id, made[1].id]));
    for (const b of board.unassignedQueue) expect(b.suggestedWorkers.length).toBeLessThanOrEqual(20);
    // Do not leave open jobs behind for the next run
    await prisma.booking.updateMany({ where: { id: { in: made.map((b) => b.id) } }, data: { status: 'CANCELLED' } });
  });

  it('a worker who signed up with the app trade names is offered that trade, and no other', async () => {
    // What the sign-up form sends, against the category slugs jobs are booked under
    const trades: [string, string][] = [
      ['Electrician', 'electrical'], ['Plumber', 'plumbing'], ['AC Repair', 'ac'], ['Appliance Repair', 'appliance'],
      ['Carpenter', 'carpentry'], ['Painter', 'painting'], ['Cleaning', 'cleaning'], ['Pest Control', 'pest'], ['Home Tutor', 'tutor']
    ];
    const fits = async (skill: string, slug: string) => (await checkWorkerFitsBooking(prisma, { userId: '', selectedServices: [skill] }, {
      bookingItems: [{ service: { title: 'Some visit', category: { id: 'c', name: `${slug} jobs`, slug } } }]
    })).fits;
    for (const [skill] of trades) {
      for (const [, slug] of trades) {
        const own = trades.find((t) => t[0] === skill)![1] === slug;
        expect(await fits(skill, slug), `${skill} for ${slug}`).toBe(own);
      }
    }
    // "ac" is only letters inside these
    expect(await fits('Washing Machine', 'ac')).toBe(false);
    expect(await fits('72ac5e11-0000-4000-8000-00000000acac', 'ac')).toBe(false);
  });

  it('a worker an admin assigned can report an issue, send SOS and share location; another worker cannot', async () => {
    await prisma.workerProfile.updateMany({ where: { id: { in: workers.map((w) => w.id) } }, data: { verificationStatus: 'VERIFIED' } });
    const tokens = workers.map((w) => signJwt({ userId: w.userId, role: 'WORKER' }, getEnv().JWT_SECRET, 3600));
    const b = await makeBooking();
    expect((await post(`/admin/bookings-center/${b.id}/reassign`, maker, { workerId: workers[0].id, reason: 'Pilot assign' })).statusCode).toBe(200);
    // The same, as the dispatch board assigns: its audit record names the admin as the actor
    const c = await makeBooking();
    expect((await post('/admin/dispatch/assign', maker, { bookingId: c.id, workerId: workers[0].id, reason: 'Pilot dispatch' })).statusCode).toBe(200);

    for (const id of [b.id, c.id]) {
      const tries = (token: string) => Promise.all([
        post('/worker/support/tickets', token, { category: 'JOB_ISSUE', subject: 'Field issue', description: 'Gate is locked', bookingId: id }),
        post('/worker/sos', token, { bookingId: id, latitude: 26.2, longitude: 78.1, reason: 'Test' })
      ]);
      expect((await tries(tokens[0])).map((r) => r.statusCode < 300)).toEqual([true, true]);
      expect((await tries(tokens[1])).map((r) => r.statusCode)).toEqual([403, 403]);
      const location = { latitude: 26.2124, longitude: 78.1772, accuracy: 10, bookingId: id };
      expect((await post('/worker/location', tokens[0], location)).statusCode).toBeLessThan(300);
      expect((await post('/worker/location', tokens[1], location)).statusCode).toBe(403);
    }
    expect(await prisma.workerSupportTicket.count({ where: { workerId: workers[0].userId } })).toBe(4);
    await prisma.workerSupportTicket.deleteMany({ where: { workerId: { in: workers.map((w) => w.userId) } } });
  });

  it('a failed refund is retried as the same refund, so it is paid once however often Retry is pressed', async () => {
    const b = await makeBooking();
    const p = await pay(b.id);
    const failed = await prisma.paymentRefund.create({ data: { paymentId: p.id, bookingId: b.id, customerId, amountPaise: 20000n, status: 'FAILED', reason: 'Gateway was down' } });
    const retry = () => post(`/admin/money-hub/refunds/${failed.id}/retry`, checker);
    const results = await Promise.all([retry(), retry()]);
    expect(results.map((r) => r.statusCode).sort()).toEqual([200, 409]);
    expect((await retry()).statusCode).toBe(409);
    const rows = await prisma.paymentRefund.findMany({ where: { paymentId: p.id } });
    expect(rows.map((r) => r.status)).toEqual(['PROCESSED']);
    expect(await prisma.financialLedger.count({ where: { bookingId: b.id } })).toBe(1);
  });

  it('a no-show cannot be reported before the slot, or once the worker has checked in', async () => {
    const early = await makeBooking({ status: 'WORKER_EN_ROUTE', workerId: workers[0].id, scheduledStartTime: new Date(Date.now() + 3600000) });
    expect((await post(`/bookings/${early.id}/worker-no-show`, customer)).json().error.code).toBe('TOO_EARLY_FOR_NO_SHOW');
    const arrived = await makeBooking({ status: 'WORKER_EN_ROUTE', workerId: workers[0].id });
    await prisma.auditLog.create({ data: { actorId: workers[0].userId, action: 'WORKER_ARRIVED', entityType: 'Booking', entityId: arrived.id, newState: {} } });
    expect((await post(`/bookings/${arrived.id}/worker-no-show`, customer)).json().error.code).toBe('WORKER_HAS_ARRIVED');
    for (const id of [early.id, arrived.id]) {
      expect(await prisma.booking.findUnique({ where: { id } })).toMatchObject({ status: 'WORKER_EN_ROUTE', workerId: workers[0].id });
    }
  });

  it('a worker the admin assigned who does not turn up is not given the job back', async () => {
    const b = await makeBooking();
    await post(`/admin/bookings-center/${b.id}/reassign`, maker, { workerId: workers[0].id, reason: 'Pilot assign' });
    // Taken back and free again, as after a first no-show with nobody else available
    await prisma.booking.update({ where: { id: b.id }, data: { status: 'ASSIGNING_WORKER', workerId: null } });
    await prisma.booking.updateMany({ where: { workerId: workers[0].id, status: { in: ['ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS'] } }, data: { status: 'CANCELLED' } });
    await prisma.workerProfile.update({ where: { id: workers[0].id }, data: { isOnline: true, city: 'Gwalior' } });
    expect((await findEligibleWorkersForBooking(prisma, b.id)).map((w) => w.id)).toContain(workers[0].id);
    await reassignBookingToNextCandidate(prisma, b.id, 'ASSIGNMENT_TIMEOUT');
    expect((await prisma.booking.findUniqueOrThrow({ where: { id: b.id } })).workerId).not.toBe(workers[0].id);
  });
});
