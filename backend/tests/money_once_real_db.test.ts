import { afterAll, beforeAll, describe, expect, it, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { getPlatformControls } from '../src/services/platform-control.service.js';

// The gateway never answers a refund, so its outcome is unknown
vi.mock('../src/services/razorpay.service.js', async (original) => {
  const { RefundOutcomeUnknownError } = await import('../src/services/refund-outcome.js');
  return {
    ...(await original<any>()),
    getPaymentGateway: () => ({ createRefund: async () => { throw new RefundOutcomeUnknownError('timed out'); } })
  };
});

// Real PostgreSQL: the unique keys and row locks are what is under test.
describe('Money is moved once', () => {
  const env = getEnv();
  const prisma = new PrismaClient();
  const run = Date.now();
  const phone = (n: number) => `+917${String(run).slice(-8)}${n}`;
  const ids = { users: [] as string[], bookings: [] as string[], customer: '', address: '', worker: '', workerUser: '', staff: '' };
  let app: FastifyInstance;
  let admin: string;
  let workerToken: string;
  let seq = 0;

  async function booking(status: 'CANCELLED' | 'COMPLETED' | 'WORK_IN_PROGRESS' | 'CONFIRMED') {
    const at = new Date(run + ++seq * 3600000);
    const row = await prisma.booking.create({
      data: {
        bookingReference: `ONCE${run}-${seq}`, customerId: ids.customer, workerId: ids.worker, addressId: ids.address,
        scheduledStartTime: at, scheduledEndTime: at, subtotalPaise: 50000n, totalPaise: 50000n, status
      }
    });
    ids.bookings.push(row.id);
    return row.id;
  }

  const post = (url: string, payload: object, key?: string, token = admin) =>
    app.inject({ method: 'POST', url, payload, headers: { authorization: `Bearer ${token}`, ...(key ? { 'idempotency-key': key } : {}) } });
  const adjust = (bookingId: string, type: string, amountPaise: number, key?: string) =>
    post('/api/v1/admin/financial-adjustments', { bookingId, workerId: ids.worker, type, amountPaise, reason: 'money once', ...(key ? { idempotencyKey: key } : {}) });
  const credits = (bookingId: string) => prisma.financialLedger.count({ where: { bookingId, entryType: 'CREDIT' } });

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const adminUser = await prisma.user.create({ data: { phone: phone(1), role: 'ADMIN' } });
    const customerUser = await prisma.user.create({ data: { phone: phone(2), role: 'CUSTOMER', customerProfile: { create: { fullName: 'Once Customer', referralCode: `ONCE${run}` } } }, include: { customerProfile: true } });
    const workerUser = await prisma.user.create({ data: { phone: phone(3), role: 'WORKER', workerProfile: { create: { fullName: 'Once Worker', verificationStatus: 'VERIFIED' } } }, include: { workerProfile: true } });
    ids.staff = (await prisma.user.create({ data: { phone: phone(4), role: 'ADMIN' } })).id;
    ids.users = [adminUser.id, customerUser.id, workerUser.id, ids.staff];
    const staffAdmin = await prisma.adminUser.create({ data: { userId: ids.staff, fullName: 'Once Staff', department: 'Ops' } });
    const adminRole = await prisma.role.upsert({ where: { name: 'ADMIN' }, update: {}, create: { name: 'ADMIN', description: 'ADMIN role' } });
    await prisma.adminUserRole.create({ data: { adminUserId: staffAdmin.id, roleId: adminRole.id } });
    ids.customer = customerUser.customerProfile!.id;
    ids.worker = workerUser.workerProfile!.id;
    ids.workerUser = workerUser.id;
    ids.address = (await prisma.address.create({ data: { customerId: ids.customer, houseFlat: '1', streetArea: 'Once Road', city: 'Gwalior', state: 'MP', pincode: '474001' } })).id;
    admin = signJwt({ userId: adminUser.id, role: 'SUPER_ADMIN', isSuperAdmin: true }, env.JWT_SECRET, 3600);
    workerToken = signJwt({ userId: workerUser.id, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    const where = { bookingId: { in: ids.bookings } };
    await prisma.financialLedger.deleteMany({ where });
    await prisma.cashRefund.deleteMany({ where });
    await prisma.cashCollection.deleteMany({ where });
    await prisma.workerJobExpense.deleteMany({ where });
    await prisma.invoiceCreditNote.deleteMany({ where: { issuedById: { in: ids.users } } });
    await prisma.invoiceTaxDocument.deleteMany({ where });
    await prisma.paymentRefund.deleteMany({ where });
    await prisma.payment.deleteMany({ where });
    await prisma.workerAdjustment.deleteMany({ where: { workerId: ids.worker } });
    await prisma.booking.deleteMany({ where: { id: { in: ids.bookings } } });
    await prisma.address.deleteMany({ where: { customerId: ids.customer || undefined } });
    await prisma.auditLog.deleteMany({ where: { actorId: { in: ids.users } } });
    await prisma.user.deleteMany({ where: { id: { in: ids.users } } });
    await app.close();
    await prisma.$disconnect();
  });

  it('credits one adjustment for one key, however often and however fast it is sent', async () => {
    const id = await booking('COMPLETED');
    const [a, b] = await Promise.all([adjust(id, 'WORKER_EARNING_ADJUSTMENT', 700, `k1-${run}`), adjust(id, 'WORKER_EARNING_ADJUSTMENT', 700, `k1-${run}`)]);
    const c = await adjust(id, 'WORKER_EARNING_ADJUSTMENT', 700, `k1-${run}`);
    expect([a.statusCode, b.statusCode, c.statusCode], a.body + b.body + c.body).toEqual([201, 201, 201]);
    expect(new Set([a, b, c].map((r) => r.json().data.id)).size).toBe(1);
    expect(await credits(id)).toBe(1);
    const other = await adjust(id, 'WORKER_EARNING_ADJUSTMENT', 800, `k1-${run}`);
    expect(other.json().error?.code, other.body).toBe('IDEMPOTENCY_KEY_REUSED');
  });

  it('pays the compensation of a cancelled booking once, without any key', async () => {
    const id = await booking('CANCELLED');
    await Promise.all([adjust(id, 'WORKER_EARNING_ADJUSTMENT', 900), adjust(id, 'WORKER_EARNING_ADJUSTMENT', 900)]);
    expect(await credits(id)).toBe(1);
    const second = await adjust(id, 'WORKER_EARNING_ADJUSTMENT', 1100);
    expect(second.json().error?.code, second.body).toBe('COMPENSATION_ALREADY_CREDITED');
    expect(await credits(id)).toBe(1);
  });

  it('does not add compensation on top of a no-show fee', async () => {
    const id = await booking('CANCELLED');
    await prisma.financialLedger.create({ data: { bookingId: id, accountType: 'WORKER_EARNING', entryType: 'CREDIT', amountPaise: 15000n, description: `No-show fee [noshow:${id}]` } });
    const res = await adjust(id, 'WORKER_EARNING_ADJUSTMENT', 900);
    expect(res.json().error?.code, res.body).toBe('COMPENSATION_ALREADY_CREDITED');
    expect(await credits(id)).toBe(1);
  });

  it('credits one of two approved compensations', async () => {
    const id = await booking('CANCELLED');
    const staff = signJwt({ userId: ids.staff, role: 'ADMIN' }, env.JWT_SECRET, 3600);
    const over = Number((await getPlatformControls(prisma)).payoutAdjustmentLimitPaise) + 100;
    const approvals: string[] = [];
    for (const amountPaise of [over, over + 100]) {
      const raised = await post('/api/v1/admin/financial-adjustments', { bookingId: id, workerId: ids.worker, type: 'WORKER_EARNING_ADJUSTMENT', amountPaise, reason: 'money once' }, undefined, staff);
      expect(raised.statusCode, raised.body).toBe(202);
      approvals.push(raised.json().approvalId);
    }
    for (const approval of approvals) {
      const done = await post(`/api/v1/admin/approvals/requests/${approval}/process`, { decision: 'APPROVED' });
      expect(done.statusCode, done.body).toBe(200);
    }
    expect(await credits(id)).toBe(1);
  });

  it('says a refund the gateway cannot send is unknown, not nothing', async () => {
    const id = await booking('CONFIRMED');
    await prisma.payment.create({ data: { bookingId: id, amountPaise: 50000n, status: 'CAPTURED', gatewayOrderId: `order_manual_${run}` } });
    const res = await post(`/api/v1/admin/bookings-center/${id}/cancel`, { reason: 'money once' });
    expect(res.json().data, res.body).toMatchObject({ refundStatus: 'unknown' });
  });

  it('says an unanswered refund is unknown, not done', async () => {
    const id = await booking('CONFIRMED');
    await prisma.payment.create({ data: { bookingId: id, amountPaise: 50000n, status: 'CAPTURED', gatewayOrderId: `order_${run}`, gatewayPaymentId: `pay_${run}` } });
    const res = await post(`/api/v1/admin/bookings-center/${id}/cancel`, { reason: 'money once' });
    expect(res.statusCode, res.body).toBe(200);
    expect(res.json().data).toMatchObject({ refundStatus: 'unknown', refundAmountPaise: 0 });
  });

  it('records one cash refund owed for one key', async () => {
    const id = await booking('COMPLETED');
    await prisma.cashCollection.create({ data: { bookingId: id, workerId: ids.worker, amountPaise: 50000, status: 'CONFIRMED' } });
    const owe = () => post('/api/v1/admin/money-hub/cash-refunds', { booking: id, amountPaise: 1000, reason: 'Job left half done' }, `cash-${run}`);
    const [a, b] = await Promise.all([owe(), owe()]);
    expect([a.statusCode, b.statusCode], a.body + b.body).toEqual([201, 201]);
    expect(await prisma.cashRefund.count({ where: { bookingId: id } })).toBe(1);
  });

  it('issues one credit note for one key, and never more than the invoice', async () => {
    const id = await booking('COMPLETED');
    const invoice = await prisma.invoiceTaxDocument.create({
      data: { invoiceNumber: `INV-ONCE-${run}`, bookingId: id, customerId: ids.customer, customerName: 'Once Customer', taxableAmountPaise: 1000, totalAmountPaise: 1000 }
    });
    const note = (amountPaise: number, key?: string) => post(`/api/v1/admin/money-hub/invoices/${invoice.id}/credit-note`, { amountPaise, reason: 'money once' }, key);
    const [a, b] = await Promise.all([note(600, `cn-${run}`), note(600, `cn-${run}`)]);
    expect([a.statusCode, b.statusCode], a.body + b.body).toEqual([200, 200]);
    expect(await prisma.invoiceCreditNote.count({ where: { invoiceId: invoice.id } })).toBe(1);
    const over = await note(600);
    expect(over.json().error?.code, over.body).toBe('OVER_INVOICE_AMOUNT');
  });

  it('records one job expense for one key', async () => {
    const id = await booking('WORK_IN_PROGRESS');
    const spend = () => post(`/api/v1/worker/jobs/${id}/expenses`, { amountPaise: 300, description: 'Washer' }, `exp-${run}`, workerToken);
    const [a, b] = await Promise.all([spend(), spend()]);
    expect([a.statusCode, b.statusCode], a.body + b.body).toEqual([201, 201]);
    expect(await prisma.workerJobExpense.count({ where: { bookingId: id } })).toBe(1);
  });
});
