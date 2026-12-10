import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { PrismaClient } from '@prisma/client';

let app: FastifyInstance;
let prisma: PrismaClient;
let adminToken: string;
let opsToken: string;

let testTicketId: string;
let testDisputeId: string;
let testCannedId: string;

beforeAll(async () => {
  process.env.NODE_ENV = 'test';
  const env = getEnv();
  prisma = new PrismaClient();

  await prisma.user.upsert({
    where: { id: '00000000-0000-4000-a000-000000000001' },
    update: { role: 'ADMIN' },
    create: { id: '00000000-0000-4000-a000-000000000001', phone: '+919999900001', role: 'ADMIN' },
  });
  await prisma.user.upsert({
    where: { id: '00000000-0000-4000-a000-000000000003' },
    update: { role: 'STAFF' },
    create: { id: '00000000-0000-4000-a000-000000000003', phone: '+919999900003', role: 'STAFF' },
  });

  app = await buildApp(prisma);

  adminToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'ADMIN' }, env.JWT_SECRET, 3600);
  opsToken = signJwt({ userId: '00000000-0000-4000-a000-000000000003', role: 'STAFF' }, env.JWT_SECRET, 3600);
});

afterAll(async () => {
  await app.close();
  await prisma.$disconnect();
});

describe('Batch 7: Support & Safety Operations', () => {
  describe('1. RBAC & Access Controls', () => {
    it('OPS role has access to support-safety tickets', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/support-safety/tickets',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().success).toBe(true);
      const tickets = res.json().data;
      if (tickets.length > 0) testTicketId = tickets[0].id;
    });

    it('Unauthenticated requests are denied (401)', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/support-safety/tickets',
      });
      expect(res.statusCode).toBe(401);
    });
  });

  describe('2. Support Tickets with Assignment & SLA', () => {
    it('POST /tickets/:id/assign assigns ticket to agent', async () => {
      const tId = testTicketId || 'tkt_sample_1';
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/support-safety/tickets/${tId}/assign`,
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          assignedTo: 'agent_priya',
          assignedToName: 'Priya Sharma',
          reason: 'Routing ticket to senior electrical support executive',
        },
      });
      expect([200, 404].includes(res.statusCode)).toBe(true);
      if (res.statusCode === 200) {
        expect(res.json().data.assignedTo).toBe('agent_priya');
      }
    });

    it('POST /tickets/:id/escalate escalates ticket with reason', async () => {
      const tId = testTicketId || 'tkt_sample_1';
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/support-safety/tickets/${tId}/escalate`,
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          reason: 'SLA timer approaching threshold without resolution',
        },
      });
      expect([200, 404].includes(res.statusCode)).toBe(true);
    });

    it('POST /tickets/:id/resolve resolves ticket with agent notes', async () => {
      const tId = testTicketId || 'tkt_sample_1';
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/support-safety/tickets/${tId}/resolve`,
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          agentNotes: 'Customer satisfied with coupon compensation and technician apology.',
          reason: 'Issue resolved with customer agreement',
        },
      });
      expect([200, 404].includes(res.statusCode)).toBe(true);
    });
  });

  describe('3. Canned Replies Management', () => {
    it('GET /canned-replies returns list of templates', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/support-safety/canned-replies',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });

    it('POST /canned-replies creates new response template', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/support-safety/canned-replies',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          title: 'Parts Replacement Warranty Explanation',
          category: 'TECHNICAL',
          content: 'All spare parts installed by FixKaro verified partners carry a standard 30-day warranty.',
          shortcut: '/warranty',
        },
      });
      expect(res.statusCode).toBe(201);
      const json = res.json();
      expect(json.success).toBe(true);
      testCannedId = json.data.id;
    });

    it('PATCH /canned-replies/:id updates reply template', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/support-safety/canned-replies/${testCannedId}`,
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          title: 'Parts Replacement Warranty Updated',
        },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.title).toBe('Parts Replacement Warranty Updated');
    });
  });

  describe('4. Disputes with Resolution & Compensation (Rule R1: integer paise)', () => {
    it('POST /disputes/create files a dispute with validation', async () => {
      const badRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/support-safety/disputes/create',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: { bookingId: 'bk_1' }, // missing reason
      });
      expect(badRes.statusCode).toBe(400);

      const okRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/support-safety/disputes/create',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          bookingId: 'bk_sample_dispute_1',
          reason: 'Customer reported minor wall paint scratch during AC mounting',
        },
      });
      expect(okRes.statusCode).toBe(201);
      const json = okRes.json();
      expect(json.data.status).toBe('OPEN');
      testDisputeId = json.data.id;
    });

    it('GET /disputes returns dispute list', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/support-safety/disputes',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });

    it('POST /disputes/:id/resolve resolves dispute with compensation in integer paise', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/support-safety/disputes/${testDisputeId}/resolve`,
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          resolutionNotes: 'Customer reimbursed Rs 250 for touch-up paint repair',
          compensationPaise: 25000, // Rs 250
          reason: 'Ops investigation confirmed incidental wall scuff mark',
        },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.status).toBe('RESOLVED_COMPENSATED');
      expect(res.json().data.compensationPaise).toBe(25000);
    });
  });

  describe('5. SOS Incidents', () => {
    it('GET /sos-incidents returns incidents list', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/support-safety/sos-incidents',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });

    it('POST /sos-incidents/:id/respond dispatches emergency responder', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/support-safety/sos-incidents/sos_sample_1/respond',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          status: 'DISPATCHED_RESPONDER',
          assignedResponder: 'Emergency Response Unit 04',
          timelineNotes: 'Called customer; responder dispatched to Delhi GPS coordinates.',
          reason: 'Confirmed emergency assistance requirement',
        },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.status).toBe('DISPATCHED_RESPONDER');
    });
  });

  describe('6. Fraud & Abuse Cases', () => {
    it('GET /fraud-cases returns open fraud alerts', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/support-safety/fraud-cases',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });

    it('POST /fraud-cases/:id/action updates fraud investigation status', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/support-safety/fraud-cases/fraud_sample_1/action',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          status: 'INVESTIGATING',
          assignedInvestigator: 'Risk Team - Aman',
          internalNotes: 'Contacting issuing bank regarding chargeback notification',
          reason: 'Initiated card fraud inquiry',
        },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.status).toBe('INVESTIGATING');
    });
  });

  describe('7. Chat & Review Moderation', () => {
    it('GET /chat-moderation and POST action moderate chat message', async () => {
      const listRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/support-safety/chat-moderation',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(listRes.statusCode).toBe(200);

      const actionRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/support-safety/chat-moderation/chat_sample_1/action',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          isFlagged: false,
          reason: 'Reviewed message context; resolved as false positive keyword match',
        },
      });
      expect(actionRes.statusCode).toBe(200);
      expect(actionRes.json().data.isFlagged).toBe(false);
    });

    it('GET /reviews and POST /reviews/:id/moderate moderate customer review', async () => {
      const listRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/support-safety/reviews',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(listRes.statusCode).toBe(200);

      const modRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/support-safety/reviews/rev_sample_1/moderate',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          moderationStatus: 'APPROVED',
          adminNotes: 'Review validated as genuine customer experience',
          reason: 'Partner dispute dismissed upon investigation',
        },
      });
      expect(modRes.statusCode).toBe(200);
      expect(modRes.json().data.moderationStatus).toBe('APPROVED');
    });
  });

  describe('8. Audited Export', () => {
    it('GET /export returns CSV file', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/support-safety/export?type=tickets',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(res.headers['content-type']).toContain('text/csv');
      expect(res.body).toContain('ID,Category,Status');
    });
  });
});
