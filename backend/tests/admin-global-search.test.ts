import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

const prisma = new PrismaClient();
const app = buildApp(prisma);
const suffix = randomUUID().replace(/-/g, '').slice(0, 12).toLowerCase();
const adminId = randomUUID();
const customerId = randomUUID();
const workerId = randomUUID();
const customerProfileId = randomUUID();
const workerProfileId = randomUUID();
const addressId = randomUUID();
const bookingId = randomUUID();
const adminPhone = `+91${randomUUID().replace(/\D/g, '').slice(0, 10)}`;
const customerPhone = `+91${randomUUID().replace(/\D/g, '').slice(0, 10)}`;
const workerPhone = `+91${randomUUID().replace(/\D/g, '').slice(0, 10)}`;
const bookingReference = `GS${suffix.toUpperCase()}`;
const ticketId = `gsearch${suffix}`;
let adminToken = '';

describe('Admin global search', () => {
  beforeAll(async () => {
    const databaseName = new URL(getEnv().DATABASE_URL).pathname.replace(/^\//, '').split('/')[0];
    if (!['fixkaro_test_b', 'fixkaro_ci'].includes(databaseName)) {
      throw new Error(`Refusing global-search integration test against database "${databaseName}"`);
    }

    await app.ready();
    await prisma.user.create({ data: { id: adminId, phone: adminPhone, role: 'ADMIN' } });
    await prisma.user.create({ data: { id: customerId, phone: customerPhone, role: 'CUSTOMER' } });
    await prisma.user.create({ data: { id: workerId, phone: workerPhone, role: 'WORKER' } });
    await prisma.customerProfile.create({
      data: { id: customerProfileId, userId: customerId, fullName: `Search Customer ${suffix}`, referralCode: `G${suffix}` },
    });
    await prisma.workerProfile.create({
      data: { id: workerProfileId, userId: workerId, fullName: `Search Worker ${suffix}` },
    });
    await prisma.address.create({
      data: { id: addressId, customerId: customerProfileId, houseFlat: '1', streetArea: 'Search Road', city: 'Test City', pincode: '000001' },
    });
    const scheduledStartTime = new Date(Date.now() + 24 * 60 * 60 * 1000);
    await prisma.booking.create({
      data: {
        id: bookingId,
        bookingReference,
        customerId: customerProfileId,
        addressId,
        scheduledStartTime,
        scheduledEndTime: new Date(scheduledStartTime.getTime() + 60 * 60 * 1000),
        subtotalPaise: 10000n,
        totalPaise: 10000n,
      },
    });
    await prisma.customerSupportTicket.create({
      data: {
        id: ticketId,
        customerId,
        bookingId,
        subject: `Search ticket ${suffix}`,
        description: 'Global search integration fixture',
        category: 'GENERAL',
      },
    });
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET);
  });

  afterAll(async () => {
    await prisma.customerSupportTicket.deleteMany({ where: { id: ticketId } });
    await prisma.booking.deleteMany({ where: { id: bookingId } });
    await prisma.address.deleteMany({ where: { id: addressId } });
    await prisma.customerProfile.deleteMany({ where: { id: customerProfileId } });
    await prisma.workerProfile.deleteMany({ where: { id: workerProfileId } });
    await prisma.user.deleteMany({ where: { id: { in: [adminId, customerId, workerId] } } });
    await app.close();
    await prisma.$disconnect();
  });

  it('searches persisted bookings by reference and ID, customers/workers by phone, and tickets by ID', async () => {
    const search = async (query: string) => {
      const response = await app.inject({
        method: 'GET',
        url: `/api/v1/admin/global-search?q=${encodeURIComponent(query)}`,
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(response.statusCode).toBe(200);
      return JSON.parse(response.payload).data;
    };

    const bookingByReference = await search(bookingReference);
    expect(bookingByReference.bookings[0]).toMatchObject({ id: bookingId, bookingReference });

    const bookingById = await search(bookingId);
    expect(bookingById.bookings[0].id).toBe(bookingId);

    const customer = await search(customerPhone);
    expect(customer.customers[0].id).toBe(customerProfileId);
    expect(customer.customers[0].phone).not.toBe(customerPhone);
    expect(customer.customers[0].phone.endsWith(customerPhone.slice(-4))).toBe(true);

    const worker = await search(workerPhone);
    expect(worker.workers[0].id).toBe(workerProfileId);
    expect(worker.workers[0].phone).not.toBe(workerPhone);

    const ticket = await search(ticketId);
    expect(ticket.tickets[0]).toMatchObject({ id: ticketId, bookingId });
  });
});
