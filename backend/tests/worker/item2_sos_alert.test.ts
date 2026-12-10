import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../../src/app.js';
import { getEnv } from '../../src/config/env.js';
import { signJwt } from '../../src/utils/crypto.js';
import { setSosAlertProvider } from '../../src/services/sos-alert.service.js';

describe('Item 2: Worker SOS alert path, retries, ops/emergency notify & CRITICAL admin alert', () => {
  let app: any;
  const prisma = new PrismaClient();
  let workerToken = '';
  let adminToken = '';
  let workerUserId = '';
  let workerProfileId = '';
  let adminUserId = '';
  let ticketId = '';

  beforeAll(async () => {
    app = buildApp(prisma as any);
    await app.ready();

    const ts = Date.now();
    const wUser = await prisma.user.create({
      data: { phone: `+9174${String(ts).slice(-8)}`, role: 'WORKER', isActive: true },
    });
    workerUserId = wUser.id;
    const wp = await prisma.workerProfile.create({
      data: { userId: wUser.id, fullName: 'SOS Worker', verificationStatus: 'VERIFIED' },
    });
    workerProfileId = wp.id;
    workerToken = signJwt({ userId: wUser.id, role: 'WORKER' }, getEnv().JWT_SECRET);

    const aUser = await prisma.user.create({
      data: { phone: `+9175${String(ts).slice(-8)}`, role: 'ADMIN', isActive: true },
    });
    adminUserId = aUser.id;
    adminToken = signJwt({ userId: aUser.id, role: 'ADMIN' }, getEnv().JWT_SECRET);
  });

  afterAll(async () => {
    setSosAlertProvider(null);
    if (ticketId) {
      await prisma.auditLog.deleteMany({ where: { entityId: ticketId } }).catch(() => {});
      await prisma.workerSupportTicket.delete({ where: { id: ticketId } }).catch(() => {});
    }
    if (workerProfileId) await prisma.workerProfile.delete({ where: { id: workerProfileId } }).catch(() => {});
    if (workerUserId) await prisma.user.delete({ where: { id: workerUserId } }).catch(() => {});
    if (adminUserId) await prisma.user.delete({ where: { id: adminUserId } }).catch(() => {});
    await app.close();
  });

  it('retries failed SMS/WhatsApp delivery, notifies ops + emergency contact, and creates CRITICAL admin alert', async () => {
    let smsAttempts = 0;
    const sentTo: Array<{ channel: string; to: string }> = [];

    setSosAlertProvider({
      async sendSms(to: string) {
        smsAttempts++;
        if (smsAttempts === 1) throw new Error('Transient SMS gateway failure');
        sentTo.push({ channel: 'SMS', to });
        return true;
      },
      async sendWhatsApp(to: string) {
        sentTo.push({ channel: 'WHATSAPP', to });
        return true;
      },
    });

    const sosRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/sos',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        latitude: 28.57,
        longitude: 77.32,
        reason: 'Roadside safety emergency',
        emergencyContactPhone: '+919900112233',
      },
    });

    expect(sosRes.statusCode).toBe(201);
    const body = sosRes.json();
    ticketId = body.data.incidentId;
    expect(body.data.severity).toBe('CRITICAL');
    expect(body.data.notifications).toHaveLength(3);
    expect(body.data.notifications[0].delivered).toBe(true);
    expect(body.data.notifications[0].attempts).toBe(2);
    expect(sentTo.some((s) => s.to === '+919900112233')).toBe(true);

    const alertsRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/alerts',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(alertsRes.statusCode).toBe(200);
    const alerts = alertsRes.json().data.alerts;
    const sosAlert = alerts.find((a: any) => a.type === 'WORKER_SOS' && a.entityId === ticketId);
    expect(sosAlert).toBeDefined();
    expect(sosAlert.severity).toBe('CRITICAL');
  });
});
