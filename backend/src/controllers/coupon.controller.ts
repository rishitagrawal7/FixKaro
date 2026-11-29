import { FastifyRequest, FastifyReply } from 'fastify';
import { Prisma, PrismaClient } from '@prisma/client';
import { checkOperationalGate } from '../services/feature-flag.service.js';
import { getPlatformControls } from '../services/platform-control.service.js';
import { z } from 'zod';
import { rethrowIfPrismaError } from '../utils/prisma-error.util.js';

// ─── In-memory fallback (used only when DB table doesn't exist yet) ───────────
export interface CouponData {
  code: string;
  title: string;
  description: string;
  type: 'flat' | 'percentage';
  value: number; // paise for flat, integer % for percentage
  minOrderAmount: number; // paise
  maxDiscountAmount?: number | null; // paise
  expiryDate: string;
  isActive: boolean;
}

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
  }
];

/** Compute discount in paise */
export function computeCouponDiscountPaise(
  type: 'flat' | 'percentage' | 'FLAT' | 'PERCENTAGE',
  valuePaise: number,
  maxDiscountPaise: number | null | undefined,
  subtotalPaise: number
): number {
  const t = type.toUpperCase();
  if (t === 'FLAT') {
    return Math.min(valuePaise, subtotalPaise);
  } else {
    let discount = Math.floor((subtotalPaise * valuePaise) / 100);
    if (maxDiscountPaise != null && discount > maxDiscountPaise) {
      discount = maxDiscountPaise;
    }
    return Math.min(discount, subtotalPaise);
  }
}

/** Legacy helper for booking controller (still accepts old float amounts) */
export function computeCouponDiscount(coupon: CouponData, subtotalRupees: number): number {
  const subtotalPaise = Math.round(subtotalRupees * 100);
  const valuePaise = Math.round(coupon.value * 100);
  const maxPaise = coupon.maxDiscountAmount != null ? Math.round(coupon.maxDiscountAmount * 100) : null;
  return computeCouponDiscountPaise(coupon.type, valuePaise, maxPaise, subtotalPaise) / 100;
}

// ─── DB-backed coupon helpers ─────────────────────────────────────────────────

async function getCouponFromDb(prisma: any, code: string): Promise<any | null> {
  return prisma.coupon.findUnique({ where: { code: code.toUpperCase() } });
}

async function validateCouponRules(
  prisma: any,
  coupon: any,
  userId: string,
  subtotalPaise: number,
  bookingId?: string
): Promise<{ ok: boolean; code?: string; message?: string }> {
  const now = new Date();
  if (coupon.status !== 'ACTIVE') return { ok: false, code: 'COUPON_INACTIVE', message: 'Coupon is inactive.' };
  if (coupon.validFrom && coupon.validFrom > now) return { ok: false, code: 'COUPON_NOT_STARTED', message: 'Coupon is not yet valid.' };
  if (coupon.validUntil && coupon.validUntil <= now) return { ok: false, code: 'COUPON_EXPIRED', message: `Coupon code '${coupon.code}' has expired.` };
  if (subtotalPaise < coupon.minOrderPaise) {
    return { ok: false, code: 'MIN_ORDER_NOT_MET', message: `Minimum order of ₹${(coupon.minOrderPaise / 100).toFixed(0)} required.` };
  }
  if (coupon.totalLimit != null && coupon.redemptionCount >= coupon.totalLimit) {
    return { ok: false, code: 'COUPON_EXHAUSTED', message: 'Coupon has reached its usage limit.' };
  }

  // Per-user limit check
  if (userId) {
    const userCount = await prisma.couponRedemption.count({
      where: { couponId: coupon.id, userId, reversedAt: null }
    });
    if (userCount >= coupon.perUserLimit) {
      return { ok: false, code: 'COUPON_LIMIT_REACHED', message: 'You have already used this coupon the maximum number of times.' };
    }
  }

  // First-order-only check
  if (coupon.firstOrderOnly && userId) {
    const hasRedemption = await prisma.couponRedemption.findFirst({ where: { userId, reversedAt: null } });
    if (hasRedemption) return { ok: false, code: 'COUPON_FIRST_ORDER_ONLY', message: 'This coupon is valid only on your first booking.' };
  }

  return { ok: true };
}

// ─── PUBLIC: GET /api/v1/coupons ─────────────────────────────────────────────
export async function getCouponsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request as any).server?.prisma || (request as any).prisma;

  try {
    const now = new Date();
    const coupons = await prisma.coupon.findMany({
      where: { status: 'ACTIVE', OR: [{ validUntil: null }, { validUntil: { gt: now } }] },
      select: { code: true, title: true, description: true, type: true, valuePaise: true,
                maxDiscountPaise: true, minOrderPaise: true, validUntil: true, firstOrderOnly: true }
    });
    return reply.status(200).send({ success: true, data: coupons });
  } catch (error) {
    rethrowIfPrismaError(error);
    return reply.status(500).send({
      success: false,
      error: {
        code: 'COUPONS_FETCH_FAILED',
        message: error instanceof Error ? error.message : 'Unable to load coupons.',
        requestId: request.id
      }
    });
  }
}

// ─── PUBLIC: POST /api/v1/coupons/validate ───────────────────────────────────
const validateCouponSchema = z.object({
  code: z.string().min(1, 'Coupon code cannot be empty'),
  orderAmountPaise: z.number().int().positive().optional(),
  orderAmount: z.number().positive().optional(), // legacy: rupees
});

export async function validateCouponHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request as any).server?.prisma || (request as any).prisma;

  if (prisma) {
    const gateCheck = await checkOperationalGate(prisma, 'COUPONS');
    if (!gateCheck.allowed) {
      return reply.status(503).send({ success: false, error: { code: gateCheck.code || 'COUPONS_SUSPENDED', message: gateCheck.reason || 'Coupons unavailable.', requestId: request.id } });
    }
  }

  const parseResult = validateCouponSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message: parseResult.error.errors.map(e => e.message).join(', '), requestId: request.id } });
  }

  const { code, orderAmountPaise, orderAmount } = parseResult.data;
  const subtotalPaise = orderAmountPaise ?? (orderAmount != null ? Math.round(orderAmount * 100) : 0);
  const cleanCode = code.trim().toUpperCase();
  const userId = (request as any).user?.userId || '';

  // Try DB first
  if (prisma) {
    const coupon = await getCouponFromDb(prisma, cleanCode);
    if (coupon) {
      const check = await validateCouponRules(prisma, coupon, userId, subtotalPaise);
      if (!check.ok) {
        return reply.status(400).send({ success: false, error: { code: check.code!, message: check.message!, requestId: request.id } });
      }
      const discountPaise = computeCouponDiscountPaise(coupon.type, coupon.valuePaise, coupon.maxDiscountPaise, subtotalPaise);
      return reply.status(200).send({
        success: true,
        data: {
          isValid: true,
          coupon: { code: coupon.code, title: coupon.title, description: coupon.description, type: coupon.type.toLowerCase(), valuePaise: coupon.valuePaise, minOrderPaise: coupon.minOrderPaise, maxDiscountPaise: coupon.maxDiscountPaise, validUntil: coupon.validUntil },
          discountPaise,
          discountAmount: discountPaise / 100,
          message: `Coupon ${cleanCode} applied! Saved ₹${(discountPaise / 100).toFixed(0)}.`
        }
      });
    }
  }

  const fallbackCoupon = ACTIVE_COUPONS.find(c => c.code.toUpperCase() === cleanCode);
  if (fallbackCoupon && fallbackCoupon.isActive) {
    const now = new Date();
    if (new Date(fallbackCoupon.expiryDate) <= now) {
      return reply.status(400).send({ success: false, error: { code: 'COUPON_EXPIRED', message: `Coupon code '${cleanCode}' has expired.`, requestId: request.id } });
    }
    const orderAmountNum = subtotalPaise / 100;
    if (orderAmountNum < fallbackCoupon.minOrderAmount) {
      return reply.status(400).send({ success: false, error: { code: 'MIN_ORDER_NOT_MET', message: `Minimum booking amount of ?${fallbackCoupon.minOrderAmount.toFixed(0)} required.`, requestId: request.id } });
    }
    const discountAmount = computeCouponDiscount(fallbackCoupon, orderAmountNum);
    const discountPaise = Math.round(discountAmount * 100);
    return reply.status(200).send({
      success: true,
      data: {
        isValid: true,
        coupon: fallbackCoupon,
        discountAmount,
        discountPaise,
        message: `Coupon ${cleanCode} applied! Saved ?${discountAmount.toFixed(0)}.`
      }
    });
  }

  return reply.status(404).send({ success: false, error: { code: 'COUPON_NOT_FOUND', message: `Coupon code '${cleanCode}' is invalid or does not exist.`, requestId: request.id } });
}

// ─── ADMIN: GET /api/v1/admin/coupons ────────────────────────────────────────
export async function adminGetCouponsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request as any).server?.prisma || (request as any).prisma;
  const query: any = (request.query as any) || {};
  const page = Math.max(1, parseInt(query.page || '1', 10));
  const limit = Math.min(100, Math.max(1, parseInt(query.limit || '20', 10)));
  const skip = (page - 1) * limit;

  try {
    const [coupons, total] = await Promise.all([
      prisma.coupon.findMany({ skip, take: limit, orderBy: { createdAt: 'desc' } }),
      prisma.coupon.count()
    ]);
    return reply.status(200).send({ success: true, data: coupons, meta: { page, limit, total, pages: Math.ceil(total / limit) } });
  } catch (err: any) {
    return reply.status(500).send({ success: false, error: { code: 'DB_ERROR', message: err.message } });
  }
}

// ─── ADMIN: POST /api/v1/admin/coupons ───────────────────────────────────────
const createCouponSchema = z.object({
  code: z.string().min(1).max(50).transform(s => s.toUpperCase()),
  title: z.string().min(1).max(150),
  description: z.string().min(1),
  type: z.enum(['FLAT', 'PERCENTAGE']),
  valuePaise: z.number().int().positive(),
  maxDiscountPaise: z.number().int().positive().optional().nullable(),
  minOrderPaise: z.number().int().nonnegative().default(0),
  totalLimit: z.number().int().positive().optional().nullable(),
  perUserLimit: z.number().int().positive().default(1),
  firstOrderOnly: z.boolean().default(false),
  validFrom: z.string().datetime({ offset: true }).optional().nullable(),
  validUntil: z.string().datetime({ offset: true }).optional().nullable(),
  serviceIds: z.array(z.string()).default([]),
  areaPincodes: z.array(z.string()).default([]),
  reason: z.string().min(1, 'Reason is required'),
});

export async function adminCreateCouponHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request as any).server?.prisma || (request as any).prisma;
  const parse = createCouponSchema.safeParse(request.body);
  if (!parse.success) return reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message: parse.error.errors.map(e => e.message).join(', ') } });

  const { reason, ...data } = parse.data;
  try {
    const coupon = await prisma.$transaction(async (tx: any) => {
      const created = await tx.coupon.create({
        data: { ...data, createdById: (request as any).user?.userId }
      });
      await tx.auditLog.create({ data: {
        actorId: (request as any).user?.userId,
        action: 'CREATE_COUPON', entityType: 'Coupon', entityId: created.id,
        newState: { ...created, reason },
      }});
      return created;
    });

    return reply.status(201).send({ success: true, data: coupon });
  } catch (err: any) {
    if (err.code === 'P2002') return reply.status(409).send({ success: false, error: { code: 'DUPLICATE_CODE', message: `Coupon code '${data.code}' already exists.` } });
    return reply.status(500).send({ success: false, error: { code: 'DB_ERROR', message: err.message } });
  }
}

// ─── ADMIN: PATCH /api/v1/admin/coupons/:id ──────────────────────────────────
const updateCouponSchema = z.object({
  title: z.string().min(1).max(150).optional(),
  description: z.string().min(1).optional(),
  maxDiscountPaise: z.number().int().positive().optional().nullable(),
  minOrderPaise: z.number().int().nonnegative().optional(),
  totalLimit: z.number().int().positive().optional().nullable(),
  perUserLimit: z.number().int().positive().optional(),
  firstOrderOnly: z.boolean().optional(),
  validFrom: z.string().datetime({ offset: true }).optional().nullable(),
  validUntil: z.string().datetime({ offset: true }).optional().nullable(),
  serviceIds: z.array(z.string()).optional(),
  areaPincodes: z.array(z.string()).optional(),
  status: z.enum(['ACTIVE', 'INACTIVE']).optional(),
  reason: z.string().min(1, 'Reason is required'),
});

export async function adminUpdateCouponHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request as any).server?.prisma || (request as any).prisma;
  const { id } = (request.params as any);
  const parse = updateCouponSchema.safeParse(request.body);
  if (!parse.success) return reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message: parse.error.errors.map(e => e.message).join(', ') } });

  const { reason, ...updates } = parse.data;
  try {
    const result = await prisma.$transaction(async (tx: any) => {
      const existing = await tx.coupon.findUnique({ where: { id } });
      if (!existing) return { error: 'NOT_FOUND' as const };

      if (existing.redemptionCount > 0 && ((updates as any).type || (updates as any).valuePaise)) {
        return { error: 'IMMUTABLE_AFTER_REDEMPTION' as const };
      }

      const coupon = await tx.coupon.update({ where: { id }, data: updates });
      await tx.auditLog.create({ data: {
        actorId: (request as any).user?.userId,
        action: 'UPDATE_COUPON', entityType: 'Coupon', entityId: coupon.id,
        oldState: { ...existing, reason }, newState: { ...coupon, reason },
      }});
      return { coupon };
    });
    if (result.error === 'NOT_FOUND') {
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Coupon not found.' } });
    }
    if (result.error === 'IMMUTABLE_AFTER_REDEMPTION') {
      return reply.status(422).send({ success: false, error: { code: 'IMMUTABLE_AFTER_REDEMPTION', message: 'Cannot change type or value after coupon has been redeemed. Deactivate and create a new coupon.' } });
    }

    return reply.status(200).send({ success: true, data: result.coupon });
  } catch (err: any) {
    return reply.status(500).send({ success: false, error: { code: 'DB_ERROR', message: err.message } });
  }
}

// ─── ADMIN: GET /api/v1/admin/coupons/:id/redemptions ────────────────────────
export async function adminGetCouponRedemptionsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request as any).server?.prisma || (request as any).prisma;
  const { id } = (request.params as any);
  try {
    const redemptions = await prisma.couponRedemption.findMany({
      where: { couponId: id },
      orderBy: { createdAt: 'desc' },
      take: 100
    });
    return reply.status(200).send({ success: true, data: redemptions });
  } catch (err: any) {
    rethrowIfPrismaError(err);
    return reply.status(500).send({ success: false, error: { code: 'DB_ERROR', message: err.message } });
  }
}

// ─── BOOKING INTEGRATION: apply coupon atomically ────────────────────────────
export async function applyCouponToBooking(
  prisma: any,
  code: string,
  userId: string,
  bookingId: string,
  subtotalPaise: number
): Promise<{ discountPaise: number; couponId: string } | null> {
  if (!code || !prisma) return null;
  const cleanCode = code.trim().toUpperCase();

  // Race-safe: use transaction
  return prisma.$transaction(async (tx: any) => {
    const coupon = await tx.coupon.findUnique({ where: { code: cleanCode } });
    if (!coupon) return null;

    const check = await validateCouponRules(tx, coupon, userId, subtotalPaise);
    if (!check.ok) return null;

    const discountPaise = computeCouponDiscountPaise(coupon.type, coupon.valuePaise, coupon.maxDiscountPaise, subtotalPaise);

    // Atomic increment redemption count
    await tx.coupon.update({
      where: { id: coupon.id },
      data: { redemptionCount: { increment: 1 } }
    });

    await tx.couponRedemption.create({
      data: { couponId: coupon.id, bookingId, userId, discountPaise }
    });

    return { discountPaise, couponId: coupon.id };
  });
}

// ─── BOOKING CANCELLATION: reverse coupon redemption ─────────────────────────
export async function reverseCouponForBooking(prisma: PrismaClient | Prisma.TransactionClient, bookingId: string): Promise<void> {
  const reverse = async (tx: Prisma.TransactionClient) => {
    const redemption = await tx.couponRedemption.findFirst({
      where: { bookingId, reversedAt: null }
    });
    if (!redemption) return;
    const updated = await tx.couponRedemption.updateMany({
      where: { id: redemption.id, reversedAt: null },
      data: { reversedAt: new Date() }
    });
    if (updated.count === 0) return;
    await tx.coupon.update({
      where: { id: redemption.couponId },
      data: { redemptionCount: { decrement: 1 } }
    });
  };
  if ('$transaction' in prisma) {
    await prisma.$transaction(reverse);
  } else {
    await reverse(prisma);
  }
}
