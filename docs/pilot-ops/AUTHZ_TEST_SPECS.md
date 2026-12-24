# Test specs for the P0/P1 authorization findings

2026-12-24, `origin/main` 52b5ca5 (no backend change since the audit at 50def94). For **Agent 2**. IDs match `AUTHZ_MATRIX.md` (PR #105). The code blocks, joined in order, type-check clean (`tsc --noEmit`, scratch copy of `main`, Prisma client from the local checkout). **No test has been run**: "today" is predicted from the source. Adapt names and messages; do not weaken the database assertions.

## How to run

- One file, `backend/tests/authz_p0p1_real_db.test.ts`, real PostgreSQL, database `fixkaro_test_b` only.
- `vitest.config.ts` already sets `fileParallelism: false`. **Never run a second vitest process on `fixkaro_test_b` at the same time.**
- **[SERIAL]** = reads or changes rows shared by the whole database (platform limits, waiting payouts, flags). Use `it.sequential` and leave shared values as found.
- Confirm `DATABASE_URL` is local without printing it, then `npx vitest run tests/authz_p0p1_real_db.test.ts`.

Helpers used: `tests/helpers/unique-values.ts` (`uniquePhone`, `uniqueCode`, `cleanupCreatedPhones`), `src/utils/test-db-guard.ts` (`assertAllowedTestDatabase`), `src/utils/crypto.ts` (`signJwt`), `src/app.ts` (`buildApp`). Role fixtures follow `tests/admin/item5_role_route_matrix.test.ts`; booking and money fixtures follow `tests/cash_payout_integrity.test.ts`.

## Shared setup (paste once)

```ts
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { getPlatformControls } from '../src/services/platform-control.service.js';
import { getWorkerBalance } from '../src/services/worker-balance.service.js';
import { uniqueCode, uniquePhone, cleanupCreatedPhones } from './helpers/unique-values.js';

assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
const prisma = new PrismaClient();
let app: FastifyInstance;
let seq = 0;
const run = Date.now();
const userIds: string[] = [];
type Who = { id: string; profileId: string; token: string };

async function customer(): Promise<Who & { addressId: string }> {
  const u = await prisma.user.create({
    data: { phone: uniquePhone(), role: 'CUSTOMER', customerProfile: { create: { fullName: 'Authz Customer', referralCode: uniqueCode('AZ') } } },
    include: { customerProfile: true }
  });
  userIds.push(u.id);
  const a = await prisma.address.create({
    data: { customerId: u.customerProfile!.id, label: 'HOME', houseFlat: '1', streetArea: 'Test Road', city: 'Gwalior', pincode: '474001', latitude: 26.2183, longitude: 78.1828 }
  });
  return { id: u.id, profileId: u.customerProfile!.id, addressId: a.id, token: signJwt({ userId: u.id, role: 'CUSTOMER' }, getEnv().JWT_SECRET) };
}

async function worker(selectedServices: string[] = []): Promise<Who> {
  const u = await prisma.user.create({
    data: { phone: uniquePhone(), role: 'WORKER', workerProfile: { create: { fullName: 'Authz Worker', verificationStatus: 'VERIFIED', selectedServices } } },
    include: { workerProfile: true }
  });
  userIds.push(u.id);
  await prisma.workerPaymentMethod.create({ data: { workerId: u.id, type: 'UPI', details: 'authz@upi', maskedDetails: 'au***@upi', isDefault: true } });
  return { id: u.id, profileId: u.workerProfile!.id, token: signJwt({ userId: u.id, role: 'WORKER' }, getEnv().JWT_SECRET) };
}

/** STAFF/ADMIN account with one preset role, so it is NOT the founder. */
async function staff(preset: 'STAFF' | 'OPS' | 'FINANCE' | 'CONTENT' | 'ADMIN') {
  const role = preset === 'ADMIN' ? 'ADMIN' : 'STAFF';
  const u = await prisma.user.create({ data: { phone: uniquePhone(), role } });
  userIds.push(u.id);
  const au = await prisma.adminUser.create({ data: { userId: u.id, fullName: `Authz ${preset}`, department: 'Ops' } });
  const r = await prisma.role.upsert({ where: { name: preset }, update: {}, create: { name: preset, description: `${preset} role` } });
  await prisma.adminUserRole.create({ data: { adminUserId: au.id, roleId: r.id } });
  return { id: u.id, token: signJwt({ userId: u.id, role: preset, isSuperAdmin: false }, getEnv().JWT_SECRET) };
}

/** ADMIN with no AdminUser row is the founder. */
async function founderUser() {
  const u = await prisma.user.create({ data: { phone: uniquePhone(), role: 'ADMIN' } });
  userIds.push(u.id);
  return { id: u.id, token: signJwt({ userId: u.id, role: 'SUPER_ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET) };
}

const bookingIds: string[] = [];
async function booking(c: Awaited<ReturnType<typeof customer>>, w: Who, status: any, totalPaise = 50000n) {
  const start = new Date(run + ++seq * 3_600_000);
  const b = await prisma.booking.create({
    data: {
      bookingReference: `AZ${run}-${seq}`, customerId: c.profileId, addressId: c.addressId, workerId: w.profileId, status,
      scheduledStartTime: start, scheduledEndTime: new Date(start.getTime() + 3_600_000), subtotalPaise: totalPaise, totalPaise
    }
  });
  bookingIds.push(b.id);
  return b;
}
const captured = (bookingId: string, amountPaise = 50000n, status: any = 'CAPTURED') =>
  prisma.payment.create({
    data: { bookingId, amountPaise, status, gateway: 'RAZORPAY', gatewayOrderId: `order_az_${run}_${++seq}`, gatewayPaymentId: `pay_az_${run}_${seq}` }
  });
const earn = (bookingId: string, amountPaise = 50000n) =>
  prisma.financialLedger.create({ data: { bookingId, accountType: 'WORKER_EARNING', entryType: 'CREDIT', amountPaise } });

const call = (method: 'GET' | 'POST' | 'PATCH', url: string, token: string, payload?: object) =>
  app.inject({ method, url, headers: { authorization: `Bearer ${token}` }, ...(payload ? { payload } : {}) });
const one = (id: string) => prisma.booking.findUniqueOrThrow({ where: { id } });
const available = async (workerUserId: string) => (await getWorkerBalance(prisma, workerUserId)).availableBalancePaise;

let c: Awaited<ReturnType<typeof customer>>;
let w1: Who, w2: Who;
let founder: { id: string; token: string };

beforeAll(async () => { app = buildApp(prisma); await app.ready(); }, 60000);
beforeEach(async () => { c = await customer(); w1 = await worker(); w2 = await worker(); founder = await founderUser(); });

afterAll(async () => {
  const workerIds = userIds;
  const profiles = await prisma.workerProfile.findMany({ where: { userId: { in: userIds } }, select: { id: true } });
  await prisma.payoutBatchItem.deleteMany({ where: { workerId: { in: workerIds } } }).catch(() => {});
  await prisma.workerSupportTicket.deleteMany({ where: { workerId: { in: workerIds } } }).catch(() => {});
  await prisma.workerPayout.deleteMany({ where: { workerId: { in: workerIds } } });
  await prisma.financialLedgerEntry.deleteMany({ where: { bookingId: { in: bookingIds } } }).catch(() => {});
  await prisma.financialLedger.deleteMany({ where: { bookingId: { in: bookingIds } } });
  await prisma.paymentRefund.deleteMany({ where: { bookingId: { in: bookingIds } } });
  await prisma.payment.deleteMany({ where: { bookingId: { in: bookingIds } } }).catch(() => {});
  await prisma.auditLog.deleteMany({ where: { OR: [{ entityId: { in: bookingIds } }, { actorId: { in: userIds } }] } });
  await prisma.booking.deleteMany({ where: { id: { in: bookingIds } } }).catch(() => {});
  await prisma.workerPaymentMethod.deleteMany({ where: { workerId: { in: workerIds } } });
  await prisma.workerProfile.deleteMany({ where: { id: { in: profiles.map((p) => p.id) } } }).catch(() => {});
  await cleanupCreatedPhones(prisma);
  await app.close();
  await prisma.$disconnect();
});
```

Shared `roles` rows are upserted and never deleted. Cleanup is best effort: add any child table the run complains about.

---

## M1 (P0) Staff refunds a finished job by forcing it open [SERIAL]

Change: `controllers/bookings-command-center.controller.ts:861` (force), `:722` (cancel), `:1167` (bulk). Founder limit: `services/refund-approval.service.ts:17`.

```ts
it.sequential('M1: a finished job cannot be forced open and refunded', async () => {
  const s = await staff('STAFF');
  const b = await booking(c, w1, 'COMPLETED');
  await captured(b.id);
  const base = `/api/v1/admin/bookings-center/${b.id}`;

  const forced = await call('POST', `${base}/force-status`, s.token, { targetStatus: 'ASSIGNED', reason: 'abc' });
  expect(forced.statusCode, forced.body).toBe(409);            // today 200
  const cancel = await call('POST', `${base}/cancel`, s.token, { reason: 'xx' });
  expect(cancel.statusCode).toBe(400);                          // TERMINAL_STATE; today 200
  const bulk = await call('POST', '/api/v1/admin/bookings-center/bulk-actions', s.token,
    { bookingIds: [b.id], action: 'FORCE_STATUS', targetStatus: 'ASSIGNED', reason: 'xx' });
  expect(bulk.statusCode).toBeLessThan(500);
  expect((await one(b.id)).status).toBe('COMPLETED');
  expect(await prisma.paymentRefund.count({ where: { bookingId: b.id } })).toBe(0);
});

it.sequential('M1 control: staff still cancels an open job and it is refunded', async () => {
  const s = await staff('STAFF');
  const b = await booking(c, w1, 'ASSIGNED', 1000n);            // well under any founder limit
  await captured(b.id, 1000n);
  const res = await call('POST', `/api/v1/admin/bookings-center/${b.id}/cancel`, s.token, { reason: 'customer asked' });
  expect(res.statusCode, res.body).toBe(200);
  expect((await one(b.id)).status).toBe('CANCELLED');
  expect(await prisma.paymentRefund.count({ where: { bookingId: b.id } })).toBe(1);
});
```

[[DECIDE]] May the founder still reopen a COMPLETED job? Does staff cancellation above the refund limit need founder approval (as admin refunds do), or is it refused? Add that case after deciding.

## M2 Payout status has no state guard

Change: `controllers/admin.controller.ts:2548` (unconditional update near `:2608`). Copy the rules of `updateWorkerPayoutStatusHandler` (`controllers/worker.controller.ts:3099`).

```ts
it('M2: a PAID payout cannot be failed and requested again', async () => {
  const f = await staff('FINANCE');
  await earn((await booking(c, w1, 'COMPLETED')).id);
  const p = await prisma.workerPayout.create({ data: { workerId: w1.id, amountPaise: 50000n, status: 'PAID' } });
  for (const status of ['FAILED', 'CANCELLED', 'PROCESSING']) {
    const res = await call('PATCH', `/api/v1/admin/payouts/${p.id}/status`, f.token, { status, reason: 'x' });
    expect([400, 409], `${status} ${res.body}`).toContain(res.statusCode);   // today 200
  }
  expect((await prisma.workerPayout.findUniqueOrThrow({ where: { id: p.id } })).status).toBe('PAID');
  expect(await available(w1.id)).toBe(0);                                   // today 50000 after FAILED
});

it('M2 control: finance still completes a waiting payout, once', async () => {
  const f = await staff('FINANCE');
  const p = await prisma.workerPayout.create({ data: { workerId: w1.id, amountPaise: 10000n, status: 'PROCESSING' } });
  const patch = (status: string) => call('PATCH', `/api/v1/admin/payouts/${p.id}/status`, f.token, { status, reason: 'bank' });
  const both = await Promise.all([patch('PAID'), patch('FAILED')]);
  expect(both.filter((r) => r.statusCode === 200)).toHaveLength(1);          // today 2
});
```

`tests/item1_pilot_critical_mutations_smoke.test.ts` walks FAILED → PROCESSING → PAID; change it to use a new payout. [[DECIDE]] Is a bank UTR compulsory for PAID on this route (it has no UTR field today)?

## M4 Payments marked paid or failed without proof

Change: `controllers/money-hub.controller.ts:1314` (mark-paid), `:1363` (mark-failed), `:1406` (verify-gateway); `routes/admin.routes.ts:4540` override (MARK_PAID, MARK_UNPAID). `backend-contracts-1` already fixes verify-gateway with the codes used below.

```ts
it('M4: nothing becomes CAPTURED without the gateway, and finished states stay', async () => {
  const f = await staff('FINANCE');
  const admin = await staff('ADMIN');
  const mk = async (status: any) => { const b = await booking(c, w1, 'ASSIGNED'); return { b, p: await captured(b.id, 50000n, status) }; };
  const money = (id: string, action: string) => call('POST', `/api/v1/admin/money-hub/payments/${id}/${action}`, f.token, { reason: 'authz test' });
  const status = async (id: string) => (await prisma.payment.findUniqueOrThrow({ where: { id } })).status;

  const failed = await mk('FAILED');
  expect((await money(failed.p.id, 'verify-gateway')).statusCode).toBe(409);  // today 200
  expect(await status(failed.p.id)).toBe('FAILED');

  const refunded = await mk('REFUNDED');
  expect((await money(refunded.p.id, 'mark-paid')).statusCode).toBe(409);     // today 200
  const o = await call('POST', `/api/v1/admin/bookings/${refunded.b.id}/override`, admin.token, { action: 'MARK_PAID', reason: 'authz test' });
  expect([400, 409]).toContain(o.statusCode);                                 // today 200
  expect(await status(refunded.p.id)).toBe('REFUNDED');

  const paid = await mk('CAPTURED');
  expect((await money(paid.p.id, 'mark-failed')).statusCode).toBe(409);       // today 200
  expect(await status(paid.p.id)).toBe('CAPTURED');
});

it('M4 control: finance still records a payment that is waiting', async () => {
  const f = await staff('FINANCE');
  const p = await captured((await booking(c, w1, 'ASSIGNED')).id, 50000n, 'CREATED');
  const res = await call('POST', `/api/v1/admin/money-hub/payments/${p.id}/mark-paid`, f.token, { reason: 'authz test' });
  expect(res.statusCode, res.body).toBe(200);
  expect((await prisma.payment.findUniqueOrThrow({ where: { id: p.id } })).status).toBe('CAPTURED');
});
```

[[DECIDE]] Should a manual mark-paid of a gateway payment need a second person?

## M5 Founder refund limit is per click, not per payment [SERIAL]

Change: `controllers/admin.controller.ts:2341` (call `refundNeedsFounder` with the amount already refunded); `controllers/money-hub.controller.ts:428` and `:522` (`backend-journey-1` fixes these two). The existing rule in `refundNeedsFounder` is cumulative.

```ts
it.sequential('M5: two refunds cannot add up past the founder limit', async () => {
  const admin = await staff('ADMIN');
  const L = BigInt((await getPlatformControls(prisma)).refundApprovalLimitPaise);
  const b = await booking(c, w1, 'COMPLETED', L * 2n);
  const p = await captured(b.id, L * 2n);
  const refund = (token: string) => call('POST', `/api/v1/admin/payments/${p.id}/refund`, token, { amountPaise: Number(L), reason: 'authz test' });

  expect((await refund(admin.token)).statusCode).toBe(200);
  const second = await refund(admin.token);
  expect(second.statusCode, second.body).toBe(202);                     // today 200
  const done = await prisma.paymentRefund.aggregate({ where: { paymentId: p.id, status: 'PROCESSED' }, _sum: { amountPaise: true } });
  expect(done._sum.amountPaise).toBe(L);                                // today 2L
});

it.sequential('M5: a limited admin cannot approve an over-limit Money Hub refund; the founder can', async () => {
  const admin = await staff('ADMIN');
  const L = BigInt((await getPlatformControls(prisma)).refundApprovalLimitPaise);
  const b = await booking(c, w1, 'COMPLETED', L * 2n);
  const p = await captured(b.id, L * 2n);
  const r = await prisma.paymentRefund.create({
    data: { paymentId: p.id, bookingId: b.id, customerId: c.profileId, amountPaise: L + 100n, status: 'PENDING_APPROVAL', requesterId: 'someone-else' }
  });
  const approve = (token: string) => call('POST', `/api/v1/admin/money-hub/refunds/${r.id}/approve`, token, { decision: 'APPROVE', reason: 'authz test' });
  expect((await approve(admin.token)).statusCode).toBe(403);            // today 200
  expect((await prisma.paymentRefund.findUniqueOrThrow({ where: { id: r.id } })).status).toBe('PENDING_APPROVAL');
  expect((await approve(founder.token)).statusCode).toBe(200);          // control
});
```

## M6 Live price changed without price approval

Change: `controllers/catalog-pricing.controller.ts:271` (also `:201` create, `:540` area price), `controllers/admin.controller.ts:1307` (`PATCH /admin/services/:id`, `routes/admin.routes.ts:511`); module map `routes/admin.routes.ts:164`. The approval rule to reuse is in `updateServicePriceHandler` (`admin.controller.ts` about `:1412-1500`): non-founder, change over 25% or over the limit → 202.

```ts
it('M6: content cannot price; an admin price drop waits for approval; the founder still can', async () => {
  const content = await staff('CONTENT');
  const admin = await staff('ADMIN');
  const cat = await prisma.serviceCategory.create({ data: { name: uniqueCode('AZC'), slug: uniqueCode('azc') } });
  const svc = await prisma.service.create({ data: { categoryId: cat.id, title: 'Authz service', basePricePaise: 50000n } });
  const price = async () => (await prisma.service.findUniqueOrThrow({ where: { id: svc.id } })).basePricePaise;
  try {
    for (const url of [`/api/v1/admin/catalog/services/${svc.id}`, `/api/v1/admin/services/${svc.id}`]) {
      expect((await call('PATCH', url, content.token, { basePricePaise: 100 })).statusCode, url).toBe(403);  // today 200 on catalog
      expect((await call('PATCH', url, admin.token, { basePricePaise: 100 })).statusCode, url).toBe(202);    // today 200
      expect(await price()).toBe(50000n);
    }
    expect((await call('PATCH', `/api/v1/admin/catalog/services/${svc.id}`, content.token, { title: 'New words' })).statusCode).toBe(200);
    expect((await call('PATCH', `/api/v1/admin/catalog/services/${svc.id}`, founder.token, { basePricePaise: 60000 })).statusCode).toBe(200);
    expect(await price()).toBe(60000n);
  } finally {
    await prisma.platformRuleDefinition.deleteMany({ where: { conditionJson: { contains: svc.id } } });
    await prisma.servicePriceHistory.deleteMany({ where: { serviceId: svc.id } });
    await prisma.service.delete({ where: { id: svc.id } });
    await prisma.serviceCategory.delete({ where: { id: cat.id } });
  }
});
```

[[DECIDE]] May CONTENT change any price at all? The test assumes no (it has no `pricing:edit`).

## M8 Hand-made payout batch never reduces the balance [SERIAL]

Change: `controllers/money-hub.controller.ts:575-650` (the `items` branch).

```ts
it.sequential('M8: a manual batch cannot pay money twice', async () => {
  const a = await staff('FINANCE'), b2 = await staff('FINANCE');
  await earn((await booking(c, w1, 'COMPLETED')).id);
  const base = '/api/v1/admin/money-hub/payout-batches';
  const made = await call('POST', `${base}/create`, a.token,
    { items: [{ workerId: w1.id, workerName: 'x', amountPaise: 50000, bankAccount: '123456789', ifscCode: 'TEST0000001' }], reason: 'authz test' });
  if (made.statusCode === 201) {
    const id = made.json().data.id;
    try {
      await call('POST', `${base}/${id}/approve`, b2.token, { reason: 'authz test' });
      await call('POST', `${base}/${id}/mark-paid`, b2.token, { utrNumber: 'UTR123456', reason: 'authz test' });
      expect(await available(w1.id)).toBe(0);                 // today 50000
    } finally {
      await prisma.payoutBatchItem.deleteMany({ where: { batchId: id } });
      await prisma.payoutBatch.delete({ where: { id } });
    }
  } else {
    expect([400, 409]).toContain(made.statusCode);           // if manual items are removed
  }
});
```

Control: the same flow without `items`, after `POST /api/v1/worker/payouts/request` by the worker, still reaches DISBURSED with balance 0. It batches **every** waiting request in the database, so remove other files' leftovers first.

[[DECIDE]] Remove hand-typed batches, or keep them with balance and verified-method checks?

## M3 Bulk assign moves a finished job's earning

Change: `controllers/bookings-command-center.controller.ts:1194-1198`; `routes/admin.routes.ts:4578-4591` (REASSIGN_WORKER). `fix-v2` guards only the single reassign.

```ts
it('M3: a finished job and its earning cannot move to another worker', async () => {
  const s = await staff('STAFF'), admin = await staff('ADMIN');
  const b = await booking(c, w1, 'COMPLETED');
  await earn(b.id);
  await prisma.workerPayout.create({ data: { workerId: w1.id, amountPaise: 50000n, status: 'PAID' } });
  await call('POST', '/api/v1/admin/bookings-center/bulk-actions', s.token, { bookingIds: [b.id], action: 'ASSIGN', workerId: w2.profileId, reason: 'xx' });
  const o = await call('POST', `/api/v1/admin/bookings/${b.id}/override`, admin.token, { action: 'REASSIGN_WORKER', reason: 'xx', payload: { workerId: w2.profileId } });
  expect([400, 409]).toContain(o.statusCode);                   // today 200
  expect((await one(b.id)).workerId).toBe(w1.profileId);        // today w2
  expect((await one(b.id)).status).toBe('COMPLETED');
  expect(await available(w2.id)).toBe(0);                       // today 50000
});
```

Control: the same bulk call on an ASSIGNED job still moves it to `w2` (give `w2` whatever the fix-v2 eligibility check needs).

[[DECIDE]] May staff reassign a job that has started but not finished?

## M7 Approved customer credit goes to the worker [SERIAL]

Change: `routes/admin.routes.ts:1604-1615`. `backend-contracts-1` already fixes it.

```ts
it.sequential('M7: an approved over-limit customer credit reaches the customer', async () => {
  const admin = await staff('ADMIN');
  const L = Number((await getPlatformControls(prisma)).payoutAdjustmentLimitPaise);
  const b = await booking(c, w1, 'COMPLETED');
  const asked = await call('POST', '/api/v1/admin/financial-adjustments', admin.token,
    { bookingId: b.id, type: 'CUSTOMER_CREDIT', amountPaise: L + 100, reason: 'authz test' });
  expect(asked.statusCode, asked.body).toBe(202);
  const id = asked.json().approvalId ?? asked.json().data?.approvalId;
  const wallet = async () => (await prisma.customerProfile.findUniqueOrThrow({ where: { id: c.profileId } })).walletBalancePaise;
  const before = await wallet();
  try {
    const ok = await call('POST', `/api/v1/admin/approvals/requests/${id}/process`, founder.token, { decision: 'APPROVED' });
    expect(ok.statusCode, ok.body).toBe(200);
    expect((await wallet()) - before).toBe(BigInt(L + 100));    // today 0
    expect(await available(w1.id)).toBe(0);                     // today L+100
  } finally {
    await prisma.customerWalletAdjustment.deleteMany({ where: { customerId: c.profileId } }).catch(() => {});
    await prisma.platformRuleDefinition.deleteMany({ where: { ruleId: id } });
  }
});
```

Control: a WORKER_EARNING_ADJUSTMENT approved the same way still credits `w1`.

## O1 Worker closes the customer's dispute and lifts the payout hold

Change: `controllers/worker.controller.ts:6305-6339`.

```ts
it('O1: only the worker\'s own SOS can be resolved by the worker', async () => {
  const b = await booking(c, w1, 'COMPLETED');
  await earn(b.id);
  const opened = await call('POST', `/api/v1/bookings/${b.id}/disputes`, c.token, { category: 'SERVICE_QUALITY', description: 'Not fixed' });
  expect(opened.statusCode, opened.body).toBeLessThan(300);
  const ticket = await prisma.workerSupportTicket.findFirstOrThrow({ where: { bookingId: b.id } });

  const res = await call('POST', `/api/v1/worker/sos/${ticket.id}/resolve`, w1.token, {});
  expect([403, 404]).toContain(res.statusCode);                 // today 200
  expect((await prisma.workerSupportTicket.findUniqueOrThrow({ where: { id: ticket.id } })).status).toBe('OPEN');
  const pay = await call('POST', '/api/v1/worker/payouts/request', w1.token, { amountPaise: 50000 });
  expect(pay.body).toContain('PAYOUT_ON_HOLD');                 // today the payout is accepted

  const sos = await call('POST', '/api/v1/worker/sos', w1.token, { reason: 'test' });   // control
  expect(sos.statusCode).toBeLessThan(300);
  const own = await prisma.workerSupportTicket.findFirstOrThrow({ where: { workerId: w1.id, priority: 'URGENT' } });
  expect((await call('POST', `/api/v1/worker/sos/${own.id}/resolve`, w1.token, {})).statusCode).toBe(200);
});
```

## E1 Encoded URL skips the founder-only rule [SERIAL]

Change: `routes/admin.routes.ts:281-458` (use `request.routeOptions.url`, as `services/web-session-policy.ts:88` does) and the module guard `app.ts:262-290`; own founder check in `controllers/admin.controller.ts:3514` and `routes/admin.routes.ts:938`.

```ts
it.sequential('E1: percent-encoding does not get past the founder-only rule', async () => {
  const admin = await staff('ADMIN');
  // Sends the flag's safe value, so nothing changes even where the bypass works today
  for (const url of ['/api/v1/admin/feature-flags/maintenance_mode', '/api/v1/admin/%66eature-flags/maintenance_mode', '/api/v1/%61dmin/feature-flags/maintenance_mode']) {
    const res = await call('PATCH', url, admin.token, { enabled: false });
    expect(res.statusCode, url).toBe(403);                      // today: 403, 200, 200
  }
  const current = (await call('GET', '/api/v1/admin/settings', founder.token)).json().data.finance.platformCommissionPercent;
  for (const url of ['/api/v1/admin/settings', '/api/v1/admin/%73ettings']) {
    const res = await call('PATCH', url, admin.token, { finance: { platformCommissionPercent: current } });
    expect(res.statusCode, url).toBe(403);                      // today: 403, 200
  }
  expect((await call('PATCH', '/api/v1/admin/feature-flags/maintenance_mode', founder.token, { enabled: false })).statusCode).toBe(200);  // control
});
```

If the flag row does not exist yet, seed it first (`POST /api/v1/admin/feature-flags/seed` as founder).

## O2 Arrival reply reveals the customer's distance to any worker

Change: `controllers/worker.controller.ts:5982-6058` (move the assignment and status checks above the distance reply).

```ts
it('O2: an unassigned worker learns no distance', async () => {
  const b = await booking(c, w1, 'ASSIGNED');
  const far = { latitude: 26.30, longitude: 78.30 };
  const stranger = await call('POST', `/api/v1/worker/jobs/${b.id}/arrive`, w2.token, far);
  expect(stranger.statusCode).toBe(403);                        // today 422
  expect(stranger.body).not.toContain('distanceMeters');
  const own = await call('POST', `/api/v1/worker/jobs/${b.id}/arrive`, w1.token, far);     // control
  expect(own.statusCode).toBe(422);
  expect(own.json().error.code).toBe('NOT_AT_LOCATION');
});
```

## O3 Customer reads the worker's SOS and private tickets

Change: `controllers/booking.controller.ts:2556-2568` (list), `:2620-2654` (post message), `:2406-2418` (duplicate check).

```ts
it('O3: a worker SOS is invisible to the customer and does not block a dispute', async () => {
  const b = await booking(c, w1, 'WORK_IN_PROGRESS');
  await call('POST', '/api/v1/worker/sos', w1.token, { bookingId: b.id, latitude: 26.2, longitude: 78.1, reason: 'unsafe' });
  const sos = await prisma.workerSupportTicket.findFirstOrThrow({ where: { bookingId: b.id, priority: 'URGENT' } });
  const list = () => call('GET', `/api/v1/bookings/${b.id}/disputes`, c.token);

  expect((await list()).json().data.map((t: any) => t.id)).not.toContain(sos.id);          // today listed with GPS
  const msg = await call('POST', `/api/v1/bookings/${b.id}/disputes/${sos.id}/messages`, c.token, { messageText: 'hi' });
  expect([403, 404]).toContain(msg.statusCode);                                            // today accepted
  const opened = await call('POST', `/api/v1/bookings/${b.id}/disputes`, c.token, { category: 'SERVICE_QUALITY', description: 'Bad work' });
  expect(opened.statusCode, opened.body).toBeLessThan(300);                                // today 409
  expect((await list()).json().data).toHaveLength(1);                                      // control: own dispute shown
});
```

## O4 Onboarding again adds skills without review

Change: `controllers/worker.controller.ts:556-576`; the rule to copy is in the profile update (`:825-833`).

```ts
it('O4: new skills need review again; unchanged skills do not', async () => {
  const w = await worker(['plumbing-test']);
  const status = async () => (await prisma.workerProfile.findUniqueOrThrow({ where: { userId: w.id } })).verificationStatus;
  const onboard = (selectedServices: string[]) => call('POST', '/api/v1/worker/onboarding', w.token, { fullName: 'Authz Worker', selectedServices });

  await onboard(['plumbing-test']);                             // control
  expect(await status()).toBe('VERIFIED');
  await onboard(['electrical-test']);
  expect(await status()).toBe('PENDING');                       // today VERIFIED
});
```

[[DECIDE]] Set PENDING (above, same as profile update) or refuse re-onboarding of a verified worker with 409? Should a name or date-of-birth change after KYC also need review?

## Order

M1 → M2 → M4 → M5 → M6 → M8 → M3 → M7 → O1 → E1 → O2 → O3 → O4. Payment and cash changes also need one QA review (`CLAUDE.md`).
