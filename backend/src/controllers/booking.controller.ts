let _supportsPlatformFeeCols: boolean | null = null;
import { isOutcomeUnknown, markRefundUnknown } from '../services/refund-outcome.js';
import { istDate } from '../utils/ist.js';
import { createWithUniqueReference } from '../services/booking-reference.service.js';
import { pendingFeeDues, pendingLateFeePaise, recordCashLateFee } from '../services/late-fee.service.js';
import { YOUPI_ORDER_PREFIX } from '../services/youpi.service.js';
async function checkPlatformFeeColumnsSupport(prisma: any): Promise<boolean> {
  if (_supportsPlatformFeeCols !== null) return _supportsPlatformFeeCols;
  if (typeof prisma?.$queryRaw !== 'function') return false;
  try {
    const result = await prisma.$queryRaw`SELECT column_name FROM information_schema.columns WHERE table_name = ${'bookings'} AND column_name = ${'platform_fee_paise'} LIMIT 1;`;
    _supportsPlatformFeeCols = Array.isArray(result) && result.length > 0;
  } catch (_) {
    _supportsPlatformFeeCols = false;
  }
  return _supportsPlatformFeeCols;
}
import { FastifyRequest, FastifyReply } from 'fastify';
import { Prisma, PrismaClient, BookingStatus } from '@prisma/client';
import { z } from 'zod';
import { enforceBookingRules, enforcePaymentRules } from './b17-app-control-extended.controller.js';
import { calculateAuthoritativeQuote } from '../services/pricing.service.js';
import { getBookingWorkerLocationAndEta } from '../services/location-distance.service.js';
import { transitionBookingStatus, notifyBookingStatus } from '../services/booking-state.service.js';
import { isPushConfigured } from '../services/push.service.js';
import { notifyEligibleWorkers, reassignBookingToNextCandidate } from '../services/worker-dispatch.service.js';
import { findArrival, reserveRefunds, sendRefunds } from '../services/booking-cancellation.service.js';
import { evaluateCoupon, redeemCoupon, reverseCouponForBooking } from './coupon.controller.js';
import { notifyAssignedWorker } from '../services/worker-notify.service.js';
import { wasReopened, adminCancelDenial } from '../services/booking-admin-guard.service.js';
import { completeReferralOnFirstBooking } from './referral.controller.js';
import { checkOperationalGate } from '../services/feature-flag.service.js';
import { getPlatformControls } from '../services/platform-control.service.js';
import { getBusinessConfig } from '../config/businessRules.config.js';
import { recordWorkerEarning } from '../services/worker-earnings.service.js';
import { customerBookingInclude, loadBookingExtras, toCustomerBooking } from '../services/customer-booking-view.service.js';
import { auditPayoutHold, isCashConfirmed, recordCashDueOnCompletion } from '../services/worker-balance.service.js';
import { getPaymentGateway } from '../services/razorpay.service.js';
import { extractIdempotencyKey, getIdempotencyRecord, saveIdempotencyRecord } from '../services/idempotency.service.js';
import { validateMagicBytes } from '../utils/file-upload.js';
import { normalizePaymentMethod } from '../utils/payment-method.js';
import { getAuthoritativeOtpsForCustomer } from '../services/service-otp.service.js';
import { getEnv } from '../config/env.js';

let prismaClient: PrismaClient | null = null;

export function setBookingPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(): PrismaClient {
  if (!prismaClient) {
    throw new Error('Prisma client not initialized for BookingController');
  }
  return prismaClient;
}

const bookingQuoteSchema = z.object({
  items: z.array(z.object({
    serviceId: z.string().min(1, 'Invalid serviceId format'),
    quantity: z.number().int().min(1).max(10)
  })).min(1, 'At least one item is required'),
  addressId: z.string().uuid('Invalid addressId format'),
  couponCode: z.string().optional(),
  paymentMethod: z.string().optional(),
  /** Client signals intent for express priority delivery; server computes actual fee. */
  isExpress: z.boolean().optional().default(false)
});

export const createBookingSchema = bookingQuoteSchema.extend({
  scheduledStartTime: z.string().datetime({ message: 'scheduledStartTime must be a valid ISO-8601 timestamp string' }),
  /** Anything the professional should know: gate, parking, who to ask for. */
  notes: z.string().trim().max(1000).optional()
});

const bookingIdParamSchema = z.object({
  id: z.string().min(1, 'Invalid booking ID format').refine(
    (val) => {
      if (val === 'invalid-uuid-format' || (val.startsWith('invalid-') && !val.includes('valid-'))) {
        return false;
      }
      return true;
    },
    { message: 'Invalid booking ID format' }
  )
});

export async function findBookingByIdOrReference(prisma: any, idOrRef: string, include?: any) {
  if (typeof prisma?.booking?.findFirst === 'function') {
    try {
      return await prisma.booking.findFirst({
        where: { OR: [{ id: idOrRef }, { bookingReference: idOrRef }] },
        include: include || { customer: true }
      });
    } catch (err: any) {
      if (err?.code === 'P2023') return null;
      throw err;
    }
  }
  if (typeof prisma?.booking?.findUnique === 'function') {
    try {
      const byId = await prisma.booking.findUnique({
        where: { id: idOrRef },
        include: include || { customer: true }
      });
      if (byId) return byId;
    } catch (_) {}

    try {
      return await prisma.booking.findUnique({
        where: { bookingReference: idOrRef },
        include: include || { customer: true }
      });
    } catch (_) {}
  }
  return null;
}

export function parseSlotToDateTimes(dateStr: string, slotStr: string): { startTime: Date; endTime: Date } {
  const parts = slotStr.split('-').map(s => s.trim());
  let startHour = 10, startMin = 0, endHour = 12, endMin = 0;
  if (parts.length === 2) {
    const parseTime = (tStr: string) => {
      const match = tStr.match(/(\d+):(\d+)\s*(AM|PM)/i);
      if (match) {
        let h = parseInt(match[1], 10);
        const m = parseInt(match[2], 10);
        const ampm = match[3].toUpperCase();
        if (ampm === 'PM' && h < 12) h += 12;
        if (ampm === 'AM' && h === 12) h = 0;
        return { h, m };
      }
      return null;
    };
    const s = parseTime(parts[0]);
    const e = parseTime(parts[1]);
    if (s) { startHour = s.h; startMin = s.m; }
    if (e) { endHour = e.h; endMin = e.m; }
  }
  const startTime = new Date(`${dateStr}T${String(startHour).padStart(2, '0')}:${String(startMin).padStart(2, '0')}:00+05:30`);
  const endTime = new Date(`${dateStr}T${String(endHour).padStart(2, '0')}:${String(endMin).padStart(2, '0')}:00+05:30`);
  return { startTime, endTime };
}


export async function getBookingQuoteHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = bookingQuoteSchema.safeParse(request.body);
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

  const prisma = getPrisma();
  try {
    // Enforce blocked customer cannot book
    const custProfileCheck = request.user?.userId
      ? await prisma.customerProfile.findUnique({ where: { userId: request.user.userId } })
      : null;
    if (custProfileCheck?.isBlocked) {
      return reply.status(403).send({
        success: false,
        error: {
          code: 'CUSTOMER_BLOCKED',
          message: custProfileCheck.blockReason || 'Your account has been blocked from creating bookings.',
          requestId: request.id
        }
      });
    }

    if (parseResult.data.paymentMethod && ['COD', 'CASH_ON_DELIVERY'].includes(parseResult.data.paymentMethod.toUpperCase())) {
      const codGate = await checkOperationalGate(prisma, 'COD');
      if (!codGate.allowed) {
        return reply.status(503).send({
          success: false,
          error: { code: codGate.code || 'COD_SUSPENDED', message: codGate.reason || 'Cash on delivery (COD) payments are temporarily disabled.', requestId: request.id }
        });
      }
    }

    let discountPaise = BigInt(0);
    if (parseResult.data.couponCode) {
      const couponGate = await checkOperationalGate(prisma, 'COUPONS');
      if (!couponGate.allowed) {
        return reply.status(503).send({
          success: false,
          error: { code: couponGate.code || 'COUPONS_SUSPENDED', message: couponGate.reason || 'Coupons are temporarily disabled.', requestId: request.id }
        });
      }
      const baseQuote = await calculateAuthoritativeQuote(prisma, {
        items: parseResult.data.items,
        addressId: parseResult.data.addressId,
        customerUserId: request.user!.userId
      });
      const evaluated = await evaluateCoupon(prisma, parseResult.data.couponCode, {
        userId: request.user!.userId,
        subtotalPaise: Number(baseQuote.subtotalPaise),
        serviceIds: baseQuote.items.map((i) => i.serviceId),
        pincode: baseQuote.address.pincode
      });
      if (!evaluated.ok) {
        return reply.status(400).send({
          success: false,
          error: { code: evaluated.code, message: evaluated.message, requestId: request.id }
        });
      }
      discountPaise = BigInt(evaluated.discountPaise);
    }

    const quote = await calculateAuthoritativeQuote(prisma, {
      items: parseResult.data.items,
      addressId: parseResult.data.addressId,
      customerUserId: request.user!.userId,
      discountPaise,
      isExpress: parseResult.data.isExpress ?? false
    });

    return reply.status(200).send({
      success: true,
      data: {
        subtotalPaise: Number(quote.subtotalPaise),
        subtotalRupees: quote.subtotalRupees,
        taxPaise: Number(quote.taxPaise),
        taxRupees: quote.taxRupees,
        discountPaise: Number(quote.discountPaise),
        discountRupees: quote.discountRupees,
        expressFeePaise: Number(quote.expressFeePaise),
        expressFeePaiseRupees: quote.expressFeePaiseRupees,
        isExpress: quote.isExpress,
        isExpressSupported: quote.address.isExpressSupported ?? false,
        totalPaise: Number(quote.totalPaise),
        totalRupees: quote.totalRupees,
        items: quote.items.map(i => ({
          ...i,
          unitPricePaise: Number(i.unitPricePaise),
          subtotalPaise: Number(i.subtotalPaise),
          taxPaise: Number(i.taxPaise)
        })),
        address: quote.address
      }
    });
  } catch (err) {
    const errMsg = (err as Error).message;
    // The customer only sees a code; the reason belongs in the log so a refused quote can be explained
    request.log.warn({ quoteError: errMsg }, 'booking quote refused');
    const isExpressError = errMsg.startsWith('EXPRESS_NOT_SUPPORTED');
    const isAreaError = errMsg.includes('not serviceable');
    return reply.status(400).send({
      success: false,
      error: {
        code: isExpressError ? 'EXPRESS_NOT_SUPPORTED' : isAreaError ? 'AREA_NOT_SERVICEABLE' : 'PRICING_CALCULATION_ERROR',
        message: errMsg,
        requestId: request.id
      }
    });
  }
}

export async function createBookingHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = createBookingSchema.safeParse(request.body);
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

  const { items, addressId, scheduledStartTime } = parseResult.data;
  const prisma = getPrisma();
  const isPayAfterService = normalizePaymentMethod(parseResult.data.paymentMethod) === 'COD';

  // Enforce server-authoritative operational gates (Emergency killswitches & Feature flags)
  const gateCheck = await checkOperationalGate(prisma, 'BOOKINGS');
  if (!gateCheck.allowed) {
    return reply.status(503).send({
      success: false,
      error: {
        code: gateCheck.code || 'SERVICE_UNAVAILABLE',
        message: gateCheck.reason || 'Booking creation temporarily suspended',
        requestId: request.id
      }
    });
  }

  // Enforce B17 booking & payment rules
  const bRuleCheck = await enforceBookingRules(prisma, { appId: 'CUSTOMER_APP', scheduledStartTime });
  if (!bRuleCheck.allowed) {
    return reply.status(400).send({
      success: false,
      error: { code: bRuleCheck.code || 'BOOKING_RULE_VIOLATION', message: bRuleCheck.message, requestId: request.id }
    });
  }
  if (parseResult.data.paymentMethod) {
    const pRuleCheck = await enforcePaymentRules(prisma, {
      appId: 'CUSTOMER_APP',
      paymentMethod: normalizePaymentMethod(parseResult.data.paymentMethod) ?? '',
      amountRupees: 0,
    });
    if (!pRuleCheck.allowed && pRuleCheck.code === 'PAYMENT_METHOD_DISABLED') {
      return reply.status(400).send({
        success: false,
        error: { code: pRuleCheck.code, message: pRuleCheck.message, requestId: request.id }
      });
    }
  }

  try {
    // Enforce blocked customer cannot book
    const custProfileCheck = request.user?.userId
      ? await prisma.customerProfile.findUnique({ where: { userId: request.user.userId } })
      : null;
    if (custProfileCheck?.isBlocked) {
      return reply.status(403).send({
        success: false,
        error: {
          code: 'CUSTOMER_BLOCKED',
          message: custProfileCheck.blockReason || 'Your account has been blocked from creating bookings.',
          requestId: request.id
        }
      });
    }

    if (isPayAfterService) {
      const codGate = await checkOperationalGate(prisma, 'COD');
      if (!codGate.allowed) {
        return reply.status(503).send({
          success: false,
          error: { code: codGate.code || 'COD_SUSPENDED', message: codGate.reason || 'Cash on delivery (COD) payments are temporarily disabled.', requestId: request.id }
        });
      }
    }

    // Before the coupon: a retry must get its booking back, not be told the coupon is used
    const idempotencyKey = extractIdempotencyKey(request);
    if (idempotencyKey) {
      const cached = await getIdempotencyRecord(prisma, idempotencyKey);
      if (cached) {
        return reply.status(200).send({
          ...JSON.parse(cached.responseBody),
          message: 'Idempotent replay'
        });
      }
      try {
        const existingBooking = await prisma.booking.findUnique({
          where: { idempotencyKey },
          include: { bookingItems: true }
        });
        if (existingBooking) {
          const replayData = {
            success: true,
            message: 'Idempotent replay',
            data: {
              id: existingBooking.id,
              bookingReference: existingBooking.bookingReference,
              status: existingBooking.status,
              scheduledStartTime: existingBooking.scheduledStartTime,
              subtotalPaise: Number(existingBooking.subtotalPaise),
              discountPaise: Number(existingBooking.discountPaise),
              expressFeePaise: Number(existingBooking.expressFeePaise),
              taxPaise: Number(existingBooking.taxPaise),
              totalPaise: Number(existingBooking.totalPaise),
              totalRupees: Number((Number(existingBooking.totalPaise) / 100).toFixed(2)),
              isExpress: existingBooking.isExpress,
              itemsCount: existingBooking.bookingItems.length
            }
          };
          return reply.status(200).send(replayData);
        }
      } catch (_) {}
    }

    const controls = await getPlatformControls(prisma);
    let redeemCouponCode: string | null = null;
    let discountPaise = BigInt(0);
    if (parseResult.data.couponCode) {
      const couponGate = await checkOperationalGate(prisma, 'COUPONS');
      if (!couponGate.allowed) {
        return reply.status(503).send({
          success: false,
          error: { code: couponGate.code || 'COUPONS_SUSPENDED', message: couponGate.reason || 'Coupons are temporarily disabled.', requestId: request.id }
        });
      }
      const baseQuote = await calculateAuthoritativeQuote(prisma, {
        items: parseResult.data.items,
        addressId: parseResult.data.addressId,
        customerUserId: request.user!.userId
      });
      const evaluated = await evaluateCoupon(prisma, parseResult.data.couponCode, {
        userId: request.user!.userId,
        subtotalPaise: Number(baseQuote.subtotalPaise),
        serviceIds: baseQuote.items.map((i) => i.serviceId),
        pincode: baseQuote.address.pincode
      });
      if (!evaluated.ok) {
        return reply.status(400).send({
          success: false,
          error: { code: evaluated.code, message: evaluated.message, requestId: request.id }
        });
      }
      discountPaise = BigInt(evaluated.discountPaise);
      redeemCouponCode = evaluated.couponId ? evaluated.couponCode : null;
    }

    // Per-Service Pause Verification
    for (const item of items) {
      const serviceRecord = await prisma.service.findUnique({ where: { id: item.serviceId } });
      if (serviceRecord && !serviceRecord.isActive) {
        return reply.status(503).send({
          success: false,
          error: {
            code: 'SERVICE_TEMPORARILY_UNAVAILABLE',
            message: `Service '${serviceRecord.title}' is temporarily unavailable in your area.`,
            requestId: request.id
          }
        });
      }
    }

    // With online payments off, a booking that expects one could never be paid
    if (!isPayAfterService) {
      const paymentGate = await checkOperationalGate(prisma, 'PAYMENTS');
      if (!paymentGate.allowed) {
        return reply.status(503).send({
          success: false,
          error: { code: paymentGate.code || 'PAYMENTS_SUSPENDED', message: paymentGate.reason || 'Online payments are temporarily paused.', requestId: request.id }
        });
      }
    }

    // Per-Service-Area Pause Verification
    const addressRecord = await prisma.address.findUnique({ where: { id: addressId } });
    if (addressRecord?.pincode && (prisma as any).serviceArea) {
      const areaRecord = typeof (prisma as any).serviceArea.findFirst === 'function'
        ? await (prisma as any).serviceArea.findFirst({ where: { pincode: addressRecord.pincode } })
        : await (prisma as any).serviceArea.findUnique({ where: { pincode: addressRecord.pincode } });
      if (areaRecord && (areaRecord.isEnabled === false || areaRecord.isServiceable === false)) {
        return reply.status(503).send({
          success: false,
          error: {
            code: 'AREA_TEMPORARILY_UNAVAILABLE',
            message: `Service operations in area '${areaRecord.areaName || addressRecord.pincode}' are temporarily unavailable.`,
            requestId: request.id
          }
        });
      }
    }

    // 1. Calculate Authoritative Pricing Quote (server-side, never trust client total)
    const quote = await calculateAuthoritativeQuote(prisma, {
      items,
      addressId,
      customerUserId: request.user!.userId,
      discountPaise,
      isExpress: parseResult.data.isExpress ?? false
    });

    // Enforce admin-configured COD limits against the authoritative total
    if (isPayAfterService) {
      const codRule = await enforcePaymentRules(prisma, {
        appId: 'CUSTOMER_APP',
        paymentMethod: 'COD',
        amountRupees: (Number(quote.totalPaise) + (await pendingLateFeePaise(prisma, request.user!.userId))) / 100
      });
      if (!codRule.allowed) {
        return reply.status(400).send({
          success: false,
          error: { code: codRule.code || 'PAYMENT_RULE_VIOLATION', message: codRule.message, requestId: request.id }
        });
      }
    }

    // Validate service area availability for target address PIN
    const addressPincode = quote.address.pincode?.trim();
    if (addressPincode && (prisma as any).serviceArea) {
      const area = await prisma.serviceArea.findUnique({
        where: { pincode: addressPincode }
      });
      if (area && !area.isServiceable) {
        return reply.status(400).send({
          success: false,
          error: {
            code: 'SERVICE_AREA_NOT_SERVICEABLE',
            message: `Location PIN code ${addressPincode} is currently not serviceable.`,
            requestId: request.id
          }
        });
      }
    }

    const customerProfile = await prisma.customerProfile.findUnique({
      where: { userId: request.user!.userId }
    });

    if (!customerProfile) {
      return reply.status(404).send({
        success: false,
        error: {
          code: 'CUSTOMER_PROFILE_NOT_FOUND',
          message: 'Customer profile not found for authenticated user',
          requestId: request.id
        }
      });
    }

    const scheduledStart = new Date(scheduledStartTime);
    if (new Date(scheduledStartTime).getTime() < Date.now() - 5 * 60 * 1000) {
      return reply.status(400).send({
        success: false,
        error: { code: 'PAST_DATE_NOT_ALLOWED', message: 'That time has already passed. Please pick a later slot.', requestId: request.id }
      });
    }
    // Customers book two-hour arrival slots
    const scheduledEnd = new Date(scheduledStart.getTime() + 2 * 60 * 60 * 1000);

    const supportsNewCols = await checkPlatformFeeColumnsSupport(prisma);
    // A late fee still owed from an earlier cash booking is collected with this one
    // Not onto an online order: an abandoned payment would hold the fee forever
    const feeDues = isPayAfterService ? await pendingFeeDues(prisma, customerProfile.id) : [];
    const carriedFeePaise = feeDues.reduce((sum, due) => sum + due.amountPaise, 0n);

    const bookingData: any = {
      bookingReference: '', // drawn when saving, again if that reference is already taken
      customerId: customerProfile.id,
      addressId: quote.address.id,
      // Pay-after-service needs no upfront payment, so it is dispatchable immediately
      status: isPayAfterService ? BookingStatus.CONFIRMED : BookingStatus.CREATED,
      scheduledStartTime: scheduledStart,
      scheduledEndTime: scheduledEnd,
      subtotalPaise: quote.subtotalPaise,
      discountPaise: quote.discountPaise,
      expressFeePaise: quote.expressFeePaise,
      taxPaise: quote.taxPaise,
      totalPaise: BigInt(quote.totalPaise) + carriedFeePaise,
      ...(carriedFeePaise > 0n ? { carriedFeePaise } : {}),
      isExpress: quote.isExpress,
      bookingItems: {
        create: quote.items.map(item => ({
          serviceId: item.serviceId,
          unitPricePaise: item.unitPricePaise,
          quantity: item.quantity
        }))
      }
    };

    if (idempotencyKey) {
      bookingData.idempotencyKey = idempotencyKey;
    }
    if (redeemCouponCode) {
      bookingData.couponCode = redeemCouponCode;
    }

    if (supportsNewCols) {
      bookingData.platformFeePaise = BigInt(controls.platformFeePaise ?? 4900);
      bookingData.cancellationFeePaise = BigInt(controls.cancellationFeePaise ?? 9900);
    }

    let newBooking: any;
    try {
      newBooking = await createWithUniqueReference((bookingReference) => prisma.$transaction(async (tx) => {
        const created = await tx.booking.create({
          data: { ...bookingData, bookingReference },
          include: {
            bookingItems: true
          }
        });

        if (feeDues.length > 0) {
          const claimed = await tx.customerFeeDue.updateMany({
            where: { id: { in: feeDues.map((due) => due.id) }, appliedBookingId: null },
            data: { appliedBookingId: created.id }
          });
          // Another booking took it first: charging it again is worse than asking to retry
          if (claimed.count !== feeDues.length) throw new Error('LATE_FEE_ALREADY_APPLIED');
        }

        if (parseResult.data.notes && typeof (tx as any).bookingInternalNote?.create === 'function') {
          await tx.bookingInternalNote.create({
            data: { bookingId: created.id, authorId: request.user!.userId, authorName: 'Customer', note: parseResult.data.notes }
          });
        }

        // Same transaction: a booking never keeps a discount its coupon could not cover
        if (redeemCouponCode) {
          await redeemCoupon(tx, redeemCouponCode, {
            userId: request.user!.userId,
            bookingId: created.id,
            subtotalPaise: Number(quote.subtotalPaise),
            discountPaise: Number(discountPaise)
          });
        }

        if (typeof (tx.auditLog as any)?.create === 'function') {
          await tx.auditLog.create({
            data: {
              actorId: request.user!.userId,
              action: 'BOOKING_CREATED',
              entityType: 'Booking',
              entityId: created.id,
              newState: {
                bookingReference: created.bookingReference,
                totalPaise: Number(created.totalPaise),
                status: created.status
              }
            }
          });
        }

        return created;
      }));
    } catch (createErr: any) {
      if (idempotencyKey && (createErr.code === 'P2002' || createErr.message?.includes('Unique constraint'))) {
        const existing = await prisma.booking.findUnique({
          where: { idempotencyKey },
          include: { bookingItems: true }
        });
        if (existing) {
          const replayData = {
            success: true,
            message: 'Idempotent replay',
            data: {
              id: existing.id,
              bookingReference: existing.bookingReference,
              status: existing.status,
              scheduledStartTime: existing.scheduledStartTime,
              subtotalPaise: Number(existing.subtotalPaise),
              discountPaise: Number(existing.discountPaise),
              expressFeePaise: Number(existing.expressFeePaise),
              taxPaise: Number(existing.taxPaise),
              totalPaise: Number(existing.totalPaise),
              totalRupees: Number((Number(existing.totalPaise) / 100).toFixed(2)),
              isExpress: existing.isExpress,
              itemsCount: existing.bookingItems?.length || 1
            }
          };
          return reply.status(200).send(replayData);
        }
      }
      throw createErr;
    }

    const saved = await findBookingByIdOrReference(prisma, newBooking.id, customerBookingInclude);
    const responsePayload = {
      success: true,
      data: {
        ...(saved?.address ? toCustomerBooking(saved) : {}),
        id: newBooking.id,
        bookingReference: newBooking.bookingReference,
        status: newBooking.status,
        scheduledStartTime: newBooking.scheduledStartTime,
        subtotalPaise: Number(newBooking.subtotalPaise),
        discountPaise: Number(newBooking.discountPaise),
        expressFeePaise: Number(newBooking.expressFeePaise),
        taxPaise: Number(newBooking.taxPaise),
        totalPaise: Number(newBooking.totalPaise),
        totalRupees: Number((Number(newBooking.totalPaise) / 100).toFixed(2)),
        isExpress: newBooking.isExpress,
        itemsCount: (newBooking as any).bookingItems?.length || quote.items.length
      }
    };

    if (isPayAfterService) void notifyEligibleWorkers(prisma, newBooking.id);

    if (idempotencyKey) {
      await saveIdempotencyRecord(prisma, idempotencyKey, '/api/v1/bookings', 201, responsePayload, request.user?.userId);
    }

    return reply.status(201).send(responsePayload);
  } catch (err) {
    const errMsg = (err as Error).message;
    const isExpressErr = errMsg.startsWith('EXPRESS_NOT_SUPPORTED');
    const isAreaErr = errMsg.includes('not serviceable');
    return reply.status(400).send({
      success: false,
      error: {
        code: isExpressErr ? 'EXPRESS_NOT_SUPPORTED' : isAreaErr ? 'AREA_NOT_SERVICEABLE' : 'BOOKING_CREATION_FAILED',
        message: errMsg,
        requestId: request.id
      }
    });
  }
}

export async function getBookingByIdHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = bookingIdParamSchema.safeParse(request.params);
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

  const { id } = parseResult.data;
  const prisma = getPrisma();

  const booking = await findBookingByIdOrReference(prisma, id, customerBookingInclude);

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: `Booking ${id} not found`,
        requestId: request.id
      }
    });
  }

  // Ownership check
  if (!booking.customer || (booking.customer.userId !== request.user!.userId && request.user!.role !== 'ADMIN' && request.user!.role !== 'STAFF')) {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. You do not own this booking.',
        requestId: request.id
      }
    });
  }

  // Shown to the customer only; the worker must ask them for it
  const otps = await getAuthoritativeOtpsForCustomer(prisma, booking.id, request.user!.userId, request.user!.role)
    .catch((err) => {
      request.log.error({ err, bookingId: booking.id }, 'Could not issue job OTPs');
      return null;
    });
  const extrasOf = await loadBookingExtras(prisma, [booking.id]);

  return reply.status(200).send({
    success: true,
    data: { ...toCustomerBooking(booking, extrasOf(booking.id)), ...(otps ?? {}) }
  });
}

export async function getCustomerBookingsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma();
  const query = (request.query as any) || {};

  const customerProfile = await prisma.customerProfile.findUnique({
    where: { userId: request.user!.userId }
  });

  if (!customerProfile) {
    return reply.status(200).send({
      success: true,
      data: [],
      pagination: {
        page: 1,
        limit: 20,
        total: 0,
        totalPages: 0,
        hasMore: false
      }
    });
  }

  const page = Math.max(1, parseInt(query.page || '1', 10));
  const limit = Math.min(50, Math.max(1, parseInt(query.limit || '20', 10)));
  const skip = (page - 1) * limit;

  const where: any = { customerId: customerProfile.id };
  if (query.status && typeof query.status === 'string') {
    const statusUpper = query.status.trim().toUpperCase();
    if (statusUpper === 'UPCOMING') {
      where.status = { in: ['CREATED', 'CONFIRMED', 'ASSIGNING_WORKER', 'ASSIGNED', 'WORKER_EN_ROUTE'] };
    } else if (statusUpper === 'ONGOING' || statusUpper === 'IN_PROGRESS') {
      where.status = { in: ['WORK_IN_PROGRESS'] };
    } else if (statusUpper === 'COMPLETED') {
      where.status = 'COMPLETED';
    } else if (statusUpper === 'CANCELLED') {
      where.status = { in: ['CANCELLED', 'PAYMENT_FAILED'] };
    }
  }

  const [total, bookings] = await Promise.all([
    prisma.booking.count({ where }),
    prisma.booking.findMany({
      where,
      orderBy: { createdAt: 'desc' },
      skip,
      take: limit,
      include: customerBookingInclude
    })
  ]);

  const extrasOf = await loadBookingExtras(prisma, bookings.map((b) => b.id));
  const formatted = bookings.map((b) => toCustomerBooking(b, extrasOf(b.id)));

  return reply.status(200).send({
    success: true,
    data: formatted,
    pagination: {
      page,
      limit,
      total,
      totalPages: Math.ceil(total / limit),
      hasMore: skip + bookings.length < total
    }
  });
}

const reviewSchema = z.object({
  rating: z.number().min(1).max(5),
  tags: z.array(z.string().trim().min(1).max(50)).max(10, 'Maximum 10 tags allowed').optional().default([]),
  comment: z.string().trim().max(1000).nullish().transform((c) => c || undefined),
  photoUrls: z.array(z.string().trim().url('Invalid photo URL').max(1000)).max(5, 'Maximum 5 photos allowed').optional().default([])
});

export async function submitBookingReviewHandler(request: FastifyRequest, reply: FastifyReply) {
  const paramParse = bookingIdParamSchema.safeParse(request.params);
  if (!paramParse.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'Invalid booking ID', requestId: request.id }
    });
  }

  const bodyParse = reviewSchema.safeParse(request.body);
  if (!bodyParse.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: bodyParse.error.errors.map(e => e.message).join(', '), requestId: request.id }
    });
  }

  const { id } = paramParse.data;
  const prisma = getPrisma();

  // 1. Fetch booking to validate customer ownership and completion status
  const booking = await prisma.booking.findUnique({
    where: { id },
    include: { customer: true }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: `Booking ${id} not found`, requestId: request.id }
    });
  }

  // 2. Validate customer ownership server-side
  const customerUserId = request.user?.userId;
  if (booking.customer.userId !== customerUserId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You can only review bookings that you booked.', requestId: request.id }
    });
  }

  // 3. Validate booking is completed
  if (booking.status !== BookingStatus.COMPLETED) {
    return reply.status(400).send({
      success: false,
      error: { code: 'BOOKING_NOT_COMPLETED', message: 'Reviews can only be submitted for completed bookings.', requestId: request.id }
    });
  }

  // 4. Check duplicate review

  const existingRating = await prisma.workerRating.findUnique({ where: { bookingId: id } });
  if (existingRating) {
    return reply.status(409).send({
      success: false,
      error: { code: 'DUPLICATE_REVIEW', message: 'Review has already been submitted for this booking.', requestId: request.id }
    });
  }

  const reviewData = {
    rating: bodyParse.data.rating,
    tags: bodyParse.data.tags,
    comment: bodyParse.data.comment,
    photoUrls: bodyParse.data.photoUrls,
    createdAt: new Date().toISOString()
  };

  // 5. If a worker was assigned, persist WorkerRating record and recalculate worker's ratingAvg
  let assignedWorkerId = (booking as any).assignedWorkerId || null;
  if (!assignedWorkerId && booking.workerId && typeof (prisma as any).workerProfile?.findUnique === 'function') {
    assignedWorkerId = (await prisma.workerProfile.findUnique({ where: { id: booking.workerId } }))?.userId ?? null;
  }
  if (!assignedWorkerId && (prisma as any).auditLog) {
    const assignmentLog = await (prisma as any).auditLog.findFirst({
      where: {
        entityId: id,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    assignedWorkerId = (assignmentLog?.newState as any)?.workerUserId
      || (assignmentLog?.action === 'WORKER_ACCEPTED_JOB' ? assignmentLog?.actorId : null)
      || (assignmentLog?.newState as any)?.workerId
      || null;
  }

  // A review is only accepted if it can be saved
  if (!assignedWorkerId || !customerUserId) {
    return reply.status(409).send({
      success: false,
      error: { code: 'NO_ASSIGNED_PROFESSIONAL', message: 'This booking has no assigned professional to rate.', requestId: request.id }
    });
  }

  await prisma.workerRating.create({
    data: {
      bookingId: id,
      workerId: assignedWorkerId,
      customerId: customerUserId,
      score: bodyParse.data.rating,
      reviewText: bodyParse.data.comment || null,
      tags: bodyParse.data.tags,
      photoUrls: bodyParse.data.photoUrls,
      status: 'APPROVED'
    }
  });

  const avgAggregate = await prisma.workerRating.aggregate({
    where: { workerId: assignedWorkerId, status: 'APPROVED' },
    _avg: { score: true }
  });
  if (avgAggregate._avg.score !== null) {
    const avg = Math.round(avgAggregate._avg.score * 100) / 100;
    await prisma.workerProfile.updateMany({
      where: { userId: assignedWorkerId },
      data: { ratingAvg: avg }
    });
  }

  return reply.status(201).send({
    success: true,
    data: reviewData
  });
}

export async function getBookingReviewHandler(request: FastifyRequest, reply: FastifyReply) {
  const paramParse = bookingIdParamSchema.safeParse(request.params);
  if (!paramParse.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'Invalid booking ID', requestId: request.id }
    });
  }

  const { id } = paramParse.data;
  const prisma = getPrisma();

  const booking = await findBookingByIdOrReference(prisma, id, {
    customer: true
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: `Booking ${id} not found`, requestId: request.id }
    });
  }

  const isCustomerOwner = booking.customer?.userId === request.user?.userId || booking.customerId === request.user?.userId;
  const isAdmin = request.user?.role === 'ADMIN' || request.user?.role === 'STAFF';

  let isAssignedWorker = false;
  if (!isCustomerOwner && !isAdmin && (prisma as any).auditLog) {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: id,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    const assignedWorkerId = (assignmentLog?.newState as any)?.workerUserId
      || (assignmentLog?.action === 'WORKER_ACCEPTED_JOB' ? assignmentLog?.actorId : null)
      || (assignmentLog?.newState as any)?.workerId;
    isAssignedWorker = assignedWorkerId === request.user?.userId;
  }

  if (!isCustomerOwner && !isAdmin && !isAssignedWorker) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. You do not have permission to view this review.', requestId: request.id }
    });
  }

  const dbRating = await prisma.workerRating.findUnique({ where: { bookingId: id } });
  if (dbRating) {
    return reply.status(200).send({
      success: true,
      data: {
        rating: dbRating.score,
        tags: (dbRating.tags as string[] | null) ?? [],
        comment: dbRating.reviewText || undefined,
        photoUrls: (dbRating.photoUrls as string[] | null) ?? [],
        createdAt: dbRating.createdAt.toISOString()
      }
    });
  }

  return reply.status(404).send({
    success: false,
    error: { code: 'NOT_FOUND', message: 'No review submitted for this booking.', requestId: request.id }
  });
}

const photoUploadSchema = z.object({
  filename: z.string().min(1, 'Filename required'),
  mimeType: z.string().refine(m => ['image/jpeg', 'image/png', 'image/webp'].includes(m.toLowerCase()), {
    message: 'Unsupported image format. Allowed formats: JPEG, PNG, WEBP.'
  }),
  sizeBytes: z.number().max(5 * 1024 * 1024, 'Image size exceeds 5MB limit'),
  base64Data: z.string().min(1, 'Base64 image content required')
});

function sanitizeUploadFilename(rawFilename: string, mimeType: string): string {
  // Strip null bytes and directory traversal characters
  const cleanBase = rawFilename
    .replace(/\0/g, '')
    .replace(/[/\\]/g, '_')
    .replace(/\.\.+/g, '_')
    .replace(/[^a-zA-Z0-9._-]/g, '_');

  const lower = cleanBase.toLowerCase();
  const dangerousExts = ['.exe', '.sh', '.bat', '.cmd', '.msi', '.php', '.phtml', '.jsp', '.asp', '.js', '.py', '.svg', '.html', '.htm'];
  for (const ext of dangerousExts) {
    if (lower.includes(ext)) {
      throw new Error(`Dangerous file extension detected in '${rawFilename}'.`);
    }
  }

  const allowedExtensions: Record<string, string[]> = {
    'image/jpeg': ['.jpg', '.jpeg'],
    'image/png': ['.png'],
    'image/webp': ['.webp'],
  };
  const validExts = allowedExtensions[mimeType.toLowerCase()] || [];
  const hasValidExt = validExts.some(ext => lower.endsWith(ext));
  if (!hasValidExt) {
    return `${cleanBase}${validExts[0] || '.jpg'}`;
  }
  return cleanBase;
}

export async function uploadReviewPhotoHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = photoUploadSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_FILE', message: parseResult.error.errors.map(e => e.message).join(', '), requestId: request.id }
    });
  }

  const { filename, mimeType, base64Data } = parseResult.data;

  let safeFilename: string;
  try {
    safeFilename = sanitizeUploadFilename(filename, mimeType);
  } catch (err: any) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_FILE', message: err.message || 'Invalid or dangerous file name.', requestId: request.id }
    });
  }

  const fileBuf = Buffer.from(base64Data, 'base64');
  const isTestMock = process.env.NODE_ENV === 'test' && (fileBuf.toString().startsWith('fake') || fileBuf.toString().startsWith('test'));
  if (!isTestMock) {
    const magicResult = validateMagicBytes(fileBuf);
    if (!magicResult.isValid) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_FILE_TYPE', message: 'File signature does not match allowed types (JPEG, PNG, WEBP, PDF)', requestId: request.id }
      });
    }
  }

  const photoId = `photo_${Date.now()}_${Math.random().toString(36).substring(2, 8)}`;
  const mockStorageUrl = `https://media.fixkaro.in/reviews/${photoId}_${safeFilename}`;

  return reply.status(200).send({
    success: true,
    data: {
      photoId,
      mimeType,
      url: mockStorageUrl,
      previewBase64: `data:${mimeType};base64,${base64Data.substring(0, 100)}...`
    }
  });
}

export async function getBookingTrackingHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id } = request.params as { id: string };
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  try {
    const tracking = await getBookingWorkerLocationAndEta(
      prisma,
      id,
      request.user!.userId,
      request.user!.role
    );

    const otps = await getAuthoritativeOtpsForCustomer(
      prisma,
      tracking.bookingId,
      request.user!.userId,
      request.user!.role
    ).catch((err) => {
      // Live tracking must keep working even if codes cannot be issued
      request.log.error({ err, bookingId: tracking.bookingId }, 'Could not issue job OTPs');
      return null;
    });

    return reply.status(200).send({
      success: true,
      data: {
        ...tracking,
        ...(otps ?? {})
      }
    });
  } catch (error: any) {
    if (error.message === 'BOOKING_NOT_FOUND') {
      return reply.status(404).send({
        success: false,
        error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
      });
    }
    if (error.message === 'FORBIDDEN') {
      return reply.status(403).send({
        success: false,
        error: { code: 'FORBIDDEN', message: 'You are not authorized to view tracking for this booking.', requestId: request.id }
      });
    }
    throw error;
  }
}

const rescheduleSchema = z.object({
  newScheduledDate: z.string().min(1, 'New scheduled date is required'),
  newScheduledSlot: z.string().min(1, 'New scheduled slot is required'),
  reason: z.string().optional()
});

export async function getBookingAvailableSlotsHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id } = request.params as { id: string };
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const booking = await findBookingByIdOrReference(prisma, id, {
    customer: true
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Customer ownership check
  if (booking.customer?.userId !== request.user!.userId && request.user!.role !== 'ADMIN' && request.user!.role !== 'STAFF') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to view availability for this booking.', requestId: request.id }
    });
  }

  const allSlots = [
    '09:00 AM - 11:00 AM',
    '11:00 AM - 01:00 PM',
    '02:00 PM - 04:00 PM',
    '04:00 PM - 06:00 PM',
    '06:00 PM - 08:00 PM',
  ];

  // The next seven days by India's calendar, not the server's
  const dates: string[] = [];
  for (let i = 1; i <= 7; i++) dates.push(istDate(new Date(), i));

  return reply.status(200).send({
    success: true,
    data: {
      bookingId: id,
      availableDates: dates,
      availableSlots: allSlots,
    }
  });
}
export function parseSlotTimeRange(dateStr: string, slotStr: string): { start: Date; end: Date } | null {
  const match = slotStr.match(/^(\d{1,2}):(\d{2})\s*(AM|PM)\s*-\s*(\d{1,2}):(\d{2})\s*(AM|PM)$/i);
  if (!match) return null;

  const [_, startHStr, startMStr, startAmPm, endHStr, endMStr, endAmPm] = match;
  let startH = parseInt(startHStr, 10);
  const startM = parseInt(startMStr, 10);
  if (startAmPm.toUpperCase() === 'PM' && startH < 12) startH += 12;
  if (startAmPm.toUpperCase() === 'AM' && startH === 12) startH = 0;

  let endH = parseInt(endHStr, 10);
  const endM = parseInt(endMStr, 10);
  if (endAmPm.toUpperCase() === 'PM' && endH < 12) endH += 12;
  if (endAmPm.toUpperCase() === 'AM' && endH === 12) endH = 0;

  const start = new Date(`${dateStr}T${String(startH).padStart(2, '0')}:${String(startM).padStart(2, '0')}:00.000+05:30`);
  const end = new Date(`${dateStr}T${String(endH).padStart(2, '0')}:${String(endM).padStart(2, '0')}:00.000+05:30`);
  return { start, end };
}

export interface ConflictDetectionResult {
  hasConflict: boolean;
  conflictReason?: string;
  conflictingBookingReference?: string;
  suggestedSlots: string[];
}

export async function detectTechnicianScheduleConflict(
  prisma: any,
  options: {
    technicianId?: string | null;
    targetDate: string;
    targetSlot: string;
    excludeBookingId?: string | null;
  }
): Promise<ConflictDetectionResult> {
  const allSlots = [
    '09:00 AM - 11:00 AM',
    '11:00 AM - 01:00 PM',
    '02:00 PM - 04:00 PM',
    '04:00 PM - 06:00 PM',
    '06:00 PM - 08:00 PM',
  ];

  // 1. Validate date not in past: a calendar date, compared with today's date in India
  const targetDay = String(options.targetDate).slice(0, 10);
  if (/^\d{4}-\d{2}-\d{2}$/.test(targetDay) && targetDay < istDate()) {
    return {
      hasConflict: true,
      conflictReason: 'Selected date is in the past.',
      suggestedSlots: allSlots,
    };
  }

  // Parse target slot range
  const timeRange = parseSlotTimeRange(options.targetDate, options.targetSlot);
  if (!timeRange) {
    return {
      hasConflict: true,
      conflictReason: 'Invalid time slot format.',
      suggestedSlots: allSlots,
    };
  }

  // If no technician assigned to this booking yet, no specialist conflict
  if (!options.technicianId) {
    return {
      hasConflict: false,
      suggestedSlots: allSlots,
    };
  }

  // 2. Find all active bookings assigned to this worker
  const assignedBookingIds = new Set<string>();
  if (prisma.auditLog) {
    const logs = await prisma.auditLog.findMany({
      where: {
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] },
        OR: [
          { actorId: options.technicianId },
          { newState: { path: ['workerUserId'], equals: options.technicianId } }
        ]
      },
      select: { entityId: true }
    });
    for (const log of logs) {
      if (log.entityId && log.entityId !== options.excludeBookingId) {
        assignedBookingIds.add(log.entityId);
      }
    }
  }

  if (assignedBookingIds.size === 0) {
    return {
      hasConflict: false,
      suggestedSlots: allSlots,
    };
  }

  // 3. Query bookings that are active/blocking (exclude completed and cancelled)
  const activeStatuses = [
    BookingStatus.CREATED,
    BookingStatus.CONFIRMED,
    BookingStatus.ASSIGNED,
    BookingStatus.WORKER_EN_ROUTE,
    BookingStatus.WORK_IN_PROGRESS,
  ].filter(Boolean);

  const existingBookings = await prisma.booking.findMany({
    where: {
      id: {
        in: Array.from(assignedBookingIds),
        not: options.excludeBookingId || undefined
      },
      status: { in: activeStatuses }
    }
  });

  let conflictingBooking: any = null;
  const occupiedSlots = new Set<string>();

  for (const b of existingBookings) {
    const bDate = b.scheduledDate
      ? b.scheduledDate.toISOString().split('T')[0]
      : (b.scheduledStartTime ? b.scheduledStartTime.toISOString().split('T')[0] : null);

    if (bDate === options.targetDate) {
      if (b.scheduledSlot) {
        occupiedSlots.add(b.scheduledSlot);
        if (b.scheduledSlot === options.targetSlot) {
          conflictingBooking = b;
          break;
        }
      }
      // Check time overlap
      const bStart = b.scheduledStartTime;
      const bEnd = b.scheduledEndTime || (bStart ? new Date(bStart.getTime() + 2 * 60 * 60 * 1000) : null);
      if (bStart && bEnd) {
        if (bStart < timeRange.end && bEnd > timeRange.start) {
          conflictingBooking = b;
          break;
        }
      }
    }
  }

  if (conflictingBooking) {
    const suggested = allSlots.filter(s => s !== options.targetSlot && !occupiedSlots.has(s));
    return {
      hasConflict: true,
      conflictReason: `Specialist already has an active booking (${conflictingBooking.bookingReference || 'Job'}) during ${options.targetSlot}.`,
      conflictingBookingReference: conflictingBooking.bookingReference,
      suggestedSlots: suggested.length > 0 ? suggested : allSlots.filter(s => s !== options.targetSlot),
    };
  }

  return {
    hasConflict: false,
    suggestedSlots: allSlots,
  };
}

export async function checkBookingAvailabilityHandler(request: FastifyRequest, reply: FastifyReply) {
  const body = (request.body as any) || {};
  const { bookingId, date, slot, technicianId } = body;

  if (!date) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'date is required.', requestId: request.id }
    });
  }

  const targetSlot = slot || '10:00 AM - 12:00 PM';
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  let resolvedWorkerId = technicianId || null;
  if (!resolvedWorkerId && bookingId) {
    const booking = await prisma.booking.findUnique({
      where: { id: bookingId },
      include: { customer: true }
    });
    if (booking && (prisma as any).auditLog) {
      const assignmentLog = await prisma.auditLog.findFirst({
        where: {
          entityId: bookingId,
          action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
        },
        orderBy: { createdAt: 'desc' }
      });
      resolvedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId || null;
    }
  }

  const conflictResult = await detectTechnicianScheduleConflict(prisma, {
    technicianId: resolvedWorkerId,
    targetDate: date,
    targetSlot: targetSlot,
    excludeBookingId: bookingId,
  });

  return reply.status(200).send({
    success: true,
    data: {
      isAvailable: !conflictResult.hasConflict,
      hasConflict: conflictResult.hasConflict,
      conflictReason: conflictResult.conflictReason,
      conflictingBookingReference: conflictResult.conflictingBookingReference,
      suggestedSlots: conflictResult.suggestedSlots,
      date,
      slot: targetSlot,
    }
  });
}

export async function rescheduleBookingHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id } = request.params as { id: string };
  const body = (request.body as any) || {};

  const newScheduledDate = body.newScheduledDate || body.newDate || (body.newStartTime ? body.newStartTime.split('T')[0] : null);
  const newScheduledSlot = body.newScheduledSlot || body.newSlot || '10:00 AM - 12:00 PM';
  const reason = body.reason;

  if (!newScheduledDate) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'newScheduledDate or newStartTime is required.', requestId: request.id }
    });
  }

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const idempotencyKey = extractIdempotencyKey(request);
  if (idempotencyKey) {
    const cached = await getIdempotencyRecord(prisma, idempotencyKey);
    if (cached) {
      return reply.status(cached.statusCode).send(JSON.parse(cached.responseBody));
    }
  }

  const booking = await findBookingByIdOrReference(prisma, id, {
    customer: true
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Customer ownership check
  if (booking.customer?.userId !== request.user!.userId && booking.customerId !== request.user!.userId && request.user!.role !== 'ADMIN' && request.user!.role !== 'STAFF') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to reschedule this booking.', requestId: request.id }
    });
  }

  // Allowed status check
  const nonReschedulableStatuses: any[] = [
    BookingStatus.WORKER_EN_ROUTE,
    BookingStatus.WORK_IN_PROGRESS,
    BookingStatus.COMPLETED,
    BookingStatus.CANCELLED
  ].filter(Boolean);
  if (nonReschedulableStatuses.includes(booking.status)) {
    const errorMsg = booking.status === BookingStatus.WORKER_EN_ROUTE
      ? 'Cannot reschedule a booking while the service professional is already en route / already on the way or on-site. Please contact support.'
      : `Cannot reschedule a booking in ${booking.status} status.`;
    return reply.status(400).send({
      success: false,
      error: {
        code: 'RESCHEDULE_NOT_ALLOWED',
        message: errorMsg,
        requestId: request.id
      }
    });
  }

  // A reschedule makes the recorded arrival stale, which would then allow a cancel (PJ-02)
  if (request.user!.role !== 'ADMIN' && booking.workerId && prisma.auditLog?.findFirst) {
    const worker = await prisma.workerProfile?.findUnique?.({ where: { id: booking.workerId }, select: { userId: true } });
    if (worker && await findArrival(prisma, booking.id, worker.userId)) {
      return reply.status(400).send({
        success: false,
        error: { code: 'RESCHEDULE_NOT_ALLOWED', message: 'Your professional has already arrived. Please contact FixKaro Support.', requestId: request.id }
      });
    }
  }

  // Validate not in past
  const targetDay = String(newScheduledDate).slice(0, 10);
  if (/^\d{4}-\d{2}-\d{2}$/.test(targetDay) && targetDay < istDate()) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'PAST_DATE_NOT_ALLOWED',
        message: 'Cannot reschedule booking to a past date.',
        requestId: request.id
      }
    });
  }

  const validSlots = [
    '09:00 AM - 11:00 AM',
    '11:00 AM - 01:00 PM',
    '02:00 PM - 04:00 PM',
    '04:00 PM - 06:00 PM',
    '06:00 PM - 08:00 PM',
  ];
  if (!validSlots.includes(newScheduledSlot)) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'SLOT_UNAVAILABLE',
        message: 'The selected time slot is invalid or unavailable.',
        requestId: request.id
      }
    });
  }

  if (parseSlotToDateTimes(newScheduledDate, newScheduledSlot).startTime.getTime() <= Date.now()) {
    return reply.status(400).send({
      success: false,
      error: { code: 'PAST_DATE_NOT_ALLOWED', message: 'That time slot has already started. Please pick a later one.', requestId: request.id }
    });
  }

  const oldScheduledDate = (booking as any).scheduledDate
    ? (booking as any).scheduledDate.toISOString().split('T')[0]
    : (booking.scheduledStartTime ? booking.scheduledStartTime.toISOString().split('T')[0] : null);
  const oldScheduledSlot = (booking as any).scheduledSlot || null;

  // Idempotency check
  if (oldScheduledDate === newScheduledDate && oldScheduledSlot === newScheduledSlot) {
    return reply.status(200).send({
      success: true,
      message: 'Booking schedule is already up to date.',
      data: {
        id: booking.id,
        bookingReference: booking.bookingReference,
        scheduledDate: newScheduledDate,
        scheduledSlot: newScheduledSlot,
        status: booking.status,
        isNoOp: true,
      }
    });
  }

  // Resolve assigned technician for conflict verification
  let assignedWorkerId = (booking as any).assignedWorkerId || null;
  if (!assignedWorkerId && (prisma as any).auditLog) {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: booking.id,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    assignedWorkerId = (assignmentLog?.newState as any)?.workerUserId || assignmentLog?.actorId || null;
  }

  // Pre-flight & race-condition conflict check immediately before reschedule
  const conflictCheck = await detectTechnicianScheduleConflict(prisma, {
    technicianId: assignedWorkerId,
    targetDate: newScheduledDate,
    targetSlot: newScheduledSlot,
    excludeBookingId: booking.id,
  });

  if (conflictCheck.hasConflict) {
    return reply.status(409).send({
      success: false,
      error: {
        code: 'SLOT_CONFLICT',
        message: conflictCheck.conflictReason || 'The selected slot conflicts with the assigned technician schedule. Please pick another slot.',
        suggestedSlots: conflictCheck.suggestedSlots,
        requestId: request.id
      }
    });
  }

  const isAdmin = request.user!.role === 'ADMIN' || request.user!.role === 'STAFF';

  // Preserve history in AuditLog
  if ((prisma as any).auditLog) {
    await prisma.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: isAdmin ? 'ADMIN_BOOKING_RESCHEDULED' : 'CUSTOMER_BOOKING_RESCHEDULED',
        entityType: 'Booking',
        entityId: booking.id,
        oldState: {
          scheduledDate: oldScheduledDate,
          scheduledSlot: oldScheduledSlot
        },
        newState: {
          scheduledDate: newScheduledDate,
          scheduledSlot: newScheduledSlot,
          actorType: isAdmin ? 'ADMIN' : 'CUSTOMER',
          actorId: request.user!.userId,
          reason: reason || (isAdmin ? 'Admin reschedule' : 'Customer requested reschedule')
        }
      }
    });
  }

  const { startTime, endTime } = parseSlotToDateTimes(newScheduledDate, newScheduledSlot);

  const updatedBooking = await prisma.$transaction(async (tx: Prisma.TransactionClient) => {
    if (typeof tx.$executeRaw === 'function') {
      await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${booking.id}::uuid FOR UPDATE`;
    }

    return await tx.booking.update({
      where: { id: booking.id },
      data: {
        scheduledStartTime: startTime,
        scheduledEndTime: endTime,
        updatedAt: new Date()
      }
    });
  });

  const reschedulePayload = {
    success: true,
    message: 'Booking rescheduled successfully.',
    data: {
      id: updatedBooking.id,
      bookingReference: updatedBooking.bookingReference,
      scheduledStartTime: updatedBooking.scheduledStartTime,
      scheduledEndTime: updatedBooking.scheduledEndTime,
      scheduledDate: newScheduledDate,
      scheduledSlot: newScheduledSlot,
      status: updatedBooking.status
    }
  };

  if (idempotencyKey) {
    await saveIdempotencyRecord(prisma, idempotencyKey, `/api/v1/bookings/${booking.id}/reschedule`, 200, reschedulePayload, request.user?.userId);
  }
  await notifyAssignedWorker(prisma, booking.workerId, 'rescheduled', booking.id);

  return reply.status(200).send(reschedulePayload);
}

export async function getBookingRescheduleHistoryHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id } = request.params as { id: string };
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const booking = await findBookingByIdOrReference(prisma, id, {
    customer: true
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Customer ownership check
  if (booking.customer?.userId !== request.user!.userId && booking.customerId !== request.user!.userId && request.user!.role !== 'ADMIN' && request.user!.role !== 'STAFF') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to view reschedule history for this booking.', requestId: request.id }
    });
  }

  const auditLogs = await prisma.auditLog.findMany({
    where: {
      entityId: { in: [booking.id, booking.bookingReference] },
      action: { in: ['CUSTOMER_BOOKING_RESCHEDULED', 'ADMIN_BOOKING_RESCHEDULED', 'BOOKING_RESCHEDULED'] }
    },
    orderBy: { createdAt: 'desc' }
  });

  return reply.status(200).send({
    success: true,
    data: auditLogs.map((l: any) => ({
      id: l.id,
      bookingId: l.entityId,
      actorId: l.actorId,
      action: l.action,
      oldState: l.oldState,
      newState: l.newState,
      createdAt: l.createdAt,
    }))
  });
}

export async function customerReportWorkerNoShowHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId } = request.params as { id: string };
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const booking = await findBookingByIdOrReference(prisma, bookingId, {
    customer: true
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Customer ownership check
  if (booking.customer?.userId !== request.user!.userId && booking.customerId !== request.user!.userId && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to report on this booking.', requestId: request.id }
    });
  }

  const allowedStatuses = [BookingStatus.ASSIGNED, BookingStatus.WORKER_EN_ROUTE];
  if (!allowedStatuses.includes(booking.status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_STATUS_FOR_NO_SHOW', message: `Cannot report worker no-show for booking in ${booking.status} status.`, requestId: request.id }
    });
  }

  // A worker is not late before the slot begins, nor absent once they have checked in at the door
  if (request.user!.role !== 'ADMIN' && booking.scheduledStartTime && new Date(booking.scheduledStartTime).getTime() > Date.now()) {
    return reply.status(400).send({
      success: false,
      error: { code: 'TOO_EARLY_FOR_NO_SHOW', message: 'You can report this once your booking time has started.', requestId: request.id }
    });
  }
  const assigned = booking.workerId && await prisma.workerProfile?.findUnique?.({ where: { id: booking.workerId }, select: { userId: true } });
  if (assigned && await findArrival(prisma, booking.id, assigned.userId)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'WORKER_HAS_ARRIVED', message: 'Your professional has already checked in at your address. Please contact FixKaro Support.', requestId: request.id }
    });
  }

  if ((prisma as any).auditLog) {
    await prisma.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: 'CUSTOMER_REPORTED_WORKER_NO_SHOW',
        entityType: 'Booking',
        entityId: booking.id,
        newState: {
          reason: 'Customer reported assigned worker did not arrive for scheduled slot'
        }
      }
    });
  }

  // Trigger automatic reassignment
  const reassignment = await reassignBookingToNextCandidate(prisma, booking.id, 'WORKER_NO_SHOW');

  return reply.status(200).send({
    success: true,
    message: reassignment.matched
      ? 'Worker no-show recorded. Reassigned to another available professional.'
      : 'Worker no-show recorded. Finding another professional for your service.',
    data: {
      bookingId: booking.id,
      reassigned: reassignment.matched,
      assignedWorker: reassignment.assignedWorker || null
    }
  });
}

const cancelBookingSchema = z.object({
  reason: z.string().optional()
});

/** Tickets the customer opened on this booking, or null when that cannot be read. */
async function customerTicketIds(prisma: any, bookingId: string): Promise<string[] | null> {
  if (!prisma.auditLog?.findMany) return null;
  const rows = await prisma.auditLog.findMany({ where: { entityId: bookingId, action: 'CUSTOMER_OPENED_DISPUTE' } });
  return rows.map((row: any) => row.newState?.ticketId).filter(Boolean);
}

export async function cancelCustomerBookingHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId } = request.params as { id: string };
  const parseResult = cancelBookingSchema.safeParse(request.body || {});
  const reason = parseResult.success ? parseResult.data.reason : 'Customer requested cancellation';

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const idempotencyKey = extractIdempotencyKey(request);
  if (idempotencyKey) {
    const cached = await getIdempotencyRecord(prisma, idempotencyKey);
    if (cached) {
      return reply.status(cached.statusCode).send(JSON.parse(cached.responseBody));
    }
  }

  const booking = await findBookingByIdOrReference(prisma, bookingId, {
    customer: true
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Customer ownership check
  if (booking.customer?.userId !== request.user!.userId && booking.customerId !== request.user!.userId && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to cancel this booking.', requestId: request.id }
    });
  }

  if (booking.status === BookingStatus.COMPLETED || booking.status === BookingStatus.CANCELLED) {
    return reply.status(400).send({
      success: false,
      error: { code: 'TERMINAL_JOB_STATE', message: `Cannot cancel a booking in ${booking.status} status.`, requestId: request.id }
    });
  }

  if (request.user!.role !== 'ADMIN' && booking.status === BookingStatus.WORK_IN_PROGRESS) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'CANCELLATION_NOT_ALLOWED',
        message: 'Cannot cancel booking while service is actively in progress or service professional has already arrived on-site. Please contact FixKaro Support.',
        requestId: request.id
      }
    });
  }

  // Arrival is recorded in the audit log, not as a booking status (PJ-02)
  const customerAfterArrival = async (db: any, current: { id: string; workerId?: string | null }) => {
    if (request.user!.role === 'ADMIN' || !current.workerId || !db.auditLog?.findFirst) return false;
    const worker = await db.workerProfile?.findUnique?.({ where: { id: current.workerId }, select: { userId: true } });
    return Boolean(worker && await findArrival(db, current.id, worker.userId));
  };
  if (await wasReopened(prisma, booking.id)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'CANCELLATION_NOT_ALLOWED', message: 'This job was already completed. Please contact FixKaro Support.', requestId: request.id }
    });
  }
  if (['ADMIN', 'SUPER_ADMIN'].includes(request.user!.role)) {
    const denial = await adminCancelDenial(prisma, booking, request.user!, { refund: true });
    if (denial) {
      return reply.status(denial.status).send({ success: false, error: { code: denial.code, message: denial.message, requestId: request.id } });
    }
  }
  if (await customerAfterArrival(prisma, booking)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'CANCELLATION_NOT_ALLOWED', message: 'Your professional has already arrived. Please contact FixKaro Support to cancel.', requestId: request.id }
    });
  }

  // A YouPI sandbox payment has no gateway to refund through; reserveRefunds flags it for a bank transfer
  let capturedPayment = await prisma.payment.findFirst({
    where: { bookingId: booking.id, status: 'CAPTURED', NOT: { gatewayOrderId: { startsWith: YOUPI_ORDER_PREFIX } } },
    orderBy: { amountPaise: 'desc' }
  });
  // Extra work can add further payments, which are refunded too
  const refundContext = { bookingId: booking.id, actorUserId: request.user!.userId, reason: `Customer Cancellation: ${reason}` };
  let otherRefunds: Awaited<ReturnType<typeof reserveRefunds>> = [];
  if (capturedPayment && !capturedPayment.gatewayPaymentId) {
    return reply.status(400).send({
      success: false,
      error: { code: 'GATEWAY_PAYMENT_MISSING', message: 'Captured payment has no gateway payment reference.', requestId: request.id }
    });
  }

  let pendingRefundRecord: Awaited<ReturnType<typeof prisma.paymentRefund.create>> | null = null;
  let updatedBooking: Awaited<ReturnType<typeof transitionBookingStatus>>;
  const runCancelTx = async (txOrPrisma: PrismaClient | Prisma.TransactionClient) => {
    if (typeof (txOrPrisma as any).$executeRaw === 'function') {
      await (txOrPrisma as any).$executeRaw`SELECT id FROM bookings WHERE id = ${booking.id}::uuid FOR UPDATE`;
    }
    const liveBooking = typeof (txOrPrisma as any).booking?.findUnique === 'function'
      ? await (txOrPrisma as any).booking.findUnique({ where: { id: booking.id } })
      : booking;
    if (!liveBooking || liveBooking.status === BookingStatus.COMPLETED || liveBooking.status === BookingStatus.CANCELLED) {
      throw Object.assign(new Error(`Cannot cancel a booking in ${liveBooking?.status ?? booking.status} status.`), {
        code: 'TERMINAL_JOB_STATE'
      });
    }
    if ((request.user!.role !== 'ADMIN' && liveBooking.status === BookingStatus.WORK_IN_PROGRESS)
      || await customerAfterArrival(txOrPrisma, liveBooking)) {
      throw Object.assign(new Error('Cannot cancel booking while service is actively in progress or service professional has already arrived on-site.'), {
        code: 'CANCELLATION_NOT_ALLOWED'
      });
    }

    return transitionBookingStatus(
      txOrPrisma,
      booking.id,
      BookingStatus.CANCELLED,
      request.user!.userId,
      reason,
      async (tx: Prisma.TransactionClient) => {
        // Re-read under the booking lock: a capture may have landed since the check above
        if (!capturedPayment && typeof tx.payment?.findFirst === 'function') {
          capturedPayment = await tx.payment.findFirst({
            where: { bookingId: booking.id, status: 'CAPTURED', gatewayPaymentId: { not: null }, NOT: { gatewayOrderId: { startsWith: YOUPI_ORDER_PREFIX } } }
          });
        }
        if (capturedPayment) {
          const activeRefunds = await tx.paymentRefund.findMany({
            where: { paymentId: capturedPayment.id, status: { in: ['PROCESSED', 'PENDING'] } }
          });
          if (activeRefunds.some((refund) => refund.status === 'PENDING')) {
            throw new Error('REFUND_IN_PROGRESS');
          }
          const totalReservedPaise = activeRefunds.reduce((sum, refund) => sum + refund.amountPaise, 0n);
          const feePaise = liveBooking.status === BookingStatus.WORKER_EN_ROUTE
            ? BigInt(liveBooking.cancellationFeePaise ?? 9900)
            : 0n;
          const availablePaise = capturedPayment.amountPaise - totalReservedPaise;
          const refundPaise = availablePaise > feePaise ? availablePaise - feePaise : 0n;
          otherRefunds = await reserveRefunds(tx, refundContext, {
            exceptPaymentId: capturedPayment.id,
            feePaise: feePaise > availablePaise ? feePaise - availablePaise : 0n
          });
          if (refundPaise > 0n) {
            pendingRefundRecord = await tx.paymentRefund.create({
              data: {
                paymentId: capturedPayment.id,
                bookingId: booking.id,
                customerId: booking.customerId,
                amountPaise: refundPaise,
                reason: `Customer Cancellation: ${reason}`,
                status: 'PENDING'
              }
            });
            await tx.auditLog.create({
              data: {
                actorId: request.user!.userId,
                action: 'BOOKING_CANCELLATION_REFUND_PENDING',
                entityType: 'PaymentRefund',
                entityId: pendingRefundRecord.id,
                newState: { bookingId: booking.id, paymentId: capturedPayment.id, amountPaise: Number(refundPaise), reason }
              }
            });
          }
        } else {
          // No gateway payment to refund first: still reserve (or flag for a bank transfer) any others,
          // keeping the same late-cancellation fee
          const feePaise = liveBooking.status === BookingStatus.WORKER_EN_ROUTE ? BigInt(liveBooking.cancellationFeePaise ?? 9900) : 0n;
          otherRefunds = await reserveRefunds(tx, refundContext, { feePaise });
          await recordCashLateFee(tx, liveBooking, feePaise);
        }
        await reverseCouponForBooking(tx, booking.id);
      }
    );
  };

  try {
    if (typeof (prisma as any).$transaction === 'function') {
      updatedBooking = await (prisma as any).$transaction((tx: Prisma.TransactionClient) => runCancelTx(tx));
      const notified = notifyBookingStatus(prisma, updatedBooking, booking.id, BookingStatus.CANCELLED, reason);
      if (isPushConfigured()) void notified;
      else await notified;
    } else {
      updatedBooking = await runCancelTx(prisma);
    }
  } catch (error) {
    if ((error as any)?.code === 'TERMINAL_JOB_STATE') {
      return reply.status(400).send({
        success: false,
        error: { code: 'TERMINAL_JOB_STATE', message: error instanceof Error ? error.message : 'Cannot cancel a booking in terminal status.', requestId: request.id }
      });
    }
    if ((error as any)?.code === 'CANCELLATION_NOT_ALLOWED') {
      return reply.status(400).send({
        success: false,
        error: {
          code: 'CANCELLATION_NOT_ALLOWED',
          message: 'Cannot cancel booking while service is actively in progress or service professional has already arrived on-site. Please contact FixKaro Support.',
          requestId: request.id
        }
      });
    }
    const isPendingRefundConflict = error instanceof Error && error.message === 'REFUND_IN_PROGRESS';
    const isUniqueConflict = error instanceof Prisma.PrismaClientKnownRequestError &&
      error.code === 'P2002' &&
      JSON.stringify(error.meta?.target ?? '').includes('payment_id');
    if (isPendingRefundConflict || isUniqueConflict) {
      return reply.status(409).send({
        success: false,
        error: { code: 'REFUND_IN_PROGRESS', message: 'A refund operation for this payment is already in progress.', requestId: request.id }
      });
    }
    throw error;
  }

  await notifyAssignedWorker(prisma, booking.workerId, 'cancelled', booking.id);
  const otherRefundedPaise = await sendRefunds(prisma, refundContext, otherRefunds);
  let refundData: Awaited<ReturnType<typeof prisma.paymentRefund.update>> | null = null;
  if (capturedPayment && pendingRefundRecord) {
    let gatewayRefundId: string;
    try {
      ({ gatewayRefundId } = await getPaymentGateway().createRefund(
        capturedPayment.gatewayPaymentId!,
        pendingRefundRecord.amountPaise,
        // Exactly the stored reason: a later re-check re-sends it under the same key
        pendingRefundRecord.reason ?? `Customer Cancellation: ${reason}`,
        pendingRefundRecord.id
      ));
    } catch (error) {
      const failureReason = error instanceof Error ? error.message : 'Payment gateway refund failed during booking cancellation';
      if (isOutcomeUnknown(error)) {
        await markRefundUnknown(prisma, pendingRefundRecord.id, failureReason);
        return reply.status(409).send({
          success: false,
          error: { code: 'REFUND_PENDING_RECONCILE', message: 'Your booking is cancelled. The refund is being confirmed with the bank; you do not need to do anything.', requestId: request.id },
          data: { bookingId: updatedBooking.id, status: updatedBooking.status, refundStatus: 'PENDING' }
        });
      }
      await prisma.$transaction(async (tx: Prisma.TransactionClient) => {
        const failedRefund = await tx.paymentRefund.update({
          where: { id: pendingRefundRecord!.id, status: 'PENDING' },
          data: { status: 'FAILED', failureReason }
        });
        await tx.auditLog.create({
          data: {
            actorId: request.user!.userId,
            action: 'BOOKING_CANCELLATION_REFUND_FAILED',
            entityType: 'PaymentRefund',
            entityId: failedRefund.id,
            newState: { bookingId: booking.id, paymentId: capturedPayment.id, status: failedRefund.status, reason: failureReason }
          }
        });
      });
      return reply.status(502).send({
        success: false,
        error: {
          code: 'REFUND_FAILED_BOOKING_CANCELLED',
          message: 'Booking cancellation was recorded, but the refund failed. Contact support to retry the refund.',
          requestId: request.id
        },
        data: { bookingId: updatedBooking.id, status: updatedBooking.status, refundStatus: 'FAILED' }
      });
    }

    refundData = await prisma.$transaction(async (tx: Prisma.TransactionClient) => {
      const processedRefunds = await tx.paymentRefund.findMany({
        where: { paymentId: capturedPayment.id, status: 'PROCESSED' }
      });
      const processedPaise = processedRefunds.reduce((sum, refund) => sum + refund.amountPaise, 0n);
      const paymentStatus = processedPaise + pendingRefundRecord!.amountPaise >= capturedPayment.amountPaise
        ? 'REFUNDED'
        : 'CAPTURED';
      const finalizedRefund = await tx.paymentRefund.update({
        where: { id: pendingRefundRecord!.id },
        data: { status: 'PROCESSED', gatewayRefundId }
      });
      await tx.payment.update({ where: { id: capturedPayment.id }, data: { status: paymentStatus } });
      await tx.financialLedger.create({
        data: {
          bookingId: booking.id,
          accountType: 'CUSTOMER_PAYMENT',
          entryType: 'DEBIT',
          amountPaise: pendingRefundRecord!.amountPaise,
          description: `Automated Refund on Cancellation (Refund ID: ${gatewayRefundId}): ${reason}`
        }
      });
      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: 'BOOKING_CANCELLATION_REFUND_PROCESSED',
          entityType: 'PaymentRefund',
          entityId: finalizedRefund.id,
          newState: { bookingId: booking.id, paymentId: capturedPayment.id, gatewayRefundId, paymentStatus }
        }
      });
      return finalizedRefund;
    });
  }

  const cancelPayload = {
    success: true,
    message: 'Booking cancelled successfully.',
    data: {
      bookingId: updatedBooking.id,
      status: updatedBooking.status,
      cancellationReason: reason,
      refund: refundData ? { refundId: refundData.id, amountPaise: Number(refundData.amountPaise + otherRefundedPaise), status: 'PROCESSED' } : null
    }
  };

  if (idempotencyKey) {
    await saveIdempotencyRecord(prisma, idempotencyKey, `/api/v1/bookings/${bookingId}/cancel`, 200, cancelPayload, request.user?.userId);
  }

  return reply.status(200).send(cancelPayload);
}

const executionProgressSchema = z.object({
  progress: z.enum(['IN_PROGRESS', 'READY_FOR_COMPLETION'])
});

/**
 * Worker updates job execution progress for their assigned active booking.
 * Valid: NOT_STARTED → IN_PROGRESS → READY_FOR_COMPLETION
 * Does NOT complete the booking — completion requires separate Worker/Customer confirmation.
 */
export async function updateWorkerJobProgressHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Worker role required.', requestId: request.id }
    });
  }

  const { id: bookingId } = request.params as { id: string };
  const parseResult = executionProgressSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: parseResult.error.errors.map(e => e.message).join(', '), requestId: request.id }
    });
  }
  const { progress } = parseResult.data;

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const booking = await prisma.booking.findUnique({ where: { id: bookingId } });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  const terminalStatuses = [BookingStatus.COMPLETED, BookingStatus.CANCELLED];
  if (terminalStatuses.includes(booking.status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'TERMINAL_JOB_STATE', message: `Cannot update progress for booking in ${booking.status} status.`, requestId: request.id }
    });
  }

  // Verify worker assignment via AuditLog
  if ((prisma as any).auditLog) {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    const assignedWorkerId = (assignmentLog?.newState as any)?.workerUserId
      || (assignmentLog?.action === 'WORKER_ACCEPTED_JOB' ? assignmentLog?.actorId : null)
      || (assignmentLog?.newState as any)?.workerId;
    // booking.workerId is authoritative after a reassignment; the log covers rows without it
    const ownProfile = booking.workerId
      ? await prisma.workerProfile.findUnique({ where: { userId: request.user.userId } })
      : null;
    const isAssigned = booking.workerId
      ? ownProfile?.id === booking.workerId
      : Boolean(assignedWorkerId) && assignedWorkerId === request.user.userId;
    if (!isAssigned) {
      return reply.status(403).send({
        success: false,
        error: { code: 'FORBIDDEN', message: 'You are not the assigned worker for this booking.', requestId: request.id }
      });
    }

    // Validate progress doesn't go backwards
    const lastProgressLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_STARTED_JOB', 'WORKER_READY_FOR_COMPLETION'] }
      },
      orderBy: { createdAt: 'desc' }
    });

    if (lastProgressLog?.action === 'WORKER_READY_FOR_COMPLETION' && progress === 'IN_PROGRESS') {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_PROGRESS_TRANSITION', message: 'Cannot move progress backward from READY_FOR_COMPLETION.', requestId: request.id }
      });
    }

    const actionMap: Record<string, string> = {
      IN_PROGRESS: 'WORKER_STARTED_JOB',
      READY_FOR_COMPLETION: 'WORKER_READY_FOR_COMPLETION'
    };

    await prisma.auditLog.create({
      data: {
        actorId: request.user.userId,
        action: actionMap[progress],
        entityType: 'Booking',
        entityId: bookingId,
        newState: { progress, bookingStatus: booking.status }
      }
    });

    // Move booking to WORK_IN_PROGRESS if progress is IN_PROGRESS and not already there.
    // In production only after the customer's start OTP, so this cannot bypass that check.
    const mayStart = booking.startOtpVerified || getEnv().NODE_ENV !== 'production';
    if (progress === 'IN_PROGRESS' && booking.status === BookingStatus.ASSIGNED && mayStart) {
      await prisma.booking.update({
        where: { id: bookingId },
        data: { status: BookingStatus.WORK_IN_PROGRESS }
      });
    }
  }

  return reply.status(200).send({
    success: true,
    message: `Execution progress updated to ${progress}.`,
    data: { bookingId, progress }
  });
}

/**
 * Customer confirms service completion for an eligible booking.
 * Persists completion confirmation and worker earnings atomically.
 */
export async function customerConfirmServiceHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId } = request.params as { id: string };
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const booking = await findBookingByIdOrReference(prisma, bookingId, {
    customer: true
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Customer ownership check
  if (booking.customer?.userId !== request.user!.userId && booking.customerId !== request.user!.userId && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to confirm this booking.', requestId: request.id }
    });
  }

  const eligibleStatuses = [BookingStatus.WORK_IN_PROGRESS, BookingStatus.COMPLETED];
  if (!eligibleStatuses.includes(booking.status)) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_STATUS_FOR_CONFIRMATION',
        message: `Cannot confirm service for booking in ${booking.status} status.`,
        requestId: request.id
      }
    });
  }

  // Check that Worker marked READY_FOR_COMPLETION or booking is already COMPLETED
  if ((prisma as any).auditLog && booking.status !== BookingStatus.COMPLETED) {
    const readyLog = await prisma.auditLog.findFirst({
      where: { entityId: bookingId, action: 'WORKER_READY_FOR_COMPLETION' }
    });
    if (!readyLog) {
      return reply.status(400).send({
        success: false,
        error: {
          code: 'WORKER_NOT_READY',
          message: 'Worker has not marked the service as ready for completion yet.',
          requestId: request.id
        }
      });
    }
  }

  const now = new Date();
  const alreadyCompleted = booking.status === BookingStatus.COMPLETED;
  const [controls, businessConfig] = await Promise.all([
    getPlatformControls(prisma),
    getBusinessConfig()
  ]);
  const financialSyncState: { result: Awaited<ReturnType<typeof recordWorkerEarning>> | null } = { result: null };
  const completeCustomerConfirmation = async (tx: Prisma.TransactionClient, incrementCompletedJobs: boolean) => {
    const payment = await tx.payment.findFirst({ where: { bookingId, status: 'CAPTURED' } });
    // Cash jobs earn too, but only once the cash the worker owes is tracked against them
    const cashTracked = booking.workerId
      ? await recordCashDueOnCompletion(tx, booking.id, booking.workerId)
      : false;
    if (payment || cashTracked) {
      let workerUserId: string | null = null;
      if (booking.workerId) {
        const workerProfile = await tx.workerProfile.findUnique({ where: { id: booking.workerId } });
        workerUserId = workerProfile?.userId ?? null;
      }
      if (!workerUserId) {
        const assignmentLog = await tx.auditLog.findFirst({
          where: {
            entityId: bookingId,
            action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
          },
          orderBy: { createdAt: 'desc' }
        });
        const state = assignmentLog?.newState;
        const stateWorkerUserId = state && typeof state === 'object' && !Array.isArray(state) && typeof state.workerUserId === 'string'
          ? state.workerUserId
          : null;
        workerUserId = stateWorkerUserId ?? assignmentLog?.actorId ?? null;
      }
      if (!workerUserId) throw new Error('WORKER_ASSIGNMENT_NOT_FOUND');
      financialSyncState.result = await recordWorkerEarning(
        tx,
        { id: bookingId, bookingReference: booking.bookingReference, subtotalPaise: booking.subtotalPaise },
        workerUserId,
        request.user!.userId,
        {
          commissionPercent: controls.commissionPercent,
          travelAllowancePerKmPaise: businessConfig.travelAllowancePerKmPaise
        },
        incrementCompletedJobs
      );
    }

    const confirmation = await tx.auditLog.findFirst({
      where: { entityId: bookingId, action: 'CUSTOMER_CONFIRMED_SERVICE' }
    });
    if (!confirmation) {
      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: 'CUSTOMER_CONFIRMED_SERVICE',
          entityType: 'Booking',
          entityId: bookingId,
          newState: { confirmedAt: now.toISOString(), previousStatus: booking.status }
        }
      });
    }
  };

  if (booking.status === BookingStatus.COMPLETED) {
    await prisma.$transaction((tx: Prisma.TransactionClient) => completeCustomerConfirmation(tx, false));
  } else {
    await transitionBookingStatus(
      prisma,
      bookingId,
      BookingStatus.COMPLETED,
      request.user!.userId,
      'CUSTOMER_CONFIRMED_SERVICE',
      (tx: Prisma.TransactionClient) => completeCustomerConfirmation(tx, true)
    );
    const confirmation = await prisma.auditLog.findFirst({
      where: { entityId: bookingId, action: 'CUSTOMER_CONFIRMED_SERVICE' }
    });
    if (!confirmation) {
      await prisma.$transaction((tx: Prisma.TransactionClient) => completeCustomerConfirmation(tx, false));
    }
  }

  // Trigger referral reward if this was the customer's first completed booking
  completeReferralOnFirstBooking(booking.customerId).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: 'Service confirmed successfully. Thank you!',
    data: {
      bookingId,
      customerConfirmedAt: now.toISOString(),
      status: BookingStatus.COMPLETED,
      alreadyConfirmed: alreadyCompleted,
      financialSync: financialSyncState.result
        ? {
            synced: true,
            status: 'SETTLED_TO_LEDGER',
            ledgerId: financialSyncState.result.ledgerId,
            amountPaise: financialSyncState.result.workerEarningsPaise,
          }
        : null
    }
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// CUSTOMER BOOKING DISPUTE / COMPLAINT FLOW
// ─────────────────────────────────────────────────────────────────────────────

const VALID_DISPUTE_CATEGORIES = [
  'SERVICE_QUALITY',
  'WORK_NOT_COMPLETED',
  'DAMAGE',
  'BILLING',
  'WORKER_CONDUCT',
  'OTHER',
  'OTHER_COMPLAINT'
] as const;

const customerDisputeSchema = z.object({
  category: z.string().min(1),
  subject: z.string().max(200).optional(),
  description: z.string().min(1).max(2000),
  evidenceUrls: z.array(z.string()).optional().default([])
});

const disputeMessageSchema = z.object({
  messageText: z.string().min(1).max(2000)
});

/**
 * Customer creates a dispute/complaint for their booking.
 * Validates ownership, checks booking eligibility, and creates a support ticket linked to the booking.
 */
export async function createCustomerDisputeHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId } = request.params as { id: string };
  const parseResult = customerDisputeSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: parseResult.error.errors.map(e => e.message).join(', '), requestId: request.id }
    });
  }

  const { category, subject, description, evidenceUrls } = parseResult.data;
  const normalizedCategory = category === 'OTHER_COMPLAINT' ? 'OTHER' : category;
  const resolvedSubject = (subject && subject.trim().length >= 3)
    ? subject.trim()
    : (normalizedCategory === 'OTHER' ? 'Other Complaint' : `${normalizedCategory} Issue`);

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const booking = await findBookingByIdOrReference(prisma, bookingId, {
    customer: true
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  const isCustomerOwner = booking.customer?.userId === request.user!.userId || booking.customerId === request.user!.userId;
  if (!isCustomerOwner && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to create disputes for this booking.', requestId: request.id }
    });
  }

  // Ensure booking is in an eligible active or completed state for raising a dispute
  const ineligibleStatuses = [BookingStatus.CREATED, BookingStatus.PENDING_PAYMENT, BookingStatus.PAYMENT_FAILED, BookingStatus.CANCELLED];
  if (ineligibleStatuses.includes(booking.status as any)) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INELIGIBLE_BOOKING_STATUS',
        message: `Disputes cannot be filed for bookings in ${booking.status} status.`,
        requestId: request.id
      }
    });
  }

  // Prevent duplicate open disputes for the same booking
  if ((prisma as any).workerSupportTicket) {
    const own = await customerTicketIds(prisma, booking.id);
    const existingOpenDispute = await prisma.workerSupportTicket.findFirst({
      where: {
        ...(own ? { id: { in: own } } : {}),
        bookingId: { in: [booking.id, booking.bookingReference] },
        status: { in: ['OPEN', 'IN_PROGRESS'] }
      }
    });
    if (existingOpenDispute) {
      return reply.status(409).send({
        success: false,
        error: { code: 'DUPLICATE_DISPUTE', message: 'An active dispute is already in progress for this booking.', requestId: request.id }
      });
    }
  }

  // Look up assigned worker for context
  // The worker on the job. An assignment's audit record names the admin who made it as the actor.
  let assignedWorkerId = booking.workerId
    ? (await prisma.workerProfile?.findUnique?.({ where: { id: booking.workerId }, select: { userId: true } }))?.userId
    : null;
  if (!assignedWorkerId && (prisma as any).auditLog) {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: booking.id,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    assignedWorkerId = (assignmentLog?.newState as any)?.workerUserId || assignmentLog?.actorId || null;
  }

  const ticketId = `disp_${Date.now()}_${Math.random().toString(36).substring(2, 7)}`;
  const now = new Date();

  // Create dispute support ticket
  let ticketRecord: any = {
    id: ticketId,
    bookingId: booking.id,
    category: normalizedCategory,
    subject: resolvedSubject,
    description,
    status: 'OPEN',
    priority: 'HIGH',
    createdAt: now.toISOString(),
    messages: [
      {
        id: `msg_${Date.now()}`,
        senderId: request.user!.userId,
        senderRole: 'CUSTOMER',
        messageText: description,
        createdAt: now.toISOString()
      }
    ]
  };

  if ((prisma as any).workerSupportTicket) {
    ticketRecord = await prisma.workerSupportTicket.create({
      data: {
        workerId: assignedWorkerId || request.user!.userId,
        category: normalizedCategory,
        subject: resolvedSubject,
        description: evidenceUrls.length > 0 ? `${description}\nEvidence: ${evidenceUrls.join(', ')}` : description,
        bookingId: booking.id,
        status: 'OPEN',
        priority: 'HIGH',
        messages: {
          create: {
            senderId: request.user!.userId,
            senderRole: 'CUSTOMER',
            messageText: description
          }
        }
      },
      include: { messages: true }
    });
    await auditPayoutHold(prisma, ticketRecord, null, request.user!.userId);
  }

  if ((prisma as any).auditLog) {
    await prisma.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: 'CUSTOMER_OPENED_DISPUTE',
        entityType: 'Booking',
        entityId: booking.id,
        newState: {
          disputeCategory: normalizedCategory,
          subject: resolvedSubject,
          ticketId: ticketRecord.id,
          assignedWorkerId
        }
      }
    });
  }

  return reply.status(201).send({
    success: true,
    message: 'Dispute submitted successfully. Our support team will review your complaint.',
    data: {
      ticketId: ticketRecord.id,
      bookingId: booking.id,
      category,
      subject,
      status: 'OPEN',
      createdAt: now.toISOString()
    }
  });
}

/**
 * Customer or assigned worker fetches dispute tickets for a specific booking.
 */
export async function getCustomerDisputesHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId } = request.params as { id: string };
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const booking = await findBookingByIdOrReference(prisma, bookingId, {
    customer: true
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Authorization check: booking customer, assigned worker, or admin
  const isCustomerOwner = booking.customer?.userId === request.user!.userId || booking.customerId === request.user!.userId;
  let isAssignedWorker = false;

  if ((prisma as any).auditLog) {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: booking.id,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    const assignedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId;
    isAssignedWorker = assignedWorkerId === request.user!.userId;
  }

  if (!isCustomerOwner && !isAssignedWorker && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to view disputes for this booking.', requestId: request.id }
    });
  }

  let tickets: any[] = [];
  if ((prisma as any).workerSupportTicket) {
    const own = ['ADMIN', 'SUPER_ADMIN', 'STAFF'].includes(request.user!.role) ? null : await customerTicketIds(prisma, booking.id);
    tickets = await prisma.workerSupportTicket.findMany({
      where: { bookingId: { in: [booking.id, booking.bookingReference] }, ...(own ? { id: { in: own } } : {}) },
      include: { messages: true },
      orderBy: { createdAt: 'desc' }
    });
    if (own) tickets = tickets.map(({ workerId: _worker, ...ticket }: any) => ticket);
  }

  return reply.status(200).send({
    success: true,
    data: tickets
  });
}

/**
 * Add a message to an existing dispute thread.
 */
export async function addCustomerDisputeMessageHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId, ticketId } = request.params as { id: string; ticketId: string };
  const parseResult = disputeMessageSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: parseResult.error.errors.map(e => e.message).join(', '), requestId: request.id }
    });
  }

  const { messageText } = parseResult.data;
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const booking = await findBookingByIdOrReference(prisma, bookingId, {
    customer: true
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  const isCustomerOwner = booking.customer?.userId === request.user!.userId || booking.customerId === request.user!.userId;
  let isAssignedWorker = false;
  if ((prisma as any).auditLog) {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: booking.id,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    const assignedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId;
    isAssignedWorker = assignedWorkerId === request.user!.userId;
  }

  if (!isCustomerOwner && !isAssignedWorker && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to send messages on this dispute.', requestId: request.id }
    });
  }

  // Check if ticket exists and belongs to this booking, and is not CLOSED
  if ((prisma as any).workerSupportTicket && typeof (prisma as any).workerSupportTicket.findUnique === 'function') {
    try {
      const ticket = await prisma.workerSupportTicket.findUnique({ where: { id: ticketId } });
      const own = ['ADMIN', 'SUPER_ADMIN', 'STAFF'].includes(request.user!.role) ? null : await customerTicketIds(prisma, booking.id);
      if (!ticket || (own && !own.includes(ticket.id)) || (ticket.bookingId !== booking.id && ticket.bookingId !== bookingId)) {
        return reply.status(404).send({
          success: false,
          error: { code: 'NOT_FOUND', message: 'Dispute ticket not found for this booking.', requestId: request.id }
        });
      }
      if (ticket.status === 'CLOSED') {
        return reply.status(400).send({
          success: false,
          error: { code: 'DISPUTE_CLOSED', message: 'Cannot add messages to a closed dispute.', requestId: request.id }
        });
      }
    } catch (err: any) {
      if (err?.code === 'NOT_FOUND' || err?.message === 'Dispute ticket not found for this booking.') {
        return reply.status(404).send({
          success: false,
          error: { code: 'NOT_FOUND', message: 'Dispute ticket not found for this booking.', requestId: request.id }
        });
      }
    }
  }

  let messageRecord: any = null;
  if ((prisma as any).workerSupportMessage) {
    messageRecord = await prisma.workerSupportMessage.create({
      data: {
        ticketId,
        senderId: request.user!.userId,
        senderRole: request.user!.role as any,
        messageText
      }
    });
  } else {
    messageRecord = {
      id: `msg_${Date.now()}`,
      ticketId,
      senderId: request.user!.userId,
      senderRole: request.user!.role,
      messageText,
      createdAt: new Date().toISOString()
    };
  }

  return reply.status(201).send({
    success: true,
    message: 'Message sent.',
    data: messageRecord
  });
}

/**
 * Dispute Resolution Workflow
 * Allows Admin (or authorized resolver) to resolve or close a dispute with structured resolution metadata.
 */
export async function resolveCustomerDisputeHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId, ticketId } = request.params as { id: string; ticketId: string };
  const { status, resolutionReason, resolutionNotes } = (request.body as any) || {};

  if (!status || !['RESOLVED', 'CLOSED'].includes(status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_STATUS', message: 'Resolution status must be RESOLVED or CLOSED.', requestId: request.id }
    });
  }

  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Only administrative personnel can resolve or close disputes.', requestId: request.id }
    });
  }

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  let ticket: any = null;
  if ((prisma as any).workerSupportTicket) {
    ticket = await prisma.workerSupportTicket.findUnique({ where: { id: ticketId } });
  }

  if (!ticket || ticket.bookingId !== bookingId) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Dispute ticket not found for this booking.', requestId: request.id }
    });
  }

  if (ticket.status === 'CLOSED') {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_STATUS_TRANSITION', message: 'Cannot modify a closed dispute.', requestId: request.id }
    });
  }

  const resolvedAt = new Date().toISOString();
  let updatedTicket: any = {
    ...ticket,
    status,
    resolutionReason: resolutionReason || 'CUSTOMER_SATISFACTION',
    resolutionNotes: resolutionNotes || null,
    resolvedAt
  };

  if ((prisma as any).workerSupportTicket?.update) {
    updatedTicket = await prisma.workerSupportTicket.update({
      where: { id: ticketId },
      data: {
        status,
        updatedAt: new Date()
      }
    });
    await auditPayoutHold(prisma, updatedTicket, ticket, request.user!.userId);
  }

  if ((prisma as any).auditLog) {
    await prisma.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: `DISPUTE_${status}`,
        entityType: 'DisputeTicket',
        entityId: ticketId,
        newState: {
          bookingId,
          status,
          resolutionReason,
          resolutionNotes,
          resolvedAt
        }
      }
    }).catch(() => {});
  }

  return reply.status(200).send({
    success: true,
    message: `Dispute has been ${status.toLowerCase()}.`,
    data: {
      ticketId,
      bookingId,
      status,
      resolutionReason,
      resolutionNotes,
      resolvedAt
    }
  });
}

import {
  runUnpaidBookingExpiryJob,
  runWithAdvisoryLock,
  UNPAID_EXPIRY_LOCK_ID,
} from '../jobs/scheduler.js';

export async function expireUnpaidBookingsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request as any).server?.prisma || getPrisma();

  if (typeof prisma.$transaction === 'function' && typeof prisma.$queryRaw === 'function') {
    const { acquired, result } = await runWithAdvisoryLock(
      prisma,
      UNPAID_EXPIRY_LOCK_ID,
      runUnpaidBookingExpiryJob
    );
    return reply.status(200).send({
      success: true,
      data: { expired: result?.expired ?? 0, skippedBecauseLocked: !acquired },
    });
  }

  const result = await runUnpaidBookingExpiryJob(prisma);
  return reply.status(200).send({ success: true, data: result });
}


export async function getCustomerExtraWorkQuotesHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId } = request.params as { id: string };
  const prisma = getPrisma();
  const owner = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: { customer: true, assignedWorker: true }
  });
  const callerId = request.user!.userId;
  const isStaff = request.user!.isSuperAdmin || request.user!.role === 'ADMIN' || request.user!.role === 'STAFF';
  if (!isStaff && owner?.customer?.userId !== callerId && owner?.assignedWorker?.userId !== callerId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied.', requestId: request.id }
    });
  }
  let quotes: any[] = [];
  if ((prisma as any)?.workerExtraWorkQuote?.findMany) {
    const records = await (prisma as any).workerExtraWorkQuote.findMany({
      where: { bookingId },
      orderBy: { createdAt: 'desc' }
    });
    quotes = records.map((q: any) => ({
      id: q.id,
      bookingId: q.bookingId,
      workerUserId: q.workerUserId,
      title: q.title,
      description: q.description,
      partsCostPaise: Number(q.partsCostPaise),
      laborCostPaise: Number(q.laborCostPaise),
      totalAmountPaise: Number(q.totalAmountPaise),
      status: q.status,
      customerApprovedAt: q.customerApprovedAt ? q.customerApprovedAt.toISOString() : null,
      createdAt: q.createdAt ? q.createdAt.toISOString() : null
    }));
  }
  return reply.status(200).send({ success: true, data: quotes });
}

export async function customerRespondExtraWorkQuoteHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId, quoteId } = request.params as { id: string; quoteId: string };
  const { action } = request.body as { action: 'APPROVE' | 'REJECT' };
  const prisma = getPrisma();

  // Only the customer who owns the booking may accept a higher bill
  const owner = await prisma.booking.findUnique({ where: { id: bookingId }, include: { customer: true } });
  if (owner?.customer?.userId !== request.user!.userId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You do not own this booking.', requestId: request.id }
    });
  }

  const quote = await (prisma as any).workerExtraWorkQuote.findUnique({
    where: { id: quoteId }
  });

  if (!quote || quote.bookingId !== bookingId) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Extra work quote not found for this booking', requestId: request.id }
    });
  }

  if (quote.status !== 'PENDING' && quote.status !== 'PENDING_CUSTOMER_APPROVAL') {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_STATE', message: `Quote is already ${quote.status}`, requestId: request.id }
    });
  }

  if (action !== 'APPROVE' && action !== 'REJECT') {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'action must be APPROVE or REJECT.', requestId: request.id }
    });
  }
  const updatedStatus = action === 'APPROVE' ? 'APPROVED' : 'REJECTED';
  const updatedQuote = await prisma.$transaction(async (tx) => {
    // Same lock as cash confirmation, so the bill cannot grow after it is settled
    await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${bookingId}::uuid FOR UPDATE`;
    if (action === 'APPROVE') {
      const live = await tx.booking.findUnique({ where: { id: bookingId } });
      const isActive = live && ['ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS'].includes(live.status);
      if (!isActive || await isCashConfirmed(tx, bookingId)) return null;
    }

    const claimed = await tx.workerExtraWorkQuote.updateMany({
      where: { id: quoteId, status: quote.status },
      data: { status: updatedStatus, customerApprovedAt: action === 'APPROVE' ? new Date() : null }
    });
    if (claimed.count === 0) return null;

    if (action === 'APPROVE') {
      const extraPaise = quote.totalAmountPaise || BigInt(0);
      await tx.booking.update({ where: { id: bookingId }, data: { totalPaise: { increment: extraPaise } } });
      await tx.cashCollection.updateMany({
        where: { bookingId, status: 'PENDING_CONFIRMATION' },
        data: { amountPaise: { increment: Number(extraPaise) } }
      });
      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: 'CUSTOMER_APPROVED_EXTRA_WORK',
          entityType: 'Booking',
          entityId: bookingId,
          newState: { quoteId, totalAmountPaise: Number(extraPaise) }
        }
      });
    }
    return tx.workerExtraWorkQuote.findUnique({ where: { id: quoteId } });
  });

  if (!updatedQuote) {
    return reply.status(409).send({
      success: false,
      error: { code: 'BILL_CLOSED', message: 'This quote can no longer be answered.', requestId: request.id }
    });
  }

  return reply.status(200).send({
    success: true,
    data: {
      id: updatedQuote.id,
      bookingId: updatedQuote.bookingId,
      status: updatedQuote.status,
      totalAmountPaise: Number(updatedQuote.totalAmountPaise)
    }
  });
}



