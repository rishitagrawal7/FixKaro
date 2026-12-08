import { describe, it, expect, beforeEach, beforeAll } from 'vitest';
import crypto from 'node:crypto';
import { hashValue, decryptData } from '../src/utils/crypto.js';
import { getEnv, resetEnvForTesting } from '../src/config/env.js';
import {
  generateAuthoritativeBookingOtps,
  verifyWorkerStartJobOtp,
  verifyWorkerCompletionPin,
  getAuthoritativeOtpsForCustomer,
  getEncryptionKey,
  MAX_OTP_ATTEMPTS
} from '../src/services/service-otp.service.js';
import {
  customerRequestCashCollectionHandler,
  workerConfirmCashCollectionHandler,
  adminGetCashCollectionSummaryHandler
} from '../src/controllers/cash-collection.controller.js';

describe('FixKaro Production Security Hardening & Audit Verification', () => {
  const bookingId = '11111111-2222-4333-8444-555555555555';
  const customerUserId = 'cccccccc-0000-4000-a000-000000000001';
  const assignedWorkerUserId = 'wwwwwwww-0000-4000-a000-000000000001';
  const assignedWorkerProfileId = 'pppppppp-0000-4000-a000-000000000001';
  const attackerWorkerUserId = 'aaaaaaaa-0000-4000-a000-000000000001';
  const attackerWorkerProfileId = 'xxxxxxxx-0000-4000-a000-000000000001';

  let mockBookingRecord: any;
  let mockAuditLogs: any[];
  let mockCashCollections: Map<string, any>;
  let mockCashSettlements: any[];
  let mockPayments: any[];
  let mockPrisma: any;

  beforeAll(() => {
    process.env.DATABASE_URL = 'postgresql://postgres:postgres@localhost:5432/fixkaro_test?schema=public';
    resetEnvForTesting();
  });

  beforeEach(() => {
    mockAuditLogs = [
      {
        entityId: bookingId,
        action: 'WORKER_ACCEPTED_JOB',
        actorId: assignedWorkerUserId,
        newState: {
          workerUserId: assignedWorkerUserId,
          workerProfileId: assignedWorkerProfileId
        },
        createdAt: new Date()
      }
    ];

    mockCashCollections = new Map();
    mockCashSettlements = [];
    mockPayments = [];

    mockBookingRecord = {
      id: bookingId,
      bookingReference: 'BK-2026-9999',
      customerId: customerUserId,
      workerId: assignedWorkerProfileId,
      status: 'WORKER_EN_ROUTE',
      totalPaise: 49900,
      customer: { userId: customerUserId },
      startJobOtpEnc: null,
      startJobOtpHash: null,
      startOtpExpiresAt: null,
      startOtpAttempts: 0,
      startOtpVerified: false,
      completionPinEnc: null,
      completionPinHash: null,
      endOtpExpiresAt: null,
      endOtpAttempts: 0,
      endOtpVerified: false
    };

    mockPrisma = {
      booking: {
        findUnique: async ({ where }: any) => {
          if (where.id === bookingId) return { ...mockBookingRecord };
          return null;
        },
        update: async ({ where, data }: any) => {
          if (where.id === bookingId) {
            if (data.startOtpAttempts && typeof data.startOtpAttempts === 'object' && data.startOtpAttempts.increment) {
              mockBookingRecord.startOtpAttempts = (mockBookingRecord.startOtpAttempts || 0) + data.startOtpAttempts.increment;
            } else if (typeof data.startOtpAttempts === 'number') {
              mockBookingRecord.startOtpAttempts = data.startOtpAttempts;
            }

            if (data.endOtpAttempts && typeof data.endOtpAttempts === 'object' && data.endOtpAttempts.increment) {
              mockBookingRecord.endOtpAttempts = (mockBookingRecord.endOtpAttempts || 0) + data.endOtpAttempts.increment;
            } else if (typeof data.endOtpAttempts === 'number') {
              mockBookingRecord.endOtpAttempts = data.endOtpAttempts;
            }

            for (const [k, v] of Object.entries(data)) {
              if (k !== 'startOtpAttempts' && k !== 'endOtpAttempts') {
                mockBookingRecord[k] = v;
              }
            }
            return { ...mockBookingRecord };
          }
          throw new Error('Not found');
        }
      },
      workerProfile: {
        update: async () => ({}),
        findUnique: async ({ where }: any) => {
          if (where.userId === assignedWorkerUserId) {
            return { id: assignedWorkerProfileId, userId: assignedWorkerUserId, fullName: 'Assigned Worker' };
          }
          if (where.userId === attackerWorkerUserId) {
            return { id: attackerWorkerProfileId, userId: attackerWorkerUserId, fullName: 'Attacker Worker' };
          }
          return null;
        }
      },
      auditLog: {
        findFirst: async ({ where }: any) => {
          for (let i = mockAuditLogs.length - 1; i >= 0; i--) {
            const l = mockAuditLogs[i];
            if (l.entityId === where.entityId) {
              if (where.action?.in && !where.action.in.includes(l.action)) continue;
              if (where.action && typeof where.action === 'string' && l.action !== where.action) continue;
              return l;
            }
          }
          return null;
        },
        create: async ({ data }: any) => {
          mockAuditLogs.push({ ...data, createdAt: new Date() });
          return data;
        }
      },
      payment: {
        findMany: async ({ where }: any) =>
          mockPayments.filter(p => p.bookingId === where.bookingId && where.status?.in?.includes(p.status)),
        findFirst: async ({ where }: any) => {
          return mockPayments.find(p => p.bookingId === where.bookingId && where.status?.in?.includes(p.status)) || null;
        }
      },
      cashCollection: {
        findUnique: async ({ where }: any) => {
          return mockCashCollections.get(where.bookingId) || null;
        },
        findMany: async ({ where }: any = {}) => {
          const all = Array.from(mockCashCollections.values());
          if (typeof where?.status === 'string') {
            return all.filter(c => c.status === where.status);
          }
          if (where?.OR) {
            return all.filter(c => where.OR.some((cond: any) => cond.status === c.status || (cond.status === null && c.status == null)));
          }
          return all;
        },
        upsert: async ({ where, create, update }: any) => {
          const existing = mockCashCollections.get(where.bookingId);
          const record = existing ? { ...existing, ...update } : { ...create, id: 'cash-col-1' };
          mockCashCollections.set(where.bookingId, record);
          return record;
        }
      },
      cashSettlement: {
        findMany: async () => mockCashSettlements
      },
      $transaction: async (cb: any) => {
        return await cb(mockPrisma);
      }
    };
  });

  describe('Priority 1 & 2: Authoritative OTP Security, AES Encryption & Concurrency', () => {
    it('generates random OTPs, stores encrypted ciphertext in DB (never plaintext), and verifies via hash', async () => {
      const otps = await generateAuthoritativeBookingOtps(mockPrisma, bookingId);
      expect(otps.startJobOtp).toMatch(/^\d{4}$/);
      expect(otps.completionPin).toMatch(/^\d{4}$/);

      // Verify hashes and encrypted ciphertext persisted on database record
      expect(mockBookingRecord.startJobOtpHash).toBe(hashValue(otps.startJobOtp));
      expect(mockBookingRecord.completionPinHash).toBe(hashValue(otps.completionPin));

      // PLAINTEXT MUST NEVER BE PERSISTED
      expect(mockBookingRecord.startJobOtp).toBeUndefined();
      expect(mockBookingRecord.completionPin).toBeUndefined();

      // Ciphertext must be valid AES-256-GCM (format: iv:tag:ciphertext)
      expect(mockBookingRecord.startJobOtpEnc).toMatch(/^[0-9a-f]{24}:[0-9a-f]{32}:[0-9a-f]+$/);
      const key = getEncryptionKey();
      const decrypted = decryptData(mockBookingRecord.startJobOtpEnc, key);
      expect(decrypted).toBe(otps.startJobOtp);
    });

    it('customer retrieval decrypts secure OTP for display without exposing to unauthorized callers', async () => {
      const otps = await generateAuthoritativeBookingOtps(mockPrisma, bookingId);

      // Customer retrieval succeeds
      const customerView = await getAuthoritativeOtpsForCustomer(mockPrisma, bookingId, customerUserId, 'CUSTOMER');
      expect(customerView).not.toBeNull();
      expect(customerView?.startJobOtp).toBe(otps.startJobOtp);

      // Attacker worker or stranger retrieval is blocked
      const strangerView = await getAuthoritativeOtpsForCustomer(mockPrisma, bookingId, attackerWorkerUserId, 'WORKER');
      expect(strangerView).toBeNull();
    });

    it('accepts correct OTP submitted by assigned worker', async () => {
      const otps = await generateAuthoritativeBookingOtps(mockPrisma, bookingId);
      const res = await verifyWorkerStartJobOtp(mockPrisma, bookingId, assignedWorkerUserId, otps.startJobOtp);

      expect(res.success).toBe(true);
      expect(mockBookingRecord.startOtpVerified).toBe(true);
    });

    it('rejects wrong OTP and atomically increments attempt counter', async () => {
      await generateAuthoritativeBookingOtps(mockPrisma, bookingId);
      const res = await verifyWorkerStartJobOtp(mockPrisma, bookingId, assignedWorkerUserId, '0000');

      expect(res.success).toBe(false);
      expect(res.error).toBe('INVALID_OTP');
      expect(res.attemptsRemaining).toBe(MAX_OTP_ATTEMPTS - 1);
      expect(mockBookingRecord.startOtpAttempts).toBe(1);
    });

    it('simulates concurrent parallel failed attempts and locks out at 3 without bypass', async () => {
      const otps = await generateAuthoritativeBookingOtps(mockPrisma, bookingId);

      // Fire 4 parallel wrong OTP submissions simultaneously
      const results = await Promise.all([
        verifyWorkerStartJobOtp(mockPrisma, bookingId, assignedWorkerUserId, '1111'),
        verifyWorkerStartJobOtp(mockPrisma, bookingId, assignedWorkerUserId, '2222'),
        verifyWorkerStartJobOtp(mockPrisma, bookingId, assignedWorkerUserId, '3333'),
        verifyWorkerStartJobOtp(mockPrisma, bookingId, assignedWorkerUserId, '4444')
      ]);

      // All 4 attempts were rejected
      results.forEach(r => expect(r.success).toBe(false));

      // Attempt counter reached at least 3
      expect(mockBookingRecord.startOtpAttempts).toBeGreaterThanOrEqual(3);

      // Subsequent attempt with the CORRECT OTP is locked out
      const lockedAttempt = await verifyWorkerStartJobOtp(mockPrisma, bookingId, assignedWorkerUserId, otps.startJobOtp);
      expect(lockedAttempt.success).toBe(false);
      expect(lockedAttempt.error).toBe('MAX_OTP_ATTEMPTS_EXCEEDED');
      expect(mockBookingRecord.startOtpVerified).toBe(false);
    });

    it('rejects unauthorized worker trying to verify start OTP', async () => {
      const otps = await generateAuthoritativeBookingOtps(mockPrisma, bookingId);
      const res = await verifyWorkerStartJobOtp(mockPrisma, bookingId, attackerWorkerUserId, otps.startJobOtp);

      expect(res.success).toBe(false);
      expect(res.error).toBe('UNAUTHORIZED_WORKER');
    });

    it('rejects expired start OTP', async () => {
      const otps = await generateAuthoritativeBookingOtps(mockPrisma, bookingId);
      mockBookingRecord.startOtpExpiresAt = new Date(Date.now() - 1000);

      const res = await verifyWorkerStartJobOtp(mockPrisma, bookingId, assignedWorkerUserId, otps.startJobOtp);
      expect(res.success).toBe(false);
      expect(res.error).toBe('OTP_EXPIRED');
    });

    it('rejects unauthorized worker trying to verify completion PIN', async () => {
      const otps = await generateAuthoritativeBookingOtps(mockPrisma, bookingId);
      const res = await verifyWorkerCompletionPin(mockPrisma, bookingId, attackerWorkerUserId, otps.completionPin);

      expect(res.success).toBe(false);
      expect(res.error).toBe('UNAUTHORIZED_WORKER');
    });

    it('accepts valid completion PIN submitted by assigned worker and marks endOtpVerified', async () => {
      const otps = await generateAuthoritativeBookingOtps(mockPrisma, bookingId);
      const res = await verifyWorkerCompletionPin(mockPrisma, bookingId, assignedWorkerUserId, otps.completionPin);

      expect(res.success).toBe(true);
      expect(mockBookingRecord.endOtpVerified).toBe(true);
    });
  });

  describe('Priority 3 & 4: Strict Cash Settlement Security & Concurrency', () => {
    it('customer cash request creates record as PENDING_CONFIRMATION', async () => {
      let responseStatus = 0;
      let responseBody: any = null;
      const fakeReply: any = {
        status: (code: number) => {
          responseStatus = code;
          return {
            send: (body: any) => {
              responseBody = body;
              return body;
            }
          };
        }
      };

      const fakeRequest: any = {
        prisma: mockPrisma,
        body: { bookingId, amountPaise: 49900 },
        user: { userId: customerUserId, role: 'CUSTOMER' },
        id: 'req-cust-1'
      };

      await customerRequestCashCollectionHandler(fakeRequest, fakeReply);

      expect(responseStatus).toBe(200);
      const record = mockCashCollections.get(bookingId);
      expect(record).toBeDefined();
      expect(record.status).toBe('PENDING_CONFIRMATION');
    });

    it('adminGetCashCollectionSummary counts ONLY confirmed records and ignores pending requests', async () => {
      // 1. Pending customer request
      mockCashCollections.set('b-1', {
        id: 'c-1',
        bookingId: 'b-1',
        workerId: assignedWorkerProfileId,
        amountPaise: 50000,
        status: 'PENDING_CONFIRMATION'
      });

      // 2. Confirmed worker collection
      mockCashCollections.set('b-2', {
        id: 'c-2',
        bookingId: 'b-2',
        workerId: assignedWorkerProfileId,
        amountPaise: 30000,
        status: 'CONFIRMED'
      });

      let summaryData: any = null;
      const fakeReply: any = {
        status: () => ({
          send: (body: any) => {
            summaryData = body.data;
            return body;
          }
        })
      };

      const fakeRequest: any = {
        server: { prisma: mockPrisma },
        prisma: mockPrisma
      };

      await adminGetCashCollectionSummaryHandler(fakeRequest, fakeReply);

      // Only the 30000 CONFIRMED collection should be counted in totalCollectedPaise!
      expect(summaryData.totalCollectedPaise).toBe(30000);
      expect(summaryData.totalCashInHandPaise).toBe(30000);
    });

    it('simultaneous concurrent cash confirmations succeed idempotently without duplicate records', async () => {
      mockBookingRecord.status = 'COMPLETED';
      let status1 = 0, status2 = 0;
      let body1: any = null, body2: any = null;

      const reply1: any = {
        status: (code: number) => {
          status1 = code;
          return { send: (b: any) => { body1 = b; return b; } };
        }
      };
      const reply2: any = {
        status: (code: number) => {
          status2 = code;
          return { send: (b: any) => { body2 = b; return b; } };
        }
      };

      const req1: any = {
        prisma: mockPrisma,
        body: { bookingId, amountPaise: 49900 },
        user: { userId: assignedWorkerUserId, role: 'WORKER' },
        id: 'concurrent-1'
      };
      const req2: any = {
        prisma: mockPrisma,
        body: { bookingId, amountPaise: 49900 },
        user: { userId: assignedWorkerUserId, role: 'WORKER' },
        id: 'concurrent-2'
      };

      await Promise.all([
        workerConfirmCashCollectionHandler(req1, reply1),
        workerConfirmCashCollectionHandler(req2, reply2)
      ]);

      expect(status1).toBe(200);
      expect(status2).toBe(200);

      // Exactly ONE cash collection record exists
      expect(mockCashCollections.size).toBe(1);
      const record = mockCashCollections.get(bookingId);
      expect(record.status).toBe('CONFIRMED');
      expect(record.amountPaise).toBe(49900);
    });

    it('prevents cash confirmation on already-paid online booking', async () => {
      mockBookingRecord.status = 'COMPLETED';
      mockPayments.push({
        bookingId,
        status: 'CAPTURED',
        amountPaise: 49900
      });

      let responseStatus = 0;
      let responseBody: any = null;
      const fakeReply: any = {
        status: (code: number) => {
          responseStatus = code;
          return {
            send: (body: any) => {
              responseBody = body;
              return body;
            }
          };
        }
      };

      const fakeRequest: any = {
        prisma: mockPrisma,
        body: { bookingId },
        user: { userId: assignedWorkerUserId, role: 'WORKER' },
        id: 'req-paid-1'
      };

      await workerConfirmCashCollectionHandler(fakeRequest, fakeReply);

      expect(responseStatus).toBe(400);
      expect(responseBody.error.code).toBe('ALREADY_PAID_ONLINE');
    });

    it('rejects unauthorized worker attempting to confirm cash collection', async () => {
      let responseStatus = 0;
      let responseBody: any = null;
      const fakeReply: any = {
        status: (code: number) => {
          responseStatus = code;
          return {
            send: (body: any) => {
              responseBody = body;
              return body;
            }
          };
        }
      };

      const fakeRequest: any = {
        prisma: mockPrisma,
        body: { bookingId },
        user: { userId: attackerWorkerUserId, role: 'WORKER' },
        id: 'req-unauth-1'
      };

      await workerConfirmCashCollectionHandler(fakeRequest, fakeReply);

      expect(responseStatus).toBe(403);
      expect(responseBody.error.code).toBe('FORBIDDEN');
    });
  });
});
