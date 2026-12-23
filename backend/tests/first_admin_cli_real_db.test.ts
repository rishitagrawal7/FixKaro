import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { createFirstAdmin, FirstAdminError } from '../src/services/first-admin.service.js';
import { generateTotpSecret } from '../src/utils/totp.helper.js';
import { totpNow } from './helpers/totp-now.js';

/** LA-02: a fresh database gets its founder from the server, with two-step login already on. */
describe('First admin from the server CLI', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const password = `Fa-${tag}-long-enough`;
  const phones = [1, 2, 3].map((i) => `+9163${tag.slice(-6)}0${i}`);
  let app: FastifyInstance;

  const input = (phone: string, secret = generateTotpSecret()) => ({
    phone, fullName: `Founder ${tag}`, email: null, password, totpSecret: secret, totpCode: totpNow(secret),
  });
  const code = (p: Promise<unknown>) => p.then(() => 'created', (e) => (e instanceof FirstAdminError ? e.code : String(e)));

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
  });

  afterAll(async () => {
    const users = await prisma.user.findMany({ where: { phone: { in: phones } }, include: { adminUser: true } });
    const ids = users.map((u) => u.id);
    await prisma.adminTotp.deleteMany({ where: { adminUserId: { in: ids } } });
    await prisma.auditLog.deleteMany({ where: { actorId: { in: ids } } });
    await prisma.refreshToken.deleteMany({ where: { userId: { in: ids } } });
    await prisma.adminUserRole.deleteMany({ where: { adminUserId: { in: users.map((u) => u.adminUser?.id ?? '00000000-0000-0000-0000-000000000000') } } });
    await prisma.adminUser.deleteMany({ where: { userId: { in: ids } } });
    await prisma.user.deleteMany({ where: { id: { in: ids } } });
    await app.close();
    await prisma.$disconnect();
  });

  it('creates the founder when nobody can sign in (rolled back afterwards)', async () => {
    const rollback = new Error('rollback');
    await expect(prisma.$transaction(async (tx) => {
      await tx.adminUser.updateMany({ data: { passwordHash: null } });
      const inside = { $transaction: (fn: (t: unknown) => unknown) => fn(tx) } as unknown as PrismaClient;
      expect(await code(createFirstAdmin(inside, input(phones[2])))).toBe('created');
      expect(await code(createFirstAdmin(inside, input(phones[1])))).toBe('ADMIN_EXISTS');
      throw rollback;
    }, { timeout: 30000 })).rejects.toBe(rollback);
  });

  it('refuses once an admin exists, unless told to add another; that admin signs in only with the code', async () => {
    const secret = generateTotpSecret();
    await createFirstAdmin(prisma, input(phones[0], secret), { addAnother: true });
    expect(await code(createFirstAdmin(prisma, input(phones[1])))).toBe('ADMIN_EXISTS');
    expect(await prisma.user.count({ where: { phone: phones[1] } })).toBe(0);
    expect(await code(createFirstAdmin(prisma, input(phones[0]), { addAnother: true }))).toBe('PHONE_IN_USE');

    const user = await prisma.user.findUniqueOrThrow({ where: { phone: phones[0] } });
    const audit = await prisma.auditLog.findFirstOrThrow({ where: { actorId: user.id, action: 'ADMIN_CREATED_BY_SERVER_CLI' } });
    expect(JSON.stringify(audit)).not.toContain(secret);
    expect(JSON.stringify(audit)).not.toContain(password);

    const login = (totpCode?: string) => app.inject({
      method: 'POST', url: '/api/v1/admin/auth/login', headers: { 'x-forwarded-for': `10.63.${Number(tag) % 250}.${totpCode ? 2 : 1}` },
      payload: { identifier: phones[0], password, ...(totpCode ? { totpCode } : {}) },
    });
    expect((await login()).json().error.code).toBe('TOTP_REQUIRED');
    const signedIn = await login(totpNow(secret, 1));
    expect(signedIn.statusCode, signedIn.body).toBe(200);
  });

  it('saves nothing for a wrong code or a short password, and will not convert a customer', async () => {
    expect(await code(createFirstAdmin(prisma, { ...input(phones[1]), totpCode: 'abcdef' }, { addAnother: true }))).toBe('INVALID_TOTP');
    expect(await code(createFirstAdmin(prisma, { ...input(phones[1]), password: 'short' }, { addAnother: true }))).toBe('INVALID_INPUT');
    expect(await prisma.user.count({ where: { phone: phones[1] } })).toBe(0);
    await prisma.user.create({ data: { phone: phones[1], role: 'STAFF', isActive: false } });
    expect(await code(createFirstAdmin(prisma, input(phones[1]), { addAnother: true }))).toBe('PHONE_IN_USE');
    await prisma.user.update({ where: { phone: phones[1] }, data: { role: 'CUSTOMER', isActive: true } });
    expect(await code(createFirstAdmin(prisma, input(phones[1]), { addAnother: true }))).toBe('PHONE_IN_USE');
  });
});
