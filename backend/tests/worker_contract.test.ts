import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase, requireDatabaseUrl } from '../src/utils/test-db-guard.js';

/**
 * A whole job as the worker app drives it, against the real test database.
 * Responses are saved as fixtures the Flutter tests parse; a change of shape fails here until
 * accepted with UPDATE_FIXTURES=1.
 */
const FIXTURES = fileURLToPath(new URL('../../test/fixtures/worker/', import.meta.url));

function shapeOf(value: any): any {
  if (Array.isArray(value)) return value.length > 0 ? [shapeOf(value[0])] : [];
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.keys(value).sort().map((k) => [k, shapeOf(value[k])]));
  }
  return value === null ? 'null' : typeof value;
}

function matchFixture(name: string, body: any) {
  const file = `${FIXTURES}${name}.json`;
  if (process.env.UPDATE_FIXTURES === '1' || !existsSync(file)) {
    mkdirSync(FIXTURES, { recursive: true });
    writeFileSync(file, `${JSON.stringify(body, null, 2)}\n`);
  }
  expect(shapeOf(body)).toEqual(shapeOf(JSON.parse(readFileSync(file, 'utf8'))));
}

describe('What the worker app receives, through one whole job', () => {
  assertAllowedTestDatabase(requireDatabaseUrl());
  const env = getEnv();
  const prisma = new PrismaClient();
  const run = Date.now();
  const phone = (n: number) => `+916${String(run).slice(-8)}${n}`;
  const pincode = String(800000 + (run % 99999));

  let app: FastifyInstance;
  const users: string[] = [];
  const tokens: Record<'customer' | 'worker' | 'elsewhere' | 'otherTrade' | 'nowhere', string> = {} as any;
  let workerProfileId: string;
  let categoryId: string;
  let otherCategoryId: string;
  let serviceId: string;
  let addressId: string;
  let bookingId: string;
  const extraBookings: string[] = [];
  let offeredEarningPaise: number;

  const as = (who: keyof typeof tokens) => ({ authorization: `Bearer ${tokens[who]}` });
  const call = (who: keyof typeof tokens, method: 'GET' | 'POST' | 'PATCH', url: string, payload?: object) =>
    app.inject({ method, url, headers: as(who), ...(payload ? { payload } : {}) });

  async function makeWorker(key: keyof typeof tokens, n: number, city: string, skills: string[], areaPincode?: string) {
    const user = await prisma.user.create({
      data: {
        phone: phone(n), role: 'WORKER',
        workerProfile: {
          create: {
            fullName: `Contract Worker ${n}`, verificationStatus: 'VERIFIED', isOnline: true, city,
            selectedServices: skills, currentLat: 26.2124, currentLng: 78.1772
          }
        }
      },
      include: { workerProfile: true }
    });
    users.push(user.id);
    if (areaPincode) {
      await prisma.workerServiceAreaRecord.create({ data: { workerId: user.id, city, pincode: areaPincode } });
    }
    tokens[key] = signJwt({ userId: user.id, role: 'WORKER' }, env.JWT_SECRET, 3600);
    return user.workerProfile!.id;
  }

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    categoryId = (await prisma.serviceCategory.create({ data: { name: `Wk Plumbing ${run}`, slug: `wk-plumbing-${run}` } })).id;
    otherCategoryId = (await prisma.serviceCategory.create({ data: { name: `Wk Beauty ${run}`, slug: `wk-beauty-${run}` } })).id;
    serviceId = (await prisma.service.create({
      data: { categoryId, title: `Wk Tap Repair ${run}`, basePricePaise: 59900n, taxRateBasisPoints: 1800 }
    })).id;
    await prisma.serviceArea.create({ data: { pincode, cityName: 'Gwalior', areaName: 'Lashkar' } });

    const customer = await prisma.user.create({
      data: {
        phone: phone(1), role: 'CUSTOMER',
        customerProfile: { create: { fullName: 'Asha Contract', referralCode: `WK${String(run).slice(-8)}` } }
      },
      include: { customerProfile: true }
    });
    users.push(customer.id);
    tokens.customer = signJwt({ userId: customer.id, role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
    addressId = (await prisma.address.create({
      data: {
        customerId: customer.customerProfile!.id, label: 'HOME', houseFlat: '14-B', streetArea: 'Phool Bagh',
        city: 'Gwalior', state: 'Madhya Pradesh', pincode, latitude: 26.2124, longitude: 78.1772
      }
    })).id;

    workerProfileId = await makeWorker('worker', 2, 'Gwalior', [categoryId], pincode);
    await makeWorker('elsewhere', 3, 'Indore', [categoryId], '452001');
    await makeWorker('otherTrade', 4, 'Gwalior', [otherCategoryId], pincode);
    await makeWorker('nowhere', 5, '', [categoryId]);
    await prisma.workerProfile.update({ where: { userId: users[users.length - 1] }, data: { city: null, pincode: null } });

    const created = await call('customer', 'POST', '/api/v1/bookings', {
      items: [{ serviceId, quantity: 1 }], addressId, paymentMethod: 'Pay on Completion',
      scheduledStartTime: new Date(Date.now() + 86400000).toISOString()
    });
    expect(created.statusCode).toBe(201);
    bookingId = created.json().data.id;
    await prisma.booking.update({ where: { id: bookingId }, data: { status: 'CONFIRMED', workerId: null } });
  });

  afterAll(async () => {
    const where = { bookingId: { in: [bookingId, ...extraBookings] } };
    await prisma.financialLedger.deleteMany({ where });
    await prisma.cashCollection.deleteMany({ where });
    await prisma.workerJobProof.deleteMany({ where });
    await prisma.bookingChatMessage.deleteMany({ where });
    await prisma.bookingInternalNote.deleteMany({ where });
    await prisma.auditLog.deleteMany({ where: { OR: [{ entityId: { in: [bookingId, ...extraBookings] } }, { actorId: { in: users } }] } });
    await prisma.booking.deleteMany({ where: { id: { in: [bookingId, ...extraBookings] } } });
    await prisma.workerServiceAreaRecord.deleteMany({ where: { workerId: { in: users } } });
    await prisma.serviceArea.deleteMany({ where: { pincode } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.serviceCategory.deleteMany({ where: { id: { in: [categoryId, otherCategoryId] } } });
    await prisma.user.deleteMany({ where: { id: { in: users } } });
    await app.close();
    await prisma.$disconnect();
  });

  it('offers the job only to workers with the skill, in their service area', async () => {
    const offered = await call('worker', 'GET', '/api/v1/worker/jobs/eligible');
    const job = offered.json().data.find((j: any) => j.id === bookingId);
    expect(job).toMatchObject({ area: { streetArea: 'Phool Bagh', city: 'Gwalior', pincode }, items: [{ title: `Wk Tap Repair ${run}`, quantity: 1 }] });
    expect(JSON.stringify(job)).not.toContain('14-B');
    // The worker's share, not the customer's bill
    offeredEarningPaise = job.estimatedEarningsPaise;
    expect(offeredEarningPaise).toBeGreaterThan(0);
    expect(offeredEarningPaise).toBeLessThan(job.totalAmountPaise);
    matchFixture('jobs_eligible', { success: true, data: [job] });

    for (const who of ['elsewhere', 'otherTrade', 'nowhere'] as const) {
      expect((await call(who, 'GET', `/api/v1/worker/jobs/${bookingId}`)).statusCode).toBe(403);
      expect((await call(who, 'GET', '/api/v1/worker/jobs/eligible')).json().data.map((j: any) => j.id)).not.toContain(bookingId);
      const refused = await call(who, 'POST', `/api/v1/worker/jobs/${bookingId}/accept`, {});
      expect(refused.statusCode).toBe(403);
      expect(refused.json().error.code).toBe('NOT_ELIGIBLE_FOR_JOB');
    }
    expect((await prisma.booking.findUniqueOrThrow({ where: { id: bookingId } })).workerId).toBeNull();
  });

  it('runs the job from accept to cash, crediting what the worker earned', async () => {
    expect((await call('worker', 'POST', `/api/v1/worker/jobs/${bookingId}/accept`, {})).statusCode).toBe(200);
    expect((await prisma.booking.findUniqueOrThrow({ where: { id: bookingId } })).workerId).toBe(workerProfileId);

    const detail = await call('worker', 'GET', `/api/v1/worker/jobs/${bookingId}`);
    expect(detail.json().data.address.houseFlat).toBe('14-B');
    expect(detail.json().data.clientName).toBe('Asha');
    expect(detail.body).not.toContain(phone(1).slice(3));
    matchFixture('job_detail', detail.json());
    matchFixture('jobs_active', (await call('worker', 'GET', '/api/v1/worker/jobs/active')).json());
    const assigned = await call('worker', 'GET', '/api/v1/worker/jobs/assigned');
    expect(assigned.json().data.map((j: any) => j.id)).toEqual([bookingId]);
    matchFixture('jobs_assigned', assigned.json());
    expect((await call('elsewhere', 'GET', '/api/v1/worker/jobs/assigned')).json().data).toEqual([]);

    expect((await call('worker', 'PATCH', `/api/v1/worker/jobs/${bookingId}/status`, { status: 'WORKER_EN_ROUTE' })).statusCode).toBe(200);
    expect((await call('worker', 'POST', `/api/v1/worker/jobs/${bookingId}/arrive`, { latitude: 26.2124, longitude: 78.1772, accuracyMeters: 10 })).statusCode).toBe(200);
    const codes = (await call('customer', 'GET', `/api/v1/bookings/${bookingId}`)).json().data;
    const wrong = await call('worker', 'PATCH', `/api/v1/worker/jobs/${bookingId}/status`, { status: 'WORK_IN_PROGRESS', startJobOtp: '0000' === codes.startJobOtp ? '1111' : '0000' });
    expect(wrong.statusCode).toBeGreaterThanOrEqual(400);
    expect((await call('worker', 'PATCH', `/api/v1/worker/jobs/${bookingId}/status`, { status: 'WORK_IN_PROGRESS', startJobOtp: codes.startJobOtp })).statusCode).toBe(200);
    expect((await call('worker', 'POST', `/api/v1/worker/jobs/${bookingId}/proof`, { fileUrl: 'https://storage.googleapis.com/x/after.jpg', proofType: 'AFTER_PHOTO' })).statusCode).toBeLessThan(300);
    const done = await call('worker', 'PATCH', `/api/v1/worker/jobs/${bookingId}/status`, { status: 'COMPLETED', completionPin: codes.completionPin });
    expect(done.statusCode).toBe(200);

    const booking = await prisma.booking.findUniqueOrThrow({ where: { id: bookingId } });
    expect(booking.status).toBe('COMPLETED');
    const cash = await call('worker', 'POST', `/api/v1/worker/jobs/${bookingId}/collect-cash`, { amountPaise: Number(booking.totalPaise) });
    expect(cash.statusCode).toBeLessThan(300);
    expect((await prisma.cashCollection.findUniqueOrThrow({ where: { bookingId } })).status).toBe('CONFIRMED');

    const credits = await prisma.financialLedger.findMany({ where: { bookingId, accountType: 'WORKER_EARNING', entryType: 'CREDIT' } });
    expect(credits.map((c) => Number(c.amountPaise))).toEqual([offeredEarningPaise]);
    const earnedPaise = credits.reduce((sum, c) => sum + Number(c.amountPaise), 0);

    const receipt = await call('worker', 'GET', `/api/v1/worker/jobs/${bookingId}/receipt`);
    expect(receipt.statusCode).toBe(200);
    expect(receipt.json().data).toMatchObject({
      workerName: 'Contract Worker 2', customerMaskedName: 'Asha', maskedAddress: 'Phool Bagh, Gwalior',
      itemizedBreakdown: { grossTotal: Number(booking.totalPaise) / 100, partnerShare: earnedPaise / 100 }
    });
    expect(receipt.body).not.toContain('14-B');
    matchFixture('job_receipt', receipt.json());
    matchFixture('payment_account', (await call('worker', 'GET', '/api/v1/worker/payments/account')).json());

    // The dashboard: the worker's own credits and cash, not customers' bills
    const profile = await call('worker', 'GET', '/api/v1/worker/profile');
    expect(profile.json().data).toMatchObject({
      monthEarnings: earnedPaise / 100, cashInHandPaise: Number(booking.totalPaise),
      serviceAreaCount: 1, verificationStatus: 'VERIFIED'
    });
    matchFixture('profile', profile.json());
    const history = await call('worker', 'GET', '/api/v1/worker/jobs/history');
    expect(history.json().data.map((j: any) => j.id)).toContain(bookingId);
    matchFixture('jobs_history', { success: true, data: history.json().data.filter((j: any) => j.id === bookingId) });
    expect((await call('elsewhere', 'GET', '/api/v1/worker/jobs/history')).json().data.map((j: any) => j.id)).not.toContain(bookingId);
  });

  it('a job taken away or given back is no longer the old worker', async () => {
    const created = await call('customer', 'POST', '/api/v1/bookings', {
      items: [{ serviceId, quantity: 1 }], addressId, paymentMethod: 'Pay on Completion',
      scheduledStartTime: new Date(Date.now() + 2 * 86400000).toISOString()
    });
    const second = created.json().data.id;
    extraBookings.push(second);
    await prisma.booking.update({ where: { id: second }, data: { status: 'CONFIRMED', workerId: null } });
    expect((await call('worker', 'POST', `/api/v1/worker/jobs/${second}/accept`, {})).statusCode).toBe(200);
    const detail = () => call('worker', 'GET', `/api/v1/worker/jobs/${second}`);
    expect((await detail()).json().data.address.houseFlat).toBe('14-B');

    // Reassigned to another worker: the old worker's accept record grants nothing
    const other = await prisma.workerProfile.findFirstOrThrow({ where: { user: { phone: phone(4) } } });
    await prisma.booking.update({ where: { id: second }, data: { workerId: other.id } });
    expect((await detail()).statusCode).toBe(403);
    expect((await call('worker', 'GET', `/api/v1/worker/jobs/${second}/messages`)).statusCode).toBe(403);

    // Given back to dispatch: offered again, but without the house number or chat
    await prisma.booking.update({ where: { id: second }, data: { workerId: null, status: 'ASSIGNING_WORKER' } });
    expect((await detail()).json().data.address.houseFlat).toBeNull();
    expect((await call('worker', 'GET', `/api/v1/worker/jobs/${second}/messages`)).statusCode).toBe(403);

    // Then cancelled: it does not come back into the old worker's history
    await prisma.booking.update({ where: { id: second }, data: { status: 'CANCELLED' } });
    await prisma.auditLog.create({ data: { action: 'DISPATCH_OFFER_RELEASED', entityType: 'Booking', entityId: second, newState: {} } });
    expect((await call('worker', 'GET', '/api/v1/worker/jobs/history')).json().data.map((j: any) => j.id)).not.toContain(second);
  });
});
