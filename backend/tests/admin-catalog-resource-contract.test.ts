import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

const prisma = new PrismaClient();
const app = buildApp(prisma);
let adminToken = '';

describe('Admin catalog category response contract', () => {
  beforeAll(async () => {
    assertAllowedTestDatabase(getEnv().DATABASE_URL);
    await prisma.$connect();
    await app.ready();

    const admin = await prisma.user.findUnique({
      where: { phone: '+919999000001' },
      select: { id: true, role: true },
    });
    if (!admin) throw new Error('Demo admin is missing from fixkaro_test_b.');

    adminToken = signJwt(
      { userId: admin.id, role: admin.role },
      getEnv().JWT_SECRET,
    );
  });

  afterAll(async () => {
    await app.close();
    await prisma.$disconnect();
  });

  it('returns categories as a data list with no deletedAt filter failure', async () => {
    const response = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/catalog/categories?page=1&limit=20',
      headers: { authorization: `Bearer ${adminToken}` },
    });

    expect(response.statusCode).toBe(200);
    const body = response.json();
    expect(body.success).toBe(true);
    expect(Array.isArray(body.data)).toBe(true);
    expect(body.data[0]).toMatchObject({
      id: expect.any(String),
      name: expect.any(String),
      slug: expect.any(String),
    });
  });
});
