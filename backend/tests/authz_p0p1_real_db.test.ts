// Payout batches are off in the pilot; these tests cover them switched on
process.env.PAYOUT_BATCHES_ENABLED = 'true';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { getPlatformControls } from '../src/services/platform-control.service.js';
import { payoutLimitPaise } from '../src/services/payout-status.service.js';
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
  const patch = (status: string) => call('PATCH', `/api/v1/admin/payouts/${p.id}/status`, f.token, { status, reason: 'bank', utrNumber: 'UTR123456' });
  const noUtr = await call('PATCH', `/api/v1/admin/payouts/${p.id}/status`, f.token, { status: 'PAID', reason: 'bank' });
  expect(noUtr.json().error?.code).toBe('UTR_REQUIRED');
  const both = await Promise.all([patch('PAID'), patch('FAILED')]);
  expect(both.filter((r) => r.statusCode === 200)).toHaveLength(1);          // today 2
});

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
  // An online payment is marked paid only by the gateway check, so the manual one is a cash-at-door row
  const p = await captured((await booking(c, w1, 'ASSIGNED')).id, 50000n, 'CREATED');
  await prisma.payment.update({ where: { id: p.id }, data: { gateway: 'PAY_ON_DELIVERY' } });
  const res = await call('POST', `/api/v1/admin/money-hub/payments/${p.id}/mark-paid`, f.token, { reason: 'authz test' });
  expect(res.statusCode, res.body).toBe(200);
  expect((await prisma.payment.findUniqueOrThrow({ where: { id: p.id } })).status).toBe('CAPTURED');
});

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

it('O1: only the worker\'s own SOS can be resolved by the worker', async () => {
  const b = await booking(c, w1, 'COMPLETED');
  await earn(b.id);
  const opened = await call('POST', `/api/v1/bookings/${b.id}/dispute`, c.token, { category: 'SERVICE_QUALITY', description: 'Not fixed at all, please check' });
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
  const ok = await call('PATCH', '/api/v1/admin/feature-flags/maintenance_mode', founder.token, { enabled: false });
  expect(ok.statusCode, ok.body).toBe(200);  // control
});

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

it('O3: a worker SOS is invisible to the customer and does not block a dispute', async () => {
  const b = await booking(c, w1, 'WORK_IN_PROGRESS');
  await call('POST', '/api/v1/worker/sos', w1.token, { bookingId: b.id, latitude: 26.2, longitude: 78.1, reason: 'unsafe' });
  const sos = await prisma.workerSupportTicket.findFirstOrThrow({ where: { bookingId: b.id, priority: 'URGENT' } });
  const list = () => call('GET', `/api/v1/bookings/${b.id}/disputes`, c.token);

  expect((await list()).json().data.map((t: any) => t.id)).not.toContain(sos.id);          // today listed with GPS
  const msg = await call('POST', `/api/v1/bookings/${b.id}/disputes/${sos.id}/messages`, c.token, { messageText: 'hi' });
  expect([403, 404]).toContain(msg.statusCode);                                            // today accepted
  const opened = await call('POST', `/api/v1/bookings/${b.id}/dispute`, c.token, { category: 'SERVICE_QUALITY', description: 'Bad work, please check' });
  expect(opened.statusCode, opened.body).toBeLessThan(300);                                // today 409
  expect((await list()).json().data).toHaveLength(1);                                      // control: own dispute shown
});

it('O4: new skills need review again; unchanged skills do not', async () => {
  const w = await worker(['plumbing-test']);
  const status = async () => (await prisma.workerProfile.findUniqueOrThrow({ where: { userId: w.id } })).verificationStatus;
  const onboard = (selectedServices: string[]) => call('POST', '/api/v1/worker/onboarding', w.token, { fullName: 'Authz Worker', selectedServices });

  await onboard(['plumbing-test']);                             // control
  expect(await status()).toBe('VERIFIED');
  await onboard(['electrical-test']);
  expect(await status()).toBe('PENDING');                       // today VERIFIED
});

// ── Founder defaults and daily limits ───────────────────────────────────────────────────────────
it.sequential('cancel with a refund over the founder limit is founder-only, on single and bulk cancel', async () => {
  const L = BigInt((await getPlatformControls(prisma)).refundApprovalLimitPaise);
  const b = await booking(c, w1, 'ASSIGNED', L * 2n);
  await captured(b.id, L * 2n);
  for (const preset of ['STAFF', 'ADMIN'] as const) {
    const who = await staff(preset);
    const single = await call('POST', `/api/v1/admin/bookings-center/${b.id}/cancel`, who.token, { reason: 'over limit' });
    expect(single.statusCode, `${preset} ${single.body}`).toBe(403);
    await call('POST', '/api/v1/admin/bookings-center/bulk-actions', who.token, { bookingIds: [b.id], action: 'CANCEL', reason: 'over limit' });
    expect((await one(b.id)).status).toBe('ASSIGNED');
  }
  expect(await prisma.paymentRefund.count({ where: { bookingId: b.id } })).toBe(0);
  const ok = await call('POST', `/api/v1/admin/bookings-center/${b.id}/cancel`, founder.token, { reason: 'founder decision' });
  expect(ok.statusCode, ok.body).toBe(200);                      // control
});

it.sequential('the other cancel routes hold the same rules', async () => {
  const L = BigInt((await getPlatformControls(prisma)).refundApprovalLimitPaise);
  const big = await booking(c, w1, 'ASSIGNED', L * 2n);
  await captured(big.id, L * 2n);
  const admin = await staff('ADMIN');
  const staffUser = await staff('STAFF');
  const older = await call('POST', `/api/v1/admin/bookings/${big.id}/cancel`, staffUser.token, { reason: 'over limit', refund: true });
  expect(older.statusCode, older.body).toBe(403);
  const asCustomer = await call('POST', `/api/v1/bookings/${big.id}/cancel`, admin.token, { reason: 'over limit' });
  expect(asCustomer.statusCode, asCustomer.body).toBe(403);

  const done = await booking(c, w1, 'COMPLETED', 1000n);
  await captured(done.id, 1000n);
  await call('POST', `/api/v1/admin/bookings-center/${done.id}/force-status`, admin.token, { targetStatus: 'ASSIGNED', reason: 'redo' });
  expect((await call('POST', `/api/v1/bookings/${done.id}/cancel`, admin.token, { reason: 'x' })).statusCode).toBe(400);
  expect((await call('POST', `/api/v1/admin/bookings/${done.id}/cancel`, staffUser.token, { reason: 'x', refund: true })).statusCode).toBe(409);
  const closed = await call('POST', `/api/v1/admin/bookings/${done.id}/cancel`, admin.token, { reason: 'x', refund: true });
  expect(closed.statusCode, closed.body).toBe(200);                 // control: cancelled, nothing refunded
  expect(await prisma.paymentRefund.count({ where: { bookingId: { in: [big.id, done.id] } } })).toBe(0);
});

it('a worker suspended by verification cannot edit the block away', async () => {
  const w = await worker(['plumbing-test']);
  await prisma.workerProfile.update({ where: { userId: w.id }, data: { verificationStatus: 'SUSPENDED' } });
  const res = await call('PATCH', '/api/v1/worker/profile', w.token, { selectedServices: ['electrical-test'] });
  expect(res.statusCode).toBeGreaterThanOrEqual(401);
  expect((await prisma.workerProfile.findUniqueOrThrow({ where: { userId: w.id } })).verificationStatus).toBe('SUSPENDED');
});

it('an admin may reopen a finished job with a reason; cancelling it then refunds nothing by itself', async () => {
  const admin = await staff('ADMIN');
  const b = await booking(c, w1, 'COMPLETED', 1000n);
  await captured(b.id, 1000n);
  const base = `/api/v1/admin/bookings-center/${b.id}`;
  expect((await call('POST', `${base}/force-status`, admin.token, { targetStatus: 'ASSIGNED' })).statusCode).toBe(400);   // reason required
  const reopened = await call('POST', `${base}/force-status`, admin.token, { targetStatus: 'ASSIGNED', reason: 'work to redo' });
  expect(reopened.statusCode, reopened.body).toBe(200);
  expect(await prisma.auditLog.count({ where: { entityId: b.id, action: 'BOOKING_REOPENED_ADMIN' } })).toBe(1);
  const staffUser = await staff('STAFF');
  expect((await call('POST', `${base}/cancel`, staffUser.token, { reason: 'try' })).statusCode).toBe(409);
  expect((await call('POST', `${base}/cancel`, admin.token, { reason: 'close it' })).statusCode).toBe(200);
  expect(await prisma.paymentRefund.count({ where: { bookingId: b.id } })).toBe(0);
});

it.sequential('the bonus limit counts the whole day for one worker', async () => {
  const admin = await staff('ADMIN');
  const L = Number((await getPlatformControls(prisma)).payoutAdjustmentLimitPaise);
  const bonus = (token: string, amountPaise: number, who = w1) => call('POST', '/api/v1/admin/money-hub/adjustments', token,
    { workerId: who.profileId, workerName: 'Authz Worker', type: 'BONUS', amountPaise, reasonCode: 'AUTHZ', reason: 'authz daily limit' });
  const both = await Promise.all([bonus(admin.token, L), bonus(admin.token, L)]);
  expect(both.map((r) => r.statusCode).sort()).toEqual([200, 403]);
  expect((await bonus(admin.token, 100)).statusCode).toBe(403);
  expect((await bonus(admin.token, 100, w2)).statusCode).toBe(200);        // another worker: control
  expect((await bonus(founder.token, 100)).statusCode).toBe(200);          // founder: control
  await prisma.workerAdjustment.deleteMany({ where: { workerId: { in: [w1.profileId, w2.profileId] } } });
  await prisma.financialLedgerEntry.deleteMany({ where: { entityId: { in: [w1.profileId, w2.profileId] } } });
});

it.sequential('the payout limit counts what the worker was already paid today', async () => {
  const f = await staff('FINANCE');
  const L = await payoutLimitPaise(prisma);
  const make = (amountPaise: bigint) => prisma.workerPayout.create({ data: { workerId: w1.id, amountPaise, status: 'PROCESSING' } });
  const first = await make(L), second = await make(100n);
  const pay = (id: string, token: string) => call('PATCH', `/api/v1/admin/payouts/${id}/status`, token, { status: 'PAID', utrNumber: 'UTR999999', reason: 'bank' });
  expect((await pay(first.id, f.token)).statusCode).toBe(200);
  expect((await pay(second.id, f.token)).statusCode).toBe(403);
  expect((await pay(second.id, founder.token)).statusCode).toBe(200);      // control
  // The worker-route handler counts the same day, also when two arrive together
  const admin = await staff('ADMIN');
  const half = L / 2n + 1n;
  const other = await worker();
  const pair = await Promise.all([1, 2].map(() => prisma.workerPayout.create({ data: { workerId: other.profileId, amountPaise: half, status: 'PROCESSING' } })));
  const both = await Promise.all(pair.map((row) => call('PATCH', `/api/v1/worker/payouts/${row.id}/status`, admin.token, { status: 'PAID', providerReference: 'UTR777777' })));
  expect(both.map((r) => r.statusCode).sort(), both.map((r) => r.body).join()).toEqual([200, 403]);
});

it('a blocked worker cannot onboard again; an admin has to approve them', async () => {
  const w = await worker(['plumbing-test']);
  await prisma.workerProfile.update({ where: { userId: w.id }, data: { accountStatus: 'SUSPENDED' } });
  const res = await call('POST', '/api/v1/worker/onboarding', w.token, { fullName: 'Authz Worker', selectedServices: ['electrical-test'] });
  expect(res.statusCode, res.body).toBeGreaterThanOrEqual(401);
  const after = await prisma.workerProfile.findUniqueOrThrow({ where: { userId: w.id } });
  expect(after).toMatchObject({ accountStatus: 'SUSPENDED', selectedServices: ['plumbing-test'] });
});

it.sequential('approving a bonus counts what the worker already had today, approved bonuses included', async () => {
  const L = Number((await getPlatformControls(prisma)).payoutAdjustmentLimitPaise);
  const [a1, a2, a3] = [await staff('ADMIN'), await staff('ADMIN'), await staff('ADMIN')];
  const w = await worker();
  const who = { id: w.id, profileId: w.profileId, token: w.token };
  const b = await booking(c, who as any, 'COMPLETED', 1000n);
  const part = Math.floor(L * 0.6);
  const request = () => call('POST', '/api/v1/admin/financial-adjustments', a1.token,
    { bookingId: b.id, workerId: w.profileId, type: 'WORKER_EARNING_ADJUSTMENT', amountPaise: L + 100, reason: 'authz over limit' });
  // Over the limit in one go: raised for approval, and a non-founder cannot approve it
  const raised = await request();
  const id = raised.json().data?.approvalId ?? raised.json().approvalId;
  expect(id, raised.body).toBeTruthy();
  const approve = (approvalId: string, token: string) => call('POST', `/api/v1/admin/approvals/requests/${approvalId}/process`, token, { decision: 'APPROVED' });
  expect((await approve(id, a2.token)).statusCode).toBe(403);
  const byFounder = await approve(id, founder.token);
  expect(byFounder.statusCode, byFounder.body).toBe(200);                 // control
  // The founder's approved bonus is today's money: the next small one is over the limit
  const next = await call('POST', '/api/v1/admin/financial-adjustments', a3.token,
    { bookingId: b.id, workerId: w.profileId, type: 'WORKER_EARNING_ADJUSTMENT', amountPaise: part, reason: 'authz next' });
  expect(next.statusCode, next.body).toBe(202);
  // Under the limit on its own, over it with the day: a second non-founder cannot approve it
  const nextId = next.json().data?.approvalId ?? next.json().approvalId;
  expect((await approve(nextId, a2.token)).statusCode).toBe(403);
});
