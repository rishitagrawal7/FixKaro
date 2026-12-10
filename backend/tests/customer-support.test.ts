import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { buildApp } from '../src/app.js';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();
let app: any;
let customerToken: string;
let customerId: string;
let bookingId: string | null = null;
let createdTicketId: string;

beforeAll(async () => {
  app = buildApp(prisma);
  await app.ready();

  // Use dev OTP flow to get a token
  const phone = '+919000000099';
  await app.inject({ method: 'POST', url: '/api/v1/dev/otp/get', body: { phone } });
  const verifyRes = await app.inject({
    method: 'POST', url: '/api/v1/auth/verify-otp',
    payload: { phone, otp: '000000' }
  });
  if (verifyRes.statusCode === 200) {
    const body = JSON.parse(verifyRes.body);
    customerToken = body.data?.accessToken;
    customerId = body.data?.user?.id;
  }

  // Try to get a real bookingId for this customer
  if (customerId) {
    const b = await prisma.booking.findFirst({ where: { customer: { userId: customerId } } });
    bookingId = b?.id ?? null;
  }
});

afterAll(async () => {
  // Clean up test tickets
  await prisma.customerSupportTicket.deleteMany({ where: { subject: { startsWith: '[TEST]' } } });
  await app.close();
  await prisma.$disconnect();
});

describe('POST /api/v1/customer/support/tickets', () => {
  it('should return 401 without auth', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/customer/support/tickets',
      payload: { subject: '[TEST] Unauthorized', description: 'Test', category: 'GENERAL' }
    });
    expect(res.statusCode).toBe(401);
  });

  it('should create a ticket when authenticated', async () => {
    if (!customerToken) return; // skip if no token (CI without DB)
    const res = await app.inject({
      method: 'POST', url: '/api/v1/customer/support/tickets',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { subject: '[TEST] Test ticket', description: 'This is a test ticket description', category: 'GENERAL' }
    });
    expect([200, 201]).toContain(res.statusCode);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.ticket.id).toBeDefined();
    createdTicketId = body.data.ticket.id;
  });

  it('should be idempotent with same idempotencyKey', async () => {
    if (!customerToken) return;
    const key = `idem_test_${Date.now()}`;
    const payload = { subject: '[TEST] Idempotent', description: 'Idempotency test', category: 'BILLING', idempotencyKey: key };
    const res1 = await app.inject({ method: 'POST', url: '/api/v1/customer/support/tickets', headers: { authorization: `Bearer ${customerToken}` }, payload });
    const res2 = await app.inject({ method: 'POST', url: '/api/v1/customer/support/tickets', headers: { authorization: `Bearer ${customerToken}` }, payload });
    expect([200, 201]).toContain(res1.statusCode);
    expect([200, 201]).toContain(res2.statusCode);
    const b1 = JSON.parse(res1.body); const b2 = JSON.parse(res2.body);
    expect(b1.data.ticket.id).toBe(b2.data.ticket.id);
  });

  it('should reject invalid category', async () => {
    if (!customerToken) return;
    const res = await app.inject({
      method: 'POST', url: '/api/v1/customer/support/tickets',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { subject: '[TEST] Bad cat', description: 'Test', category: 'INVALID_CAT' }
    });
    expect(res.statusCode).toBe(400);
  });
});

describe('GET /api/v1/customer/support/tickets', () => {
  it('should return 401 without auth', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/customer/support/tickets' });
    expect(res.statusCode).toBe(401);
  });

  it('should return own tickets', async () => {
    if (!customerToken) return;
    const res = await app.inject({
      method: 'GET', url: '/api/v1/customer/support/tickets',
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(Array.isArray(body.data.tickets)).toBe(true);
  });
});

describe('GET /api/v1/customer/support/tickets/:ticketId', () => {
  it('should return 404 for non-existent ticket', async () => {
    if (!customerToken) return;
    const res = await app.inject({
      method: 'GET', url: '/api/v1/customer/support/tickets/non-existent-id',
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect(res.statusCode).toBe(404);
  });

  it('should return a specific ticket by id', async () => {
    if (!customerToken || !createdTicketId) return;
    const res = await app.inject({
      method: 'GET', url: `/api/v1/customer/support/tickets/${createdTicketId}`,
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.data.ticket.id).toBe(createdTicketId);
  });
});
