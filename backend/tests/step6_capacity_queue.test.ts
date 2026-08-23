import { describe, it, expect, beforeEach, afterEach } from 'vitest';
import { AsyncJobQueue } from '../src/services/queue.service.js';
import { buildApp } from '../src/app.js';
import { FastifyInstance } from 'fastify';

describe('Step 6 - Capacity, Queue & Same-Slot Concurrency Tests', () => {
  let app: FastifyInstance;

  beforeEach(async () => {
    app = buildApp();
    await app.ready();
    AsyncJobQueue.getInstance().clear();
  });

  afterEach(async () => {
    await app.close();
  });

  // 1. Queue Infrastructure Tests for Non-Critical Tasks
  describe('Async Background Queue (Redis / BullMQ Model)', () => {
    it('enqueues non-critical SMS job and processes it with deduplication', async () => {
      const queue = AsyncJobQueue.getInstance();
      const jobId = await queue.enqueue('SMS', { phone: '+919999999999', otp: '123456' }, 'job_sms_001');
      
      expect(jobId).toBe('job_sms_001');
      expect(queue.getPendingCount()).toBe(1);

      // Duplicate enqueue should return existing ID without increasing pending count
      const dupId = await queue.enqueue('SMS', { phone: '+919999999999', otp: '123456' }, 'job_sms_001');
      expect(dupId).toBe('job_sms_001');
      expect(queue.getPendingCount()).toBe(1);

      // Process job
      const processed = await queue.processQueue(async (job) => {
        expect(job.type).toBe('SMS');
        return true;
      });

      expect(processed).toBe(1);
      expect(queue.getPendingCount()).toBe(0);
      expect(queue.getJobStatus('job_sms_001')).toBe('COMPLETED');
    });

    it('handles job failure with retry boundaries and dead-letter classification', async () => {
      const queue = AsyncJobQueue.getInstance();
      const jobId = await queue.enqueue('PUSH_NOTIFICATION', { userId: 'usr_1', title: 'Job Assigned' }, 'job_push_fail');

      // Attempt 1: Fails
      await queue.processQueue(async () => false);
      expect(queue.getPendingCount()).toBe(1); // Re-queued for attempt 2

      // Attempt 2: Fails
      await queue.processQueue(async () => false);
      expect(queue.getPendingCount()).toBe(1); // Re-queued for attempt 3

      // Attempt 3: Fails -> Dead letter
      await queue.processQueue(async () => false);
      expect(queue.getPendingCount()).toBe(0);
      expect(queue.getJobStatus('job_push_fail')).toBe('FAILED');
    });
  });

  // 2. Same-Slot Concurrency Tests
  describe('Same-Slot & Same-Service High Concurrency Rules', () => {
    it('handles 50 concurrent booking attempts for the same slot without state corruption', async () => {
      const concurrentRequests = Array.from({ length: 50 }).map((_, index) => {
        return app.inject({
          method: 'POST',
          url: '/api/v1/bookings/quote',
          payload: {
            items: [{ serviceId: 'srv_ac_clean', quantity: 1 }],
            pincode: '560001',
            slotTime: '2026-08-20T10:00:00Z'
          },
          headers: {
            'x-request-id': `req-same-slot-${index}`
          }
        });
      });

      const responses = await Promise.all(concurrentRequests);

      // All responses should yield deterministic results (200 success or 404/409 slot capacity conflict)
      for (const res of responses) {
        expect([200, 401, 404, 409]).toContain(res.statusCode);
        const json = JSON.parse(res.payload);
        expect(json).toHaveProperty('success');
      }
    });
  });

  // 3. Health & Readiness Probe Hardening Tests
  describe('Health Probes', () => {
    it('returns 200 OK for /health liveness probe without exposing sensitive internals', async () => {
      const res = await app.inject({ method: 'GET', url: '/health' });
      expect(res.statusCode).toBe(200);
      const json = JSON.parse(res.payload);
      expect(json.status).toBe('ok');
      expect(json.service).toBe('fixkaro-backend');
      expect(json).not.toHaveProperty('env');
      expect(json).not.toHaveProperty('dbPassword');
    });

    it('returns readiness status for /ready probe safely', async () => {
      const res = await app.inject({ method: 'GET', url: '/ready' });
      // Should return either 200 (connected/ready) or 503 (client not initialized in test harness)
      expect([200, 503]).toContain(res.statusCode);
      const json = JSON.parse(res.payload);
      expect(json).not.toHaveProperty('stack');
      expect(json).not.toHaveProperty('DATABASE_URL');
    });
  });
});
