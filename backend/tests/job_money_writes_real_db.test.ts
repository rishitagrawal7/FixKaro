import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

/**
 * Writes that used to be swallowed (or kept in memory) on failure, run against the real schema: extra work,
 * material purchase and reviews must actually be saved.
 */
describe('Job writes are saved in the database', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  let app: FastifyInstance;
  let customer = ''; let worker = ''; let customerId = ''; let workerId = ''; let profileId = ''; let bookingId = ''; let addressId = '';
  const users: string[] = [];

  const call = (method: 'GET' | 'POST' | 'PATCH', url: string, token: string, payload?: object) =>
    app.inject({ method, url, headers: { authorization: `Bearer ${token}` }, payload });

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const user = async (suffix: string, role: 'CUSTOMER' | 'WORKER') => {
      const u = await prisma.user.create({ data: { phone: `+9157${tag}${suffix}`, role } });
      users.push(u.id);
      return u.id;
    };
    const c = await user('01', 'CUSTOMER');
    customerId = (await prisma.customerProfile.create({ data: { userId: c, fullName: 'Writes Customer', referralCode: `JW${tag}` } })).id;
    workerId = await user('02', 'WORKER');
    profileId = (await prisma.workerProfile.create({ data: { userId: workerId, fullName: 'Writes Worker', verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE' } })).id;
    addressId = (await prisma.address.create({ data: { customerId, houseFlat: '1', streetArea: 'Road', city: 'Gwalior', pincode: '474001' } })).id;
    bookingId = (await prisma.booking.create({
      data: {
        bookingReference: `JW-${tag}`, customerId, addressId, workerId: profileId, status: 'WORK_IN_PROGRESS',
        scheduledStartTime: new Date(), scheduledEndTime: new Date(Date.now() + 3600000), subtotalPaise: 50000n, totalPaise: 50000n,
      },
    })).id;
    customer = signJwt({ userId: c, role: 'CUSTOMER' }, getEnv().JWT_SECRET, 3600);
    worker = signJwt({ userId: workerId, role: 'WORKER' }, getEnv().JWT_SECRET, 3600);
  }, 60000);

  afterAll(async () => {
    await prisma.workerRating.deleteMany({ where: { bookingId } });
    await prisma.workerJobExpense.deleteMany({ where: { bookingId } });
    await prisma.workerMaterialRequest.deleteMany({ where: { bookingId } });
    await prisma.workerExtraWorkQuote.deleteMany({ where: { bookingId } });
    await prisma.financialLedger.deleteMany({ where: { bookingId } });
    await prisma.booking.deleteMany({ where: { id: bookingId } });
    await prisma.address.deleteMany({ where: { id: addressId } });
    await prisma.customerProfile.deleteMany({ where: { id: customerId } });
    await prisma.workerProfile.deleteMany({ where: { id: profileId } });
    await prisma.user.deleteMany({ where: { id: { in: users } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  it('extra work: approved quote is executed once, with its ledger credit', async () => {
    const created = await call('POST', `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`, worker, { title: 'Pipe', description: 'Replace pipe', partsCostPaise: 10000, laborCostPaise: 5000 });
    expect(created.statusCode, created.body).toBe(201);
    const quoteId = created.json().quote.id;
    await prisma.workerExtraWorkQuote.update({ where: { id: quoteId }, data: { status: 'APPROVED' } });
    const run = () => call('PATCH', `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`, worker, { status: 'EXECUTED' });
    const executed = await run();
    expect(executed.statusCode, executed.body).toBe(200);
    expect((await run()).statusCode).toBe(409);
    expect((await prisma.workerExtraWorkQuote.findUniqueOrThrow({ where: { id: quoteId } })).status).toBe('EXECUTED');
    expect(await prisma.financialLedger.count({ where: { bookingId, description: { contains: quoteId } } })).toBe(1);
  });

  it('material: a purchase is claimed once', async () => {
    const created = await call('POST', `/api/v1/worker/jobs/${bookingId}/material-requests`, worker, { itemName: 'Valve', quantity: 2, estimatedCostPaise: 3000 });
    expect(created.statusCode, created.body).toBe(201);
    const id = created.json().materialRequest.id;
    const buy = () => call('PATCH', `/api/v1/worker/jobs/${bookingId}/material-requests/${id}/status`, worker, { status: 'PURCHASED', actualCostPaise: 2900 });
    const bought = await buy();
    expect(bought.statusCode, bought.body).toBe(200);
    expect((await buy()).statusCode).toBe(409);
    expect(await prisma.workerJobExpense.count({ where: { bookingId } })).toBe(1);
  });

  it('review: tags and photos come back after being saved', async () => {
    await prisma.booking.update({ where: { id: bookingId }, data: { status: 'COMPLETED' } });
    const sent = await call('POST', `/api/v1/bookings/${bookingId}/review`, customer, { rating: 4, tags: ['On time'], comment: 'Good work', photoUrls: ['https://img.example.test/a.jpg'] });
    expect(sent.statusCode, sent.body).toBe(201);
    const read = await call('GET', `/api/v1/bookings/${bookingId}/review`, customer);
    expect(read.json().data).toMatchObject({ rating: 4, tags: ['On time'], photoUrls: ['https://img.example.test/a.jpg'] });
  });
});
