// Payout batches are off in the pilot; these tests cover them switched on
process.env.PAYOUT_BATCHES_ENABLED = 'true';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

/**
 * The admin's "Create Batch" made a hardcoded payout to a made-up worker, and marking a batch paid
 * never reached the workers in it. A batch is now built from what workers asked for.
 */
describe('Pilot e2e: worker payout request to bank file to PAID', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? 'postgresql://localhost/fixkaro_test_b');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  let app: FastifyInstance;
  let maker = ''; let checker = '';
  const users: string[] = []; const batches: string[] = [];
  let held: { id: string; previous: string }[] = [];

  const post = (url: string, token: string, payload: object = {}) =>
    app.inject({ method: 'POST', url: `/api/v1/admin/money-hub/payout-batches${url}`, headers: { authorization: `Bearer ${token}` }, payload });
  const csv = (id: string) =>
    app.inject({ method: 'GET', url: `/api/v1/admin/money-hub/payout-batches/${id}/bank-csv`, headers: { authorization: `Bearer ${checker}` } });
  const create = async () => {
    const res = await post('/create', maker, { reason: 'Weekly payout cycle' });
    if (res.statusCode === 201) batches.push(res.json().data.id);
    return res;
  };
  const worker = async (n: number, details: string | null, extra = {}) => {
    const user = await prisma.user.create({ data: { phone: `+9165${tag}${String(n).padStart(2, '0')}`, role: 'WORKER' } });
    users.push(user.id);
    await prisma.workerProfile.create({
      data: { userId: user.id, fullName: `Payout Worker ${n}`, verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE', ...extra }
    });
    const method = details ? await prisma.workerPaymentMethod.create({
      data: { workerId: user.id, type: details.includes('@') ? 'UPI' : 'BANK_ACCOUNT', details, maskedDetails: 'x', ifsc: details.includes('@') ? null : 'TEST0000001', accountHolderName: `Holder, ${n}` }
    }) : null;
    return prisma.workerPayout.create({ data: { workerId: user.id, amountPaise: BigInt(50000 + n), payoutMethodId: method?.id ?? null } });
  };
  const payout = (id: string) => prisma.workerPayout.findUniqueOrThrow({ where: { id } });

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    for (const n of [90, 91]) {
      const u = await prisma.user.create({ data: { phone: `+9165${tag}${n}`, role: 'ADMIN' } });
      users.push(u.id);
      const token = signJwt({ userId: u.id, role: 'SUPER_ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET, 3600);
      if (n === 90) maker = token; else checker = token;
    }
    // Requests left by other tests would join the batch; set them aside and put them back after
    held = (await prisma.workerPayout.findMany({ where: { status: 'REQUESTED' } })).map((p) => ({ id: p.id, previous: p.status }));
    await prisma.workerPayout.updateMany({ where: { id: { in: held.map((h) => h.id) } }, data: { status: 'CANCELLED' } });
  }, 60000);

  afterAll(async () => {
    await prisma.workerPayout.deleteMany({ where: { workerId: { in: users } } });
    await prisma.workerPayout.updateMany({ where: { id: { in: held.map((h) => h.id) } }, data: { status: 'REQUESTED' } });
    await prisma.payoutBatch.deleteMany({ where: { id: { in: batches } } });
    await prisma.workerPaymentMethod.deleteMany({ where: { workerId: { in: users } } });
    await prisma.workerProfile.deleteMany({ where: { userId: { in: users } } });
    await prisma.auditLog.deleteMany({ where: { actorId: { in: users } } });
    await prisma.user.deleteMany({ where: { id: { in: users } } });
    await app.close();
    await prisma.$disconnect();
  }, 60000);

  it('makes no batch when nobody has asked to be paid', async () => {
    const res = await create();
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('NO_PENDING_PAYOUTS');
  });

  it('batches what workers asked for, pays it once, and shows the worker PAID', async () => {
    const bank = await worker(1, '123456789012');
    const upi = await worker(2, 'test.worker@upi');
    const noBank = await worker(3, null);
    const onHold = await worker(4, '999999999999', { isPayoutHold: true });

    // Two admins at once: every request lands in one batch only
    const [a, b] = await Promise.all([create(), create()]);
    expect([a.statusCode, b.statusCode].sort()).toEqual([201, 400]);
    const batch = (a.statusCode === 201 ? a : b).json().data;
    expect(batch).toMatchObject({ totalAmountPaise: 50001 + 50002, workerCount: 2, status: 'PENDING_APPROVAL' });
    expect(batch.skipped).toEqual(expect.arrayContaining([
      { payoutId: noBank.id, reason: 'NO_BANK_DETAILS' }, { payoutId: onHold.id, reason: 'PAYOUT_ON_HOLD' }
    ]));
    expect((await payout(bank.id)).status).toBe('PROCESSING');
    expect((await payout(noBank.id)).status).toBe('REQUESTED');

    // Nothing leaves before a second admin approves
    const paid = (token: string, utrNumber: string) => post(`/${batch.id}/mark-paid`, token, { utrNumber, reason: 'Bank confirmed' });
    expect((await csv(batch.id)).statusCode).toBe(409);
    expect((await paid(checker, `UTR${tag}1`)).statusCode).toBe(409);
    expect((await post(`/${batch.id}/approve`, maker, { reason: 'Approving my own' })).statusCode).toBe(403);
    expect((await payout(bank.id)).status).toBe('PROCESSING');
    expect((await post(`/${batch.id}/approve`, checker, { reason: 'Checked the list' })).statusCode).toBe(200);

    const file = await csv(batch.id);
    expect(file.statusCode).toBe(200);
    const lines = file.body.trim().split('\n').slice(1).sort();
    expect(lines).toHaveLength(2);
    expect(lines.some((l) => l.includes('"Holder, 1",123456789012,TEST0000001,500.01,NEFT'))).toBe(true);
    expect(lines.some((l) => l.includes('"Holder, 2",test.worker@upi,N/A,500.02,UPI'))).toBe(true);

    const results = await Promise.all([paid(checker, `UTR${tag}2`), paid(checker, `UTR${tag}3`)]);
    expect(results.map((r) => r.statusCode).sort()).toEqual([200, 409]);
    for (const id of [bank.id, upi.id]) {
      const row = await payout(id);
      expect(row.status).toBe('PAID');
      expect(row.providerReference).toMatch(new RegExp(`^UTR${tag}[23]$`));
    }
    expect((await payout(onHold.id)).status).toBe('REQUESTED');
  });

  it('refuses a UTR already used on another batch, and leaves the workers unpaid', async () => {
    const p = await worker(5, '123456789013');
    const batch = (await create()).json().data;
    await post(`/${batch.id}/approve`, checker, { reason: 'Checked the list' });
    const used = (await prisma.payoutBatch.findFirstOrThrow({ where: { utrNumber: { startsWith: `UTR${tag}` } } })).utrNumber;
    const res = await post(`/${batch.id}/mark-paid`, checker, { utrNumber: used, reason: 'Bank confirmed' });
    expect(res.statusCode).toBe(409);
    expect(res.json().error.code).toBe('UTR_DUPLICATE');
    expect((await payout(p.id)).status).toBe('PROCESSING');
    expect((await prisma.payoutBatch.findUniqueOrThrow({ where: { id: batch.id } })).status).toBe('APPROVED');
  });

  it('never lets a name or account run as a spreadsheet formula', async () => {
    const p = await worker(6, '123456789014');
    await prisma.workerPaymentMethod.updateMany({ where: { workerId: p.workerId }, data: { accountHolderName: '=HYPERLINK("http://x")' } });
    const batch = (await create()).json().data;
    await post(`/${batch.id}/approve`, checker, { reason: 'Checked the list' });
    expect((await csv(batch.id)).body).toContain(`"'=HYPERLINK(""http://x"")"`);
  });

  it('a batched payout cannot also be settled by hand, and rejecting the batch frees it', async () => {
    const p = await worker(7, '123456789015');
    const batch = (await create()).json().data;
    const settle = (status: string) => app.inject({
      method: 'PATCH', url: `/api/v1/admin/payouts/${p.id}/status`, headers: { authorization: `Bearer ${checker}` }, payload: { status, reason: 'By hand' }
    });
    for (const status of ['PAID', 'FAILED']) {
      expect((await settle(status)).json().error.code).toBe('IN_PAYOUT_BATCH');
    }
    expect((await payout(p.id)).status).toBe('PROCESSING');
    expect((await post(`/${batch.id}/reject`, checker, { reason: 'Wrong week' })).statusCode).toBe(200);
    expect(await payout(p.id)).toMatchObject({ status: 'REQUESTED', providerReference: null });
    expect((await post(`/${batch.id}/approve`, checker, { reason: 'Too late now' })).statusCode).toBe(409);
    expect((await settle('CANCELLED')).statusCode).toBe(200);
  });

  it('will not approve a batch that pays a worker put on hold since, or batch a bank payout with no IFSC', async () => {
    const p = await worker(8, '123456789016');
    const noIfsc = await worker(9, '123456789017');
    await prisma.workerPaymentMethod.updateMany({ where: { workerId: noIfsc.workerId }, data: { ifsc: null } });
    const batch = (await create()).json().data;
    expect(batch.skipped).toContainEqual({ payoutId: noIfsc.id, reason: 'NO_BANK_DETAILS' });
    await prisma.workerProfile.update({ where: { userId: p.workerId }, data: { isPayoutHold: true } });
    expect((await post(`/${batch.id}/approve`, checker, { reason: 'Checked the list' })).statusCode).toBe(409);
    expect((await prisma.payoutBatch.findUniqueOrThrow({ where: { id: batch.id } })).status).toBe('PENDING_APPROVAL');
  });
});
