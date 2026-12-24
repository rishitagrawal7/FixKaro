import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import fs from 'node:fs/promises';
import path from 'node:path';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { consumeDbRateLimit } from '../src/services/rate-limit.service.js';
import { DEV_UPLOADS_DIR } from '../src/services/file-storage.service.js';
import { retryPendingFileDeletions } from '../src/services/account-erasure.service.js';

/** Two people who signed in by OTP must both be able to delete; files go only once the rows are gone. */
describe('Account deletion: order, retries and uploaded files', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const made: { userIds: string[]; customerIds: string[]; workerIds: string[]; bookingIds: string[] } = { userIds: [], customerIds: [], workerIds: [], bookingIds: [] };
  let app: FastifyInstance;
  let n = 0;

  /** A file in the development upload folder, and the URL the API stores for it. */
  async function file(folder: string): Promise<{ url: string; disk: string }> {
    const rel = `${folder}/${tag}-${++n}.jpg`;
    const disk = path.resolve(DEV_UPLOADS_DIR, rel);
    await fs.mkdir(path.dirname(disk), { recursive: true });
    await fs.writeFile(disk, 'x');
    return { disk, url: `http://127.0.0.1:${getEnv().PORT}/dev/uploads/${rel}` };
  }
  const exists = (disk: string) => fs.access(disk).then(() => true, () => false);

  async function person(role: 'CUSTOMER' | 'WORKER') {
    const phone = `+9162${tag}${String(++n).padStart(2, '0')}`;
    const user = await prisma.user.create({ data: { phone, role } });
    made.userIds.push(user.id);
    // What an OTP sign-in leaves behind
    for (const key of [`otp:req:phone:${phone}`, `otp:verify:phone:${phone}`]) await consumeDbRateLimit(prisma, key, 10, 600000);
    let customerId = ''; let workerId = '';
    if (role === 'CUSTOMER') {
      customerId = (await prisma.customerProfile.create({ data: { userId: user.id, fullName: `Del ${tag} ${n}`, referralCode: `DL${tag}${n}` } })).id;
      made.customerIds.push(customerId);
    } else {
      workerId = (await prisma.workerProfile.create({ data: { userId: user.id, fullName: `Delw ${tag} ${n}`, verificationStatus: 'VERIFIED' } })).id;
      made.workerIds.push(workerId);
    }
    return { id: user.id, phone, customerId, workerId, token: signJwt({ userId: user.id, role }, getEnv().JWT_SECRET, 3600) };
  }

  async function booking(customerId: string, workerId: string | null, status: string) {
    const address = await prisma.address.create({ data: { customerId, houseFlat: '1', streetArea: 'Road', city: 'Gwalior', pincode: '474001' } });
    const row = await prisma.booking.create({
      data: {
        bookingReference: `DL-${tag}-${++n}`, customerId, addressId: address.id, workerId, status: status as any,
        scheduledStartTime: new Date(), scheduledEndTime: new Date(Date.now() + 3600000), subtotalPaise: 50000n, totalPaise: 50000n,
      },
    });
    made.bookingIds.push(row.id);
    return row.id;
  }

  const del = (token: string) => app.inject({ method: 'DELETE', url: '/api/v1/profile', headers: { authorization: `Bearer ${token}` } });
  const workerDel = (token: string) => app.inject({ method: 'POST', url: '/api/v1/worker/account/deletion-request', headers: { authorization: `Bearer ${token}` }, payload: {} });

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
  });

  afterAll(async () => {
    await prisma.workerSupportMessage.deleteMany({ where: { senderId: { in: made.userIds } } });
    await prisma.workerSupportTicket.deleteMany({ where: { workerId: { in: [...made.userIds, ...made.workerIds] } } });
    await prisma.workerJobProof.deleteMany({ where: { bookingId: { in: made.bookingIds } } });
    await prisma.cashCollection.deleteMany({ where: { bookingId: { in: made.bookingIds } } });
    await prisma.bookingChatMessage.deleteMany({ where: { bookingId: { in: made.bookingIds } } });
    await prisma.booking.deleteMany({ where: { id: { in: made.bookingIds } } });
    await prisma.address.deleteMany({ where: { customerId: { in: made.customerIds } } });
    await prisma.workerDeletionRequest.deleteMany({ where: { workerId: { in: made.userIds } } });
    await prisma.auditLog.deleteMany({ where: { entityId: { in: made.userIds } } });
    await prisma.customerProfile.deleteMany({ where: { id: { in: made.customerIds } } });
    await prisma.workerProfile.deleteMany({ where: { id: { in: made.workerIds } } });
    await prisma.user.deleteMany({ where: { id: { in: made.userIds } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  it('a second person who signed in by OTP can delete after the first', async () => {
    const first = await person('CUSTOMER');
    const second = await person('CUSTOMER');
    const photo = await file('chat');
    const bookingId = await booking(second.customerId, null, 'COMPLETED');
    await prisma.bookingChatMessage.create({ data: { bookingId, senderId: second.id, senderRole: 'CUSTOMER', messageText: 'hi', attachmentUrl: photo.url } });

    const one = await del(first.token);
    expect(one.statusCode, one.body).toBe(200);
    const two = await del(second.token);
    expect(two.statusCode, two.body).toBe(200);
    expect(await exists(photo.disk)).toBe(false);
    expect(await prisma.rateLimitRecord.count({ where: { key: { contains: second.phone.slice(3) } } })).toBe(0);
  }, 120000);

  it('a deletion that fails part-way keeps the account and every file, and works when retried', async () => {
    const customer = await person('CUSTOMER');
    const photo = await file('chat');
    const bookingId = await booking(customer.customerId, null, 'COMPLETED');
    await prisma.bookingChatMessage.create({ data: { bookingId, senderId: customer.id, senderRole: 'CUSTOMER', messageText: 'hi', attachmentUrl: photo.url } });
    await prisma.$executeRawUnsafe(`CREATE OR REPLACE FUNCTION del_fail_${tag}() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN
      IF NEW.action = 'ACCOUNT_ERASED' AND NEW.entity_id = '${customer.id}' THEN RAISE EXCEPTION 'forced'; END IF; RETURN NEW; END $$`);
    await prisma.$executeRawUnsafe(`CREATE TRIGGER del_fail_${tag} BEFORE INSERT ON audit_logs FOR EACH ROW EXECUTE FUNCTION del_fail_${tag}()`);
    try {
      expect((await del(customer.token)).statusCode).toBeGreaterThanOrEqual(500);
    } finally {
      await prisma.$executeRawUnsafe(`DROP TRIGGER del_fail_${tag} ON audit_logs`);
      await prisma.$executeRawUnsafe(`DROP FUNCTION del_fail_${tag}()`);
    }
    expect((await prisma.user.findUniqueOrThrow({ where: { id: customer.id } })).isActive).toBe(true);
    expect(await exists(photo.disk)).toBe(true);
    expect((await del(customer.token)).statusCode).toBe(200);
    expect(await exists(photo.disk)).toBe(false);
  }, 120000);

  it('a file that storage cannot delete is remembered and removed by a later retry', async () => {
    const customer = await person('CUSTOMER');
    const photo = await file('chat');
    const bookingId = await booking(customer.customerId, null, 'COMPLETED');
    await prisma.bookingChatMessage.create({ data: { bookingId, senderId: customer.id, senderRole: 'CUSTOMER', messageText: 'hi', attachmentUrl: photo.url } });
    // A folder where the file was: removing it fails until it is a file again
    await fs.rm(photo.disk);
    await fs.mkdir(path.join(photo.disk, 'inner'), { recursive: true });

    const response = await del(customer.token);
    expect(response.statusCode, response.body).toBe(200);
    const pending = () => prisma.auditLog.count({ where: { entityId: customer.id, action: 'ACCOUNT_ERASURE_FILES_PENDING' } });
    expect(await pending()).toBe(1);

    await fs.rm(photo.disk, { recursive: true });
    await fs.writeFile(photo.disk, 'x');
    await retryPendingFileDeletions(prisma);
    await retryPendingFileDeletions(prisma);
    expect(await exists(photo.disk)).toBe(false);
    expect(await pending()).toBe(0);
  }, 120000);

  it('customer: photos of their home and review photos are deleted; an open booking keeps everything', async () => {
    const customer = await person('CUSTOMER');
    const worker = await person('WORKER');
    const home = await file(`worker-proof`);
    const bookingId = await booking(customer.customerId, worker.workerId, 'ASSIGNED');
    await prisma.workerJobProof.create({ data: { bookingId, workerId: worker.id, fileUrl: home.url } });

    const refused = await del(customer.token);
    expect(refused.statusCode).toBe(400);
    expect(refused.json().error.code).toBe('ACTIVE_BOOKINGS_EXIST');
    expect(await exists(home.disk)).toBe(true);

    await prisma.booking.update({ where: { id: bookingId }, data: { status: 'COMPLETED' } });
    expect((await del(customer.token)).statusCode).toBe(200);
    expect(await exists(home.disk)).toBe(false);
    expect(await prisma.workerJobProof.count({ where: { bookingId } })).toBe(0);
  }, 120000);

  it('worker: support photos are deleted; an open job or unsettled cash keeps everything', async () => {
    const customer = await person('CUSTOMER');
    const worker = await person('WORKER');
    const inTicket = await file('support-tickets');
    const inMessage = await file('support-tickets');
    const ticket = await prisma.workerSupportTicket.create({
      data: { workerId: worker.id, subject: 'Help', description: `see ${inTicket.url}`, category: 'OTHER', status: 'RESOLVED' },
    });
    await prisma.workerSupportMessage.create({ data: { ticketId: ticket.id, senderId: worker.id, senderRole: 'WORKER', messageText: `photo: ${inMessage.url}` } });
    const bookingId = await booking(customer.customerId, worker.workerId, 'ASSIGNED');

    const open = await workerDel(worker.token);
    expect(open.json().error.code).toBe('ACTIVE_JOBS_EXIST');
    await prisma.booking.update({ where: { id: bookingId }, data: { status: 'COMPLETED' } });
    await prisma.cashCollection.create({ data: { bookingId, workerId: worker.workerId, amountPaise: 50000, status: 'CONFIRMED' } });
    const holding = await workerDel(worker.token);
    expect(holding.statusCode).toBe(400);
    expect(holding.json().error.code).toBe('CASH_DUE');
    expect(await exists(inTicket.disk)).toBe(true);

    await prisma.cashCollection.deleteMany({ where: { bookingId } });
    const done = await workerDel(worker.token);
    expect(done.statusCode, done.body).toBeLessThan(300);
    expect(await exists(inTicket.disk)).toBe(false);
    expect(await exists(inMessage.disk)).toBe(false);
  }, 120000);
});
