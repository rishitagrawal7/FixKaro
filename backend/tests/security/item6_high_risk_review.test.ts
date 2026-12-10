import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../../src/app.js';
import { getEnv } from '../../src/config/env.js';
import { generateRandomToken, hashValue, signJwt } from '../../src/utils/crypto.js';

describe('Item 6: High-Risk Security Review (Auth Role Resolution & Refresh Token Rotation)', () => {
  let app: any;
  const prisma = new PrismaClient();
  const createdUserIds: string[] = [];
  let customRoleId = '';

  beforeAll(async () => {
    app = buildApp(prisma as any);
    await app.ready();
  });

  afterAll(async () => {
    for (const uid of createdUserIds) {
      await prisma.refreshToken.deleteMany({ where: { userId: uid } }).catch(() => {});
      await prisma.adminUser.deleteMany({ where: { userId: uid } }).catch(() => {});
      await prisma.user.delete({ where: { id: uid } }).catch(() => {});
    }
    if (customRoleId) {
      await prisma.role.delete({ where: { id: customRoleId } }).catch(() => {});
    }
    await app.close();
  });

  it('Defect 1: concurrent refresh requests with the same token allow at most one 200', async () => {
    const ts = Date.now();
    const u = await prisma.user.create({
      data: { phone: `+9151${String(ts).slice(-8)}`, role: 'CUSTOMER', isActive: true },
    });
    createdUserIds.push(u.id);

    const rawRefresh = generateRandomToken();
    await prisma.refreshToken.create({
      data: {
        userId: u.id,
        tokenHash: hashValue(rawRefresh),
        expiresAt: new Date(ts + 3600_000),
        isRevoked: false,
      },
    });

    const [r1, r2] = await Promise.all([
      app.inject({ method: 'POST', url: '/api/v1/auth/refresh', payload: { refreshToken: rawRefresh } }),
      app.inject({ method: 'POST', url: '/api/v1/auth/refresh', payload: { refreshToken: rawRefresh } }),
    ]);

    const codes = [r1.statusCode, r2.statusCode].sort();
    expect(codes).toEqual([200, 401]);
  });

  it('Defect 2: refreshTokenHandler falls back to STAFF when DB role is non-preset custom name', async () => {
    const ts = Date.now();
    const u = await prisma.user.create({
      data: { phone: `+9152${String(ts).slice(-8)}`, role: 'STAFF', isActive: true },
    });
    createdUserIds.push(u.id);

    const au = await prisma.adminUser.create({
      data: { userId: u.id, fullName: 'Custom Role Staff', department: 'Audit' },
    });
    const role = await prisma.role.create({
      data: { name: `CUSTOM_AUDITOR_${String(ts).slice(-4)}`, description: 'Custom' },
    });
    customRoleId = role.id;
    await prisma.adminUserRole.create({
      data: { adminUserId: au.id, roleId: role.id },
    });

    const rawRefresh = generateRandomToken();
    await prisma.refreshToken.create({
      data: {
        userId: u.id,
        tokenHash: hashValue(rawRefresh),
        expiresAt: new Date(ts + 3600_000),
        isRevoked: false,
      },
    });

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/refresh',
      payload: { refreshToken: rawRefresh },
    });
    expect(res.statusCode).toBe(200);
    const accessToken = res.json().data.accessToken;

    const meRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/dashboard',
      headers: { authorization: `Bearer ${accessToken}` },
    });
    expect(meRes.statusCode).toBe(200);
  });

  it('Defect 3: demoted user (CUSTOMER in DB) with stale isSuperAdmin=true JWT cannot access admin routes', async () => {
    const ts = Date.now();
    const u = await prisma.user.create({
      data: { phone: `+9153${String(ts).slice(-8)}`, role: 'CUSTOMER', isActive: true },
    });
    createdUserIds.push(u.id);

    const staleAdminToken = signJwt(
      { userId: u.id, role: 'ADMIN', isSuperAdmin: true },
      getEnv().JWT_SECRET,
    );

    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/feature-flags',
      headers: { authorization: `Bearer ${staleAdminToken}` },
    });
    expect(res.statusCode).toBe(403);
  });
});
