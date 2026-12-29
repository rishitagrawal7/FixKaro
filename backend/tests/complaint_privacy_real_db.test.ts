// G01: the professional a customer complains about never reads or answers the complaint
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { uniqueCode, uniquePhone, cleanupCreatedPhones } from './helpers/unique-values.js';

assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
const prisma = new PrismaClient();
let app: FastifyInstance;
const token = (userId: string, role: 'CUSTOMER' | 'WORKER') => signJwt({ userId, role }, getEnv().JWT_SECRET);
const call = (method: 'GET' | 'POST', url: string, as: string, payload?: object) =>
  app.inject({ method, url, headers: { authorization: `Bearer ${as}` }, ...(payload ? { payload } : {}) });

describe('complaint privacy (real DB)', () => {
  let customer: string, worker: string, complaintId: string, ownId: string, bookingId: string;
  const userIds: string[] = [];
  const secret = 'He took money in cash and was rude';

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const c = await prisma.user.create({
      data: { phone: uniquePhone(), role: 'CUSTOMER', customerProfile: { create: { fullName: 'Privacy Customer', referralCode: uniqueCode('CP') } } },
      include: { customerProfile: true }
    });
    const w = await prisma.user.create({
      data: { phone: uniquePhone(), role: 'WORKER', workerProfile: { create: { fullName: 'Privacy Worker', verificationStatus: 'VERIFIED' } } },
      include: { workerProfile: true }
    });
    userIds.push(c.id, w.id);
    await prisma.workerPaymentMethod.create({ data: { workerId: w.id, type: 'UPI', details: 'privacy@upi', maskedDetails: 'pr***@upi', isDefault: true } });
    customer = token(c.id, 'CUSTOMER');
    worker = token(w.id, 'WORKER');
    const address = await prisma.address.create({
      data: { customerId: c.customerProfile!.id, label: 'HOME', houseFlat: '1', streetArea: 'Test Road', city: 'Gwalior', pincode: '474001', latitude: 26.2183, longitude: 78.1828 }
    });
    const start = new Date(Date.now() - 7_200_000);
    const booking = await prisma.booking.create({
      data: {
        bookingReference: uniqueCode('CPB'), customerId: c.customerProfile!.id, addressId: address.id, workerId: w.workerProfile!.id,
        status: 'COMPLETED', scheduledStartTime: start, scheduledEndTime: new Date(start.getTime() + 3_600_000), subtotalPaise: 50000n, totalPaise: 50000n
      }
    });
    bookingId = booking.id;
    // The job history that used to open the dispute routes to the worker
    await prisma.auditLog.create({
      data: { actorId: w.id, action: 'WORKER_ACCEPTED_JOB', entityType: 'Booking', entityId: bookingId, newState: { workerUserId: w.id } }
    });

    const filed = await call('POST', `/api/v1/bookings/${bookingId}/dispute`, customer, { category: 'WORKER_BEHAVIOR', subject: 'Complaint', description: secret });
    expect(filed.statusCode, filed.body).toBe(201);
    complaintId = filed.json().data.ticketId;

    const own = await call('POST', '/api/v1/worker/support/tickets', worker, { category: 'OTHER', subject: 'My payout', description: 'When is it paid?' });
    expect(own.statusCode, own.body).toBe(201);
    ownId = own.json().data.id;
  }, 60000);

  afterAll(async () => {
    await prisma.workerSupportTicket.deleteMany({ where: { id: { in: [complaintId, ownId].filter(Boolean) } } });
    await prisma.auditLog.deleteMany({ where: { OR: [{ entityId: bookingId }, { actorId: { in: userIds } }] } });
    await prisma.booking.deleteMany({ where: { id: bookingId } });
    await prisma.workerPaymentMethod.deleteMany({ where: { workerId: { in: userIds } } });
    await cleanupCreatedPhones(prisma);
    await app.close();
    await prisma.$disconnect();
  });

  it('keeps the complaint off every worker route', async () => {
    const list = await call('GET', '/api/v1/worker/support/tickets', worker);
    expect(list.json().data.map((t: any) => t.id)).toEqual([ownId]);
    expect(list.body).not.toContain(secret);

    for (const res of [
      await call('GET', `/api/v1/worker/support/tickets/${complaintId}`, worker),
      await call('GET', `/api/v1/worker/support/tickets/${complaintId}/messages`, worker),
      await call('POST', `/api/v1/worker/support/tickets/${complaintId}/messages`, worker, { messageText: 'He is lying' }),
    ]) {
      expect(res.statusCode, res.body).toBe(404);
      expect(res.body).not.toContain(secret);
    }

    const read = await call('GET', `/api/v1/bookings/${bookingId}/disputes`, worker);
    const reply = await call('POST', `/api/v1/bookings/${bookingId}/disputes/${complaintId}/messages`, worker, { messageText: 'He is lying' });
    expect([read.statusCode, reply.statusCode]).toEqual([403, 403]);
    expect(await prisma.workerSupportMessage.count({ where: { ticketId: complaintId, senderRole: { not: 'CUSTOMER' } } })).toBe(0);
  });

  it('keeps the complaint out of the job timeline and the payout hold, which still applies', async () => {
    const job = await call('GET', `/api/v1/worker/jobs/${bookingId}`, worker);
    expect(job.statusCode, job.body).toBe(200);
    expect(job.json().data.timeline.map((t: any) => t.action)).toContain('WORKER_ACCEPTED_JOB');

    const hold = await call('GET', '/api/v1/worker/payouts/eligibility', worker);
    expect(hold.json().data.code, hold.body).toBe('PAYOUT_ON_HOLD');

    for (const body of [job.body, hold.body]) {
      expect(body).not.toContain(complaintId);
      expect(body).not.toContain('Complaint"');
      expect(body).not.toContain(secret);
    }
  });

  it('leaves the customer their complaint and the worker their own ticket', async () => {
    const mine = await call('GET', `/api/v1/bookings/${bookingId}/disputes`, customer);
    expect(mine.json().data.map((t: any) => t.id)).toEqual([complaintId]);
    const more = await call('POST', `/api/v1/bookings/${bookingId}/disputes/${complaintId}/messages`, customer, { messageText: 'Please look' });
    expect(more.statusCode, more.body).toBe(201);

    const own = await call('GET', `/api/v1/worker/support/tickets/${ownId}`, worker);
    expect(own.statusCode, own.body).toBe(200);
    const note = await call('POST', `/api/v1/worker/support/tickets/${ownId}/messages`, worker, { messageText: 'Any update?' });
    expect(note.statusCode, note.body).toBe(201);
  });
});
