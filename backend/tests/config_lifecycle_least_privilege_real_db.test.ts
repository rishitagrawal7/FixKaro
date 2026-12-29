import { randomBytes } from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { uniquePhone, cleanupCreatedPhones } from './helpers/unique-values.js';

// The server connects as a role that reads and writes rows but cannot create, alter or drop anything
assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
const owner = new PrismaClient();
const role = `fk_app_test_${randomBytes(4).toString('hex')}`;
const password = randomBytes(24).toString('hex');
const configKey = `lp-${role}`;
let limited: PrismaClient;
let app: FastifyInstance;
let token: string;
let userId: string;

const call = (method: 'GET' | 'PUT' | 'POST', url: string, payload?: object) =>
  app.inject({ method, url: `/api/v1/admin/config-lifecycle${url}`, headers: { authorization: `Bearer ${token}` }, ...(payload ? { payload } : {}) });

beforeAll(async () => {
  await owner.$executeRawUnsafe(`CREATE ROLE ${role} WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD '${password}'`);
  await owner.$executeRawUnsafe(`GRANT USAGE ON SCHEMA public TO ${role}`);
  await owner.$executeRawUnsafe(`GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO ${role}`);
  await owner.$executeRawUnsafe(`GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO ${role}`);
  const url = new URL(process.env.DATABASE_URL!);
  url.username = role;
  url.password = password;
  limited = new PrismaClient({ datasources: { db: { url: url.toString() } } });
  app = buildApp(limited);
  await app.ready();
  const user = await owner.user.create({ data: { phone: uniquePhone(), role: 'ADMIN' } });
  userId = user.id;
  token = signJwt({ userId, role: 'ADMIN' }, getEnv().JWT_SECRET);
}, 60000);

afterAll(async () => {
  await app?.close();
  await limited?.$disconnect();
  await owner.$executeRaw`DELETE FROM config_lifecycle_history WHERE config_key = ${configKey}`;
  await owner.$executeRaw`DELETE FROM config_lifecycle WHERE config_key = ${configKey}`;
  await owner.$executeRawUnsafe(`DROP OWNED BY ${role}`);
  await owner.$executeRawUnsafe(`DROP ROLE ${role}`);
  if (userId) await owner.auditLog.deleteMany({ where: { actorId: userId } });
  await cleanupCreatedPhones(owner);
  await owner.$disconnect();
});

describe('Config lifecycle under a least-privilege database role', () => {
  it('the role really cannot create tables', async () => {
    await expect(limited.$executeRawUnsafe('CREATE TABLE IF NOT EXISTS config_lifecycle (id TEXT)')).rejects.toThrow(/permission denied/i);
  });

  it('saves a draft, approves, publishes, lists and rolls back', async () => {
    const draft = (value: number, extra: object = {}) => call('PUT', `/${configKey}/draft`, { draftValues: { value }, ...extra });
    const publish = () => call('POST', `/${configKey}/publish`, { reason: 'test publish' });

    const first = await draft(1, { approveRequired: true, scheduledPublishAt: '2030-01-01T10:00:00.000Z' });
    expect(first.statusCode, first.body).toBe(200);
    expect((await publish()).statusCode).toBe(403);
    expect((await call('POST', `/${configKey}/approve`, {})).statusCode).toBe(200);
    const published = await publish();
    expect(published.statusCode, published.body).toBe(200);

    expect((await draft(2)).statusCode).toBe(200);
    const second = await publish();
    expect(second.statusCode, second.body).toBe(200);

    const list = await call('GET', `?configKey=${configKey}`);
    expect(list.json().data[0].published_values).toEqual({ value: 2 });
    const history = await call('GET', `/${configKey}/history`);
    expect(history.json().data.length).toBe(2);

    const back = await call('POST', `/${configKey}/rollback`, { rollbackToken: second.json().data.rollbackToken, reason: 'test rollback' });
    expect(back.statusCode, back.body).toBe(200);
    expect((await call('GET', `?configKey=${configKey}`)).json().data[0].published_values).toEqual({ value: 1 });
  });

  it('refuses a publish time that is not a date', async () => {
    for (const scheduledPublishAt of ['next week', 'foo 2030', 5, '2030-13-45T99:00']) {
      const bad = await call('PUT', `/${configKey}/draft`, { draftValues: { value: 3 }, scheduledPublishAt });
      expect(bad.statusCode, String(scheduledPublishAt)).toBe(400);
    }
  });
});
