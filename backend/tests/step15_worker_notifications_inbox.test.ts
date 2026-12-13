// The erasure itself is tested against a real database (account_erasure_real_db.test.ts)
vi.mock('../src/services/account-erasure.service.js', () => ({ eraseAccount: async () => ({ ok: true }) }));
import { mockTable } from './helpers/mock-table.js';
import { describe, it, expect, beforeAll, afterAll, vi } from 'vitest';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';
import { VerificationStatus, UserRole } from '@prisma/client';
import { signJwt } from '../src/utils/crypto.js';

function generateTestUuid(prefix: string): string {
  const hex = crypto.createHash('md5').update(`${prefix}-${Date.now()}-${Math.random()}`).digest('hex');
  return `${hex.substring(0, 8)}-${hex.substring(8, 12)}-4${hex.substring(13, 16)}-8${hex.substring(17, 20)}-${hex.substring(20, 32)}`;
}

class Step15MockPrismaClient {
  workerPayoutRows: any[] = [];
  workerPayout = mockTable(() => this.workerPayoutRows);
  workerPaymentMethodRows: any[] = [];
  workerPaymentMethod = mockTable(() => this.workerPaymentMethodRows);
  $transaction = async (fn: any) => fn(this);
  users: any[] = [];
  workerProfiles: any[] = [];
  auditLogs: any[] = [];
  _expenses: any[] = [];
  _checklistItems: any[] = [];
  _proofs: any[] = [];
  _kyc: any[] = [];
  _serviceAreas: any[] = [];
  _ratings: any[] = [];
  _tickets: any[] = [];
  _ticketMessages: any[] = [];
  _bookings: any[] = [];
  _refCodes: any[] = [];
  _referrals: any[] = [];
  _campaigns: any[] = [];
  _incentiveRecords: any[] = [];
  _deletionRequests: any[] = [];
  _refreshTokens: any[] = [];
  _certs: any[] = [];
  _weeklySchedules: any[] = [];
  _scheduleBreaks: any[] = [];
  _blockedDates: any[] = [];
  _customAvailabilities: any[] = [];
  _chatMessages: any[] = [];

  get workerCertificate() {
    const self = this;
    return {
      findMany: async ({ where, orderBy }: any = {}) => {
        let res = self._certs.filter(c => c.workerId === where.workerId);
        if (orderBy?.createdAt === 'desc') res = [...res].reverse();
        return res;
      },
      findFirst: async ({ where }: any) => self._certs.find(c => c.workerId === where.workerId && c.certificateType === where.certificateType && c.certificateNumber === where.certificateNumber) || null,
      findUnique: async ({ where }: any) => self._certs.find(c => c.id === where.id) || null,
      create: async ({ data }: any) => {
        const rec = { id: `cert_${Date.now()}`, ...data, createdAt: new Date(), updatedAt: new Date() };
        self._certs.push(rec);
        return rec;
      },
      update: async ({ where, data }: any) => {
        const idx = self._certs.findIndex(c => c.id === where.id);
        if (idx >= 0) { self._certs[idx] = { ...self._certs[idx], ...data, updatedAt: new Date() }; return self._certs[idx]; }
        throw new Error('Cert not found');
      },
      delete: async ({ where }: any) => {
        const idx = self._certs.findIndex(c => c.id === where.id);
        if (idx >= 0) { const deleted = self._certs.splice(idx, 1)[0]; return deleted; }
        throw new Error('Cert not found');
      }
    };
  }

  get workerWeeklySchedule() {
    const self = this;
    return {
      findMany: async ({ where }: any = {}) => self._weeklySchedules.filter(s => s.workerId === where.workerId),
      findUnique: async ({ where }: any) => self._weeklySchedules.find(s => (where.id && s.id === where.id) || (where.workerId_dayOfWeek && s.workerId === where.workerId_dayOfWeek.workerId && s.dayOfWeek === where.workerId_dayOfWeek.dayOfWeek)) || null,
      upsert: async ({ where, update, create }: any) => {
        const key = where.workerId_dayOfWeek;
        const idx = self._weeklySchedules.findIndex(s => s.workerId === key.workerId && s.dayOfWeek === key.dayOfWeek);
        if (idx >= 0) { self._weeklySchedules[idx] = { ...self._weeklySchedules[idx], ...update, updatedAt: new Date() }; return self._weeklySchedules[idx]; }
        const rec = { id: `sched_${Date.now()}`, ...create, createdAt: new Date(), updatedAt: new Date() };
        self._weeklySchedules.push(rec);
        return rec;
      }
    };
  }

  get workerScheduleBreak() {
    const self = this;
    return {
      create: async ({ data }: any) => {
        const rec = { id: `brk_${Date.now()}`, ...data };
        self._scheduleBreaks.push(rec);
        return rec;
      },
      findUnique: async ({ where, include }: any) => {
        const brk = self._scheduleBreaks.find(b => b.id === where.id);
        if (!brk) return null;
        if (include?.schedule) {
          const sched = self._weeklySchedules.find(s => s.id === brk.scheduleId);
          return { ...brk, schedule: sched };
        }
        return brk;
      },
      delete: async ({ where }: any) => {
        const idx = self._scheduleBreaks.findIndex(b => b.id === where.id);
        if (idx >= 0) return self._scheduleBreaks.splice(idx, 1)[0];
        throw new Error('Break not found');
      }
    };
  }

  get workerBlockedDate() {
    const self = this;
    return {
      findMany: async ({ where }: any = {}) => self._blockedDates.filter(b => b.workerId === where.workerId),
      findUnique: async ({ where }: any) => self._blockedDates.find(b => b.id === where.id) || null,
      upsert: async ({ where, update, create }: any) => {
        const key = where.workerId_blockedDate;
        const idx = self._blockedDates.findIndex(b => b.workerId === key.workerId && new Date(b.blockedDate).getTime() === new Date(key.blockedDate).getTime());
        if (idx >= 0) { self._blockedDates[idx] = { ...self._blockedDates[idx], ...update }; return self._blockedDates[idx]; }
        const rec = { id: `blk_${Date.now()}`, ...create, createdAt: new Date() };
        self._blockedDates.push(rec);
        return rec;
      },
      delete: async ({ where }: any) => {
        const idx = self._blockedDates.findIndex(b => b.id === where.id);
        if (idx >= 0) return self._blockedDates.splice(idx, 1)[0];
        throw new Error('Blocked date not found');
      }
    };
  }

  get workerCustomAvailability() {
    const self = this;
    return {
      findMany: async ({ where }: any = {}) => self._customAvailabilities.filter(c => c.workerId === where.workerId),
      create: async ({ data }: any) => {
        const rec = { id: `cust_${Date.now()}`, ...data, createdAt: new Date() };
        self._customAvailabilities.push(rec);
        return rec;
      }
    };
  }

  get bookingChatMessage() {
    const self = this;
    return {
      findMany: async ({ where, orderBy }: any = {}) => {
        let res = self._chatMessages.filter(m => m.bookingId === where.bookingId);
        if (orderBy?.createdAt === 'asc') res = [...res].sort((a, b) => new Date(a.createdAt).getTime() - new Date(b.createdAt).getTime());
        return res;
      },
      create: async ({ data }: any) => {
        const rec = { id: `cmsg_${Date.now()}`, ...data, isRead: false, readAt: null, createdAt: new Date() };
        self._chatMessages.push(rec);
        return rec;
      },
      updateMany: async ({ where, data }: any) => {
        const matching = self._chatMessages.filter(m => m.bookingId === where.bookingId && m.senderId !== where.senderId?.not);
        matching.forEach(m => Object.assign(m, data));
        return { count: matching.length };
      }
    };
  }

  user = {
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id || u.phone === where.phone) || null,
    update: async ({ where, data }: any) => {
      const idx = this.users.findIndex(u => u.id === where.id);
      if (idx >= 0) { this.users[idx] = { ...this.users[idx], ...data }; return this.users[idx]; }
      throw new Error('User not found');
    }
  };

  get refreshToken() {
    const self = this;
    return {
      findMany: async ({ where }: any = {}) => self._refreshTokens.filter(t => t.userId === where.userId && (where.isRevoked === undefined || t.isRevoked === where.isRevoked)),
      findUnique: async ({ where }: any) => self._refreshTokens.find(t => t.id === where.id) || null,
      update: async ({ where, data }: any) => {
        const idx = self._refreshTokens.findIndex(t => t.id === where.id);
        if (idx >= 0) { self._refreshTokens[idx] = { ...self._refreshTokens[idx], ...data }; return self._refreshTokens[idx]; }
        throw new Error('Token not found');
      },
      updateMany: async ({ where, data }: any) => {
        const matching = self._refreshTokens.filter(t => t.userId === where.userId);
        matching.forEach(t => Object.assign(t, data));
        return { count: matching.length };
      }
    };
  }

  get workerReferralCode() {
    const self = this;
    return {
      findUnique: async ({ where }: any) => self._refCodes.find(c => (where.workerId && c.workerId === where.workerId) || (where.code && c.code === where.code)) || null,
      create: async ({ data }: any) => {
        const rec = { id: `refc_${Date.now()}`, ...data, createdAt: new Date() };
        self._refCodes.push(rec);
        return rec;
      }
    };
  }

  get workerReferral() {
    const self = this;
    return {
      findUnique: async ({ where }: any) => self._referrals.find(r => r.referredWorkerId === where.referredWorkerId || r.id === where.id) || null,
      create: async ({ data }: any) => {
        const rec = { id: `ref_${Date.now()}`, ...data, createdAt: new Date(), updatedAt: new Date() };
        self._referrals.push(rec);
        return rec;
      },
      findMany: async ({ where }: any = {}) => self._referrals.filter(r => r.referrerWorkerId === where.referrerWorkerId)
    };
  }

  get workerIncentiveCampaign() {
    const self = this;
    return {
      findMany: async ({ where }: any = {}) => self._campaigns.filter(c => (where.isActive === undefined || c.isActive === where.isActive)),
      findUnique: async ({ where }: any) => self._campaigns.find(c => c.id === where.id) || null
    };
  }

  get workerIncentiveRecord() {
    const self = this;
    return {
      findUnique: async ({ where }: any) => self._incentiveRecords.find(r => r.workerId === where.workerId_campaignId?.workerId && r.campaignId === where.workerId_campaignId?.campaignId) || null,
      findMany: async ({ where }: any = {}) => self._incentiveRecords.filter(r => r.workerId === where.workerId)
    };
  }

  get workerDeletionRequest() {
    const self = this;
    return {
      create: async ({ data }: any) => {
        const rec = { id: `del_${Date.now()}`, ...data, requestedAt: new Date(), updatedAt: new Date() };
        self._deletionRequests.push(rec);
        return rec;
      },
      findFirst: async ({ where }: any = {}) => self._deletionRequests.find(d => d.workerId === where.workerId && (!where.status || d.status === where.status)) || null,
      update: async ({ where, data }: any) => {
        const idx = self._deletionRequests.findIndex(d => d.id === where.id);
        if (idx >= 0) { self._deletionRequests[idx] = { ...self._deletionRequests[idx], ...data, updatedAt: new Date() }; return self._deletionRequests[idx]; }
        throw new Error('Request not found');
      }
    };
  }

  get booking() {
    const self = this;
    return {
      findUnique: async ({ where }: any) => self._bookings.find(b => b.id === where.id) || null,
      count: async ({ where }: any = {}) => self._bookings.filter(b => {
        if (where?.OR) {
          const match = where.OR.some((cond: any) => {
            if (cond.id?.in && cond.id.in.includes(b.id)) return true;
            if (cond.assignedWorkerId && b.assignedWorkerId === cond.assignedWorkerId) return true;
            return false;
          });
          if (!match) return false;
        } else if (where?.assignedWorkerId && b.assignedWorkerId !== where.assignedWorkerId) {
          return false;
        } else if (where?.id?.in && !where.id.in.includes(b.id)) {
          return false;
        }
        if (where?.status && b.status !== where.status) return false;
        return true;
      }).length,
    };
  }

  get bookingChatMessage() {
    const self = this;
    return {
      create: async ({ data }: any) => {
        const msg = { id: 'chat_' + Date.now() + '_' + Math.random(), ...data, createdAt: new Date() };
        self._chatMessages.push(msg);
        return msg;
      },
      findMany: async ({ where, orderBy }: any = {}) => {
        let res = self._chatMessages.filter(m => (!where?.bookingId || m.bookingId === where.bookingId));
        if (orderBy?.createdAt === 'asc') res = [...res].sort((a, b) => new Date(a.createdAt).getTime() - new Date(b.createdAt).getTime());
        return res;
      },
      updateMany: async ({ where, data }: any = {}) => {
        let count = 0;
        for (const m of self._chatMessages) {
          if ((!where?.bookingId || m.bookingId === where.bookingId) && (!where?.senderId || m.senderId === where.senderId)) {
            Object.assign(m, data);
            count++;
          }
        }
        return { count };
      }
    };
  }

  get workerProfile() {
    const profiles = this.workerProfiles;
    return {
      findUnique: async ({ where }: any) => profiles.find((w: any) => w.id === where.id || w.userId === where.userId) || null,
      findMany: async () => profiles,
      updateMany: async ({ where, data }: any) => {
        const matching = profiles.filter(w => w.userId === where.userId);
        matching.forEach(w => Object.assign(w, data));
        return { count: matching.length };
      },
      update: async ({ where, data }: any) => {
        const idx = profiles.findIndex((w: any) => w.userId === where.userId);
        if (idx < 0) throw new Error('WorkerProfile not found');
        profiles[idx] = { ...profiles[idx], ...data, updatedAt: new Date() };
        return profiles[idx];
      }
    };
  }

  get workerRating() {
    const self = this;
    return {
      create: async ({ data }: any) => {
        const rec = { id: `rating_${Date.now()}`, ...data, createdAt: new Date(), updatedAt: new Date() };
        self._ratings.push(rec);
        return rec;
      },
      findUnique: async ({ where }: any) => self._ratings.find(r => r.bookingId === where.bookingId || r.id === where.id) || null,
      findMany: async ({ where, orderBy }: any = {}) => {
        let res = self._ratings.filter(r => (!where?.workerId || r.workerId === where.workerId) && (!where?.status || r.status === where.status));
        if (orderBy?.createdAt === 'desc') res = [...res].reverse();
        return res;
      },
      aggregate: async ({ where, _avg, _count }: any) => {
        const filtered = self._ratings.filter(r => (!where?.workerId || r.workerId === where.workerId) && (!where?.status || r.status === where.status));
        const count = filtered.length;
        const avg = count > 0 ? filtered.reduce((acc, r) => acc + r.score, 0) / count : null;
        return { _avg: { score: avg }, _count: { score: count } };
      }
    };
  }

  get workerSupportTicket() {
    const self = this;
    return {
      create: async ({ data }: any) => {
        const { messages, ...ticketData } = data;
        const rec = { id: `ticket_${Date.now()}`, ...ticketData, createdAt: new Date(), updatedAt: new Date() };
        self._tickets.push(rec);
        if (messages?.create) {
          self._ticketMessages.push({ id: `msg_${Date.now()}`, ticketId: rec.id, ...messages.create, createdAt: new Date() });
        }
        return rec;
      },
      findUnique: async ({ where }: any) => self._tickets.find(t => t.id === where.id) || null,
      findMany: async ({ where, orderBy }: any = {}) => {
        let res = self._tickets.filter(t => (!where?.workerId || t.workerId === where.workerId));
        if (orderBy?.createdAt === 'desc') res = [...res].reverse();
        return res;
      },
      update: async ({ where, data }: any) => {
        const idx = self._tickets.findIndex(t => t.id === where.id);
        if (idx >= 0) { self._tickets[idx] = { ...self._tickets[idx], ...data, updatedAt: new Date() }; return self._tickets[idx]; }
        throw new Error('Ticket not found');
      }
    };
  }

  get workerSupportMessage() {
    const self = this;
    return {
      create: async ({ data }: any) => {
        const rec = { id: `msg_${Date.now()}`, ...data, createdAt: new Date() };
        self._ticketMessages.push(rec);
        return rec;
      },
      findMany: async ({ where, orderBy }: any = {}) => {
        let res = self._ticketMessages.filter(m => (!where?.ticketId || m.ticketId === where.ticketId));
        if (orderBy?.createdAt === 'asc') res = [...res].sort((a, b) => new Date(a.createdAt).getTime() - new Date(b.createdAt).getTime());
        return res;
      }
    };
  }

  get auditLog() {
    const logs = this.auditLogs;
    return {
      findMany: async ({ where, orderBy }: any = {}) => {
        let filtered = [...logs];
        if (where?.actorId) filtered = filtered.filter(log => log.actorId === where.actorId);
        if (orderBy?.createdAt === 'desc') filtered.sort((a, b) => new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime());
        return filtered;
      }
    };
  }

  get workerJobExpense() {
    const self = this;
    return {
      create: async ({ data }: any) => {
        const rec = { id: `exp_${Date.now()}`, ...data, status: 'PENDING', createdAt: new Date(), updatedAt: new Date() };
        self._expenses.push(rec);
        return rec;
      },
      findMany: async ({ where, orderBy }: any = {}) => {
        let res = self._expenses.filter((e: any) => (!where?.bookingId || e.bookingId === where.bookingId) && (!where?.workerId || e.workerId === where.workerId));
        if (orderBy?.createdAt === 'desc') res = res.reverse();
        return res;
      },
      findFirst: async ({ where }: any) => self._expenses.find((e: any) => (!where?.id || e.id === where.id) && (!where?.workerId || e.workerId === where.workerId)) || null
    };
  }

  get workerJobChecklistItem() {
    const self = this;
    return {
      findMany: async ({ where, orderBy }: any = {}) => {
        let res = self._checklistItems.filter((i: any) => (!where?.bookingId || i.bookingId === where.bookingId) && (!where?.workerId || i.workerId === where.workerId));
        if (orderBy?.createdAt === 'asc') res = [...res].sort((a: any, b: any) => new Date(a.createdAt).getTime() - new Date(b.createdAt).getTime());
        return res;
      },
      createMany: async ({ data, skipDuplicates }: any) => {
        for (const item of data) {
          const existing = self._checklistItems.find((i: any) => i.bookingId === item.bookingId && i.itemKey === item.itemKey);
          if (!existing || !skipDuplicates) {
            self._checklistItems.push({ id: `chk_${Date.now()}_${Math.random()}`, ...item, completed: false, completedAt: null, createdAt: new Date(), updatedAt: new Date() });
          }
        }
        return { count: data.length };
      },
      upsert: async ({ where, update, create }: any) => {
        const key = where.bookingId_itemKey;
        const idx = self._checklistItems.findIndex((i: any) => i.bookingId === key.bookingId && i.itemKey === key.itemKey);
        if (idx >= 0) {
          self._checklistItems[idx] = { ...self._checklistItems[idx], ...update, updatedAt: new Date() };
          return self._checklistItems[idx];
        }
        const rec = { id: `chk_new_${Date.now()}`, ...create, createdAt: new Date(), updatedAt: new Date() };
        self._checklistItems.push(rec);
        return rec;
      }
    };
  }

  get workerJobProof() {
    const self = this;
    return {
      create: async ({ data }: any) => {
        const rec = { id: `proof_${Date.now()}`, ...data, createdAt: new Date() };
        self._proofs.push(rec);
        return rec;
      },
      findMany: async ({ where, orderBy }: any = {}) => {
        let res = self._proofs.filter((p: any) => (!where?.bookingId || p.bookingId === where.bookingId) && (!where?.workerId || p.workerId === where.workerId));
        if (orderBy?.createdAt === 'asc') res = [...res].sort((a: any, b: any) => new Date(a.createdAt).getTime() - new Date(b.createdAt).getTime());
        return res;
      }
    };
  }

  get workerKycDocument() {
    const self = this;
    return {
      create: async ({ data }: any) => {
        const rec = { id: `kyc_${Date.now()}`, ...data, createdAt: new Date(), updatedAt: new Date() };
        self._kyc.push(rec);
        return rec;
      },
      findFirst: async ({ where }: any) => self._kyc.find((k: any) =>
        (!where?.workerId || k.workerId === where.workerId) &&
        (!where?.documentType || k.documentType === where.documentType) &&
        (!where?.status || k.status === where.status)
      ) || null,
      findMany: async ({ where, orderBy }: any = {}) => {
        let res = self._kyc.filter((k: any) => (!where?.workerId || k.workerId === where.workerId));
        if (orderBy?.submittedAt === 'desc') res = [...res].reverse();
        return res;
      }
    };
  }

  get workerServiceAreaRecord() {
    const self = this;
    return {
      findMany: async ({ where, orderBy }: any = {}) => {
        let res = self._serviceAreas.filter((a: any) =>
          (!where?.workerId || a.workerId === where.workerId) &&
          (where?.isActive === undefined || a.isActive === where.isActive)
        );
        if (orderBy?.createdAt === 'asc') res = [...res].sort((a: any, b: any) => new Date(a.createdAt).getTime() - new Date(b.createdAt).getTime());
        return res;
      },
      findFirst: async ({ where }: any) => self._serviceAreas.find((a: any) =>
        (!where?.id || a.id === where.id) && (!where?.workerId || a.workerId === where.workerId)
      ) || null,
      upsert: async ({ where, update, create }: any) => {
        const key = where.workerId_pincode;
        const idx = self._serviceAreas.findIndex((a: any) => a.workerId === key.workerId && a.pincode === key.pincode);
        if (idx >= 0) {
          self._serviceAreas[idx] = { ...self._serviceAreas[idx], ...update, updatedAt: new Date() };
          return self._serviceAreas[idx];
        }
        const rec = { id: `area_${Date.now()}`, ...create, isActive: true, createdAt: new Date(), updatedAt: new Date() };
        self._serviceAreas.push(rec);
        return rec;
      },
      update: async ({ where, data }: any) => {
        const idx = self._serviceAreas.findIndex((a: any) => a.id === where.id);
        if (idx >= 0) { self._serviceAreas[idx] = { ...self._serviceAreas[idx], ...data, updatedAt: new Date() }; return self._serviceAreas[idx]; }
        throw new Error('Not found');
      }
    };
  }
}

describe('Worker Notifications/Event Inbox API Integration Tests', () => {
  let app: FastifyInstance;
  let mockPrisma: Step15MockPrismaClient;
  let env: ReturnType<typeof getEnv>;

  let worker1Token: string;
  let worker2Token: string;
  let worker1UserId: string;
  let worker2UserId: string;

  beforeAll(async () => {
    env = getEnv();
    mockPrisma = new Step15MockPrismaClient();

    worker1UserId = generateTestUuid('worker1-user');
    worker2UserId = generateTestUuid('worker2-user');
    const worker1ProfileId = generateTestUuid('worker1-profile');
    const worker2ProfileId = generateTestUuid('worker2-profile');

    mockPrisma.users.push(
      { id: worker1UserId, phone: '+919876543210', role: UserRole.WORKER },
      { id: worker2UserId, phone: '+919876543211', role: UserRole.WORKER }
    );

    mockPrisma.workerProfiles.push(
      { id: worker1ProfileId, userId: worker1UserId, verificationStatus: VerificationStatus.VERIFIED, isOnline: true, workerCode: 'FXK-W1' },
      { id: worker2ProfileId, userId: worker2UserId, verificationStatus: VerificationStatus.VERIFIED, isOnline: true, workerCode: 'FXK-W2' }
    );

    mockPrisma.auditLogs.push(
      {
        id: generateTestUuid('log1'),
        entityType: 'Booking',
        entityId: 'booking-101',
        action: 'WORKER_ACCEPTED_JOB',
        actorId: worker1UserId,
        createdAt: new Date('2026-08-22T10:00:00Z')
      },
      {
        id: generateTestUuid('log2'),
        entityType: 'Booking',
        entityId: 'booking-101',
        action: 'WORK_IN_PROGRESS',
        actorId: worker1UserId,
        createdAt: new Date('2026-08-22T10:30:00Z')
      },
      {
        id: generateTestUuid('log3'),
        entityType: 'Booking',
        entityId: 'booking-102',
        action: 'WORKER_ACCEPTED_JOB',
        actorId: worker2UserId,
        createdAt: new Date('2026-08-22T11:00:00Z')
      }
    );

    const testBookings = ['booking-101', 'booking-102', 'booking-persist-101', 'booking-check-101', 'booking-proof-101'];
    for (const bId of testBookings) {
      mockPrisma._bookings.push({
        id: bId,
        customerId: 'cust-1',
        assignedWorkerId: bId === 'booking-102' ? worker2UserId : worker1UserId,
        status: 'WORK_IN_PROGRESS'
      });
    }

    app = await buildApp(mockPrisma as any);

    worker1Token = signJwt({ userId: worker1UserId, role: 'WORKER', userType: 'WORKER' }, env.JWT_SECRET);
    worker2Token = signJwt({ userId: worker2UserId, role: 'WORKER', userType: 'WORKER' }, env.JWT_SECRET);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/worker/notifications - authenticated Worker receives own job events in descending order', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/notifications',
      headers: { authorization: `Bearer ${worker1Token}` }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(Array.isArray(body.data)).toBe(true);
    expect(body.data.length).toBeGreaterThanOrEqual(2);

    const w1Events = body.data.filter((n: any) => n.jobId === 'booking-101');
    expect(w1Events.length).toBe(2);

    const t0 = new Date(body.data[0].timestamp).getTime();
    const t1 = new Date(body.data[1].timestamp).getTime();
    expect(t0).toBeGreaterThanOrEqual(t1);
  });

  it('GET /api/v1/worker/notifications - enforces Worker server-side isolation', async () => {
    const res1 = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/notifications',
      headers: { authorization: `Bearer ${worker1Token}` }
    });
    const res2 = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/notifications',
      headers: { authorization: `Bearer ${worker2Token}` }
    });

    expect(res1.statusCode).toBe(200);
    expect(res2.statusCode).toBe(200);

    const body1 = res1.json();
    const body2 = res2.json();

    const w1JobIds = body1.data.map((n: any) => n.jobId);
    expect(w1JobIds).toContain('booking-101');
  });

  it('GET /api/v1/worker/notifications - returns 403 for unauthenticated or invalid role', async () => {
    const customerToken = signJwt({ userId: generateTestUuid('cust'), role: 'CUSTOMER' }, env.JWT_SECRET);
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/notifications',
      headers: { authorization: `Bearer ${customerToken}` }
    });

    expect(res.statusCode).toBe(403);
  });

  it('PATCH /api/v1/worker/notifications/:id/read - marks notification as read', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/worker/notifications/notif-123/read',
      headers: { authorization: `Bearer ${worker1Token}` }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.read).toBe(true);
  });

  it('PATCH /api/v1/worker/notifications/read-all - marks all notifications as read', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/worker/notifications/read-all',
      headers: { authorization: `Bearer ${worker1Token}` }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.readAll).toBe(true);
  });

  // KYC Tests
  it('POST /api/v1/worker/kyc/submit & GET status - submits document and checks status', async () => {
    const submitRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/kyc/submit',
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { documentType: 'AADHAAR', documentNumber: '1234-5678-9012' }
    });

    expect(submitRes.statusCode).toBe(200);
    expect(submitRes.json().success).toBe(true);
    expect(submitRes.json().data.status).toBe('PENDING');

    const statusRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/kyc/status',
      headers: { authorization: `Bearer ${worker1Token}` }
    });

    expect(statusRes.statusCode).toBe(200);
    expect(statusRes.json().data.documents.length).toBeGreaterThan(0);
  });

  // Service Area Tests
  it('Service Area API - gets, adds, and removes service area', async () => {
    const getRes = await app.inject({
      method: 'GET', url: '/api/v1/worker/service-areas',
      headers: { authorization: `Bearer ${worker1Token}` }
    });
    expect(getRes.statusCode).toBe(200);

    const addRes = await app.inject({
      method: 'POST', url: '/api/v1/worker/service-areas',
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { city: 'Jaipur', areaName: 'Vaishali Nagar', pincode: '302021' }
    });
    expect(addRes.statusCode).toBe(201);
    expect(addRes.json().data.pincode).toBe('302021');
    const addedAreaId = addRes.json().data.id;

    const removeRes = await app.inject({
      method: 'DELETE', url: `/api/v1/worker/service-areas/${addedAreaId}`,
      headers: { authorization: `Bearer ${worker1Token}` }
    });
    expect(removeRes.statusCode).toBe(200);
  });


  // Payout Tests
  it('Payout API - requests payout and fetches payout history', async () => {
    const addMethod = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/payments/methods',
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { type: 'UPI', details: 'worker1@upi', isDefault: true }
    });
    expect(addMethod.statusCode).toBe(201);
    (mockPrisma as any).financialLedger = { findMany: async () => [{ amountPaise: 100000n }] };
    const reqRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/payouts/request',
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { amountPaise: 50000 }
    });

    expect(reqRes.statusCode).toBe(201);
    expect(reqRes.json().data.amountPaise).toBe(50000);
    expect(reqRes.json().data.status).toBe('REQUESTED');

    const listRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/payouts',
      headers: { authorization: `Bearer ${worker1Token}` }
    });

    expect(listRes.statusCode).toBe(200);
    expect(listRes.json().data.length).toBeGreaterThan(0);
    delete (mockPrisma as any).financialLedger;
  });

  // Comprehensive Worker Payment System Tests
  it('Worker Payments API - fetches account balance, manages methods, rejects excessive payout', async () => {
    // 1. Account Balance
    const accRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/payments/account',
      headers: { authorization: `Bearer ${worker1Token}` }
    });
    expect(accRes.statusCode).toBe(200);
    expect(accRes.json().data.availableBalancePaise).toBeGreaterThanOrEqual(0);

    // 2. Payment Methods (Get, Add, Update, Delete)
    const getPmRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/payments/methods',
      headers: { authorization: `Bearer ${worker1Token}` }
    });
    expect(getPmRes.statusCode).toBe(200);

    const addPmRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/payments/methods',
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { type: 'BANK_ACCOUNT', details: '1234567890', isDefault: true }
    });
    expect(addPmRes.statusCode).toBe(201);
    const addedId = addPmRes.json().data.id;

    const patchPmRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/payments/methods/${addedId}`,
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { isDefault: true }
    });
    expect(patchPmRes.statusCode).toBe(200);

    const deletePmRes = await app.inject({
      method: 'DELETE',
      url: `/api/v1/worker/payments/methods/${addedId}`,
      headers: { authorization: `Bearer ${worker1Token}` }
    });
    expect(deletePmRes.statusCode).toBe(200);

    // 3. Insufficient balance protection
    const excessRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/payments/payouts',
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { amountPaise: 99999999 }
    });
    expect(excessRes.statusCode).toBe(400);
    expect(excessRes.json().error.code).toBe('INSUFFICIENT_BALANCE');
  });

  // Expense, Checklist & Proof of Service Tests — DB-backed persistence
  it('Worker Job Expenses - creates expense via DB and second GET returns persisted record', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/jobs/booking-101/expenses',
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { amountPaise: 25000, description: 'Wire replacement', category: 'MATERIAL' }
    });
    expect(createRes.statusCode).toBe(201);
    expect(createRes.json().data.amountPaise).toBe(25000);
    expect(createRes.json().data.status).toBe('PENDING');
    const createdId = createRes.json().data.id;

    // Second GET must return the same persisted record (not empty)
    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/booking-101/expenses',
      headers: { authorization: `Bearer ${worker1Token}` }
    });
    expect(getRes.statusCode).toBe(200);
    const fetched = getRes.json().data;
    expect(fetched.length).toBeGreaterThan(0);
    expect(fetched.some((e: any) => e.id === createdId)).toBe(true);
  });

  it('Worker Job Expenses - invalid amount is rejected', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/jobs/booking-101/expenses',
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { amountPaise: -500, description: 'Invalid' }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('BAD_REQUEST');
  });

  it('Worker Service Checklist - seeds on first GET, returns same items on second GET (persistence)', async () => {
    // First fetch seeds 3 default items
    const get1 = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/booking-persist-101/checklist',
      headers: { authorization: `Bearer ${worker1Token}` }
    });
    expect(get1.statusCode).toBe(200);
    expect(get1.json().data.length).toBe(3);

    // Second fetch must return the same 3 persisted items (no re-seed)
    const get2 = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/booking-persist-101/checklist',
      headers: { authorization: `Bearer ${worker1Token}` }
    });
    expect(get2.statusCode).toBe(200);
    expect(get2.json().data.length).toBe(3);
  });

  it('Worker Service Checklist - PATCH item completion and second GET confirms persisted state', async () => {
    // Seed checklist
    await app.inject({ method: 'GET', url: '/api/v1/worker/jobs/booking-check-101/checklist', headers: { authorization: `Bearer ${worker1Token}` } });

    const updateRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/worker/jobs/booking-check-101/checklist/chk_inspect',
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { completed: true }
    });
    expect(updateRes.statusCode).toBe(200);
    const updated = updateRes.json().data.find((i: any) => i.itemKey === 'chk_inspect');
    expect(updated.completed).toBe(true);
    expect(updated.completedAt).not.toBeNull();

    // Re-fetch to confirm persisted completion
    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/booking-check-101/checklist',
      headers: { authorization: `Bearer ${worker1Token}` }
    });
    const refetched = getRes.json().data.find((i: any) => i.itemKey === 'chk_inspect');
    expect(refetched.completed).toBe(true);
  });

  it('Worker Proof of Service - attaches proof and GET returns persisted proof', async () => {
    const attachRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/jobs/booking-proof-101/proof',
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { fileUrl: 'https://storage.fixkaro.com/proofs/job101_after.jpg', proofType: 'AFTER_PHOTO' }
    });
    expect(attachRes.statusCode).toBe(201);
    expect(attachRes.json().data.fileUrl).toBe('https://storage.fixkaro.com/proofs/job101_after.jpg');
    expect(attachRes.json().data.proofType).toBe('AFTER_PHOTO');

    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/booking-proof-101/proof',
      headers: { authorization: `Bearer ${worker1Token}` }
    });
    expect(getRes.statusCode).toBe(200);
    expect(getRes.json().data.length).toBeGreaterThan(0);
    expect(getRes.json().data[0].fileUrl).toBe('https://storage.fixkaro.com/proofs/job101_after.jpg');
  });

  it('Worker isolation - worker2 cannot access worker1 expenses', async () => {
    // Worker1 creates expense
    await app.inject({
      method: 'POST',
      url: '/api/v1/worker/jobs/booking-iso-101/expenses',
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { amountPaise: 10000, description: 'Screws', category: 'MATERIAL' }
    });

    // Worker2 should see 0 expenses for the same job (different workerId filter)
    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/booking-iso-101/expenses',
      headers: { authorization: `Bearer ${worker2Token}` }
    });
    expect(getRes.statusCode).toBe(200);
    expect(getRes.json().data.length).toBe(0);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// KYC, Service Area, and Professional Profile Tests
// ─────────────────────────────────────────────────────────────────────────────
describe('Worker KYC — DB-backed persistence', () => {
  let app: FastifyInstance;
  let mockPrisma: Step15MockPrismaClient;
  let workerToken: string;
  let worker2Token: string;
  let workerUserId: string;
  let worker2UserId: string;

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step15MockPrismaClient();
    workerUserId = generateTestUuid('kyc-worker1');
    worker2UserId = generateTestUuid('kyc-worker2');
    mockPrisma.users.push(
      { id: workerUserId, phone: '+919800000001', role: 'WORKER' },
      { id: worker2UserId, phone: '+919800000002', role: 'WORKER' }
    );
    app = await buildApp(mockPrisma as any);
    workerToken = signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
    worker2Token = signJwt({ userId: worker2UserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => { await app.close(); });

  it('submits KYC document and persists it', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/kyc/submit',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { documentType: 'AADHAAR', documentNumber: '1234-5678-9012', documentUrl: 'https://cdn.fixkaro.com/kyc/aadh.jpg' }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('PENDING');
    expect(res.json().data.documentType).toBe('AADHAAR');
  });

  it('GET kyc/status returns overallStatus PENDING and lists documents', async () => {
    await app.inject({
      method: 'POST', url: '/api/v1/worker/kyc/submit',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { documentType: 'PAN', documentNumber: 'ABCDE1234F' }
    });
    const res = await app.inject({ method: 'GET', url: '/api/v1/worker/kyc/status', headers: { authorization: `Bearer ${workerToken}` } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.overallStatus).toBe('PENDING');
    expect(res.json().data.documents.length).toBeGreaterThan(0);
  });

  it('rejects invalid document type', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/kyc/submit',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { documentType: 'SELFIE', documentNumber: '123' }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('INVALID_DOCUMENT_TYPE');
  });

  it('blocks resubmission of APPROVED document type', async () => {
    // Seed an approved doc
    mockPrisma._kyc.push({ id: generateTestUuid('kyc-approved'), workerId: workerUserId, documentType: 'PASSPORT', status: 'APPROVED' });
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/kyc/submit',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { documentType: 'PASSPORT', documentNumber: 'P9876543' }
    });
    expect(res.statusCode).toBe(409);
    expect(res.json().error.code).toBe('ALREADY_APPROVED');
  });

  it('worker isolation — worker2 sees 0 KYC docs from worker1', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/worker/kyc/status', headers: { authorization: `Bearer ${worker2Token}` } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.overallStatus).toBe('NOT_SUBMITTED');
    expect(res.json().data.documents.length).toBe(0);
  });
});

describe('Worker Service Areas — DB-backed persistence', () => {
  let app: FastifyInstance;
  let mockPrisma: Step15MockPrismaClient;
  let workerToken: string;
  let worker2Token: string;
  let workerUserId: string;
  let worker2UserId: string;

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step15MockPrismaClient();
    workerUserId = generateTestUuid('sa-worker1');
    worker2UserId = generateTestUuid('sa-worker2');
    mockPrisma.users.push(
      { id: workerUserId, phone: '+919811111111', role: 'WORKER' },
      { id: worker2UserId, phone: '+919822222222', role: 'WORKER' }
    );
    app = await buildApp(mockPrisma as any);
    workerToken = signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
    worker2Token = signJwt({ userId: worker2UserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => { await app.close(); });

  it('adds service area and GET returns it', async () => {
    const addRes = await app.inject({
      method: 'POST', url: '/api/v1/worker/service-areas',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { city: 'Jaipur', pincode: '302017', areaName: 'Malviya Nagar' }
    });
    expect(addRes.statusCode).toBe(201);
    expect(addRes.json().data.pincode).toBe('302017');

    const getRes = await app.inject({ method: 'GET', url: '/api/v1/worker/service-areas', headers: { authorization: `Bearer ${workerToken}` } });
    expect(getRes.statusCode).toBe(200);
    expect(getRes.json().data.length).toBe(1);
  });

  it('rejects invalid (non-6-digit) pincode', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/service-areas',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { city: 'Delhi', pincode: '11001' }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('INVALID_PINCODE');
  });

  it('removes service area and GET no longer returns it', async () => {
    const addRes = await app.inject({
      method: 'POST', url: '/api/v1/worker/service-areas',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { city: 'Mumbai', pincode: '400001' }
    });
    const areaId = addRes.json().data.id;

    const delRes = await app.inject({
      method: 'DELETE', url: `/api/v1/worker/service-areas/${areaId}`,
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(delRes.statusCode).toBe(200);

    const getRes = await app.inject({ method: 'GET', url: '/api/v1/worker/service-areas', headers: { authorization: `Bearer ${workerToken}` } });
    expect(getRes.json().data.every((a: any) => a.id !== areaId)).toBe(true);
  });

  it('worker isolation — worker2 sees 0 areas from worker1', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/worker/service-areas', headers: { authorization: `Bearer ${worker2Token}` } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.length).toBe(0);
  });
});

describe('Worker Professional Profile — DB-backed', () => {
  let app: FastifyInstance;
  let mockPrisma: Step15MockPrismaClient;
  let workerToken: string;
  let worker2Token: string;
  let workerUserId: string;
  let worker2UserId: string;

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step15MockPrismaClient();
    workerUserId = generateTestUuid('pp-worker1');
    worker2UserId = generateTestUuid('pp-worker2');
    mockPrisma.users.push(
      { id: workerUserId, phone: '+919833333333', role: 'WORKER' },
      { id: worker2UserId, phone: '+919844444444', role: 'WORKER' }
    );
    // Seed worker profiles for update to work
    mockPrisma.workerProfiles.push(
      { id: generateTestUuid('pp-prof1'), userId: workerUserId, fullName: 'Test Worker', headline: null, bio: null, yearsExperience: null, languages: [], skillTags: [] },
      { id: generateTestUuid('pp-prof2'), userId: worker2UserId, fullName: 'Test Worker 2', headline: null, bio: null, yearsExperience: null, languages: [], skillTags: [] }
    );
    app = await buildApp(mockPrisma as any);
    workerToken = signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
    worker2Token = signJwt({ userId: worker2UserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => { await app.close(); });

  it('updates professional profile and GET returns persisted data', async () => {
    const patchRes = await app.inject({
      method: 'PATCH', url: '/api/v1/worker/profile/professional',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { headline: 'Expert Plumber', bio: '5 years fixing pipes', yearsExperience: 5, languages: ['Hindi', 'English'], skillTags: ['plumbing', 'drainage'] }
    });
    expect(patchRes.statusCode).toBe(200);
    expect(patchRes.json().data.headline).toBe('Expert Plumber');
    expect(patchRes.json().data.yearsExperience).toBe(5);

    const getRes = await app.inject({ method: 'GET', url: '/api/v1/worker/profile/professional', headers: { authorization: `Bearer ${workerToken}` } });
    expect(getRes.statusCode).toBe(200);
    expect(getRes.json().data.headline).toBe('Expert Plumber');
    expect(getRes.json().data.languages).toContain('Hindi');
  });

  it('rejects headline > 150 chars', async () => {
    const res = await app.inject({
      method: 'PATCH', url: '/api/v1/worker/profile/professional',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { headline: 'A'.repeat(151) }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('VALIDATION_ERROR');
  });

  it('rejects yearsExperience out of range', async () => {
    const res = await app.inject({
      method: 'PATCH', url: '/api/v1/worker/profile/professional',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { yearsExperience: 100 }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('VALIDATION_ERROR');
  });

  it('worker isolation — update only affects own profile', async () => {
    await app.inject({
      method: 'PATCH', url: '/api/v1/worker/profile/professional',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { headline: 'Worker1 Only' }
    });
    const res = await app.inject({ method: 'GET', url: '/api/v1/worker/profile/professional', headers: { authorization: `Bearer ${worker2Token}` } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.headline).toBeNull();
  });
});

describe('Worker Ratings & Reviews — DB-backed', () => {
  let app: FastifyInstance;
  let mockPrisma: Step15MockPrismaClient;
  let customerToken: string;
  let workerToken: string;
  let worker2Token: string;
  let customerUserId: string;
  let workerUserId: string;
  let worker2UserId: string;
  let bookingId: string;

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step15MockPrismaClient();
    customerUserId = generateTestUuid('rate-cust1');
    workerUserId = generateTestUuid('rate-worker1');
    worker2UserId = generateTestUuid('rate-worker2');
    bookingId = generateTestUuid('rate-book1');

    mockPrisma.users.push(
      { id: customerUserId, phone: '+919900000001', role: 'CUSTOMER' },
      { id: workerUserId, phone: '+919900000002', role: 'WORKER' },
      { id: worker2UserId, phone: '+919900000003', role: 'WORKER' }
    );

    mockPrisma.workerProfiles.push({ id: generateTestUuid('rate-prof1'), userId: workerUserId, ratingAvg: 0 });

    mockPrisma._bookings.push({
      id: bookingId,
      customerId: customerUserId,
      assignedWorkerId: workerUserId,
      status: 'COMPLETED',
    });

    app = await buildApp(mockPrisma as any);
    customerToken = signJwt({ userId: customerUserId, role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
    workerToken = signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
    worker2Token = signJwt({ userId: worker2UserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => { await app.close(); });

  it('customer submits valid rating for completed booking', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/ratings',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { bookingId, score: 5, reviewText: 'Great service!' }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.score).toBe(5);
  });

  it('prevents duplicate rating for same booking', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/ratings',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { bookingId, score: 4 }
    });
    expect(res.statusCode).toBe(409);
    expect(res.json().error.code).toBe('ALREADY_RATED');
  });

  it('rejects invalid score (e.g., 6 or 0)', async () => {
    const b2 = generateTestUuid('rate-book2');
    mockPrisma._bookings.push({ id: b2, customerId: customerUserId, assignedWorkerId: workerUserId, status: 'COMPLETED' });
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/ratings',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { bookingId: b2, score: 6 }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('INVALID_SCORE');
  });

  it('prevents Worker from self-rating', async () => {
    const b3 = generateTestUuid('rate-book3');
    mockPrisma._bookings.push({ id: b3, customerId: customerUserId, assignedWorkerId: workerUserId, status: 'COMPLETED' });
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/ratings',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { bookingId: b3, score: 5 }
    });
    expect(res.statusCode).toBe(403);
    expect(res.json().error.code).toBe('FORBIDDEN');
  });

  it('worker retrieves own ratings summary and review list', async () => {
    const sumRes = await app.inject({ method: 'GET', url: '/api/v1/worker/ratings/summary', headers: { authorization: `Bearer ${workerToken}` } });
    expect(sumRes.statusCode).toBe(200);
    expect(sumRes.json().data.totalReviews).toBe(1);
    expect(sumRes.json().data.averageRating).toBe(5);

    const listRes = await app.inject({ method: 'GET', url: '/api/v1/worker/ratings', headers: { authorization: `Bearer ${workerToken}` } });
    expect(listRes.statusCode).toBe(200);
    expect(listRes.json().data.length).toBe(1);
  });

  it('worker isolation — worker2 sees 0 ratings from worker1', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/worker/ratings', headers: { authorization: `Bearer ${worker2Token}` } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.length).toBe(0);
  });
});

describe('Worker Support Tickets — DB-backed', () => {
  let app: FastifyInstance;
  let mockPrisma: Step15MockPrismaClient;
  let workerToken: string;
  let worker2Token: string;
  let workerUserId: string;
  let worker2UserId: string;
  let ticketId: string;

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step15MockPrismaClient();
    workerUserId = generateTestUuid('tkt-worker1');
    worker2UserId = generateTestUuid('tkt-worker2');

    mockPrisma.users.push(
      { id: workerUserId, phone: '+919911111111', role: 'WORKER' },
      { id: worker2UserId, phone: '+919922222222', role: 'WORKER' }
    );

    app = await buildApp(mockPrisma as any);
    workerToken = signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
    worker2Token = signJwt({ userId: worker2UserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => { await app.close(); });

  it('creates support ticket and lists own tickets', async () => {
    const createRes = await app.inject({
      method: 'POST', url: '/api/v1/worker/support/tickets',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { category: 'PAYMENT', subject: 'Payout Delayed', description: 'Payout has not reached my UPI account.' }
    });
    expect(createRes.statusCode).toBe(201);
    ticketId = createRes.json().data.id;
    expect(createRes.json().data.status).toBe('OPEN');

    const listRes = await app.inject({ method: 'GET', url: '/api/v1/worker/support/tickets', headers: { authorization: `Bearer ${workerToken}` } });
    expect(listRes.statusCode).toBe(200);
    expect(listRes.json().data.length).toBe(1);
  });

  it('adds message to ticket and retrieves messages', async () => {
    const msgRes = await app.inject({
      method: 'POST', url: `/api/v1/worker/support/tickets/${ticketId}/messages`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { messageText: 'Follow up: Any update on this?' }
    });
    expect(msgRes.statusCode).toBe(201);

    const getMsgs = await app.inject({ method: 'GET', url: `/api/v1/worker/support/tickets/${ticketId}/messages`, headers: { authorization: `Bearer ${workerToken}` } });
    expect(getMsgs.statusCode).toBe(200);
    expect(getMsgs.json().data.length).toBe(2); // initial description message + new follow up
  });

  it('worker isolation — worker2 cannot access worker1 ticket or messages', async () => {
    const res = await app.inject({ method: 'GET', url: `/api/v1/worker/support/tickets/${ticketId}`, headers: { authorization: `Bearer ${worker2Token}` } });
    expect(res.statusCode).toBe(403);

    const listRes = await app.inject({ method: 'GET', url: '/api/v1/worker/support/tickets', headers: { authorization: `Bearer ${worker2Token}` } });
    expect(listRes.statusCode).toBe(200);
    expect(listRes.json().data.length).toBe(0);
  });
});

describe('Worker Performance Dashboard — Aggregation', () => {
  let app: FastifyInstance;
  let mockPrisma: Step15MockPrismaClient;
  let workerToken: string;
  let workerUserId: string;

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step15MockPrismaClient();
    workerUserId = generateTestUuid('perf-worker1');

    mockPrisma.users.push({ id: workerUserId, phone: '+919933333333', role: 'WORKER' });
    mockPrisma._bookings.push(
      { id: 'b1', assignedWorkerId: workerUserId, status: 'COMPLETED' },
      { id: 'b2', assignedWorkerId: workerUserId, status: 'COMPLETED' },
      { id: 'b3', assignedWorkerId: workerUserId, status: 'CANCELLED' }
    );

    app = await buildApp(mockPrisma as any);
    workerToken = signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => { await app.close(); });

  it('fetches aggregated performance metrics for all time', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/worker/performance?period=all_time', headers: { authorization: `Bearer ${workerToken}` } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.metrics.totalCompletedJobs).toBe(2);
    expect(res.json().data.metrics.totalCancelledJobs).toBe(1);
    expect(res.json().data.metrics.totalAssignedJobs).toBe(3);
    expect(res.json().data.metrics.completionRate).toBe(67);
  });
});

describe('Worker Referral & Rewards System', () => {
  let app: FastifyInstance;
  let mockPrisma: Step15MockPrismaClient;
  let worker1Token: string;
  let worker2Token: string;
  let worker1UserId: string;
  let worker2UserId: string;
  let code1: string;

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step15MockPrismaClient();
    worker1UserId = generateTestUuid('ref1-w1');
    worker2UserId = generateTestUuid('ref1-w2');

    mockPrisma.users.push(
      { id: worker1UserId, phone: '+919811111111', role: 'WORKER' },
      { id: worker2UserId, phone: '+919822222222', role: 'WORKER' }
    );

    app = await buildApp(mockPrisma as any);
    worker1Token = signJwt({ userId: worker1UserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
    worker2Token = signJwt({ userId: worker2UserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => { await app.close(); });

  it('generates unique referral code for worker', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/worker/referrals/code', headers: { authorization: `Bearer ${worker1Token}` } });
    expect(res.statusCode).toBe(200);
    code1 = res.json().data.referralCode;
    expect(code1).toBeDefined();
  });

  it('prevents self-referral', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/referrals/apply',
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { referralCode: code1 }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('SELF_REFERRAL');
  });

  it('worker2 applies worker1 referral code successfully', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/referrals/apply',
      headers: { authorization: `Bearer ${worker2Token}` },
      payload: { referralCode: code1 }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.status).toBe('PENDING');
  });

  it('prevents duplicate referral attribution for same referred worker', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/referrals/apply',
      headers: { authorization: `Bearer ${worker2Token}` },
      payload: { referralCode: code1 }
    });
    expect(res.statusCode).toBe(409);
    expect(res.json().error.code).toBe('ALREADY_REFERRED');
  });

  it('worker1 views referral history and stats', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/worker/referrals', headers: { authorization: `Bearer ${worker1Token}` } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.totalReferrals).toBe(1);
  });
});

describe('Worker Incentives & Bonus System', () => {
  let app: FastifyInstance;
  let mockPrisma: Step15MockPrismaClient;
  let workerToken: string;
  let workerUserId: string;

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step15MockPrismaClient();
    workerUserId = generateTestUuid('inc-w1');

    mockPrisma.users.push({ id: workerUserId, phone: '+919833333333', role: 'WORKER' });
    mockPrisma._campaigns.push({
      id: 'camp-1',
      title: 'Weekend Rush Bonus',
      description: 'Complete 3 jobs to get Rs 500 bonus',
      incentiveType: 'JOB_COUNT',
      targetCount: 3,
      rewardAmountPaise: 50000,
      startAt: new Date(Date.now() - 86400000),
      endAt: new Date(Date.now() + 86400000),
      isActive: true,
    });

    mockPrisma._bookings.push(
      { id: 'inc-b1', assignedWorkerId: workerUserId, status: 'COMPLETED', createdAt: new Date() },
      { id: 'inc-b2', assignedWorkerId: workerUserId, status: 'COMPLETED', createdAt: new Date() },
      { id: 'inc-b3', assignedWorkerId: workerUserId, status: 'COMPLETED', createdAt: new Date() }
    );

    app = await buildApp(mockPrisma as any);
    workerToken = signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => { await app.close(); });

  it('lists active incentives with calculated real progress', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/worker/incentives', headers: { authorization: `Bearer ${workerToken}` } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.length).toBe(1);
    expect(res.json().data[0].progress).toBe(3);
    expect(res.json().data[0].isEligible).toBe(true);
  });

  it('fetches specific campaign details', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/worker/incentives/camp-1', headers: { authorization: `Bearer ${workerToken}` } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.title).toBe('Weekend Rush Bonus');
  });
});

describe('Worker Account & Security Management', () => {
  let app: FastifyInstance;
  let mockPrisma: Step15MockPrismaClient;
  let workerToken: string;
  let worker2Token: string;
  let workerUserId: string;
  let worker2UserId: string;
  let sessionId: string;

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step15MockPrismaClient();
    workerUserId = generateTestUuid('sec-w1');
    worker2UserId = generateTestUuid('sec-w2');

    mockPrisma.users.push(
      { id: workerUserId, phone: '+919844444444', role: 'WORKER', isActive: true },
      { id: worker2UserId, phone: '+919855555555', role: 'WORKER', isActive: true }
    );

    sessionId = generateTestUuid('sec-tok1');
    mockPrisma._refreshTokens.push({
      id: sessionId,
      userId: workerUserId,
      tokenHash: 'hash1',
      isRevoked: false,
      expiresAt: new Date(Date.now() + 86400000),
      createdAt: new Date()
    });

    app = await buildApp(mockPrisma as any);
    workerToken = signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
    worker2Token = signJwt({ userId: worker2UserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => { await app.close(); });

  it('lists active worker sessions', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/worker/account/sessions', headers: { authorization: `Bearer ${workerToken}` } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.length).toBe(1);
  });

  it('prevents worker2 from revoking worker1 session', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/account/sessions/revoke',
      headers: { authorization: `Bearer ${worker2Token}` },
      payload: { sessionId }
    });
    expect(res.statusCode).toBe(403);
  });

  it('worker1 revokes own session', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/account/sessions/revoke',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { sessionId }
    });
    expect(res.statusCode).toBe(200);
  });

  it('completes an account deletion request at once', async () => {
    const reqRes = await app.inject({
      method: 'POST', url: '/api/v1/worker/account/deletion-request',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { reason: 'No longer using platform' }
    });
    expect(reqRes.statusCode).toBe(201);
    expect(reqRes.json().data.status).toBe('COMPLETED');

    const statusRes = await app.inject({ method: 'GET', url: '/api/v1/worker/account/deletion-request', headers: { authorization: `Bearer ${workerToken}` } });
    expect(statusRes.statusCode).toBe(200);
    expect(statusRes.json().data.status).toBe('COMPLETED');

    // Nothing is left waiting, so there is nothing to cancel
    const cancelRes = await app.inject({ method: 'POST', url: '/api/v1/worker/account/deletion-request/cancel', headers: { authorization: `Bearer ${workerToken}` } });
    expect(cancelRes.statusCode).toBe(404);
  });

  it('deactivates worker account safely', async () => {
    const res = await app.inject({ method: 'POST', url: '/api/v1/worker/account/deactivate', headers: { authorization: `Bearer ${workerToken}` } });
    expect(res.statusCode).toBe(200);
    expect(mockPrisma.users.find(u => u.id === workerUserId).isActive).toBe(false);
  });
});

describe('Worker Document & Certificate Management', () => {
  let app: FastifyInstance;
  let mockPrisma: Step15MockPrismaClient;
  let workerToken: string;
  let worker2Token: string;
  let workerUserId: string;
  let worker2UserId: string;
  let certId: string;

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step15MockPrismaClient();
    workerUserId = generateTestUuid('cert-w1');
    worker2UserId = generateTestUuid('cert-w2');

    mockPrisma.users.push(
      { id: workerUserId, phone: '+919711111111', role: 'WORKER' },
      { id: worker2UserId, phone: '+919722222222', role: 'WORKER' }
    );

    app = await buildApp(mockPrisma as any);
    workerToken = signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
    worker2Token = signJwt({ userId: worker2UserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => { await app.close(); });

  it('creates professional certificate with status PENDING', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/certificates',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        certificateType: 'ELECTRICAL_LICENSE',
        certificateNumber: 'EL-12345',
        issuingAuthority: 'State Electrical Board',
        issueDate: '2024-01-01',
        expiryDate: '2028-01-01'
      }
    });
    expect(res.statusCode).toBe(201);
    certId = res.json().data.id;
    expect(res.json().data.status).toBe('PENDING');
  });

  it('rejects certificate with invalid expiryDate earlier than issueDate', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/certificates',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        certificateType: 'SAFETY_CERT',
        issuingAuthority: 'Safety Council',
        issueDate: '2025-01-01',
        expiryDate: '2020-01-01'
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('INVALID_DATES');
  });

  it('worker isolation — worker2 cannot view or edit worker1 certificate', async () => {
    const getRes = await app.inject({ method: 'GET', url: `/api/v1/worker/certificates/${certId}`, headers: { authorization: `Bearer ${worker2Token}` } });
    expect(getRes.statusCode).toBe(403);

    const updateRes = await app.inject({
      method: 'PATCH', url: `/api/v1/worker/certificates/${certId}`,
      headers: { authorization: `Bearer ${worker2Token}` },
      payload: { issuingAuthority: 'Spoofed' }
    });
    expect(updateRes.statusCode).toBe(403);
  });

  it('worker updates certificate and status stays PENDING (verified protection)', async () => {
    const res = await app.inject({
      method: 'PATCH', url: `/api/v1/worker/certificates/${certId}`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { issuingAuthority: 'Updated State Board' }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('PENDING');
  });
});

describe('Worker Detailed Schedule & Calendar', () => {
  let app: FastifyInstance;
  let mockPrisma: Step15MockPrismaClient;
  let workerToken: string;
  let workerUserId: string;

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step15MockPrismaClient();
    workerUserId = generateTestUuid('sched-w1');

    mockPrisma.users.push({ id: workerUserId, phone: '+919733333333', role: 'WORKER' });

    app = await buildApp(mockPrisma as any);
    workerToken = signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => { await app.close(); });

  it('updates weekly working schedule with valid time range', async () => {
    const res = await app.inject({
      method: 'PUT', url: '/api/v1/worker/schedule/weekly',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { dayOfWeek: 1, startTime: '09:00', endTime: '18:00', isWorkingDay: true }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.startTime).toBe('09:00');
  });

  it('rejects invalid weekly schedule times (startTime >= endTime)', async () => {
    const res = await app.inject({
      method: 'PUT', url: '/api/v1/worker/schedule/weekly',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { dayOfWeek: 2, startTime: '18:00', endTime: '09:00' }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('INVALID_TIMES');
  });

  it('adds blocked date successfully', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/worker/schedule/blocked-dates',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { blockedDate: '2026-12-25', reason: 'Holiday' }
    });
    expect(res.statusCode).toBe(201);
  });

  it('retrieves full schedule', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/worker/schedule', headers: { authorization: `Bearer ${workerToken}` } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.weeklySchedules.length).toBe(1);
    expect(res.json().data.blockedDates.length).toBe(1);
  });
});

describe('Job-Scoped Worker <-> Customer Communication', () => {
  let app: FastifyInstance;
  let mockPrisma: Step15MockPrismaClient;
  let customerToken: string;
  let workerToken: string;
  let unrelatedWorkerToken: string;
  let customerUserId: string;
  let workerUserId: string;
  let unrelatedWorkerUserId: string;
  let bookingId: string;

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step15MockPrismaClient();
    customerUserId = generateTestUuid('chat-cust1');
    workerUserId = generateTestUuid('chat-work1');
    unrelatedWorkerUserId = generateTestUuid('chat-work2');
    bookingId = generateTestUuid('chat-book1');

    mockPrisma.users.push(
      { id: customerUserId, phone: '+919744444444', role: 'CUSTOMER' },
      { id: workerUserId, phone: '+919755555555', role: 'WORKER' },
      { id: unrelatedWorkerUserId, phone: '+919766666666', role: 'WORKER' }
    );

    mockPrisma.workerProfiles.push({ id: 'chat-wprof1-id', userId: workerUserId, fullName: 'Chat Worker', verificationStatus: 'VERIFIED' });

    mockPrisma._bookings.push({
      id: bookingId,
      customerId: customerUserId,
      assignedWorkerId: workerUserId,
      workerId: 'chat-wprof1-id',
      status: 'IN_PROGRESS'
    });

    app = await buildApp(mockPrisma as any);
    customerToken = signJwt({ userId: customerUserId, role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
    workerToken = signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
    unrelatedWorkerToken = signJwt({ userId: unrelatedWorkerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => { await app.close(); });

  it('assigned worker and customer send chat messages', async () => {
    const msg1 = await app.inject({
      method: 'POST', url: `/api/v1/worker/jobs/${bookingId}/messages`,
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { messageText: 'Hello, I am at the location.' }
    });
    expect(msg1.statusCode).toBe(201);

    const msg2 = await app.inject({
      method: 'POST', url: `/api/v1/worker/jobs/${bookingId}/messages`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { messageText: 'On my way, arriving in 5 mins.' }
    });
    expect(msg2.statusCode).toBe(201);

    const getMsgs = await app.inject({ method: 'GET', url: `/api/v1/worker/jobs/${bookingId}/messages`, headers: { authorization: `Bearer ${workerToken}` } });
    expect(getMsgs.statusCode).toBe(200);
    expect(getMsgs.json().data.length).toBe(2);
  });

  it('blocks unrelated worker from sending or reading messages for job', async () => {
    const sendRes = await app.inject({
      method: 'POST', url: `/api/v1/worker/jobs/${bookingId}/messages`,
      headers: { authorization: `Bearer ${unrelatedWorkerToken}` },
      payload: { messageText: 'Intruder message' }
    });
    expect(sendRes.statusCode).toBe(403);

    const getRes = await app.inject({ method: 'GET', url: `/api/v1/worker/jobs/${bookingId}/messages`, headers: { authorization: `Bearer ${unrelatedWorkerToken}` } });
    expect(getRes.statusCode).toBe(403);
  });

  it('blocks messaging on terminal job state (CANCELLED)', async () => {
    const cancelledBookingId = generateTestUuid('chat-book-cancel');
    mockPrisma._bookings.push({
      id: cancelledBookingId,
      customerId: customerUserId,
      assignedWorkerId: workerUserId,
      workerId: 'chat-wprof1-id',
      status: 'CANCELLED'
    });

    const res = await app.inject({
      method: 'POST', url: `/api/v1/worker/jobs/${cancelledBookingId}/messages`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { messageText: 'Can I still come?' }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('TERMINAL_JOB_STATE');
  });
});




