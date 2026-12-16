import { afterAll, afterEach, beforeAll, expect, it, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import * as sms from '../src/services/sms.service.js';
import { uniquePhone, cleanupCreatedPhones } from './helpers/unique-values.js';

const prisma = new PrismaClient();
// A fresh number per endpoint: both share one request limit per phone
let phone = '';
let seq = 0;
let app: FastifyInstance;

const cleanUp = () => prisma.otpVerification.deleteMany({ where: { phone } });

beforeAll(async () => {
  app = buildApp(prisma);
  await app.ready();
});
afterEach(async () => {
  vi.restoreAllMocks();
  await cleanUp();
});
afterAll(async () => {
  await app.close();
  await cleanupCreatedPhones(prisma);
  await prisma.$disconnect();
});

it.each(['/api/v1/auth/request-otp', '/api/v1/worker/auth/request-otp'])(
  '%s admits when the SMS was not sent, and allows an immediate retry',
  async (url) => {
    phone = uniquePhone();
    // The limit per IP is stored in the database, so earlier runs count towards it
    const ip = `10.${[0, 0, 0].map(() => Math.floor(Math.random() * 256)).join('.')}`;
    const provider = Object.getPrototypeOf(sms.getSmsProvider());
    const request = () => app.inject({ method: 'POST', url, payload: { phone }, remoteAddress: ip });

    for (const outcome of [async () => false, async () => { throw new Error('gateway down'); }]) {
      vi.spyOn(provider, 'sendOtp').mockImplementationOnce(outcome);
      const failed = await request();
      expect(failed.statusCode).toBe(503);
      expect(failed.json().error.code).toBe('OTP_SEND_FAILED');
      expect(await prisma.otpVerification.count({ where: { phone, isUsed: false } })).toBe(0);
    }
    expect((await request()).statusCode).toBe(200);
  }
);
