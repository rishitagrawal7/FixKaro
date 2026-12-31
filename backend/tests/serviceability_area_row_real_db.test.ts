// G04/G23: a PIN is served because of its service-area row, not because someone is online
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { calculateAuthoritativeQuote } from '../src/services/pricing.service.js';
import { uniqueCode, uniquePhone, cleanupCreatedPhones } from './helpers/unique-values.js';

assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
const prisma = new PrismaClient();
let app: FastifyInstance;
const base = 800000 + Math.floor(Math.random() * 90000);
const served = String(base), paused = String(base + 1), off = String(base + 2), unlisted = String(base + 3);
const unserviceable = String(base + 4), noCity = String(base + 5);
let cityId: string;

const eligibility = async (payload: object) =>
  (await app.inject({ method: 'POST', url: '/api/v1/service-areas/check-eligibility', payload })).json().data;
const coverage = async (pincode: string) =>
  (await app.inject({ method: 'GET', url: `/api/v1/service-areas/check?pincode=${pincode}` })).json().data;

describe('serviceability comes from the service-area row (real DB)', () => {
  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const city = await prisma.serviceCity.create({ data: { name: `Area Test ${base}`, state: 'Madhya Pradesh' } });
    cityId = city.id;
    await prisma.serviceArea.createMany({
      data: [
        { pincode: served, cityId, areaName: 'Served' },
        { pincode: paused, cityId, areaName: 'Paused', isPaused: true },
        { pincode: off, cityId, areaName: 'Off', isEnabled: false },
        { pincode: unserviceable, cityId, areaName: 'Unserviceable', isServiceable: false },
        { pincode: noCity, areaName: 'No city' }
      ]
    });
  }, 60000);

  afterAll(async () => {
    await prisma.serviceArea.deleteMany({ where: { pincode: { in: [served, paused, off, unserviceable, noCity] } } });
    await prisma.serviceCity.delete({ where: { id: cityId } });
    await cleanupCreatedPhones(prisma);
    await app.close();
    await prisma.$disconnect();
  });

  it('serves a listed PIN even when nobody matching is online', async () => {
    const data = await eligibility({ pincode: served, categorySlug: `nobody-does-this-${base}` });
    expect(data.serviceAvailable).toBe(true);
    expect((await coverage(served)).isServed).toBe(true);
  });

  it('refuses a PIN with no row, a paused one and a switched-off one', async () => {
    for (const pincode of [unlisted, paused, off, unserviceable]) {
      expect((await eligibility({ pincode })).serviceAvailable, pincode).toBe(false);
      expect((await coverage(pincode)).isServed, pincode).toBe(false);
      const lookup = await app.inject({ method: 'GET', url: `/api/v1/service-areas/${pincode}` });
      expect(lookup.json().data?.isServiceable ?? false, pincode).toBe(false);
    }
  });

  it('serves a row that has no city, the same way booking does', async () => {
    expect((await eligibility({ pincode: noCity })).serviceAvailable).toBe(true);
    expect((await coverage(noCity)).isServed).toBe(true);
  });

  it('will not quote a price for a paused or switched-off PIN', async () => {
    const user = await prisma.user.create({
      data: { phone: uniquePhone(), role: 'CUSTOMER', customerProfile: { create: { fullName: 'Area Customer', referralCode: uniqueCode('SA') } } },
      include: { customerProfile: true }
    });
    for (const pincode of [paused, off]) {
      const address = await prisma.address.create({
        data: { customerId: user.customerProfile!.id, label: 'HOME', houseFlat: '1', streetArea: 'Test Road', city: 'Gwalior', pincode, latitude: 26.2183, longitude: 78.1828 }
      });
      await expect(calculateAuthoritativeQuote(prisma, { items: [{ serviceId: '00000000-0000-4000-8000-000000000000', quantity: 1 }], addressId: address.id, customerUserId: user.id }))
        .rejects.toThrow('not serviceable');
    }
  });
});
