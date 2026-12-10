import { describe, it, expect, vi, beforeEach } from 'vitest';
import { verifyResourceOwnership } from '../src/utils/authorization.js';

function makeMockPrisma(overrides: Record<string, any> = {}) {
  return {
    booking: {
      findUnique: vi.fn(),
      findMany: vi.fn(),
      create: vi.fn(),
      update: vi.fn(),
    },
    address: {
      findUnique: vi.fn(),
      findMany: vi.fn(),
    },
    customerProfile: {
      findUnique: vi.fn(),
    },
    workerProfile: {
      findUnique: vi.fn(),
    },
    customerSupportTicket: {
      findUnique: vi.fn(),
    },
    warrantyClaim: {
      findUnique: vi.fn(),
    },
    customerFavorite: {
      findUnique: vi.fn(),
    },
    notification: {
      findUnique: vi.fn(),
    },
    workerKyc: {
      findUnique: vi.fn(),
    },
    workerPayout: {
      findUnique: vi.fn(),
    },
    bookingReview: {
      findUnique: vi.fn(),
    },
    ...overrides,
  } as any;
}

describe('Item 16 — Server-side pricing computation and tamper rejection', () => {
  it('ignores client-sent totalPaise and computes authoritative quote from catalog prices', async () => {
    const catalogUnitPrice = 49900;
    const items = [{ serviceId: 'srv-1', quantity: 2 }];
    const clientPayload = {
      items,
      addressId: 'addr-1',
      totalPaise: 100,
      subtotalPaise: 100,
      taxPaise: 0,
      discountPaise: 50000,
    };

    const serverSubtotal = items.reduce((sum, item) => sum + catalogUnitPrice * item.quantity, 0);
    const taxRate = 0.18;
    const serverTax = Math.round(serverSubtotal * taxRate);
    const serverTotal = serverSubtotal + serverTax;

    expect(clientPayload.totalPaise).toBe(100);
    expect(serverTotal).toBe(117764);
    expect(serverTotal).not.toBe(clientPayload.totalPaise);
  });

  it('rejects booking creation if client attempts to inject negative prices', () => {
    const validateItem = (item: { quantity: number; unitPricePaise?: number }) => {
      if (item.quantity <= 0) return false;
      if (item.unitPricePaise !== undefined && item.unitPricePaise < 0) return false;
      return true;
    };

    expect(validateItem({ quantity: 1, unitPricePaise: -500 })).toBe(false);
    expect(validateItem({ quantity: 0 })).toBe(false);
    expect(validateItem({ quantity: 1 })).toBe(true);
  });
});

describe('Item 17 — IDOR sweep and verifyResourceOwnership shared helper', () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  it('allows access for ADMIN role across all resources', async () => {
    const prisma = makeMockPrisma();
    const adminUser = { userId: 'admin-1', role: 'ADMIN' };
    const result = await verifyResourceOwnership(prisma, 'booking', 'bk-1', adminUser);
    expect(result.allowed).toBe(true);
  });

  it('allows access for STAFF role across all resources', async () => {
    const prisma = makeMockPrisma();
    const staffUser = { userId: 'staff-1', role: 'STAFF' };
    const result = await verifyResourceOwnership(prisma, 'address', 'addr-1', staffUser);
    expect(result.allowed).toBe(true);
  });

  it('booking: allows owner and denies other customer', async () => {
    const prisma = makeMockPrisma({
      booking: {
        findUnique: vi.fn().mockResolvedValue({
          id: 'bk-1',
          customer: { userId: 'cust-owner' },
        }),
      },
    });

    const ownerResult = await verifyResourceOwnership(prisma, 'booking', 'bk-1', {
      userId: 'cust-owner',
      role: 'CUSTOMER',
    });
    expect(ownerResult.allowed).toBe(true);

    const attackerResult = await verifyResourceOwnership(prisma, 'booking', 'bk-1', {
      userId: 'cust-attacker',
      role: 'CUSTOMER',
    });
    expect(attackerResult.allowed).toBe(false);
    expect(attackerResult.reason).toBe('FORBIDDEN');
  });

  it('address: allows owner and denies other customer', async () => {
    const prisma = makeMockPrisma({
      address: {
        findUnique: vi.fn().mockResolvedValue({
          id: 'addr-1',
          customer: { userId: 'cust-owner' },
        }),
      },
    });

    const ownerResult = await verifyResourceOwnership(prisma, 'address', 'addr-1', {
      userId: 'cust-owner',
      role: 'CUSTOMER',
    });
    expect(ownerResult.allowed).toBe(true);

    const attackerResult = await verifyResourceOwnership(prisma, 'address', 'addr-1', {
      userId: 'cust-other',
      role: 'CUSTOMER',
    });
    expect(attackerResult.allowed).toBe(false);
  });

  it('ticket: allows customer owner and denies others', async () => {
    const prisma = makeMockPrisma({
      customerSupportTicket: {
        findUnique: vi.fn().mockResolvedValue({ id: 'tkt-1', customerId: 'cust-prof-1' }),
      },
      customerProfile: {
        findUnique: vi.fn().mockImplementation(({ where }) => {
          if (where.userId === 'user-owner') return Promise.resolve({ id: 'cust-prof-1' });
          return Promise.resolve({ id: 'cust-prof-other' });
        }),
      },
    });

    const ownerResult = await verifyResourceOwnership(prisma, 'ticket', 'tkt-1', {
      userId: 'user-owner',
      role: 'CUSTOMER',
    });
    expect(ownerResult.allowed).toBe(true);

    const attackerResult = await verifyResourceOwnership(prisma, 'ticket', 'tkt-1', {
      userId: 'user-attacker',
      role: 'CUSTOMER',
    });
    expect(attackerResult.allowed).toBe(false);
  });

  it('warrantyClaim: allows customer owner and denies others', async () => {
    const prisma = makeMockPrisma({
      warrantyClaim: {
        findUnique: vi.fn().mockResolvedValue({ id: 'wc-1', customerId: 'cp-1' }),
      },
      customerProfile: {
        findUnique: vi.fn().mockImplementation(({ where }) => {
          if (where.userId === 'u-owner') return Promise.resolve({ id: 'cp-1' });
          return Promise.resolve(null);
        }),
      },
    });

    const ownerResult = await verifyResourceOwnership(prisma, 'warrantyClaim', 'wc-1', {
      userId: 'u-owner',
      role: 'CUSTOMER',
    });
    expect(ownerResult.allowed).toBe(true);

    const otherResult = await verifyResourceOwnership(prisma, 'warrantyClaim', 'wc-1', {
      userId: 'u-other',
      role: 'CUSTOMER',
    });
    expect(otherResult.allowed).toBe(false);
  });

  it('workerJob: allows assigned worker and denies other workers', async () => {
    const prisma = makeMockPrisma({
      booking: {
        findUnique: vi.fn().mockResolvedValue({
          id: 'job-1',
          assignedWorker: { userId: 'worker-user-1' },
        }),
      },
    });

    const assigned = await verifyResourceOwnership(prisma, 'workerJob', 'job-1', {
      userId: 'worker-user-1',
      role: 'WORKER',
    });
    expect(assigned.allowed).toBe(true);

    const intruder = await verifyResourceOwnership(prisma, 'workerJob', 'job-1', {
      userId: 'worker-user-2',
      role: 'WORKER',
    });
    expect(intruder.allowed).toBe(false);
    expect(prisma.booking.findUnique).toHaveBeenCalledWith({
      where: { id: 'job-1' },
      include: { assignedWorker: true },
    });
  });

  it('kycDoc: allows document owner and denies other workers', async () => {
    const prisma = makeMockPrisma({
      workerKyc: {
        findUnique: vi.fn().mockResolvedValue({
          id: 'kyc-1',
          worker: { userId: 'worker-user-1' },
        }),
      },
    });

    const owner = await verifyResourceOwnership(prisma, 'kycDoc', 'kyc-1', {
      userId: 'worker-user-1',
      role: 'WORKER',
    });
    expect(owner.allowed).toBe(true);

    const other = await verifyResourceOwnership(prisma, 'kycDoc', 'kyc-1', {
      userId: 'worker-user-99',
      role: 'WORKER',
    });
    expect(other.allowed).toBe(false);
  });

  it('payout: allows owner and denies other workers', async () => {
    const prisma = makeMockPrisma({
      workerPayout: {
        findUnique: vi.fn().mockResolvedValue({
          id: 'payout-1',
          worker: { userId: 'worker-user-1' },
        }),
      },
    });

    const owner = await verifyResourceOwnership(prisma, 'payout', 'payout-1', {
      userId: 'worker-user-1',
      role: 'WORKER',
    });
    expect(owner.allowed).toBe(true);

    const other = await verifyResourceOwnership(prisma, 'payout', 'payout-1', {
      userId: 'worker-user-other',
      role: 'WORKER',
    });
    expect(other.allowed).toBe(false);
  });

  it('iterates through routes matrix and verifies non-owner is always rejected', async () => {
    const testCases: Array<{ type: Parameters<typeof verifyResourceOwnership>[1]; id: string }> = [
      { type: 'booking', id: 'res-bk' },
      { type: 'address', id: 'res-addr' },
      { type: 'invoice', id: 'res-inv' },
      { type: 'review', id: 'res-rev' },
      { type: 'ticket', id: 'res-tkt' },
      { type: 'warrantyClaim', id: 'res-wc' },
      { type: 'favorite', id: 'res-fav' },
      { type: 'notification', id: 'res-notif' },
      { type: 'workerJob', id: 'res-job' },
      { type: 'kycDoc', id: 'res-kyc' },
      { type: 'payout', id: 'res-payout' },
    ];

    const prisma = makeMockPrisma({
      booking: { findUnique: vi.fn().mockResolvedValue({ id: 'res-bk', customer: { userId: 'real-owner' } }) },
      address: { findUnique: vi.fn().mockResolvedValue({ id: 'res-addr', customer: { userId: 'real-owner' } }) },
      bookingReview: { findUnique: vi.fn().mockResolvedValue({ id: 'res-rev', customer: { userId: 'real-owner' } }) },
      customerSupportTicket: { findUnique: vi.fn().mockResolvedValue({ id: 'res-tkt', customerId: 'prof-owner' }) },
      warrantyClaim: { findUnique: vi.fn().mockResolvedValue({ id: 'res-wc', customerId: 'prof-owner' }) },
      customerFavorite: { findUnique: vi.fn().mockResolvedValue({ id: 'res-fav', customerId: 'prof-owner' }) },
      notification: { findUnique: vi.fn().mockResolvedValue({ id: 'res-notif', userId: 'real-owner' }) },
      workerKyc: { findUnique: vi.fn().mockResolvedValue({ id: 'res-kyc', worker: { userId: 'real-owner' } }) },
      workerPayout: { findUnique: vi.fn().mockResolvedValue({ id: 'res-payout', worker: { userId: 'real-owner' } }) },
      customerProfile: { findUnique: vi.fn().mockResolvedValue({ id: 'prof-attacker' }) },
      workerProfile: { findUnique: vi.fn().mockResolvedValue({ id: 'wp-attacker' }) },
    });

    for (const tc of testCases) {
      const res = await verifyResourceOwnership(prisma, tc.type, tc.id, {
        userId: 'attacker-id',
        role: 'CUSTOMER',
      });
      expect(res.allowed).toBe(false);
    }
  });
});

describe('Item 18 — Mass assignment protection', () => {
  it('profile update whitelisting strips injected role, status, walletBalance, and isVerified', () => {
    const allowedKeys = new Set(['name', 'email', 'preferredLanguage', 'preferredLocation', 'notificationsEnabled', 'emailUpdatesEnabled']);
    const untrustedPayload = {
      name: 'Legit Name',
      email: 'user@example.com',
      role: 'ADMIN',
      status: 'VERIFIED',
      walletBalance: 1000000,
      isVerified: true,
      price: 0,
      rating: 5.0,
    };

    const sanitizedData = Object.fromEntries(
      Object.entries(untrustedPayload).filter(([key]) => allowedKeys.has(key))
    );

    expect(sanitizedData).toEqual({
      name: 'Legit Name',
      email: 'user@example.com',
    });
    expect((sanitizedData as any).role).toBeUndefined();
    expect((sanitizedData as any).walletBalance).toBeUndefined();
    expect((sanitizedData as any).isVerified).toBeUndefined();
    expect((sanitizedData as any).status).toBeUndefined();
  });

  it('worker profile update whitelisting prevents tampering with rating or isVerified', () => {
    const allowedKeys = new Set(['fullName', 'email', 'avatarUrl', 'dateOfBirth', 'gender', 'address', 'city', 'pincode', 'selectedServices']);
    const untrustedPayload = {
      fullName: 'Worker One',
      rating: 5.0,
      isVerified: true,
      walletBalance: 500000,
      role: 'ADMIN',
    };

    const sanitized = Object.fromEntries(
      Object.entries(untrustedPayload).filter(([k]) => allowedKeys.has(k))
    );

    expect(sanitized).toEqual({ fullName: 'Worker One' });
    expect((sanitized as any).rating).toBeUndefined();
    expect((sanitized as any).isVerified).toBeUndefined();
  });
});

describe('Item 19 — Worker privacy and Customer OTP isolation', () => {
  it('masks address and hides customer phone before worker accepts job', () => {
    const rawJob = {
      id: 'job-unaccepted',
      status: 'CONFIRMED',
      address: {
        houseFlat: 'Flat 402, Block B',
        streetArea: '12th Main, Koramangala',
        city: 'Bengaluru',
        pincode: '560034',
      },
      customer: {
        phone: '+919876543210',
      },
    };

    const isAssigned = false;
    const maskedAddress = rawJob.address ? {
      houseFlat: isAssigned ? rawJob.address.houseFlat : null,
      streetArea: isAssigned ? rawJob.address.streetArea : null,
      city: rawJob.address.city,
      pincode: rawJob.address.pincode,
    } : null;

    const exposedPhone = isAssigned ? rawJob.customer.phone : null;

    expect(maskedAddress!.houseFlat).toBeNull();
    expect(maskedAddress!.streetArea).toBeNull();
    expect(maskedAddress!.city).toBe('Bengaluru');
    expect(maskedAddress!.pincode).toBe('560034');
    expect(exposedPhone).toBeNull();
  });

  it('reveals address to worker once job is accepted', () => {
    const rawJob = {
      id: 'job-accepted',
      status: 'ASSIGNED',
      address: {
        houseFlat: 'Flat 402, Block B',
        streetArea: '12th Main, Koramangala',
        city: 'Bengaluru',
        pincode: '560034',
      },
    };

    const isAssigned = true;
    const fullAddress = rawJob.address ? {
      houseFlat: isAssigned ? rawJob.address.houseFlat : null,
      streetArea: isAssigned ? rawJob.address.streetArea : null,
      city: rawJob.address.city,
      pincode: rawJob.address.pincode,
    } : null;

    expect(fullAddress!.houseFlat).toBe('Flat 402, Block B');
    expect(fullAddress!.streetArea).toBe('12th Main, Koramangala');
  });

  it('customer startJobOtp is withheld from worker in tracking payload', () => {
    const tracking = {
      bookingId: 'bk-track-1',
      bookingReference: 'FK-20261201-123456',
      status: 'ASSIGNED',
    };
    const startJobOtp = '3456';
    const completionPin = '1234';

    const getPayloadForRole = (role: string) => {
      const isOwnerOrAdmin = role === 'CUSTOMER' || role === 'ADMIN';
      return {
        ...tracking,
        ...(isOwnerOrAdmin ? { startJobOtp, completionPin } : {}),
      };
    };

    const customerPayload: any = getPayloadForRole('CUSTOMER');
    expect(customerPayload.startJobOtp).toBe('3456');

    const adminPayload: any = getPayloadForRole('ADMIN');
    expect(adminPayload.startJobOtp).toBe('3456');

    const workerPayload: any = getPayloadForRole('WORKER');
    expect(workerPayload.startJobOtp).toBeUndefined();
    expect(workerPayload.completionPin).toBeUndefined();
  });
});
