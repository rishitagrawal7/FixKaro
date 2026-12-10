import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

/** A bonus an admin adds as a worker earning adjustment reaches the worker's own ledger and balance. */
describe('Admin bonus in the worker ledger', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? 'postgresql://localhost/fixkaro_test_b');
  const prisma = new PrismaClient();
  const run = Date.now();
  const phone = (n: number) => `+918${String(run).slice(-8)}${n}`;
  let app: FastifyInstance;
  let adminToken: string;
  let workerToken: string;
  const ids = { users: [] as string[], booking: '', worker: '', customer: '', address: '' };

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const env = getEnv();
    const admin = await prisma.user.create({ data: { phone: phone(1), role: 'ADMIN' } });
    const worker = await prisma.user.create({
      data: { phone: phone(2), role: 'WORKER', workerProfile: { create: { fullName: 'Bonus Worker', verificationStatus: 'VERIFIED' } } },
      include: { workerProfile: true }
    });
    const customer = await prisma.user.create({
      data: { phone: phone(3), role: 'CUSTOMER', customerProfile: { create: { fullName: 'Bonus Customer', referralCode: `BN${String(run).slice(-8)}` } } },
      include: { customerProfile: true }
    });
    ids.users = [admin.id, worker.id, customer.id];
    ids.worker = worker.workerProfile!.id;
    ids.customer = customer.customerProfile!.id;
    ids.address = (await prisma.address.create({
      data: { customerId: ids.customer, label: 'HOME', houseFlat: '1', streetArea: 'Lashkar', city: 'Gwalior', state: 'Madhya Pradesh', pincode: '474001' }
    })).id;
    const at = new Date(Date.now() - 86400000);
    ids.booking = (await prisma.booking.create({
      data: {
        bookingReference: `BON-${String(run).slice(-8)}`, customerId: ids.customer, workerId: ids.worker, addressId: ids.address,
        scheduledStartTime: at, scheduledEndTime: at, subtotalPaise: 50000n, totalPaise: 50000n, status: 'COMPLETED'
      }
    })).id;
    adminToken = signJwt({ userId: admin.id, role: 'SUPER_ADMIN', isSuperAdmin: true }, env.JWT_SECRET, 3600);
    workerToken = signJwt({ userId: worker.id, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await prisma.financialLedger.deleteMany({ where: { bookingId: ids.booking } });
    await prisma.workerAdjustment.deleteMany({ where: { workerId: ids.worker } });
    await prisma.booking.deleteMany({ where: { id: ids.booking } });
    await prisma.address.deleteMany({ where: { id: ids.address } });
    await prisma.auditLog.deleteMany({ where: { actorId: { in: ids.users } } });
    await prisma.user.deleteMany({ where: { id: { in: ids.users } } });
    await app.close();
    await prisma.$disconnect();
  });

  it('shows a ₹500 bonus as a credit in the worker earnings history and balance', async () => {
    const before = (await app.inject({ method: 'GET', url: '/api/v1/worker/earnings/history', headers: { authorization: `Bearer ${workerToken}` } })).json().data;

    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/financial-adjustments', headers: { authorization: `Bearer ${adminToken}` },
      payload: { bookingId: ids.booking, workerId: ids.worker, type: 'WORKER_EARNING_ADJUSTMENT', amountPaise: 50000, reason: 'Diwali bonus' }
    });
    expect(res.statusCode).toBeLessThan(300);

    const history = await app.inject({ method: 'GET', url: '/api/v1/worker/earnings/history', headers: { authorization: `Bearer ${workerToken}` } });
    expect(history.statusCode).toBe(200);
    const data = history.json().data;
    const bonus = (data.transactions as any[]).find((t) => /Diwali bonus/.test(t.description ?? ''));
    expect(bonus).toMatchObject({ entryType: 'CREDIT', amountPaise: 50000, bookingReference: `BON-${String(run).slice(-8)}` });

    const balanceKey = ['availableBalancePaise', 'availableBalance', 'balancePaise'].find((k) => typeof data[k] === 'number' || typeof data?.summary?.[k] === 'number');
    const read = (d: any) => d[balanceKey!] ?? d.summary?.[balanceKey!];
    expect(balanceKey).toBeDefined();
    expect(read(data) - read(before)).toBe(50000);
  });
});
