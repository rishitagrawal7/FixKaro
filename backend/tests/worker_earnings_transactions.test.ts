import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

/** GET /api/v1/worker/earnings/transactions returns the worker's own ledger rows, never a silent empty list. */
describe('Worker earnings transactions', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? 'postgresql://localhost/fixkaro_test_b');
  const prisma = new PrismaClient();
  const run = Date.now();
  const tag = String(run).slice(-8);
  const phone = (n: number) => `+918${tag}${n}`;
  let app: FastifyInstance;
  let token: string;
  const ids = { users: [] as string[], bookings: [] as string[], address: '', category: '', service: '' };
  let online: string;
  let cash: string;

  const get = (query = '', t = token) =>
    app.inject({ method: 'GET', url: `/api/v1/worker/earnings/transactions${query}`, headers: { authorization: `Bearer ${t}` } });

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const env = getEnv();
    const mkWorker = (n: number, name: string) => prisma.user.create({
      data: { phone: phone(n), role: 'WORKER', workerProfile: { create: { fullName: name, verificationStatus: 'VERIFIED' } } },
      include: { workerProfile: true }
    });
    const worker = await mkWorker(1, 'Ledger Worker');
    const other = await mkWorker(2, 'Other Worker');
    const customer = await prisma.user.create({
      data: { phone: phone(3), role: 'CUSTOMER', customerProfile: { create: { fullName: 'Ledger Customer', referralCode: `LW${tag}` } } },
      include: { customerProfile: true }
    });
    ids.users = [worker.id, other.id, customer.id];
    ids.category = (await prisma.serviceCategory.create({ data: { name: `Ledger ${run}`, slug: `ledger-${run}` } })).id;
    ids.service = (await prisma.service.create({ data: { categoryId: ids.category, title: `Ledger Tap Repair ${run}`, basePricePaise: 50000n, taxRateBasisPoints: 0 } })).id;
    ids.address = (await prisma.address.create({
      data: { customerId: customer.customerProfile!.id, label: 'HOME', houseFlat: '1', streetArea: 'Morar', city: 'Gwalior', state: 'Madhya Pradesh', pincode: '474006' }
    })).id;
    const at = new Date(Date.now() - 3600000);
    const mkBooking = async (ref: string, workerId: string) => {
      const b = await prisma.booking.create({
        data: {
          bookingReference: `${ref}-${tag}`, customerId: customer.customerProfile!.id, workerId, addressId: ids.address,
          scheduledStartTime: at, scheduledEndTime: at, subtotalPaise: 50000n, totalPaise: 50000n, status: 'COMPLETED',
          bookingItems: { create: { serviceId: ids.service, quantity: 1, unitPricePaise: 50000n } }
        }
      });
      ids.bookings.push(b.id);
      return b.id;
    };
    online = await mkBooking('LGO', worker.workerProfile!.id);
    cash = await mkBooking('LGC', worker.workerProfile!.id);
    const others = await mkBooking('LGX', other.workerProfile!.id);
    await prisma.payment.create({ data: { bookingId: online, gatewayOrderId: `order_ledger_${run}`, gatewayPaymentId: `pay_ledger_${run}`, amountPaise: 50000n, status: 'CAPTURED' } });
    await prisma.financialLedger.createMany({
      data: [
        { bookingId: online, accountType: 'WORKER_EARNING', entryType: 'CREDIT', amountPaise: 40000n, description: 'Online job earning' },
        { bookingId: cash, accountType: 'WORKER_EARNING', entryType: 'CREDIT', amountPaise: 38000n, description: 'Cash job earning' },
        { bookingId: cash, accountType: 'WORKER_EARNING', entryType: 'CREDIT', amountPaise: 1000n, description: 'Old earning', createdAt: new Date('2020-01-15T10:00:00Z') },
        { bookingId: others, accountType: 'WORKER_EARNING', entryType: 'CREDIT', amountPaise: 99900n, description: 'Someone else' },
        { bookingId: online, accountType: 'CUSTOMER_PAYMENT', entryType: 'CREDIT', amountPaise: 50000n, description: 'Customer paid' }
      ]
    });
    token = signJwt({ userId: worker.id, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await prisma.financialLedger.deleteMany({ where: { bookingId: { in: ids.bookings } } });
    await prisma.payment.deleteMany({ where: { bookingId: { in: ids.bookings } } });
    await prisma.bookingItem.deleteMany({ where: { bookingId: { in: ids.bookings } } });
    await prisma.booking.deleteMany({ where: { id: { in: ids.bookings } } });
    await prisma.address.deleteMany({ where: { id: ids.address } });
    await prisma.service.deleteMany({ where: { id: ids.service } });
    await prisma.serviceCategory.deleteMany({ where: { id: ids.category } });
    await prisma.user.deleteMany({ where: { id: { in: ids.users } } });
    await app.close();
    await prisma.$disconnect();
  });

  it("lists only this worker's earning rows, with how the job was paid", async () => {
    const res = await get();
    expect(res.statusCode).toBe(200);
    const rows = res.json().data.transactions as any[];
    expect(rows.map((r) => r.description).sort()).toEqual(['Cash job earning', 'Old earning', 'Online job earning']);
    expect(rows.find((r) => r.description === 'Online job earning')).toMatchObject({
      type: 'CREDIT', amountPaise: 40000, workerEarningPaise: 40000, paymentMethod: 'DIGITAL_UPI', bookingId: online,
      bookingReference: `LGO-${tag}`, service: `Ledger Tap Repair ${run}`, status: 'COMPLETED'
    });
    expect(rows.find((r) => r.description === 'Cash job earning')).toMatchObject({ paymentMethod: 'CASH', bookingId: cash });
    expect(res.json().data.pagination).toMatchObject({ totalRecords: 3 });
  });

  it('filters by payment method and by period, and pages in the database', async () => {
    expect(((await get('?type=UPI')).json().data.transactions as any[]).map((r) => r.description)).toEqual(['Online job earning']);
    expect(((await get('?type=CASH')).json().data.transactions as any[]).map((r) => r.description).sort()).toEqual(['Cash job earning', 'Old earning']);
    expect(((await get('?period=month')).json().data.transactions as any[]).map((r) => r.description).sort()).toEqual(['Cash job earning', 'Online job earning']);
    const range = await get('?startDate=2020-01-01T00:00:00Z&endDate=2020-01-31T23:59:59Z');
    expect((range.json().data.transactions as any[]).map((r) => r.description)).toEqual(['Old earning']);
    const page = (await get('?limit=1&page=2')).json().data;
    expect(page.transactions).toHaveLength(1);
    expect(page.pagination).toMatchObject({ page: 2, limit: 1, totalRecords: 3, totalPages: 3 });
  });

  it('refuses bad dates and non-workers', async () => {
    expect((await get('?startDate=nope&endDate=2020-01-01')).statusCode).toBe(400);
    const customer = signJwt({ userId: ids.users[2], role: 'CUSTOMER' }, getEnv().JWT_SECRET, 3600);
    expect([401, 403]).toContain((await get('', customer)).statusCode);
  });

  it('reports a database failure as an error, not as an empty list', async () => {
    const failing = new Proxy(prisma, {
      get(target, key) {
        if (key === 'financialLedger') {
          const boom = async () => { throw new Error('database unavailable'); };
          return { count: boom, findMany: boom };
        }
        return Reflect.get(target, key);
      }
    }) as PrismaClient;
    const broken = buildApp(failing);
    await broken.ready();
    const res = await broken.inject({ method: 'GET', url: '/api/v1/worker/earnings/transactions', headers: { authorization: `Bearer ${token}` } });
    await broken.close();
    expect(res.statusCode).toBe(500);
  });
});
