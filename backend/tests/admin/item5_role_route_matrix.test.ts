import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../../src/app.js';
import { getEnv } from '../../src/config/env.js';
import { signJwt } from '../../src/utils/crypto.js';

type RoleKey =
  | 'SUPER_ADMIN'
  | 'ADMIN'
  | 'OPS'
  | 'FINANCE'
  | 'STAFF'
  | 'DEACTIVATED_STAFF'
  | 'CUSTOMER'
  | 'WORKER'
  | 'NONE';

describe('Item 5: Pilot-Critical Admin Role x Route Matrix (Real DB)', () => {
  let app: any;
  const prisma = new PrismaClient();
  const tokens: Record<RoleKey, string> = {} as any;
  const createdUserIds: string[] = [];
  let workerProfileId = '';
  let customerProfileId = '';
  let addressId = '';
  let bookingId = '';
  let payoutId = '';

  beforeAll(async () => {
    app = buildApp(prisma as any);
    await app.ready();
    const ts = Date.now();
    const secret = getEnv().JWT_SECRET;

    async function makeUser(phoneSuffix: string, role: any, isActive = true, presetRoleName?: string) {
      const u = await prisma.user.create({
        data: { phone: `+9161${phoneSuffix}${String(ts).slice(-6)}`, role, isActive },
      });
      createdUserIds.push(u.id);
      if (['ADMIN', 'STAFF'].includes(role)) {
        const au = await prisma.adminUser.create({
          data: { userId: u.id, fullName: `Matrix ${presetRoleName || role}`, department: 'Ops' },
        });
        if (presetRoleName) {
          const r = await prisma.role.upsert({
            where: { name: presetRoleName },
            update: {},
            create: { name: presetRoleName, description: `${presetRoleName} role` },
          });
          await prisma.adminUserRole.create({
            data: { adminUserId: au.id, roleId: r.id },
          });
        }
      }
      return u;
    }

    const superAdmin = await makeUser('01', 'ADMIN', true);
    tokens.SUPER_ADMIN = signJwt({ userId: superAdmin.id, role: 'ADMIN', isSuperAdmin: true }, secret);

    const admin = await makeUser('02', 'ADMIN', true);
    tokens.ADMIN = signJwt({ userId: admin.id, role: 'ADMIN', isSuperAdmin: false }, secret);

    const ops = await makeUser('03', 'STAFF', true, 'OPS');
    tokens.OPS = signJwt({ userId: ops.id, role: 'OPS', isSuperAdmin: false }, secret);

    const finance = await makeUser('04', 'STAFF', true, 'FINANCE');
    tokens.FINANCE = signJwt({ userId: finance.id, role: 'FINANCE', isSuperAdmin: false }, secret);

    const staff = await makeUser('05', 'STAFF', true, 'STAFF');
    tokens.STAFF = signJwt({ userId: staff.id, role: 'STAFF', isSuperAdmin: false }, secret);

    const deactivated = await makeUser('06', 'STAFF', false, 'STAFF');
    tokens.DEACTIVATED_STAFF = signJwt({ userId: deactivated.id, role: 'STAFF', isSuperAdmin: false }, secret);

    const cust = await makeUser('07', 'CUSTOMER', true);
    const cp = await prisma.customerProfile.create({
      data: { userId: cust.id, fullName: 'Matrix Cust', referralCode: `MX-${String(ts).slice(-6)}` },
    });
    customerProfileId = cp.id;
    tokens.CUSTOMER = signJwt({ userId: cust.id, role: 'CUSTOMER' }, secret);

    const wrk = await makeUser('08', 'WORKER', true);
    const wp = await prisma.workerProfile.create({
      data: { userId: wrk.id, fullName: 'Matrix Worker', verificationStatus: 'VERIFIED' },
    });
    workerProfileId = wp.id;
    tokens.WORKER = signJwt({ userId: wrk.id, role: 'WORKER' }, secret);

    tokens.NONE = '';

    const addr = await prisma.address.create({
      data: {
        customerId: cp.id,
        label: 'Home',
        houseFlat: '1',
        streetArea: 'MG Road',
        city: 'Noida',
        state: 'UP',
        pincode: '201301',
      },
    });
    addressId = addr.id;

    const b = await prisma.booking.create({
      data: {
        bookingReference: `MX-${String(ts).slice(-6)}`,
        customerId: cp.id,
        addressId,
        status: 'CONFIRMED',
        scheduledStartTime: new Date(ts + 3600000),
        scheduledEndTime: new Date(ts + 7200000),
        subtotalPaise: 50000n,
        totalPaise: 50000n,
      },
    });
    bookingId = b.id;

    const p = await prisma.workerPayout.create({
      data: {
        workerId: wrk.id,
        amountPaise: 10000n,
        payoutMethodId: 'pm_default_upi',
        status: 'REQUESTED',
      },
    });
    payoutId = p.id;
  });

  afterAll(async () => {
    if (payoutId) await prisma.workerPayout.delete({ where: { id: payoutId } }).catch(() => {});
    if (bookingId) {
      await prisma.auditLog.deleteMany({ where: { entityId: bookingId } }).catch(() => {});
      await prisma.booking.delete({ where: { id: bookingId } }).catch(() => {});
    }
    if (addressId) await prisma.address.delete({ where: { id: addressId } }).catch(() => {});
    if (customerProfileId) await prisma.customerProfile.delete({ where: { id: customerProfileId } }).catch(() => {});
    if (workerProfileId) await prisma.workerProfile.delete({ where: { id: workerProfileId } }).catch(() => {});
    for (const uid of createdUserIds) {
      await prisma.adminUser.deleteMany({ where: { userId: uid } }).catch(() => {});
      await prisma.user.delete({ where: { id: uid } }).catch(() => {});
    }
    await app.close();
  });

  it('enforces exact role x route permission matrix across all 9 caller types', async () => {
    const matrix: Array<{
      method: 'GET' | 'POST' | 'PATCH';
      url: string;
      payload?: any;
      expected: Record<RoleKey, number[]>;
    }> = [
      {
        method: 'GET',
        url: '/api/v1/admin/dashboard',
        expected: {
          SUPER_ADMIN: [200],
          ADMIN: [200],
          OPS: [200],
          FINANCE: [200],
          STAFF: [200],
          DEACTIVATED_STAFF: [401],
          CUSTOMER: [403],
          WORKER: [403],
          NONE: [401],
        },
      },
      {
        method: 'GET',
        url: '/api/v1/admin/alerts',
        expected: {
          SUPER_ADMIN: [200],
          ADMIN: [200],
          OPS: [200],
          FINANCE: [200],
          STAFF: [200],
          DEACTIVATED_STAFF: [401],
          CUSTOMER: [403],
          WORKER: [403],
          NONE: [401],
        },
      },
      {
        method: 'GET',
        url: '/api/v1/admin/bookings',
        expected: {
          SUPER_ADMIN: [200],
          ADMIN: [200],
          OPS: [200],
          FINANCE: [403],
          STAFF: [200],
          DEACTIVATED_STAFF: [401],
          CUSTOMER: [403],
          WORKER: [403],
          NONE: [401],
        },
      },
      {
        method: 'POST',
        url: `/api/v1/admin/bookings/${bookingId}/assign`,
        payload: { workerId: workerProfileId },
        expected: {
          SUPER_ADMIN: [200, 400],
          ADMIN: [200, 400],
          OPS: [200, 400],
          FINANCE: [403],
          STAFF: [200, 400],
          DEACTIVATED_STAFF: [401],
          CUSTOMER: [403],
          WORKER: [403],
          NONE: [401],
        },
      },
      {
        method: 'GET',
        url: '/api/v1/admin/workers',
        expected: {
          SUPER_ADMIN: [200],
          ADMIN: [200],
          OPS: [200],
          FINANCE: [403],
          STAFF: [200],
          DEACTIVATED_STAFF: [401],
          CUSTOMER: [403],
          WORKER: [403],
          NONE: [401],
        },
      },
      {
        method: 'PATCH',
        url: `/api/v1/admin/workers/${workerProfileId}/verification`,
        payload: { verificationStatus: 'VERIFIED' },
        expected: {
          SUPER_ADMIN: [200],
          ADMIN: [200],
          OPS: [200],
          FINANCE: [403],
          STAFF: [403],
          DEACTIVATED_STAFF: [401],
          CUSTOMER: [403],
          WORKER: [403],
          NONE: [401],
        },
      },
      {
        method: 'GET',
        url: '/api/v1/admin/payments',
        expected: {
          SUPER_ADMIN: [200],
          ADMIN: [200],
          OPS: [403],
          FINANCE: [200],
          STAFF: [403],
          DEACTIVATED_STAFF: [401],
          CUSTOMER: [403],
          WORKER: [403],
          NONE: [401],
        },
      },
      {
        method: 'POST',
        url: '/api/v1/admin/payments/00000000-0000-0000-0000-000000000000/refund',
        payload: { amountPaise: 100, reason: 'Matrix test' },
        expected: {
          SUPER_ADMIN: [400, 404],
          ADMIN: [400, 404],
          OPS: [403],
          FINANCE: [400, 404],
          STAFF: [403],
          DEACTIVATED_STAFF: [401],
          CUSTOMER: [403],
          WORKER: [403],
          NONE: [401],
        },
      },
      {
        method: 'GET',
        url: '/api/v1/admin/payouts',
        expected: {
          SUPER_ADMIN: [200],
          ADMIN: [200],
          OPS: [403],
          FINANCE: [200],
          STAFF: [403],
          DEACTIVATED_STAFF: [401],
          CUSTOMER: [403],
          WORKER: [403],
          NONE: [401],
        },
      },
      {
        method: 'PATCH',
        url: `/api/v1/admin/payouts/${payoutId}/status`,
        payload: { status: 'PROCESSING' },
        expected: {
          SUPER_ADMIN: [200],
          ADMIN: [200],
          OPS: [403],
          FINANCE: [200],
          STAFF: [403],
          DEACTIVATED_STAFF: [401],
          CUSTOMER: [403],
          WORKER: [403],
          NONE: [401],
        },
      },
      {
        method: 'GET',
        url: '/api/v1/admin/audit-logs',
        expected: {
          SUPER_ADMIN: [200],
          ADMIN: [200],
          OPS: [403],
          FINANCE: [200],
          STAFF: [403],
          DEACTIVATED_STAFF: [401],
          CUSTOMER: [403],
          WORKER: [403],
          NONE: [401],
        },
      },
      {
        method: 'GET',
        url: '/api/v1/admin/feature-flags',
        expected: {
          SUPER_ADMIN: [200],
          ADMIN: [200],
          OPS: [403],
          FINANCE: [403],
          STAFF: [403],
          DEACTIVATED_STAFF: [401],
          CUSTOMER: [403],
          WORKER: [403],
          NONE: [401],
        },
      },
    ];

    const roles: RoleKey[] = [
      'SUPER_ADMIN',
      'ADMIN',
      'OPS',
      'FINANCE',
      'STAFF',
      'DEACTIVATED_STAFF',
      'CUSTOMER',
      'WORKER',
      'NONE',
    ];

    for (const row of matrix) {
      for (const role of roles) {
        const headers: Record<string, string> = {};
        if (tokens[role]) headers.authorization = `Bearer ${tokens[role]}`;
        const res = await app.inject({
          method: row.method,
          url: row.url,
          headers,
          ...(row.payload ? { payload: row.payload } : {}),
        });
        expect(
          row.expected[role],
          `${row.method} ${row.url} as ${role} returned ${res.statusCode} (${res.body})`,
        ).toContain(res.statusCode);
      }
    }
  });
});
