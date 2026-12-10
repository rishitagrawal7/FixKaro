import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient, UserRole } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

const prisma = new PrismaClient();
const app = buildApp(prisma);
let adminToken = '';
let createdUserId = '';
let createdCategoryId = '';

describe('Admin catalog category response contract', () => {
  beforeAll(async () => {
    assertAllowedTestDatabase(getEnv().DATABASE_URL);
    await prisma.$connect();
    await app.ready();

    const suffix = `${Date.now()}_${Math.floor(Math.random() * 10000)}`;
    const uniquePhone = `+9198${String(Date.now()).slice(-8)}`;
    const admin = await prisma.user.create({
      data: {
        phone: uniquePhone,
        email: `catalog_contract_${suffix}@fixkaro.test`,
        role: UserRole.ADMIN,
        isActive: true,
      },
      select: { id: true, role: true },
    });
    createdUserId = admin.id;

    const category = await prisma.serviceCategory.create({
      data: {
        name: `Contract Test Category ${suffix}`,
        slug: `contract-test-cat-${suffix}`,
        sortOrder: 999,
        isActive: true,
      },
      select: { id: true },
    });
    createdCategoryId = category.id;

    adminToken = signJwt(
      { userId: admin.id, role: 'SUPER_ADMIN', isSuperAdmin: true },
      getEnv().JWT_SECRET,
    );
  });

  afterAll(async () => {
    if (createdCategoryId) {
      await prisma.serviceCategory.delete({ where: { id: createdCategoryId } }).catch(() => {});
    }
    if (createdUserId) {
      await prisma.user.delete({ where: { id: createdUserId } }).catch(() => {});
    }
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
    expect(body.data.length).toBeGreaterThan(0);
    expect(body.data[0]).toMatchObject({
      id: expect.any(String),
      name: expect.any(String),
      slug: expect.any(String),
    });
  });
});
