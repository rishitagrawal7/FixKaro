// Payout batches are off in the pilot; these tests cover them switched on
process.env.PAYOUT_BATCHES_ENABLED = 'true';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { findEligibleWorkersForBooking } from '../src/services/worker-dispatch.service.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

/** The three items the pilot end-to-end run left open, on the real database. */
describe('Pilot open items', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? 'postgresql://localhost/fixkaro_test_b');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  let app: FastifyInstance;
  const users: string[] = []; const batches: string[] = []; const bookings: string[] = [];
  let maker = ''; let checker = ''; let customerId = ''; let addressId = '';
  let held: string[] = [];

  const req = (method: 'GET' | 'POST' | 'PATCH', url: string, token: string, payload?: object) =>
    app.inject({ method, url: `/api/v1${url}`, headers: { authorization: `Bearer ${token}` }, ...(payload ? { payload } : {}) });
  const sign = (userId: string, role: string, extra = {}) => signJwt({ userId, role, ...extra }, getEnv().JWT_SECRET, 3600);
  const user = async (n: number, role: 'ADMIN' | 'CUSTOMER' | 'WORKER') => {
    const u = await prisma.user.create({ data: { phone: `+9166${tag}${String(n).padStart(2, '0')}`, role } });
    users.push(u.id);
    return u.id;
  };
  const worker = async (n: number, extra = {}) => {
    const userId = await user(n, 'WORKER');
    const profile = await prisma.workerProfile.create({
      data: { userId, fullName: `Open Item ${n}`, verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE', isOnline: false, ...extra }
    });
    return { userId, profileId: profile.id, token: sign(userId, 'WORKER') };
  };
  /** A verified worker with money earned and somewhere to send it. */
  const earner = async (n: number) => {
    const w = await worker(n);
    await prisma.workerPaymentMethod.create({ data: { workerId: w.userId, type: 'UPI', details: `test${n}@upi`, maskedDetails: 'x', accountHolderName: `Earner ${n}`, isDefault: true } });
    const at = new Date(Date.now() - 86400000);
    const b = await prisma.booking.create({
      data: {
        bookingReference: `POI-${tag}-${n}`, customerId, addressId, scheduledStartTime: at, scheduledEndTime: at, subtotalPaise: 200000n,
        totalPaise: 200000n, status: 'COMPLETED', workerId: w.profileId
      }
    });
    bookings.push(b.id);
    await prisma.financialLedger.create({ data: { bookingId: b.id, accountType: 'WORKER_EARNING', entryType: 'CREDIT', amountPaise: 200000n, description: 'Earnings for completed job' } });
    return { ...w, bookingId: b.id };
  };
  const balance = async (token: string) => (await req('GET', '/worker/payments/account', token)).json().data;
  const ask = (token: string, amountPaise: number) => req('POST', '/worker/payouts/request', token, { amountPaise });

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    maker = sign(await user(1, 'ADMIN'), 'SUPER_ADMIN', { isSuperAdmin: true });
    checker = sign(await user(2, 'ADMIN'), 'SUPER_ADMIN', { isSuperAdmin: true });
    customerId = (await prisma.customerProfile.create({ data: { userId: await user(3, 'CUSTOMER'), fullName: 'POI Customer', referralCode: `POI${tag}` } })).id;
    addressId = (await prisma.address.create({ data: { customerId, label: 'HOME', houseFlat: '1', streetArea: 'Lashkar', city: 'Gwalior', state: 'MP', pincode: '474001' } })).id;
    held = (await prisma.workerPayout.findMany({ where: { status: 'REQUESTED' }, select: { id: true } })).map((p) => p.id);
    await prisma.workerPayout.updateMany({ where: { id: { in: held } }, data: { status: 'CANCELLED' } });
  }, 60000);

  afterAll(async () => {
    await prisma.workerPayout.deleteMany({ where: { workerId: { in: users } } });
    await prisma.workerPayout.updateMany({ where: { id: { in: held } }, data: { status: 'REQUESTED' } });
    await prisma.payoutBatch.deleteMany({ where: { id: { in: batches } } });
    await prisma.workerPaymentMethod.deleteMany({ where: { workerId: { in: users } } });
    await prisma.workerSupportTicket.deleteMany({ where: { workerId: { in: users } } });
    await prisma.financialLedger.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.booking.deleteMany({ where: { id: { in: bookings } } });
    await prisma.address.deleteMany({ where: { customerId } });
    await prisma.auditLog.deleteMany({ where: { actorId: { in: users } } });
    await prisma.workerProfile.deleteMany({ where: { userId: { in: users } } });
    await prisma.customerProfile.deleteMany({ where: { id: customerId } });
    await prisma.user.deleteMany({ where: { id: { in: users } } });
    await app.close();
    await prisma.$disconnect();
  }, 60000);

  it('an unverified or suspended worker cannot go online, and is told why; a verified one can', async () => {
    const online = (token: string, isOnline = true) => req('PATCH', '/worker/availability', token, { isOnline });
    const isOnline = async (id: string) => (await prisma.workerProfile.findUniqueOrThrow({ where: { id } })).isOnline;
    for (const [n, extra, code] of [
      [10, { verificationStatus: 'PENDING' }, 'KYC_PENDING'],
      [11, { verificationStatus: 'REJECTED' }, 'KYC_PENDING'],
      [12, { accountStatus: 'SUSPENDED' }, 'ACCOUNT_SUSPENDED'],
      [13, { verificationStatus: 'SUSPENDED' }, 'ACCOUNT_SUSPENDED']
    ] as const) {
      const w = await worker(n, extra);
      const res = await online(w.token);
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe(code);
      expect(await isOnline(w.profileId)).toBe(false);
      expect((await online(w.token, false)).statusCode).toBe(200); // going offline is always allowed
    }
    const ok = await worker(14);
    expect((await online(ok.token)).statusCode).toBe(200);
    expect(await isOnline(ok.profileId)).toBe(true);
    // Losing verification takes them offline
    expect((await req('PATCH', `/admin/workers/${ok.profileId}/verification`, maker, { verificationStatus: 'REJECTED' })).statusCode).toBe(200);
    expect(await isOnline(ok.profileId)).toBe(false);
  });

  it('a field issue pauses payouts in plain sight, and resolving it resumes them', async () => {
    const w = await earner(20);
    const raise = (subject: string) => req('POST', '/worker/support/tickets', w.token, { category: 'JOB_ISSUE', priority: 'HIGH', subject, description: 'Gate locked', bookingId: w.bookingId });
    const eligibility = async () => (await req('GET', '/worker/payouts/eligibility', w.token)).json().data;
    const row = async (id: string) => (await req('GET', '/admin/disputes?limit=50', maker)).json().data.find((d: any) => d.id === id);
    const audits = (id: string) => prisma.auditLog.findMany({ where: { entityId: id, action: { startsWith: 'WORKER_PAYOUT_' } }, orderBy: { createdAt: 'asc' } });
    const resolve = (id: string, status: string) => req('PATCH', `/admin/disputes/${id}/status`, maker, { status, reason: 'Customer called back' });

    expect((await eligibility()).eligible).toBe(true);
    const first = (await raise('Field issue: gate locked')).json().data;
    expect(await eligibility()).toMatchObject({ eligible: false, code: 'PAYOUT_ON_HOLD', holdTicket: { id: first.id, subject: 'Field issue: gate locked' } });
    const refused = await ask(w.token, 60000);
    expect(refused.json().error).toMatchObject({ code: 'PAYOUT_ON_HOLD', message: expect.stringContaining('gate locked') });
    expect(await row(first.id)).toMatchObject({ payoutHold: true, workerName: 'Open Item 20' });
    expect((await audits(first.id)).map((a) => a.action)).toEqual(['WORKER_PAYOUT_PAUSED_BY_TICKET']);

    // A second report keeps the pause until both are done
    const second = (await raise('Field issue: no power')).json().data;
    await resolve(first.id, 'IN_PROGRESS');
    expect((await eligibility()).eligible).toBe(false);
    await resolve(first.id, 'RESOLVED');
    expect((await eligibility()).holdTicket.id).toBe(second.id);
    expect((await audits(first.id)).map((a) => a.action)).toEqual(['WORKER_PAYOUT_PAUSED_BY_TICKET']);

    expect((await resolve(second.id, 'RESOLVED')).statusCode).toBe(200);
    expect((await eligibility()).eligible).toBe(true);
    expect((await audits(second.id)).map((a) => a.action)).toEqual(['WORKER_PAYOUT_PAUSED_BY_TICKET', 'WORKER_PAYOUT_RESUMED']);
    expect((await row(second.id)).payoutHold).toBe(false);
    expect((await ask(w.token, 60000)).statusCode).toBe(201);
    await prisma.workerPayout.updateMany({ where: { workerId: w.userId }, data: { status: 'CANCELLED' } });
  });

  it('a payout the bank refuses fails on its own and its money returns to that worker', async () => {
    const [a, b] = [await earner(30), await earner(31)];
    for (const w of [a, b]) expect((await ask(w.token, 60000)).statusCode).toBe(201);
    expect((await balance(a.token)).availableBalancePaise).toBe(140000);

    const batch = (await req('POST', '/admin/money-hub/payout-batches/create', maker, { reason: 'Weekly payout cycle' })).json().data;
    batches.push(batch.id);
    const item = (w: { profileId: string }) => batch.items.find((i: any) => i.workerId === w.profileId).id;
    const fail = (id: string, reason = 'Account closed') => req('POST', `/admin/money-hub/payout-batches/${batch.id}/items/${id}/fail`, checker, { reason });

    expect((await fail(item(a))).json().error.code).toBe('NOT_APPROVED'); // nothing has been sent yet
    expect((await req('POST', `/admin/money-hub/payout-batches/${batch.id}/approve`, checker, { reason: 'Checked the list' })).statusCode).toBe(200);
    const bankFile = await req('GET', `/admin/money-hub/payout-batches/${batch.id}/bank-csv`, checker);
    expect(bankFile.statusCode).toBe(200);
    expect(bankFile.body).toContain('test30@upi');
    expect(bankFile.body).toContain('test31@upi');
    await req('POST', `/admin/money-hub/payout-batches/${batch.id}/mark-paid`, checker, { utrNumber: `POIUTR${tag}`, reason: 'Bank confirmed' });
    expect(await balance(a.token)).toMatchObject({ totalWithdrawnPaise: 60000, availableBalancePaise: 140000 });

    expect((await fail(item(a), '')).statusCode).toBe(400); // the bank's reason is required
    const results = await Promise.all([fail(item(a)), fail(item(a))]);
    expect(results.map((r) => r.statusCode).sort()).toEqual([200, 409]);

    expect(await balance(a.token)).toMatchObject({ totalWithdrawnPaise: 0, pendingPayoutPaise: 0, availableBalancePaise: 200000 });
    expect(await balance(b.token)).toMatchObject({ totalWithdrawnPaise: 60000, availableBalancePaise: 140000 });
    const [pa, pb] = await Promise.all([a, b].map((w) => prisma.workerPayout.findFirstOrThrow({ where: { workerId: w.userId } })));
    expect(pa).toMatchObject({ status: 'FAILED', failureReason: 'Account closed' });
    expect(pb.status).toBe('PAID');
    const csv = (await req('GET', `/admin/money-hub/payout-batches/${batch.id}/bank-csv`, checker)).body;
    expect(csv).toContain('test31@upi');
    expect(csv).not.toContain('test30@upi');
    expect((await req('POST', `/admin/money-hub/payout-batches/${batch.id}/items/${item(b)}/fail`, b.token, { reason: 'Let me have it' })).statusCode).toBe(403);
    expect((await ask(a.token, 70000)).statusCode).toBe(201); // and can be asked for again (a new amount: the same one within 5s counts as a double tap)
    await prisma.workerPayout.updateMany({ where: { workerId: a.userId, status: 'REQUESTED' }, data: { status: 'CANCELLED' } });
  });

  it('a transfer refused before the batch is marked paid stays failed when the rest is', async () => {
    const [a, b] = [await earner(40), await earner(41)];
    for (const w of [a, b]) await ask(w.token, 60000);
    const batch = (await req('POST', '/admin/money-hub/payout-batches/create', maker, { reason: 'Weekly payout cycle' })).json().data;
    batches.push(batch.id);
    await req('POST', `/admin/money-hub/payout-batches/${batch.id}/approve`, checker, { reason: 'Checked the list' });
    const item = batch.items.find((i: any) => i.workerId === a.profileId).id;
    expect((await req('POST', `/admin/money-hub/payout-batches/${batch.id}/items/${item}/fail`, checker, { reason: 'Wrong account' })).statusCode).toBe(200);
    await req('POST', `/admin/money-hub/payout-batches/${batch.id}/mark-paid`, checker, { utrNumber: `POIUTR${tag}B`, reason: 'Bank confirmed' });
    const statuses = await Promise.all([a, b].map(async (w) => (await prisma.workerPayout.findFirstOrThrow({ where: { workerId: w.userId } })).status));
    expect(statuses).toEqual(['FAILED', 'PAID']);
    expect((await prisma.payoutBatchItem.findUniqueOrThrow({ where: { id: item } })).status).toBe('FAILED');
  });

  it('a dispute opened after the request keeps that payout out of a batch, and out of the bank', async () => {
    const [a, b] = [await earner(50), await earner(51)];
    const ticket = (w: { userId: string }) => prisma.workerSupportTicket.create({
      data: { workerId: w.userId, category: 'OTHER', subject: 'Customer dispute', description: 'Damage', priority: 'HIGH' }
    });
    for (const w of [a, b]) await ask(w.token, 60000);
    const first = await ticket(a);
    const create = async () => {
      const data = (await req('POST', '/admin/money-hub/payout-batches/create', maker, { reason: 'Weekly payout cycle' })).json().data;
      batches.push(data.id);
      return data;
    };
    const approve = (id: string) => req('POST', `/admin/money-hub/payout-batches/${id}/approve`, checker, { reason: 'Checked the list' });

    const batch = await create();
    expect(batch.items.map((i: any) => i.workerId)).toEqual([b.profileId]);
    expect(batch.skipped).toEqual([expect.objectContaining({ reason: 'PAYOUT_ON_HOLD' })]);
    expect(await prisma.workerPayout.findFirstOrThrow({ where: { workerId: a.userId } })).toMatchObject({ status: 'REQUESTED', providerReference: null });
    expect(await prisma.payoutBatchItem.count({ where: { batchId: batch.id, workerId: a.profileId } })).toBe(0);
    const second = await ticket(b);
    expect((await approve(batch.id)).statusCode).toBe(409); // disputed after it was batched
    await prisma.workerSupportTicket.updateMany({ where: { id: { in: [first.id, second.id] } }, data: { status: 'RESOLVED' } });
    expect((await approve(batch.id)).statusCode).toBe(200);

    // Once the bank may have the file, rejecting could pay people twice
    const bankFile = await req('GET', `/admin/money-hub/payout-batches/${batch.id}/bank-csv`, checker);
    expect(bankFile.statusCode).toBe(200);
    expect(bankFile.body).toContain(`test51@upi`);
    expect(bankFile.body).not.toContain(`test50@upi`);
    const rejected = await req('POST', `/admin/money-hub/payout-batches/${batch.id}/reject`, checker, { reason: 'Changed my mind' });
    expect(rejected.statusCode).toBe(409);
    expect(rejected.json().error.code).toBe('BANK_FILE_SENT');
    expect(await prisma.payoutBatch.findUniqueOrThrow({ where: { id: batch.id } })).toMatchObject({ status: 'APPROVED' });
    expect((await prisma.workerPayout.findFirstOrThrow({ where: { workerId: b.userId } })).status).toBe('PROCESSING');
    expect((await prisma.workerPayout.findFirstOrThrow({ where: { workerId: a.userId } })).status).toBe('REQUESTED');
    expect(await prisma.auditLog.count({ where: { entityId: batch.id, action: 'PAYOUT_BANK_CSV_EXPORTED' } })).toBe(1);
    expect(await prisma.auditLog.count({ where: { entityId: batch.id, action: 'PAYOUT_BATCH_REJECTED' } })).toBe(0);
    await prisma.workerPayout.updateMany({ where: { workerId: { in: [a.userId, b.userId] } }, data: { status: 'CANCELLED' } });
  });

  it('a customer dispute pauses the worker on the job, not the admin who assigned them or the one before', async () => {
    const [before, now] = [await worker(60), await worker(61)];
    const at = new Date(Date.now() - 3600000);
    const b = await prisma.booking.create({
      data: { bookingReference: `POI-${tag}-60`, customerId, addressId, scheduledStartTime: at, scheduledEndTime: at, subtotalPaise: 50000n, totalPaise: 50000n, status: 'CONFIRMED' }
    });
    bookings.push(b.id);
    for (const w of [before, now]) {
      expect((await req('POST', `/admin/bookings-center/${b.id}/reassign`, maker, { workerId: w.profileId, reason: 'Pilot assign' })).statusCode).toBe(200);
    }
    await prisma.booking.update({ where: { id: b.id }, data: { status: 'COMPLETED' } });
    const customer = sign(users[2], 'CUSTOMER');
    const res = await req('POST', `/bookings/${b.id}/dispute`, customer, { category: 'DAMAGE', subject: 'Broken tile', description: 'A tile was broken during the visit' });
    expect(res.statusCode).toBeLessThan(300);
    expect(await prisma.workerSupportTicket.findFirstOrThrow({
      where: { bookingId: b.id },
      select: { workerId: true, bookingId: true, status: true, priority: true }
    })).toMatchObject({ workerId: now.userId, bookingId: b.id, status: 'OPEN', priority: 'HIGH' });
    const eligible = async (w: { userId: string }) => (await prisma.workerSupportTicket.count({ where: { workerId: w.userId, bookingId: b.id } })) === 0;
    expect(await eligible(now)).toBe(false);
    expect(await eligible(before)).toBe(true);
  });

  it('a suspended worker is taken offline and offered nothing', async () => {
    const w = await worker(70, { isOnline: true, city: 'Gwalior' });
    const at = new Date(Date.now() + 86400000);
    const b = await prisma.booking.create({
      data: { bookingReference: `POI-${tag}-70`, customerId, addressId, scheduledStartTime: at, scheduledEndTime: at, subtotalPaise: 50000n, totalPaise: 50000n, status: 'CONFIRMED' }
    });
    bookings.push(b.id);
    const offered = async () => (await findEligibleWorkersForBooking(prisma, b.id)).some((c) => c.id === w.profileId);
    expect(await offered()).toBe(true);
    await req('POST', '/admin/app-control/conduct/strike', maker, { workerId: w.profileId, violationCode: 'RUDE', reason: 'Test', strikePoints: 3 });
    expect(await prisma.workerProfile.findUnique({ where: { id: w.profileId } })).toMatchObject({ accountStatus: 'SUSPENDED', isOnline: false });
    await prisma.workerProfile.update({ where: { id: w.profileId }, data: { isOnline: true } });
    expect(await prisma.workerProfile.findUnique({ where: { id: w.profileId } })).toMatchObject({ accountStatus: 'SUSPENDED', isOnline: true });
    expect(await offered()).toBe(false);
    await prisma.workerConductStrike.deleteMany({ where: { workerId: w.profileId } });
  }, 120000); // dispatch looks at every online worker the shared test database has piled up
});
