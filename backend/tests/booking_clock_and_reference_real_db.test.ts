import { afterAll, afterEach, beforeAll, describe, expect, it, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { detectTechnicianScheduleConflict } from '../src/controllers/booking.controller.js';
import { setBookingReferenceGeneratorForTesting } from '../src/services/booking-reference.service.js';
import { istDate } from '../src/utils/ist.js';

/**
 * The booking path at the moments a day turns over (in India and in UTC) and at a slot's start, and
 * booking references that collide. The clock is faked; the database is real.
 */
describe('Booking: clock and references', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const pincode = `5${tag.slice(-5)}`;
  const users: string[] = [];
  let app: FastifyInstance;
  let customer = ''; let admin = '';
  let customerId = ''; let addressId = ''; let serviceId = ''; let categoryId = '';

  const call = (method: 'GET' | 'POST', url: string, token: string, payload?: object) =>
    app.inject({ method, url, headers: { authorization: `Bearer ${token}` }, ...(payload ? { payload } : {}) });
  const at = (iso: string) => { vi.useFakeTimers({ toFake: ['Date'] }); vi.setSystemTime(new Date(iso)); };
  // A fresh token at the faked moment, so it is valid then
  const token = (userId: string, role: string) => signJwt({ userId, role: role as any }, getEnv().JWT_SECRET, 3600);
  let customerUserId = '';
  const book = (startIso: string, extra: object = {}) =>
    call('POST', '/api/v1/bookings', token(customerUserId, 'CUSTOMER'), {
      items: [{ serviceId, quantity: 1 }], addressId, paymentMethod: 'COD', scheduledStartTime: startIso, ...extra
    });

  const tomorrow = istDate(new Date(), 1);
  const dayAfter = istDate(new Date(), 2);
  const instants: [string, string][] = [
    ['23:50 IST', `${tomorrow}T23:50:00+05:30`],
    ['00:05 IST', `${dayAfter}T00:05:00+05:30`],
    ['18:29 UTC', `${tomorrow}T18:29:00Z`],
    ['18:31 UTC', `${tomorrow}T18:31:00Z`],
    ['just before 09:00 IST', `${tomorrow}T08:59:00+05:30`],
    ['just after 09:00 IST', `${tomorrow}T09:01:00+05:30`]
  ];

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const user = async (n: string, role: 'ADMIN' | 'CUSTOMER') => {
      const u = await prisma.user.create({ data: { phone: `+9159${tag}${n}`, role } });
      users.push(u.id);
      return u.id;
    };
    customerUserId = await user('1', 'CUSTOMER');
    customer = token(customerUserId, 'CUSTOMER');
    admin = signJwt({ userId: await user('9', 'ADMIN'), role: 'SUPER_ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET, 3600);
    customerId = (await prisma.customerProfile.create({ data: { userId: customerUserId, fullName: 'Clock Customer', referralCode: `CK${tag}` } })).id;
    categoryId = (await prisma.serviceCategory.create({ data: { name: `Clock ${tag}`, slug: `clock-${tag}` } as any })).id;
    serviceId = (await prisma.service.create({ data: { categoryId, title: `Clock service ${tag}`, basePricePaise: 49900n, durationMinutes: 60 } as any })).id;
    await prisma.serviceArea.create({ data: { pincode, cityName: 'Gwalior', areaName: 'Test area', isExpressSupported: true } });
    addressId = (await prisma.address.create({ data: { customerId, houseFlat: '1', streetArea: 'Road', city: 'Gwalior', pincode } })).id;
  }, 60000);

  afterEach(() => { vi.useRealTimers(); setBookingReferenceGeneratorForTesting(null); });

  afterAll(async () => {
    vi.useRealTimers();
    const bookings = (await prisma.booking.findMany({ where: { customerId }, select: { id: true } })).map((b) => b.id);
    for (const table of ['cashCollection', 'financialLedger', 'payment', 'bookingItem', 'bookingInternalNote', 'bookingTimeline'] as const) {
      await (prisma as any)[table]?.deleteMany?.({ where: { bookingId: { in: bookings } } }).catch(() => {});
    }
    await prisma.auditLog.deleteMany({ where: { OR: [{ entityId: { in: bookings } }, { actorId: { in: users } }] } });
    await prisma.booking.deleteMany({ where: { id: { in: bookings } } });
    await prisma.address.deleteMany({ where: { id: addressId } });
    await prisma.serviceArea.deleteMany({ where: { pincode } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await prisma.customerProfile.deleteMany({ where: { id: customerId } });
    await prisma.user.deleteMany({ where: { id: { in: users } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  describe.each(instants)('at %s', (_name, iso) => {
    it('quotes and books: nothing in the path depends on the hour or the day', async () => {
      at(iso);
      const t = token(customerUserId, 'CUSTOMER');
      for (const isExpress of [false, true]) {
        const quote = await call('POST', '/api/v1/bookings/quote', t, { items: [{ serviceId, quantity: 1 }], addressId, isExpress });
        expect(quote.statusCode, quote.body).toBe(200);
        expect(quote.json().data.subtotalRupees).toBe(499);
      }
      const start = new Date(Date.now() + 24 * 3600000).toISOString();
      const created = await book(start);
      expect(created.statusCode, created.body).toBe(201);
    });

    it('offers the next seven days by India\'s calendar', async () => {
      at(iso);
      const id = (await book(new Date(Date.now() + 26 * 3600000).toISOString())).json().data.id;
      const res = await call('GET', `/api/v1/bookings/${id}/available-slots`, token(customerUserId, 'CUSTOMER'));
      expect(res.statusCode, res.body).toBe(200);
      expect(res.json().data.availableDates).toEqual(Array.from({ length: 7 }, (_, i) => istDate(new Date(), i + 1)));
    });
  });

  it('allows a slot that started a moment ago, and refuses one that started a while ago', async () => {
    at(`${tomorrow}T10:00:00+05:30`);
    expect((await book(new Date(Date.now() - 4 * 60000).toISOString())).statusCode).toBe(201);
    const late = await book(new Date(Date.now() - 6 * 60000).toISOString());
    expect(late.statusCode).toBe(400);
    expect(late.json().error.code).toBe('PAST_DATE_NOT_ALLOWED');
  });

  it('reschedules into a slot until the minute it starts', async () => {
    const slot = '09:00 AM - 11:00 AM';
    for (const [clock, status] of [[`${tomorrow}T08:59:00+05:30`, 200], [`${tomorrow}T09:01:00+05:30`, 400]] as const) {
      at(clock);
      const id = (await book(new Date(Date.now() + 5 * 86400000).toISOString())).json().data.id;
      const res = await call('POST', `/api/v1/bookings/${id}/reschedule`, token(customerUserId, 'CUSTOMER'), { newScheduledDate: tomorrow, newScheduledSlot: slot });
      expect(res.statusCode, `${clock} ${res.body}`).toBe(status);
      vi.useRealTimers();
    }
  });

  it('calls yesterday, in India, a past date even in the first hours of a new Indian day', async () => {
    at(`${dayAfter}T00:05:00+05:30`); // still the same UTC day as `tomorrow`
    const id = (await book(new Date(Date.now() + 3 * 86400000).toISOString())).json().data.id;
    const res = await call('POST', `/api/v1/bookings/${id}/reschedule`, token(customerUserId, 'CUSTOMER'), { newScheduledDate: tomorrow, newScheduledSlot: '09:00 AM - 11:00 AM' });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.message).toMatch(/past date/i);
    const check = await detectTechnicianScheduleConflict(prisma, { technicianId: null, targetDate: tomorrow, targetSlot: '09:00 AM - 11:00 AM' });
    expect(check.hasConflict).toBe(true);
    expect(check.conflictReason).toMatch(/past/i);
  });

  describe('booking references that collide', () => {
    // Every reference is drawn twice, so half the creates meet a taken reference and must draw again
    const collidingGenerator = () => {
      let drawn = 0;
      return (prefix: string) => `${prefix}-${tag.slice(-4)}-${String(Math.floor(drawn++ / 2)).padStart(4, '0')}`;
    };

    it('50 customers booking at once all get a booking, each with its own reference', async () => {
      setBookingReferenceGeneratorForTesting(collidingGenerator());
      const results = await Promise.all(Array.from({ length: 50 }, (_, i) =>
        book(new Date(Date.now() + (2 + i) * 3600000).toISOString())));
      expect(results.map((r) => r.statusCode), results.find((r) => r.statusCode !== 201)?.body).toEqual(Array(50).fill(201));
      const refs = results.map((r) => r.json().data.bookingReference);
      expect(new Set(refs).size).toBe(50);
      expect(await prisma.booking.count({ where: { bookingReference: { in: refs } } })).toBe(50);
    }, 90000);

    it('a reference already in the database is skipped, not an error', async () => {
      const taken = `FXK-${tag.slice(-4)}-TAKEN`;
      const existing = await book(new Date(Date.now() + 9 * 3600000).toISOString());
      await prisma.booking.update({ where: { id: existing.json().data.id }, data: { bookingReference: taken } });
      let drawn = 0;
      setBookingReferenceGeneratorForTesting(() => (drawn++ < 3 ? taken : `FXK-${tag.slice(-4)}-FRESH`));
      const res = await book(new Date(Date.now() + 10 * 3600000).toISOString());
      expect(res.statusCode, res.body).toBe(201);
      expect(res.json().data.bookingReference).toBe(`FXK-${tag.slice(-4)}-FRESH`);
    });

    it('the office creating bookings for customers at once gets distinct references too', async () => {
      setBookingReferenceGeneratorForTesting(collidingGenerator());
      const results = await Promise.all(Array.from({ length: 20 }, (_, i) =>
        call('POST', '/api/v1/admin/bookings-center/create-on-behalf', admin, {
          customerId, addressId, serviceId, scheduledStartTime: new Date(Date.now() + (30 + i) * 3600000).toISOString(), reason: 'Booked by phone'
        })));
      expect(results.map((r) => r.statusCode < 300), results.find((r) => r.statusCode >= 300)?.body).toEqual(Array(20).fill(true));
      const refs = results.map((r) => r.json().data?.bookingReference ?? r.json().data?.booking?.bookingReference ?? r.json().data?.reference);
      expect(refs.every(Boolean), JSON.stringify(results[0].json())).toBe(true);
      expect(new Set(refs).size).toBe(20);
    }, 90000);
  });
});
