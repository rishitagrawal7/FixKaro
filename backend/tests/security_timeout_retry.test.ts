import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { RazorpayPaymentGateway } from '../src/services/razorpay.service.js';
import { dispatchFcmHttpWithRetry } from '../src/controllers/customer-profile.controller.js';

describe('Item 8: Timeouts and Limited Retries for Razorpay and FCM External Calls', () => {
  const originalFetch = globalThis.fetch;

  beforeEach(() => {
    vi.restoreAllMocks();
  });

  afterEach(() => {
    globalThis.fetch = originalFetch;
  });

  describe('RazorpayPaymentGateway createOrder & createRefund timeouts & retries', () => {
    const gateway = new RazorpayPaymentGateway();

    it('createOrder retries on initial timeout and succeeds on retry', async () => {
      let callCount = 0;
      globalThis.fetch = vi.fn().mockImplementation(async (url: string, opts: any) => {
        callCount++;
        expect(opts.signal).toBeDefined(); // Verifies timeout signal is attached
        if (callCount === 1) {
          throw new DOMException('The operation was aborted due to timeout', 'TimeoutError');
        }
        return {
          ok: true,
          status: 200,
          json: async () => ({ id: 'order_retry_success_123' })
        };
      });

      const result = await gateway.createOrder('bk-test-101', 50000n, 'INR', 2, 100);
      expect(result.gatewayOrderId).toBe('order_retry_success_123');
      expect(callCount).toBe(2);
    });

    it('createOrder throws after exhausting limited retries on continuous timeouts', async () => {
      let callCount = 0;
      globalThis.fetch = vi.fn().mockImplementation(async (_url: string, opts: any) => {
        callCount++;
        expect(opts.signal).toBeDefined();
        throw new DOMException('The operation was aborted due to timeout', 'TimeoutError');
      });

      await expect(gateway.createOrder('bk-test-102', 50000n, 'INR', 2, 50)).rejects.toThrow();
      expect(callCount).toBe(2); // Exactly 2 attempts (maxRetries)
    });

    it('createRefund retries on initial timeout and succeeds on retry', async () => {
      let callCount = 0;
      globalThis.fetch = vi.fn().mockImplementation(async (_url: string, opts: any) => {
        callCount++;
        expect(opts.signal).toBeDefined();
        if (callCount === 1) {
          throw new DOMException('The operation was aborted due to timeout', 'TimeoutError');
        }
        return {
          ok: true,
          status: 200,
          json: async () => ({ id: 'rfnd_retry_success_456' })
        };
      });

      const result = await gateway.createRefund('pay_123', 25000n, 'Customer cancellation', 2, 100);
      expect(result.gatewayRefundId).toBe('rfnd_retry_success_456');
      expect(callCount).toBe(2);
    });
  });

  describe('FCM dispatch timeouts and retries', () => {
    it('does not report delivery when the provider is not configured', async () => {
      const fetchSpy = vi.spyOn(globalThis, 'fetch');

      const success = await dispatchFcmHttpWithRetry(
        'fcm-target-token-xyz',
        { title: 'Test Title', body: 'Test Body' },
        2,
        100,
        ''
      );

      expect(success).toBe(false);
      expect(fetchSpy).not.toHaveBeenCalled();
    });

    it('dispatchFcmHttpWithRetry retries on initial timeout and returns true on second attempt', async () => {
      let callCount = 0;
      globalThis.fetch = vi.fn().mockImplementation(async (_url: string, opts: any) => {
        callCount++;
        expect(opts.signal).toBeDefined();
        if (callCount === 1) {
          throw new DOMException('The operation was aborted due to timeout', 'TimeoutError');
        }
        return {
          ok: true,
          status: 200,
          json: async () => ({ success: 1, failure: 0 })
        };
      });

      const success = await dispatchFcmHttpWithRetry(
        'fcm-target-token-xyz',
        { title: 'Test Title', body: 'Test Body' },
        2,
        100,
        'mock-fcm-server-key'
      );

      expect(success).toBe(true);
      expect(callCount).toBe(2);
    });

    it('dispatchFcmHttpWithRetry fails gracefully and returns false after retries exhaust', async () => {
      let callCount = 0;
      globalThis.fetch = vi.fn().mockImplementation(async (_url: string, opts: any) => {
        callCount++;
        expect(opts.signal).toBeDefined();
        throw new DOMException('The operation was aborted due to timeout', 'TimeoutError');
      });

      const success = await dispatchFcmHttpWithRetry(
        'fcm-target-token-xyz',
        { title: 'Test Title', body: 'Test Body' },
        2,
        50,
        'mock-fcm-server-key'
      );

      expect(success).toBe(false);
      expect(callCount).toBe(2);
    });
  });
});
