import { afterEach, describe, expect, it, vi } from 'vitest';
import { StepUpUnavailableError, requireStepUp, stepUpEnabled } from '../src/services/step-up.service.js';

/**
 * The step-up flag decides whether bank details, payouts and account deletion are protected.
 * If it cannot be read, those actions must stop (503), never quietly go ahead unchecked.
 * The one exception is a bare test app (NODE_ENV=test with no feature-flag table at all).
 */
describe('step-up flag fails closed outside the test environment', () => {
  const original = process.env.NODE_ENV;
  afterEach(() => {
    process.env.NODE_ENV = original;
  });

  const bare = {} as any;
  const failing = { featureFlag: { findUnique: vi.fn().mockRejectedValue(new Error('connection lost')) } } as any;
  const off = { featureFlag: { findUnique: vi.fn().mockResolvedValue({ enabled: false }) } } as any;
  const on = { featureFlag: { findUnique: vi.fn().mockResolvedValue({ enabled: true }) } } as any;

  const run = async (prisma: any | null) => {
    const sent: { status?: number; body?: any } = {};
    const reply: any = { status(code: number) { sent.status = code; return this; }, send(body: any) { sent.body = body; return this; } };
    const request: any = { id: 'req-1', server: prisma ? { prisma } : {}, headers: {}, user: { userId: 'u1', role: 'WORKER', sessionId: 's1' }, ip: '127.0.0.1' };
    await requireStepUp('BANK')(request, reply);
    return sent;
  };

  it('in the test environment, a client with no feature-flag table is a bare test app: the flag is off', async () => {
    process.env.NODE_ENV = 'test';
    expect(await stepUpEnabled(bare)).toBe(false);
    expect((await run(bare)).status).toBeUndefined();
  });

  it('in production, a client with no feature-flag table stops the action with 503, never "off"', async () => {
    for (const env of ['production', 'development', 'staging']) {
      process.env.NODE_ENV = env;
      await expect(stepUpEnabled(bare)).rejects.toBeInstanceOf(StepUpUnavailableError);
      const sent = await run(bare);
      expect([sent.status, sent.body?.error?.code]).toEqual([503, 'SERVICE_UNAVAILABLE']);
    }
  });

  it('in production, no database client at all stops the action with 503', async () => {
    process.env.NODE_ENV = 'production';
    const sent = await run(null);
    expect([sent.status, sent.body?.error?.code]).toEqual([503, 'SERVICE_UNAVAILABLE']);
    expect(JSON.stringify(sent.body)).not.toMatch(/prisma|connection|stack/i);
  });

  it('a database error while reading the flag stops the action with 503, in every environment', async () => {
    for (const env of ['test', 'production']) {
      process.env.NODE_ENV = env;
      await expect(stepUpEnabled(failing)).rejects.toBeInstanceOf(StepUpUnavailableError);
      const sent = await run(failing);
      expect([sent.status, sent.body?.error?.code]).toEqual([503, 'SERVICE_UNAVAILABLE']);
    }
  });

  it('a readable flag behaves as set, in every environment', async () => {
    for (const env of ['test', 'production']) {
      process.env.NODE_ENV = env;
      expect(await stepUpEnabled(off)).toBe(false);
      expect(await stepUpEnabled(on)).toBe(true);
      expect((await run(off)).status).toBeUndefined();
      expect((await run(on)).status).toBe(403); // flag on and no proof
    }
  });
});
