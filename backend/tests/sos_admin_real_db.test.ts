import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

/** An SOS raised by a customer or worker must reach the admin SOS screen and keep its status. */
describe('Admin SOS screen shows real alerts', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  let app: FastifyInstance;
  let customer = ''; let worker = ''; let admin = ''; let customerId = ''; let workerId = '';
  const users: string[] = [];

  const call = (method: 'GET' | 'POST' | 'PATCH', url: string, token: string, payload?: object) =>
    app.inject({ method, url, headers: { authorization: `Bearer ${token}` }, payload });
  const screen = async () =>
    (await call('GET', '/api/v1/admin/safety/sos-incidents', admin)).json().data.filter((i: any) => i.customerId === customerId || i.workerId === workerId);

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const user = async (suffix: string, role: 'CUSTOMER' | 'WORKER' | 'ADMIN') => {
      const u = await prisma.user.create({ data: { phone: `+9159${tag}${suffix}`, role } });
      users.push(u.id);
      return u.id;
    };
    const c = await user('01', 'CUSTOMER');
    customerId = (await prisma.customerProfile.create({ data: { userId: c, fullName: 'SOS Customer', referralCode: `SOS${tag}` } })).id;
    workerId = await user('02', 'WORKER');
    await prisma.workerProfile.create({ data: { userId: workerId, fullName: 'SOS Worker' } });
    customer = signJwt({ userId: c, role: 'CUSTOMER' }, getEnv().JWT_SECRET, 3600);
    worker = signJwt({ userId: workerId, role: 'WORKER' }, getEnv().JWT_SECRET, 3600);
    admin = signJwt({ userId: await user('90', 'ADMIN'), role: 'SUPER_ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET, 3600);
  }, 60000);

  afterAll(async () => {
    await prisma.customerSosIncident.deleteMany({ where: { OR: [{ customerId }, { workerId }] } });
    await prisma.workerSupportTicket.deleteMany({ where: { workerId } });
    await prisma.customerProfile.deleteMany({ where: { id: customerId } });
    await prisma.workerProfile.deleteMany({ where: { userId: workerId } });
    await prisma.user.deleteMany({ where: { id: { in: users } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  it('customer and worker alerts appear, and an acknowledgement is saved', async () => {
    expect((await call('POST', '/api/v1/customer/sos', customer, { latitude: 26.2, longitude: 78.1 })).statusCode).toBeLessThan(300);
    expect((await call('POST', '/api/v1/worker/sos', worker, { reason: 'Need help' })).statusCode).toBeLessThan(300);

    const shown = await screen();
    expect(shown.map((i: any) => i.triggerType).sort()).toEqual(['PANIC_BUTTON', 'WORKER_PANIC_BUTTON']);
    expect(shown.every((i: any) => i.status === 'TRIGGERED' && i.severity === 'CRITICAL')).toBe(true);

    const updated = await call('PATCH', `/api/v1/admin/safety/sos-incidents/${shown[0].id}/status`, admin, { status: 'ACKNOWLEDGED', resolutionNotes: 'Called' });
    expect(updated.statusCode, updated.body).toBe(200);
    const row = await prisma.customerSosIncident.findUniqueOrThrow({ where: { id: shown[0].id } });
    expect(row.status).toBe('ACKNOWLEDGED');
    expect((await call('PATCH', '/api/v1/admin/safety/sos-incidents/00000000-0000-4000-8000-000000000999/status', admin, { status: 'RESOLVED' })).statusCode).toBe(404);
  });
});
