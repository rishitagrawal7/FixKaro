import { FastifyRequest, FastifyReply } from 'fastify';
import { z } from 'zod';

export interface CouponData {
  code: string;
  title: string;
  description: string;
  type: 'flat' | 'percentage';
  value: number;
  minOrderAmount: number;
  maxDiscountAmount?: number | null;
  expiryDate: string;
  isActive: boolean;
}

// Server-authoritative coupon repository
export const ACTIVE_COUPONS: CouponData[] = [
  {
    code: 'FIXKARO150',
    title: '₹150 Flat Discount',
    description: 'Get flat ₹150 off on home service bookings above ₹500.',
    type: 'flat',
    value: 150.0,
    minOrderAmount: 500.0,
    maxDiscountAmount: null,
    expiryDate: new Date(Date.now() + 365 * 86400000).toISOString(),
    isActive: true
  },
  {
    code: 'FIXKARO50',
    title: '₹50 Flat Discount',
    description: 'Get ₹50 off on all home service bookings above ₹299.',
    type: 'flat',
    value: 50.0,
    minOrderAmount: 299.0,
    maxDiscountAmount: null,
    expiryDate: new Date(Date.now() + 90 * 86400000).toISOString(),
    isActive: true
  },
  {
    code: 'WELCOME10',
    title: '10% Welcome Offer',
    description: 'Get 10% instant discount up to ₹100 on your first booking.',
    type: 'percentage',
    value: 10.0,
    minOrderAmount: 199.0,
    maxDiscountAmount: 100.0,
    expiryDate: new Date(Date.now() + 180 * 86400000).toISOString(),
    isActive: true
  },
  {
    code: 'MONSOON20',
    title: '20% Monsoon Special',
    description: 'Get 20% off on plumbing & electrical maintenance above ₹499.',
    type: 'percentage',
    value: 20.0,
    minOrderAmount: 499.0,
    maxDiscountAmount: 150.0,
    expiryDate: new Date(Date.now() + 60 * 86400000).toISOString(),
    isActive: true
  },
  {
    code: 'FESTIVE100',
    title: '₹100 Festive Saver',
    description: 'Save ₹100 on deep cleaning & home repair orders above ₹699.',
    type: 'flat',
    value: 100.0,
    minOrderAmount: 699.0,
    maxDiscountAmount: null,
    expiryDate: new Date(Date.now() + 120 * 86400000).toISOString(),
    isActive: true
  }
];

export function computeCouponDiscount(coupon: CouponData, subtotal: number): number {
  if (subtotal < coupon.minOrderAmount) return 0;
  if (coupon.type === 'flat') {
    return Math.min(coupon.value, subtotal);
  } else {
    let discount = (subtotal * coupon.value) / 100.0;
    if (coupon.maxDiscountAmount && discount > coupon.maxDiscountAmount) {
      discount = coupon.maxDiscountAmount;
    }
    return Math.min(discount, subtotal);
  }
}

export async function getCouponsHandler(request: FastifyRequest, reply: FastifyReply) {
  const now = new Date();
  const validCoupons = ACTIVE_COUPONS.filter(c => c.isActive && new Date(c.expiryDate) > now);
  return reply.status(200).send({
    success: true,
    data: validCoupons
  });
}

const validateCouponSchema = z.object({
  code: z.string().min(1, 'Coupon code cannot be empty'),
  orderAmount: z.number().positive('Order amount must be greater than zero')
});

export async function validateCouponHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = validateCouponSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_INPUT',
        message: parseResult.error.errors.map(e => e.message).join(', '),
        requestId: request.id
      }
    });
  }

  const { code, orderAmount } = parseResult.data;
  const cleanCode = code.trim().toUpperCase();

  const coupon = ACTIVE_COUPONS.find(c => c.code.toUpperCase() === cleanCode);
  if (!coupon || !coupon.isActive) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'COUPON_NOT_FOUND',
        message: `Coupon code '${cleanCode}' is invalid or does not exist.`,
        requestId: request.id
      }
    });
  }

  const now = new Date();
  if (new Date(coupon.expiryDate) <= now) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'COUPON_EXPIRED',
        message: `Coupon code '${cleanCode}' has expired.`,
        requestId: request.id
      }
    });
  }

  if (orderAmount < coupon.minOrderAmount) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'MIN_ORDER_NOT_MET',
        message: `Minimum booking amount of ₹${coupon.minOrderAmount.toFixed(0)} required for this coupon.`,
        requestId: request.id
      }
    });
  }

  const discountAmount = computeCouponDiscount(coupon, orderAmount);
  const discountPaise = Math.round(discountAmount * 100);

  return reply.status(200).send({
    success: true,
    data: {
      isValid: true,
      coupon: {
        code: coupon.code,
        title: coupon.title,
        description: coupon.description,
        type: coupon.type,
        value: coupon.value,
        minOrderAmount: coupon.minOrderAmount,
        maxDiscountAmount: coupon.maxDiscountAmount,
        expiryDate: coupon.expiryDate
      },
      discountAmount,
      discountPaise,
      message: `Coupon ${cleanCode} applied! Saved ₹${discountAmount.toFixed(0)}.`
    }
  });
}
