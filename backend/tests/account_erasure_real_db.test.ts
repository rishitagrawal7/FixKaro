import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { encryptField } from '../src/utils/data-encryption.js';

/**
 * Deleting an account must leave no personal data anywhere. Every value given to the person is a unique
 * marker, and afterwards every text column of every table is searched for those markers.
 */
describe('Account deletion removes personal data from every table', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const cust = { phone: `+9161${tag}01`, email: `erase.cust.${tag}@example.test`, name: `Erasecust${tag}`, street: `Erasestreet${tag}`, chat: `Erasechat${tag}`, note: `Erasenote${tag}` };
  const work = { phone: `+9161${tag}02`, email: `erase.work.${tag}@example.test`, name: `Erasework${tag}`, account: `99${tag}55501`, doc: `ERASEDOC${tag}`, chat: `Erasereply${tag}` };
  let app: FastifyInstance;
  let custId = ''; let workId = ''; let customerId = ''; let workerProfileId = ''; let bookingId = ''; let addressId = '';
  let custToken = ''; let workToken = '';

  const del = (url: string, token: string) => app.inject({ method: 'DELETE', url, headers: { authorization: `Bearer ${token}` } });
  const post = (url: string, token: string, payload: object = {}) => app.inject({ method: 'POST', url, headers: { authorization: `Bearer ${token}` }, payload });

  async function tablesContaining(marker: string): Promise<string[]> {
    const columns = await prisma.$queryRaw<{ table_name: string; column_name: string }[]>`
      SELECT c.table_name, c.column_name FROM information_schema.columns c
      JOIN information_schema.tables t ON t.table_schema = c.table_schema AND t.table_name = c.table_name AND t.table_type = 'BASE TABLE'
      WHERE c.table_schema = 'public' AND c.data_type IN ('text', 'character varying', 'json', 'jsonb', 'ARRAY')`;
    const found: string[] = [];
    for (const { table_name, column_name } of columns) {
      const [row] = await prisma.$queryRawUnsafe<{ found: boolean }[]>(
        `SELECT EXISTS (SELECT 1 FROM "${table_name}" WHERE "${column_name}"::text ILIKE $1) AS found`, `%${marker}%`,
      );
      if (row.found) found.push(`${table_name}.${column_name}`);
    }
    return found;
  }

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();

    const c = await prisma.user.create({ data: { phone: cust.phone, email: cust.email, role: 'CUSTOMER' } });
    custId = c.id;
    customerId = (await prisma.customerProfile.create({ data: { userId: custId, fullName: cust.name, referralCode: `ER${tag}` } })).id;
    addressId = (await prisma.address.create({ data: { customerId, houseFlat: `Flat ${cust.street}`, streetArea: cust.street, landmark: cust.street, city: 'Gwalior', pincode: '474001', latitude: 26.2183, longitude: 78.1828 } })).id;

    const w = await prisma.user.create({ data: { phone: work.phone, email: work.email, role: 'WORKER' } });
    workId = w.id;
    workerProfileId = (await prisma.workerProfile.create({ data: { userId: workId, fullName: work.name, address: work.name, serviceDescription: work.name, verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE', dateOfBirth: new Date('1990-05-17'), gender: 'Female', city: 'Gwalior', pincode: '474001', currentLat: 26.2183, currentLng: 78.1828, headline: `Headline ${work.name}`, bio: `Bio ${work.name}`, yearsExperience: 9, languages: ['Hindi', 'English'], skillTags: ['wiring'], totalJobs: 12, tier: 'SILVER' } })).id;
    await prisma.webLoginPairing.create({ data: { idHash: `i${tag}`.padEnd(64, '0'), secretHash: 's'.repeat(64), pollHash: 'p'.repeat(64), codeHash: 'c'.repeat(64), creatorIpHash: 'h'.repeat(64), status: 'APPROVED', browserLabel: 'Chrome', locationLabel: 'Gwalior, IN', expiresAt: new Date(Date.now() + 60000), approvedByUserId: custId } });

    custToken = signJwt({ userId: custId, role: 'CUSTOMER' }, getEnv().JWT_SECRET, 3600);
    workToken = signJwt({ userId: workId, role: 'WORKER' }, getEnv().JWT_SECRET, 3600);

    const booking = await prisma.booking.create({
      data: {
        bookingReference: `ER-${tag}`, customerId, addressId, workerId: workerProfileId, status: 'ASSIGNED',
        scheduledStartTime: new Date(), scheduledEndTime: new Date(Date.now() + 3600000), subtotalPaise: 50000n, totalPaise: 50000n,
        cancellationReason: `${cust.note} ${cust.phone}`,
      },
    });
    bookingId = booking.id;
    await prisma.bookingChatMessage.createMany({ data: [
      { bookingId, senderId: custId, senderRole: 'CUSTOMER', messageText: `${cust.chat} call me on ${cust.phone}` },
      { bookingId, senderId: workId, senderRole: 'WORKER', messageText: `${work.chat} I am ${work.name}, ${work.phone}` },
    ] });
    await prisma.refreshToken.create({ data: { userId: custId, tokenHash: `erase-${tag}`, expiresAt: new Date(Date.now() + 3600000) } });
    await prisma.deviceFcmToken.create({ data: { userId: custId, userType: 'CUSTOMER', token: `fcm-${cust.name}` } });
    await prisma.auditLog.create({ data: { actorId: custId, action: 'PROFILE_UPDATED', entityType: 'User', entityId: custId, newState: { fullName: cust.name, phone: cust.phone, email: cust.email } } });
    // A record written by someone else that copied the phone number
    await prisma.auditLog.create({ data: { action: 'ADMIN_NOTE', entityType: 'Misc', entityId: crypto.randomUUID(), newState: { note: `rang ${cust.phone} and ${work.phone.slice(3)}` } } });
    await prisma.workerKycDocument.create({ data: { workerId: workId, documentType: 'AADHAAR', documentNumber: work.doc, documentUrl: `https://files.example.test/${work.doc}.jpg` } });
    await prisma.workerPaymentMethod.create({ data: { workerId: workId, type: 'BANK_ACCOUNT', details: encryptField(work.account), maskedDetails: 'x', accountHolderName: work.name, ifsc: 'HDFC0001234' } });
  }, 60000);

  afterAll(async () => {
    await prisma.bookingChatMessage.deleteMany({ where: { bookingId } });
    await prisma.cashCollection.deleteMany({ where: { bookingId } });
    await prisma.financialLedger.deleteMany({ where: { bookingId } });
    await prisma.cashSettlement.deleteMany({ where: { workerId: workerProfileId } });
    await prisma.supportDispute.deleteMany({ where: { bookingId } });
    await prisma.booking.deleteMany({ where: { id: bookingId } });
    await prisma.address.deleteMany({ where: { id: addressId } });
    await prisma.workerDeletionRequest.deleteMany({ where: { workerId: workId } });
    await prisma.webLoginPairing.deleteMany({ where: { idHash: `i${tag}`.padEnd(64, '0') } });
    await prisma.customerProfile.deleteMany({ where: { id: customerId } });
    await prisma.workerProfile.deleteMany({ where: { id: workerProfileId } });
    await prisma.user.deleteMany({ where: { id: { in: [custId, workId] } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  it('is refused while there is an active booking, job or cash still held, and nothing changes', async () => {
    const customer = await del('/api/v1/profile', custToken);
    expect(customer.statusCode).toBe(400);
    expect(customer.json().error.code).toBe('ACTIVE_BOOKINGS_EXIST');
    const worker = await post('/api/v1/worker/account/deletion-request', workToken);
    expect(worker.statusCode).toBe(400);
    expect(worker.json().error.code).toBe('ACTIVE_JOBS_EXIST');

    await prisma.booking.update({ where: { id: bookingId }, data: { status: 'COMPLETED' } });
    await prisma.cashCollection.create({ data: { bookingId, workerId: workerProfileId, amountPaise: 50000, status: 'CONFIRMED' } });
    const holding = await post('/api/v1/worker/account/deletion-request', workToken);
    expect(holding.statusCode).toBe(400);
    expect(holding.json().error.code).toBe('CASH_DUE');
    expect((await prisma.user.findUniqueOrThrow({ where: { id: workId } })).phone).toBe(work.phone);

    // An open complaint blocks both sides, so neither can wipe the other's evidence
    const dispute = await prisma.supportDispute.create({
      data: { disputeNumber: `DSP-${tag}`, bookingId, customerId, workerId: workerProfileId, reason: `${cust.note} about ${work.name}`, status: 'OPEN' },
    });
    for (const blocked of [await del('/api/v1/profile', custToken), await post('/api/v1/worker/account/deletion-request', workToken)]) {
      expect(blocked.statusCode).toBe(400);
      expect(blocked.json().error.code).toBe('OPEN_COMPLAINT');
    }
    await prisma.supportDispute.update({ where: { id: dispute.id }, data: { status: 'RESOLVED_DISMISSED' } });
    // A longer number that merely contains the phone's digits belongs to someone else
    await prisma.auditLog.create({ data: { action: 'BANK_REFERENCE', entityType: 'Misc', entityId: crypto.randomUUID(), newState: { utr: `77${cust.phone.slice(3)}88` } } });

    await prisma.cashSettlement.create({ data: { workerId: workerProfileId, amountPaise: 50000, method: 'CASH_DEPOSIT', idempotencyKey: `erase-${tag}` } });
  });

  it('customer: every personal detail is gone, sessions are dead, the accounting row stays', async () => {
    const response = await del('/api/v1/profile', custToken);
    expect(response.statusCode, response.body).toBe(200);
    expect(response.json().message).toContain('deleted');

    // The unrelated reference keeps its digits
    const reference = await prisma.auditLog.findFirstOrThrow({ where: { action: 'BANK_REFERENCE' }, orderBy: { createdAt: 'desc' } });
    expect((reference.newState as any).utr).toBe(`77${cust.phone.slice(3)}88`);
    await prisma.auditLog.delete({ where: { id: reference.id } });

    for (const marker of [cust.phone.slice(3), cust.email, cust.name, cust.street, cust.chat, cust.note]) {
      expect(await tablesContaining(marker), marker).toEqual([]);
    }
    expect(await prisma.refreshToken.count({ where: { userId: custId } })).toBe(0);
    // A computer sign-in this customer approved is not kept
    expect(await prisma.webLoginPairing.count({ where: { approvedByUserId: custId } })).toBe(0);
    expect(await prisma.deviceFcmToken.count({ where: { userId: custId } })).toBe(0);
    const booking = await prisma.booking.findUniqueOrThrow({ where: { id: bookingId } });
    expect(booking.totalPaise).toBe(50000n);
    expect((await prisma.address.findUniqueOrThrow({ where: { id: addressId } })).latitude).toBeNull();
    const again = await app.inject({ method: 'GET', url: '/api/v1/profile', headers: { authorization: `Bearer ${custToken}` } });
    expect(again.statusCode).toBe(401);
  }, 120000);

  it('worker: name, phone, documents, bank account and chat are gone; the job and cash rows stay', async () => {
    // Two requests at once: one deletes, the other changes nothing, and one record is kept
    const both = await Promise.all([0, 1].map(() => post('/api/v1/worker/account/deletion-request', workToken, { reason: 'leaving' })));
    const [response, second] = both[0].statusCode === 201 ? both : [both[1], both[0]];
    expect(response.statusCode, response.body).toBe(201);
    expect([400, 401], second.body).toContain(second.statusCode);
    expect(await prisma.workerDeletionRequest.count({ where: { workerId: workId } })).toBe(1);
    expect(response.json().data.status).toBe('COMPLETED');
    // The account is gone, so the same token can ask for nothing more
    expect((await post('/api/v1/worker/account/deletion-request', workToken)).statusCode).toBe(401);

    for (const marker of [work.phone.slice(3), work.email, work.name, work.doc, work.chat, work.account]) {
      expect(await tablesContaining(marker), marker).toEqual([]);
    }
    expect(await prisma.workerPaymentMethod.count({ where: { workerId: workId } })).toBe(0);
    expect(await prisma.workerKycDocument.count({ where: { workerId: workId } })).toBe(0);
    expect(await prisma.cashCollection.count({ where: { bookingId } })).toBe(1);
    expect((await prisma.user.findUniqueOrThrow({ where: { id: workId } })).isActive).toBe(false);

    // Personal and profile details are cleared; the figures the accounts refer to stay
    const profile = await prisma.workerProfile.findUniqueOrThrow({ where: { id: workerProfileId } });
    expect([profile.dateOfBirth, profile.gender, profile.city, profile.pincode, profile.currentLat, profile.currentLng, profile.headline, profile.bio, profile.yearsExperience]).toEqual(Array(9).fill(null));
    expect(profile.languages).toEqual([]);
    expect(profile.skillTags).toEqual([]);
    expect(profile.fullName).toBe('Deleted Professional');
    expect(profile.totalJobs).toBe(12);
    expect(profile.tier).toBe('SILVER');
  }, 120000);
});
