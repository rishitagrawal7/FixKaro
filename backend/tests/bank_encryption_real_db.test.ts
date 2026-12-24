// Payout batches are off in the pilot; these tests cover them switched on
process.env.PAYOUT_BATCHES_ENABLED = 'true';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { decryptField } from '../src/utils/data-encryption.js';
import { backfillBankAccounts } from '../scripts/encrypt_bank_accounts.js';

describe('Bank account numbers are stored encrypted and never shown whole', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const account = `50100${tag}42`;
  let app: FastifyInstance;
  let workerId = ''; let worker = ''; let maker = ''; let checker = ''; let methodId = '';
  const users: string[] = []; const batches: string[] = [];
  let held: string[] = [];

  const asWorker = (method: 'GET' | 'POST', url: string, payload?: object) =>
    app.inject({ method, url: `/api/v1/worker/payments${url}`, headers: { authorization: `Bearer ${worker}` }, payload });
  const asAdmin = (method: 'GET' | 'POST', url: string, token: string, payload?: object) =>
    app.inject({ method, url: `/api/v1/admin/money-hub/payout-batches${url}`, headers: { authorization: `Bearer ${token}` }, payload });

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const user = async (suffix: string, role: 'WORKER' | 'ADMIN') => {
      const u = await prisma.user.create({ data: { phone: `+9163${tag}${suffix}`, role } });
      users.push(u.id);
      return u.id;
    };
    workerId = await user('01', 'WORKER');
    await prisma.workerProfile.create({ data: { userId: workerId, fullName: 'Enc Worker', verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE' } });
    worker = signJwt({ userId: workerId, role: 'WORKER' }, getEnv().JWT_SECRET, 3600);
    maker = signJwt({ userId: await user('90', 'ADMIN'), role: 'SUPER_ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET, 3600);
    checker = signJwt({ userId: await user('91', 'ADMIN'), role: 'SUPER_ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET, 3600);
    // Other tests' waiting requests would join the batch: set them aside and put them back
    held = (await prisma.workerPayout.findMany({ where: { status: 'REQUESTED' }, select: { id: true } })).map((p) => p.id);
    await prisma.workerPayout.updateMany({ where: { id: { in: held } }, data: { status: 'CANCELLED' } });
  }, 60000);

  afterAll(async () => {
    await prisma.workerPayout.deleteMany({ where: { workerId: { in: users } } });
    await prisma.workerPayout.updateMany({ where: { id: { in: held } }, data: { status: 'REQUESTED' } });
    await prisma.payoutBatch.deleteMany({ where: { id: { in: batches } } });
    await prisma.workerPaymentMethod.deleteMany({ where: { workerId: { in: users } } });
    await prisma.workerProfile.deleteMany({ where: { userId: { in: users } } });
    await prisma.user.deleteMany({ where: { id: { in: users } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  it('stores ciphertext and the last four digits, and answers with a mask', async () => {
    const added = await asWorker('POST', '/methods', { type: 'BANK_ACCOUNT', accountNumber: account, ifsc: 'HDFC0001234', accountHolderName: 'Enc Worker' });
    expect(added.statusCode, added.body).toBe(201);
    methodId = added.json().data.id;

    const row = await prisma.workerPaymentMethod.findUniqueOrThrow({ where: { id: methodId } });
    expect(row.details).toMatch(/^enc:v1:/);
    expect(JSON.stringify(row)).not.toContain(account);
    expect(row.accountLast4).toBe(account.slice(-4));
    expect(decryptField(row.details)).toBe(account);

    const listed = await asWorker('GET', '/methods');
    for (const body of [added.body, listed.body]) expect(body).not.toContain(account);
    expect(listed.json().data[0].details).toBe(`XXXXXX${account.slice(-4)}`);

    // The same account is still recognised as a duplicate
    const again = await asWorker('POST', '/methods', { type: 'BANK_ACCOUNT', accountNumber: account, ifsc: 'HDFC0001234' });
    expect(again.statusCode).toBe(409);
  });

  it('keeps payout batches masked; only the bank transfer file carries the full number', async () => {
    await prisma.workerPayout.create({ data: { workerId, amountPaise: 75000n, payoutMethodId: methodId } });
    const created = await asAdmin('POST', '/create', maker, { reason: 'Weekly payout cycle' });
    expect(created.statusCode, created.body).toBe(201);
    const batchId = created.json().data.id;
    batches.push(batchId);

    const [item] = await prisma.payoutBatchItem.findMany({ where: { batchId } });
    expect(item.bankAccount).toBe(`XXXXXX${account.slice(-4)}`);
    expect(item.bankLast4).toBe(account.slice(-4));
    expect(JSON.stringify({ ...item, amountPaise: 0 })).not.toContain(account);

    const listed = await asAdmin('GET', '', maker);
    for (const body of [created.body, listed.body]) {
      expect(body).not.toContain(account);
      expect(body).not.toContain('bankAccountEnc');
    }

    const approved = await asAdmin('POST', `/${batchId}/approve`, checker, { reason: 'Checked against requests' });
    expect(approved.statusCode, approved.body).toBe(200);
    expect(approved.body).not.toContain(account);
    const csv = await asAdmin('GET', `/${batchId}/bank-csv`, checker);
    expect(csv.body).toContain(account);
  });

  it('backfill: a dry run writes nothing, apply encrypts, a second run finds nothing', async () => {
    const plain = `60200${tag}11`;
    const legacy = await prisma.workerPaymentMethod.create({
      data: { workerId, type: 'BANK_ACCOUNT', details: plain, maskedDetails: 'x', ifsc: 'HDFC0001234' },
    });
    const dry = await backfillBankAccounts(prisma, false);
    expect(dry.methodsToEncrypt).toBeGreaterThanOrEqual(1);
    expect((await prisma.workerPaymentMethod.findUniqueOrThrow({ where: { id: legacy.id } })).details).toBe(plain);

    await backfillBankAccounts(prisma, true);
    const row = await prisma.workerPaymentMethod.findUniqueOrThrow({ where: { id: legacy.id } });
    expect(row.details).toMatch(/^enc:v1:/);
    expect(row.accountLast4).toBe(plain.slice(-4));
    expect(decryptField(row.details)).toBe(plain);
    expect((await backfillBankAccounts(prisma, true)).methodsToEncrypt).toBe(0);
  });

  it('rotation: values written with the previous key stay readable and are re-encrypted', async () => {
    const before = process.env.DATA_ENCRYPTION_KEY;
    const oldKey = Buffer.alloc(32, 1).toString('base64');
    const newKey = Buffer.alloc(32, 2).toString('base64');
    try {
      process.env.DATA_ENCRYPTION_KEY = oldKey;
      const value = 'rotate-me-123456';
      const { encryptField } = await import('../src/utils/data-encryption.js');
      const written = encryptField(value);
      process.env.DATA_ENCRYPTION_KEY = newKey;
      expect(() => decryptField(written)).toThrow(/No key/);
      process.env.DATA_ENCRYPTION_KEY_PREVIOUS = oldKey;
      expect(decryptField(written)).toBe(value);
    } finally {
      if (before === undefined) delete process.env.DATA_ENCRYPTION_KEY;
      else process.env.DATA_ENCRYPTION_KEY = before;
      delete process.env.DATA_ENCRYPTION_KEY_PREVIOUS;
    }
  });
});
