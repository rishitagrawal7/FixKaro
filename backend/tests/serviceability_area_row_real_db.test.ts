// G04/G23: a PIN is served because of its service-area row, not because someone is online
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
const prisma = new PrismaClient();
let app: FastifyInstance;
const base = 800000 + Math.floor(Math.random() * 90000);
const served = String(base), paused = String(base + 1), off = String(base + 2), unlisted = String(base + 3);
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
        { pincode: off, cityId, areaName: 'Off', isEnabled: false }
      ]
    });
  }, 60000);

  afterAll(async () => {
    await prisma.serviceArea.deleteMany({ where: { pincode: { in: [served, paused, off] } } });
    await prisma.serviceCity.delete({ where: { id: cityId } });
    await app.close();
    await prisma.$disconnect();
  });

  it('serves a listed PIN even when nobody matching is online', async () => {
    const data = await eligibility({ pincode: served, categorySlug: `nobody-does-this-${base}` });
    expect(data.serviceAvailable).toBe(true);
    expect((await coverage(served)).isServed).toBe(true);
  });

  it('refuses a PIN with no row, a paused one and a switched-off one', async () => {
    for (const pincode of [unlisted, paused, off]) {
      expect((await eligibility({ pincode })).serviceAvailable, pincode).toBe(false);
      expect((await coverage(pincode)).isServed, pincode).toBe(false);
    }
  });
});
