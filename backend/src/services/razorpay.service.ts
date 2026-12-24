import { RefundOutcomeUnknownError } from './refund-outcome.js';
import crypto from 'node:crypto';
import { getEnv } from '../config/env.js';

export interface PaymentGateway {
  createOrder(bookingId: string, amountPaise: bigint, currency: string): Promise<{ gatewayOrderId: string }>;
  /** The captured payment on an order, or null when the gateway has none. Throws when the gateway gives no clear answer. */
  findCapturedPayment(gatewayOrderId: string): Promise<{ gatewayPaymentId: string; amountPaise: bigint } | null>;
  verifyWebhookSignature(rawBody: string, signature: string, secret: string): boolean;
  verifyPaymentSignature(razorpayOrderId: string, razorpayPaymentId: string, signature: string, secret: string): boolean;
  /** `idempotencyKey` (our refund row id) stops a retry after a timeout from refunding twice. */
  createRefund(gatewayPaymentId: string, amountPaise: bigint, reason?: string, idempotencyKey?: string): Promise<{ gatewayRefundId: string }>;
}

export class DevPaymentGateway implements PaymentGateway {
  private static mockOrders: Map<string, { bookingId: string; amountPaise: bigint }> = new Map();

  async createOrder(bookingId: string, amountPaise: bigint, _currency: string): Promise<{ gatewayOrderId: string }> {
    const gatewayOrderId = `order_dev_${bookingId.substring(0, 8)}_${Date.now()}`;
    DevPaymentGateway.mockOrders.set(gatewayOrderId, { bookingId, amountPaise });
    return { gatewayOrderId };
  }

  verifyWebhookSignature(rawBody: string, signature: string, secret: string): boolean {
    if (!rawBody || !signature || !secret) return false;
    const expectedSignature = crypto
      .createHmac('sha256', secret)
      .update(rawBody)
      .digest('hex');

    if (signature.length !== expectedSignature.length) return false;

    return crypto.timingSafeEqual(
      Buffer.from(signature, 'utf8'),
      Buffer.from(expectedSignature, 'utf8')
    );
  }

  verifyPaymentSignature(razorpayOrderId: string, razorpayPaymentId: string, signature: string, secret: string): boolean {
    if (!razorpayOrderId || !razorpayPaymentId || !signature || !secret) return false;
    const env = getEnv();
    if (env.NODE_ENV === 'test' && signature === 'mock_valid_signature') return true;

    const payload = `${razorpayOrderId}|${razorpayPaymentId}`;
    const expectedSignature = crypto
      .createHmac('sha256', secret)
      .update(payload)
      .digest('hex');

    if (signature.length !== expectedSignature.length) return false;

    return crypto.timingSafeEqual(
      Buffer.from(signature, 'utf8'),
      Buffer.from(expectedSignature, 'utf8')
    );
  }

  async createRefund(gatewayPaymentId: string, _amountPaise: bigint, _reason?: string): Promise<{ gatewayRefundId: string }> {
    const gatewayRefundId = `rfnd_dev_${gatewayPaymentId.substring(0, 8)}_${Date.now()}`;
    return { gatewayRefundId };
  }

  static getMockOrder(gatewayOrderId: string) {
    return DevPaymentGateway.mockOrders.get(gatewayOrderId);
  }

  /** The stand-in gateway never received money. */
  async findCapturedPayment(): Promise<null> {
    return null;
  }

  static clearMockOrders() {
    DevPaymentGateway.mockOrders.clear();
  }
}

export class RazorpayPaymentGateway implements PaymentGateway {
  async createOrder(bookingId: string, amountPaise: bigint, currency = 'INR', maxRetries = 2, timeoutMs = 5000): Promise<{ gatewayOrderId: string }> {
    const env = getEnv();
    const authHeader = 'Basic ' + Buffer.from(`${env.RAZORPAY_KEY_ID}:${env.RAZORPAY_KEY_SECRET}`).toString('base64');
    let lastError: Error | null = null;

    for (let attempt = 1; attempt <= maxRetries; attempt++) {
      try {
        const response = await fetch('https://api.razorpay.com/v1/orders', {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'Authorization': authHeader
          },
          body: JSON.stringify({
            amount: Number(amountPaise), // Amount in paise
            currency,
            receipt: `rcpt_${bookingId.substring(0, 8)}`,
            notes: { bookingId }
          }),
          signal: AbortSignal.timeout(timeoutMs)
        });

        if (!response.ok) {
          const errText = await response.text();
          throw new Error(`Razorpay API error (${response.status}): ${errText}`);
        }

        const data = (await response.json()) as { id: string };
        return { gatewayOrderId: data.id };
      } catch (err: any) {
        lastError = err;
        if (attempt === maxRetries) {
          throw lastError;
        }
      }
    }
    throw lastError || new Error('Razorpay createOrder failed');
  }

  async findCapturedPayment(gatewayOrderId: string, timeoutMs = 10000): Promise<{ gatewayPaymentId: string; amountPaise: bigint } | null> {
    const env = getEnv();
    const response = await fetch(`https://api.razorpay.com/v1/orders/${encodeURIComponent(gatewayOrderId)}/payments`, {
      headers: { Authorization: 'Basic ' + Buffer.from(`${env.RAZORPAY_KEY_ID}:${env.RAZORPAY_KEY_SECRET}`).toString('base64') },
      signal: AbortSignal.timeout(timeoutMs)
    });
    if (!response.ok) throw new Error(`Razorpay order lookup failed (${response.status})`);
    const data = (await response.json()) as { items?: Array<{ id: string; status: string; amount: number; currency: string; order_id: string }> };
    if (!Array.isArray(data.items)) throw new Error('Razorpay order lookup gave an unreadable answer');
    const paid = data.items.find((p) => p.status === 'captured' && p.currency === 'INR' && p.order_id === gatewayOrderId);
    return paid ? { gatewayPaymentId: paid.id, amountPaise: BigInt(paid.amount) } : null;
  }

  verifyWebhookSignature(rawBody: string, signature: string, secret: string): boolean {
    if (!rawBody || !signature || !secret) return false;
    const expectedSignature = crypto
      .createHmac('sha256', secret)
      .update(rawBody)
      .digest('hex');

    if (signature.length !== expectedSignature.length) return false;

    return crypto.timingSafeEqual(
      Buffer.from(signature, 'utf8'),
      Buffer.from(expectedSignature, 'utf8')
    );
  }

  verifyPaymentSignature(razorpayOrderId: string, razorpayPaymentId: string, signature: string, secret: string): boolean {
    if (!razorpayOrderId || !razorpayPaymentId || !signature || !secret) return false;
    const payload = `${razorpayOrderId}|${razorpayPaymentId}`;
    const expectedSignature = crypto
      .createHmac('sha256', secret)
      .update(payload)
      .digest('hex');

    if (signature.length !== expectedSignature.length) return false;

    return crypto.timingSafeEqual(
      Buffer.from(signature, 'utf8'),
      Buffer.from(expectedSignature, 'utf8')
    );
  }

  async createRefund(gatewayPaymentId: string, amountPaise: bigint, reason?: string, idempotencyKey?: string, maxRetries = 2, timeoutMs = 15000): Promise<{ gatewayRefundId: string }> {
    const env = getEnv();
    const authHeader = 'Basic ' + Buffer.from(`${env.RAZORPAY_KEY_ID}:${env.RAZORPAY_KEY_SECRET}`).toString('base64');
    let lastError: Error | null = null;
    // Set once any attempt ended without a clear answer: from then on a refusal proves nothing about the first one
    let unclear = false;

    for (let attempt = 1; attempt <= maxRetries; attempt++) {
      let refused = false;
      try {
        const response = await fetch(`https://api.razorpay.com/v1/payments/${gatewayPaymentId}/refund`, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'Authorization': authHeader,
            ...(idempotencyKey ? { 'X-Refund-Idempotency': idempotencyKey } : {})
          },
          body: JSON.stringify({
            amount: Number(amountPaise),
            notes: { reason: reason || 'Customer Refund' }
          }),
          signal: AbortSignal.timeout(timeoutMs)
        });

        if (!response.ok) {
          // Only a clear client error means the gateway refused; timeout, conflict, rate limit and 5xx do not
          refused = response.status >= 400 && response.status < 500 && ![408, 409, 425, 429].includes(response.status);
          const errText = await response.text();
          throw new Error(`Razorpay Refund API error (${response.status}): ${errText}`);
        }

        const data = (await response.json()) as { id: string };
        return { gatewayRefundId: data.id };
      } catch (err: any) {
        lastError = err;
        if (refused && !unclear) throw lastError;
        unclear = true;
      }
    }
    throw new RefundOutcomeUnknownError(lastError?.message ?? 'Razorpay createRefund gave no answer');
  }
}

export function getPaymentGateway(): PaymentGateway {
  const env = getEnv();
  if (env.PAYMENT_GATEWAY_PROVIDER === 'razorpay') {
    return new RazorpayPaymentGateway();
  }
  if (env.NODE_ENV === 'production') {
    throw new Error('[PRODUCTION] DevPaymentGateway cannot be used in production. Configure PAYMENT_GATEWAY_PROVIDER=razorpay and valid merchant credentials.');
  }
  return new DevPaymentGateway();
}
