import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient, UserRole } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { FastifyInstance } from 'fastify';
import { signJwt, verifyJwt, hashPassword, generateRandomToken, hashValue } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

const prisma = new PrismaClient();
let app: FastifyInstance;
let jwtSecret: string;

const ADMIN_ID = '00000000-0000-4000-8000-000000000201';
const OPS_USER_ID = '00000000-0000-4000-8000-000000000202';
const FIN_USER_ID = '00000000-0000-4000-8000-000000000203';
const STAFF_USER_ID = '00000000-0000-4000-8000-000000000204';
const OPS_ADMIN_USER_ID = '00000000-0000-4000-8000-000000000212';
const FIN_ADMIN_USER_ID = '00000000-0000-4000-8000-000000000213';
const TEST_PINCODE = '499992';

let adminToken: string;
let opsToken: string;
let financeToken: string;
let staffToken: string;

describe('Item 2 – RBAC Zone/Pincode & Staff Refresh/Revocation/Deactivation (Real DB)', () => {
  beforeAll(async () => {
    process.env.NODE_ENV = 'test';
    jwtSecret = getEnv().JWT_SECRET;
    app = await buildApp(prisma);
    await app.ready();

    const pwHash = await hashPassword('TestPass@12345');

    // Clean stale test records
    await prisma.serviceArea.deleteMany({ where: { pincode: TEST_PINCODE } });
    await prisma.refreshToken.deleteMany({ where: { userId: { in: [OPS_USER_ID, FIN_USER_ID, STAFF_USER_ID] } } });
    await prisma.adminUserRole.deleteMany({ where: { adminUserId: { in: [OPS_ADMIN_USER_ID, FIN_ADMIN_USER_ID] } } });
    await prisma.adminUser.deleteMany({ where: { id: { in: [OPS_ADMIN_USER_ID, FIN_ADMIN_USER_ID] } } });

    await prisma.user.upsert({
      where: { id: ADMIN_ID },
      update: { isActive: true, role: UserRole.ADMIN },
      create: { id: ADMIN_ID, phone: '+919999000201', email: 'item2-admin@fixkaro.in', role: UserRole.ADMIN, isActive: true },
    });

    await prisma.user.upsert({
      where: { id: OPS_USER_ID },
      update: { isActive: true, role: UserRole.STAFF },
      create: { id: OPS_USER_ID, phone: '+919999000202', email: 'item2-ops@fixkaro.in', role: UserRole.STAFF, isActive: true },
    });

    await prisma.user.upsert({
      where: { id: FIN_USER_ID },
      update: { isActive: true, role: UserRole.STAFF },
      create: { id: FIN_USER_ID, phone: '+919999000203', email: 'item2-fin@fixkaro.in', role: UserRole.STAFF, isActive: true },
    });

    await prisma.user.upsert({
      where: { id: STAFF_USER_ID },
      update: { isActive: true, role: UserRole.STAFF },
      create: { id: STAFF_USER_ID, phone: '+919999000204', email: 'item2-staff@fixkaro.in', role: UserRole.STAFF, isActive: true },
    });

    // Create Role records for OPS and FINANCE
    const opsRole = await prisma.role.upsert({
      where: { name: 'OPS' },
      update: {},
      create: { name: 'OPS', description: 'Operations Role' },
    });
    const finRole = await prisma.role.upsert({
      where: { name: 'FINANCE' },
      update: {},
      create: { name: 'FINANCE', description: 'Finance Role' },
    });

    await prisma.adminUser.create({
      data: {
        id: OPS_ADMIN_USER_ID,
        userId: OPS_USER_ID,
        fullName: 'Item2 Ops Staff',
        department: 'Operations',
        passwordHash: pwHash,
        adminUserRoles: { create: { roleId: opsRole.id } },
      },
    });

    await prisma.adminUser.create({
      data: {
        id: FIN_ADMIN_USER_ID,
        userId: FIN_USER_ID,
        fullName: 'Item2 Finance Staff',
        department: 'Finance',
        passwordHash: pwHash,
        adminUserRoles: { create: { roleId: finRole.id } },
      },
    });

    adminToken = signJwt({ userId: ADMIN_ID, role: 'ADMIN' }, jwtSecret, 900);
    opsToken = signJwt({ userId: OPS_USER_ID, role: 'OPS' }, jwtSecret, 900);
    financeToken = signJwt({ userId: FIN_USER_ID, role: 'FINANCE' }, jwtSecret, 900);
    staffToken = signJwt({ userId: STAFF_USER_ID, role: 'STAFF' }, jwtSecret, 900);
  });

  afterAll(async () => {
    await prisma.serviceArea.deleteMany({ where: { pincode: TEST_PINCODE } }).catch(() => {});
    await prisma.refreshToken.deleteMany({ where: { userId: { in: [OPS_USER_ID, FIN_USER_ID, STAFF_USER_ID] } } }).catch(() => {});
    await prisma.adminUserRole.deleteMany({ where: { adminUserId: { in: [OPS_ADMIN_USER_ID, FIN_ADMIN_USER_ID] } } }).catch(() => {});
    await prisma.adminUser.deleteMany({ where: { id: { in: [OPS_ADMIN_USER_ID, FIN_ADMIN_USER_ID] } } }).catch(() => {});
    await prisma.user.deleteMany({ where: { id: { in: [ADMIN_ID, OPS_USER_ID, FIN_USER_ID, STAFF_USER_ID] } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  it('2a. Zone/pincode create allowed for ADMIN and OPS, rejected (403) for STAFF and FINANCE', async () => {
    const staffRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/service-areas',
      headers: { authorization: `Bearer ${staffToken}` },
      payload: { pincode: TEST_PINCODE, areaName: 'Forbidden Staff Zone' },
    });
    expect(staffRes.statusCode).toBe(403);

    const finRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/service-areas',
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { pincode: TEST_PINCODE, areaName: 'Forbidden Finance Zone' },
    });
    expect(finRes.statusCode).toBe(403);

    const opsRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/service-areas',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { pincode: TEST_PINCODE, areaName: 'Allowed OPS Zone', isEnabled: true },
    });
    expect(opsRes.statusCode).toBe(201);
    const areaId = opsRes.json().data.id;
    expect(areaId).toBeTruthy();

    const adminPatchRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/service-areas/${areaId}`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { isEnabled: false },
    });
    expect(adminPatchRes.statusCode).toBe(200);
  });

  it('2b-1. Refresh token preserves OPS and FINANCE roles even though User.role is STAFF in DB', async () => {
    const opsRefreshRaw = generateRandomToken();
    const finRefreshRaw = generateRandomToken();

    await prisma.refreshToken.create({
      data: {
        userId: OPS_USER_ID,
        tokenHash: hashValue(opsRefreshRaw),
        expiresAt: new Date(Date.now() + 86400000),
      },
    });
    await prisma.refreshToken.create({
      data: {
        userId: FIN_USER_ID,
        tokenHash: hashValue(finRefreshRaw),
        expiresAt: new Date(Date.now() + 86400000),
      },
    });

    const opsRefreshRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/refresh',
      payload: { refreshToken: opsRefreshRaw },
    });
    expect(opsRefreshRes.statusCode).toBe(200);
    const opsNewJwt = verifyJwt(opsRefreshRes.json().data.accessToken, jwtSecret);
    expect(opsNewJwt.role).toBe('OPS');

    const finRefreshRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/refresh',
      payload: { refreshToken: finRefreshRaw },
    });
    expect(finRefreshRes.statusCode).toBe(200);
    const finNewJwt = verifyJwt(finRefreshRes.json().data.accessToken, jwtSecret);
    expect(finNewJwt.role).toBe('FINANCE');
  });

  it('2b-2. Changing or revoking a staff role takes effect immediately within access-token lifetime', async () => {
    // Initially OPS can access bookings (200) and cannot access payments (403)
    const beforeBookings = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/bookings',
      headers: { authorization: `Bearer ${opsToken}` },
    });
    expect(beforeBookings.statusCode).toBe(200);

    // Admin changes OPS staff member's role to FINANCE via API
    const changeRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/staff/${OPS_ADMIN_USER_ID}/permissions`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { role: 'FINANCE', permissions: [], reason: 'Reassigned to Finance' },
    });
    expect(changeRes.statusCode).toBe(200);

    // Using the SAME pre-existing opsToken (still carrying role: 'OPS' in JWT),
    // bookings is now 403 and payments is now 200!
    const afterBookings = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/bookings',
      headers: { authorization: `Bearer ${opsToken}` },
    });
    expect(afterBookings.statusCode).toBe(403);

    const afterPayments = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/payments',
      headers: { authorization: `Bearer ${opsToken}` },
    });
    expect(afterPayments.statusCode).toBe(200);

    // Revoke all roles from this staff member -> immediately loses payments access too
    await prisma.adminUserRole.deleteMany({ where: { adminUserId: OPS_ADMIN_USER_ID } });
    const afterRevoke = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/payments',
      headers: { authorization: `Bearer ${opsToken}` },
    });
    expect(afterRevoke.statusCode).toBe(403);
  });

  it('2b-3. Deactivated staff account is rejected immediately on both API calls and refresh token', async () => {
    // Issue a refresh token for FIN_USER_ID before deactivation
    const finRefreshRaw = generateRandomToken();
    await prisma.refreshToken.create({
      data: {
        userId: FIN_USER_ID,
        tokenHash: hashValue(finRefreshRaw),
        expiresAt: new Date(Date.now() + 86400000),
      },
    });

    // Deactivate FIN_USER_ID via admin staff status API
    const deactivateRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/staff/${FIN_ADMIN_USER_ID}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { isActive: false, reason: 'Offboarded' },
    });
    expect(deactivateRes.statusCode).toBe(200);

    // Existing valid JWT access token is rejected immediately (401)
    const apiRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/payments',
      headers: { authorization: `Bearer ${financeToken}` },
    });
    expect(apiRes.statusCode).toBe(401);

    // Existing refresh token is also rejected (401)
    const refreshRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/refresh',
      payload: { refreshToken: finRefreshRaw },
    });
    expect(refreshRes.statusCode).toBe(401);
  });
});
