import { notifyBookingStatus } from '../services/booking-state.service.js';
import { claimedJobIds, sendFcmNotificationToWorker } from './worker.controller.js';
import { notifyAssignedWorker } from '../services/worker-notify.service.js';
import { assignOpenJob } from '../services/job-assignment.service.js';
import { adminCancelDenial, forceStatusDenial, REOPENED_ACTION } from '../services/booking-admin-guard.service.js';
import { bookingUsedUpi } from '../services/youpi.service.js';
import { createWithUniqueReference } from '../services/booking-reference.service.js';
import { refundView } from './pilot-ops.controller.js';
import { gstBasisPoints } from '../config/pilot-settings.js';
import { recordCashLateFee } from '../services/late-fee.service.js';
import { watchDatabase } from '../utils/db-outage-guard.js';
import { rethrowIfDatabaseError } from '../utils/prisma-error.util.js';
import { CLEARED_JOB_CODES } from '../services/service-otp.service.js';
import { cancelBookingWithRefund, cancellationRefundStatus } from '../services/booking-cancellation.service.js';
import { isCashConfirmed } from '../services/worker-balance.service.js';
import { TRADE_NAMES } from '../services/worker-dispatch.service.js';
import { FastifyInstance, FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';
import { hasPermission, checkIsSuperAdmin } from '../utils/rbac.helper.js';
import { dispatchTemplateNotification } from './communications.controller.js';
import { PAID_ONLINE_STATUSES } from '../services/worker-balance.service.js';

/**
 * Money decisions on a booking (mark a payment paid, apply a price change) need the permission to approve payments
 * (finance, admin, the founder). Operations staff run bookings but do not decide money. Fails closed: with no
 * permission set on the request, the answer is no.
 */
async function moneyApprovalDenied(req: FastifyRequest, reply: FastifyReply): Promise<boolean> {
  const permissions = (req as any).user?.permissions as Set<string> | undefined;
  if (permissions && hasPermission(permissions, 'payments:approve')) return false;
  // The founder skips the permission lookup in the admin gate, so check the founder here
  if (await checkIsSuperAdmin((req as any).user, (req as any).server?.prisma ?? getPrisma(req))) return false;
  reply.status(403).send({
    success: false,
    error: { code: 'MONEY_APPROVAL_REQUIRED', message: 'Only finance or an administrator can approve payments and price changes.', requestId: (req as any).id }
  });
  return true;
}

// In-memory fallback store for test environments without live DB migration
const memoryBookings: Map<string, any> = new Map();

/** Every value a worker's skill list may hold for these items: service or category ids, slugs or names. */
function skillKeysOf(items: any[]): Set<string> {
  const keys = new Set<string>();
  for (const { serviceId, service } of items) {
    for (const v of [serviceId, service?.categoryId, service?.category?.slug, service?.category?.name, service?.title]) {
      if (v) { keys.add(String(v)); keys.add(String(v).toLowerCase()); }
    }
    for (const name of TRADE_NAMES[String(service?.category?.slug ?? '').toLowerCase()] ?? []) keys.add(name);
  }
  return keys;
}

const memoryTimelines: Map<string, any[]> = new Map();
const memoryNotes: Map<string, any[]> = new Map();
const memoryAdjustments: Map<string, any[]> = new Map();

function getPrisma(req: FastifyRequest): PrismaClient {
  return (req as any).server?.prisma || (req as any).prisma || watchDatabase(new PrismaClient());
}

function getActorName(req: FastifyRequest): string {
  const user = (req as any).user;
  return user?.name || user?.fullName || user?.phone || user?.userId || 'Staff';
}

function calculateSla(booking: any) {
  const scheduled = new Date(booking.scheduledStartTime).getTime();
  const now = Date.now();
  const minutesElapsed = Math.floor((now - scheduled) / 60000);
  const isTerminal = ['COMPLETED', 'CANCELLED'].includes(booking.status);
  const slaBreached = !isTerminal && minutesElapsed > 15 && booking.status !== 'IN_PROGRESS';
  return {
    slaMinutesElapsed: minutesElapsed > 0 ? minutesElapsed : 0,
    slaBreached,
    slaStatus: isTerminal ? 'CLOSED' : slaBreached ? 'BREACHED' : 'ON_TRACK',
  };
}

export function registerBookingsCommandCenterRoutes(fastify: FastifyInstance) {
  // ----------------------------------------------------
  // 1. List Bookings with Multi-Dimensional Filters
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/bookings-center', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const {
      status,
      area,
      serviceId,
      workerId,
      paymentMode,
      source,
      slaState,
      hideTest = 'true',
      sortBy = 'scheduledStartTime',
      sortDir = 'desc',
      dateFrom,
      dateTo,
      couponCode,
      search,
      page = '1',
      limit = '20',
    } = req.query as any;

    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));

    try {
      const where: any = {};
      if (hideTest !== 'false') {
        where.isTestBooking = false;
      }
      if (status) where.status = status;
      if (workerId) where.workerId = workerId;
      if (couponCode) where.couponCode = couponCode;
      if (source) where.source = source;
      if (paymentMode) {
        where.payments = { some: { paymentMethod: paymentMode } };
      }
      if (serviceId) {
        where.bookingItems = { some: { serviceId } };
      }
      if (area) {
        where.address = {
          OR: [
            { pincode: { contains: area, mode: 'insensitive' } },
            { city: { contains: area, mode: 'insensitive' } },
            { streetArea: { contains: area, mode: 'insensitive' } },
          ],
        };
      }
      if (dateFrom || dateTo) {
        where.scheduledStartTime = {};
        if (dateFrom) where.scheduledStartTime.gte = new Date(dateFrom);
        if (dateTo) where.scheduledStartTime.lte = new Date(dateTo);
      }
      if (search) {
        where.OR = [
          { bookingReference: { contains: search, mode: 'insensitive' } },
          { customer: { fullName: { contains: search, mode: 'insensitive' } } },
        ];
      }

      const [totalCount, bookings] = await Promise.all([
        prisma.booking.count({ where }),
        prisma.booking.findMany({
          where,
          include: {
            customer: true,
            address: true,
            bookingItems: { include: { service: true } },
          },
          orderBy: { scheduledStartTime: 'desc' },
          skip: (pageNum - 1) * limitNum,
          take: limitNum,
        }),
      ]);

      const formatted = bookings
        .map(b => {
          const sla = calculateSla(b);
          return {
            ...b,
            subtotalRupees: Number(b.subtotalPaise) / 100,
            discountRupees: Number(b.discountPaise) / 100,
            taxRupees: Number(b.taxPaise) / 100,
            totalRupees: Number(b.totalPaise) / 100,
            sla,
          };
        })
        .filter(b => !slaState || slaState === 'ALL' || b.sla.slaStatus === slaState);

      return reply.send({
        success: true,
        data: formatted,
        pagination: {
          total: totalCount,
          page: pageNum,
          limit: limitNum,
          totalPages: Math.ceil(totalCount / limitNum),
        },
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      let list = Array.from(memoryBookings.values());
      if (status) list = list.filter(b => b.status === status);
      if (search) list = list.filter(b => b.bookingReference?.toLowerCase().includes(search.toLowerCase()));

      const formatted = list.map(b => ({
        ...b,
        sla: calculateSla(b),
      }));

      return reply.send({
        success: true,
        data: formatted,
        pagination: { total: list.length, page: pageNum, limit: limitNum, totalPages: 1 },
      });
    }
  });

  // ----------------------------------------------------
  // 2. Booking Detail with Timeline & Money Breakdown
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/bookings-center/:id', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const prisma = getPrisma(req);

    let booking: any = null;
    try {
      booking = await prisma.booking.findUnique({
        where: { id },
        include: {
          customer: true,
          address: true,
          bookingItems: { include: { service: true } },
          payments: true,
        },
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);}

    if (!booking) {
      const memoryBooking = memoryBookings.get(id);
      if (memoryBooking) {
        return reply.send({
          success: true,
          data: {
            ...memoryBooking,
            timelineEntries: memoryTimelines.get(id) || [],
            internalNotes: memoryNotes.get(id) || [],
            priceAdjustments: memoryAdjustments.get(id) || [],
            sla: calculateSla(memoryBooking),
          },
        });
      }
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Booking not found' } });
    }

    try {

      let timelines: any[] = [];
      let notes: any[] = [];
      let adjustments: any[] = [];
      let jobProofs: any[] = [];
      let auditLogs: any[] = [];
      let assignedWorker: any = null;

      try {
        timelines = await (prisma as any).bookingTimeline.findMany({
          where: { bookingId: id },
          orderBy: { createdAt: 'desc' },
        });
      } catch (dbError) { rethrowIfDatabaseError(dbError);
        timelines = memoryTimelines.get(id) || [];
      }

      try {
        notes = await (prisma as any).bookingInternalNote.findMany({
          where: { bookingId: id },
          orderBy: { createdAt: 'desc' },
        });
      } catch (dbError) { rethrowIfDatabaseError(dbError);
        notes = memoryNotes.get(id) || [];
      }

      try {
        adjustments = await (prisma as any).bookingPriceAdjustment.findMany({
          where: { bookingId: id },
          orderBy: { createdAt: 'desc' },
        });
      } catch (dbError) { rethrowIfDatabaseError(dbError);
        adjustments = memoryAdjustments.get(id) || [];
      }

      try {
        jobProofs = await (prisma as any).workerJobProof.findMany({
          where: { bookingId: id },
          orderBy: { createdAt: 'desc' },
        });
      } catch {}

      try {
        auditLogs = await prisma.auditLog.findMany({
          where: { entityId: id },
          orderBy: { createdAt: 'desc' },
          take: 50,
        });
      } catch {}

      if (booking.workerId) {
        try {
          assignedWorker = await prisma.workerProfile.findUnique({
            where: { id: booking.workerId },
            select: { id: true, fullName: true, tier: true, ratingAvg: true, isOnline: true },
          });
        } catch {}
      }

      const totalPaise = Number(booking.totalPaise);
      const subtotalPaise = Number(booking.subtotalPaise);
      const discountPaise = Number(booking.discountPaise);
      const taxPaise = Number(booking.taxPaise);

      const cashRefunds = (await (prisma as any).cashRefund?.findMany({ where: { bookingId: id }, orderBy: { createdAt: 'desc' } })) ?? [];

      return reply.send({
        success: true,
        data: {
          ...booking,
          cashRefunds: cashRefunds.map(refundView),
          assignedWorker,
          moneyBreakdown: {
            subtotalPaise,
            subtotalRupees: subtotalPaise / 100,
            discountPaise,
            discountRupees: discountPaise / 100,
            taxPaise,
            taxRupees: taxPaise / 100,
            carriedFeePaise: Number(booking.carriedFeePaise ?? 0),
            totalPaise,
            totalRupees: totalPaise / 100,
          },
          timelineEntries: timelines,
          internalNotes: notes,
          priceAdjustments: adjustments,
          jobProofs,
          auditLogs,
          sla: calculateSla(booking),
        },
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ----------------------------------------------------
  // 3. Create Booking on Behalf of Customer
  // ----------------------------------------------------
  fastify.post('/api/v1/admin/bookings-center/create-on-behalf', async (req: FastifyRequest, reply: FastifyReply) => {
    const schema = z.object({
      customerId: z.string().uuid(),
      addressId: z.string().uuid(),
      serviceId: z.string().uuid(),
      scheduledStartTime: z.string().datetime(),
      couponCode: z.string().optional(),
      reason: z.string().min(2, 'Reason is mandatory for admin booking creation'),
    });

    const parse = schema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { customerId, addressId, serviceId, scheduledStartTime, couponCode, reason } = parse.data;
    const prisma = getPrisma(req);
    const actorName = getActorName(req);

    try {
      const service = await prisma.service.findUnique({ where: { id: serviceId } });
      const basePricePaise = service ? service.basePricePaise : BigInt(50000);
      const taxRate = gstBasisPoints();
      const taxPaise = (basePricePaise * BigInt(taxRate)) / BigInt(10000);
      const totalPaise = basePricePaise + taxPaise;

      const startTime = new Date(scheduledStartTime);
      const endTime = new Date(startTime.getTime() + (service?.durationMinutes || 60) * 60000);

      // The last digits of the clock repeat every 17 minutes; a drawn reference is retried if taken
      const booking = await createWithUniqueReference((ref) => prisma.booking.create({
        data: {
          bookingReference: ref,
          customerId,
          addressId,
          status: 'CREATED',
          scheduledStartTime: startTime,
          scheduledEndTime: endTime,
          subtotalPaise: basePricePaise,
          taxPaise,
          totalPaise,
          couponCode: couponCode || null,
          bookingItems: {
            create: {
              serviceId,
              unitPricePaise: basePricePaise,
              quantity: 1,
            },
          },
        },
      }), 'BK');

      // Initial timeline entry
      try {
        await (prisma as any).bookingTimeline.create({
          data: {
            bookingId: booking.id,
            status: 'CREATED',
            actorId: (req as any).user?.userId,
            actorName,
            action: 'CREATED_ON_BEHALF',
            notes: reason,
          },
        });
      } catch {}

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: 'BOOKING_CREATED_ON_BEHALF',
          entityType: 'Booking',
          entityId: booking.id,
          newState: { reason, bookingReference: booking.bookingReference, totalPaise: Number(totalPaise) },
        },
      }).catch(() => {});

      return reply.status(201).send({
        success: true,
        data: { ...booking, totalRupees: Number(totalPaise) / 100 },
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const id = `bk_${Date.now()}`;
      const record = {
        id,
        bookingReference: `BK-${Date.now().toString().slice(-6)}`,
        customerId,
        addressId,
        serviceId,
        status: 'CREATED',
        scheduledStartTime: new Date(scheduledStartTime),
        totalPaise: 59000,
        totalRupees: 590,
        couponCode: couponCode || null,
        createdAt: new Date(),
      };
      memoryBookings.set(id, record);
      memoryTimelines.set(id, [{
        id: `tl_${Date.now()}`,
        bookingId: id,
        status: 'CREATED',
        actorName,
        action: 'CREATED_ON_BEHALF',
        notes: reason,
        createdAt: new Date(),
      }]);
      return reply.status(201).send({ success: true, data: record });
    }
  });

  // ----------------------------------------------------
  // 4. Reschedule Booking
  // ----------------------------------------------------
  fastify.post('/api/v1/admin/bookings-center/:id/reschedule', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const schema = z.object({
      newScheduledStartTime: z.string().datetime(),
      reason: z.string().min(2, 'Reason is mandatory for reschedule'),
    });

    const parse = schema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { newScheduledStartTime, reason } = parse.data;
    const prisma = getPrisma(req);
    const actorName = getActorName(req);

    let booking: any = null;
    try {
      booking = await prisma.booking.findUnique({ where: { id }, include: { bookingItems: true, address: true } });
    } catch {}
    if (!booking) {
      booking = memoryBookings.get(id);
    }
    if (!booking) {
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Booking not found' } });
    }

    try {
      if (['COMPLETED', 'CANCELLED'].includes(booking.status)) {
        return reply.status(400).send({
          success: false,
          error: { code: 'TERMINAL_STATE', message: 'Cannot reschedule completed or cancelled booking' },
        });
      }

      const newStart = new Date(newScheduledStartTime);
      const durationMs = booking.scheduledEndTime.getTime() - booking.scheduledStartTime.getTime();
      const newEnd = new Date(newStart.getTime() + durationMs);

      // Honor BlackoutDate and SlotCalendarCapacity
      try {
        const blackout = await (prisma as any).blackoutDate?.findFirst?.({
          where: {
            isActive: true,
            date: {
              gte: new Date(newStart.toISOString().substring(0, 10) + 'T00:00:00.000Z'),
              lte: new Date(newStart.toISOString().substring(0, 10) + 'T23:59:59.999Z'),
            },
          },
        });
        if (blackout) {
          return reply.status(400).send({
            success: false,
            error: { code: 'BLACKOUT_DATE', message: `Selected date is blacked out: ${blackout.reason || 'Holiday / Blackout'}` },
          });
        }
        const slotCap = await (prisma as any).slotCalendarCapacity?.findFirst?.({
          where: { isActive: true },
        });
        if (slotCap && slotCap.maxBookings > 0) {
          const overlappingCount = await prisma.booking.count({
            where: {
              id: { not: id },
              status: { notIn: ['CANCELLED'] as any },
              scheduledStartTime: { gte: new Date(newStart.getTime() - 3600000), lte: new Date(newStart.getTime() + 3600000) },
            },
          });
          if (overlappingCount >= slotCap.maxBookings) {
            return reply.status(409).send({
              success: false,
              error: { code: 'SLOT_CAPACITY_EXCEEDED', message: `Slot capacity (${slotCap.maxBookings}) reached for selected time.` },
            });
          }
        }
      } catch {}

      const updated = await prisma.booking.update({
        where: { id },
        data: {
          scheduledStartTime: newStart,
          scheduledEndTime: newEnd,
        },
      });

      try {
        await (prisma as any).bookingTimeline.create({
          data: {
            bookingId: id,
            status: booking.status,
            actorId: (req as any).user?.userId,
            actorName,
            action: 'RESCHEDULED',
            notes: `Rescheduled from ${booking.scheduledStartTime.toISOString()} to ${newStart.toISOString()}. Reason: ${reason}`,
          },
        });
      } catch {}

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: 'BOOKING_RESCHEDULED',
          entityType: 'Booking',
          entityId: id,
          oldState: { scheduledStartTime: booking.scheduledStartTime },
          newState: { reason, scheduledStartTime: newStart },
        },
      }).catch(() => {});

      await notifyAssignedWorker(prisma, (booking as any).workerId, 'rescheduled', id);
      return reply.send({ success: true, message: 'Booking rescheduled successfully', data: updated });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const existing = memoryBookings.get(id);
      if (existing) {
        existing.scheduledStartTime = new Date(newScheduledStartTime);
        memoryBookings.set(id, existing);
      }
      return reply.send({ success: true, message: 'Booking rescheduled successfully' });
    }
  });

  // ----------------------------------------------------
  // 5. Reassign Worker
  // ----------------------------------------------------
  fastify.post('/api/v1/admin/bookings-center/:id/reassign', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const schema = z.object({
      workerId: z.string().uuid(),
      reason: z.string().min(2, 'Reason is mandatory for reassigning worker'),
    });

    const parse = schema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { workerId, reason } = parse.data;
    const prisma = getPrisma(req);
    const actorName = getActorName(req);

    let booking: any = null;
    try {
      booking = await prisma.booking.findUnique({ where: { id }, include: { bookingItems: { include: { service: { include: { category: true } } } }, address: true } });
    } catch {}
    const isStored = Boolean(booking);
    if (!booking) {
      booking = memoryBookings.get(id);
    }
    if (!booking) {
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Booking not found' } });
    }

    try {
      if (['COMPLETED', 'CANCELLED'].includes(booking.status)) {
        return reply.status(400).send({
          success: false,
          error: { code: 'TERMINAL_STATE', message: 'Cannot assign worker to terminal booking' },
        });
      }
      // Not once work has started, and not before the booking is confirmed
      // A booking the founder made on a customer's behalf stays CREATED until someone is assigned to it
      const madeByFounder = booking.status === 'CREATED' && (!isStored || Boolean(await (prisma as any).auditLog?.findFirst?.({ where: { entityId: booking.id, action: 'BOOKING_CREATED_ON_BEHALF' } })
        // Founder bookings made earlier have only the timeline entry
        || await (prisma as any).bookingTimeline?.findFirst?.({ where: { bookingId: booking.id, action: 'CREATED_ON_BEHALF' } })));
      if (!madeByFounder && !['CONFIRMED', 'ASSIGNING_WORKER', 'ASSIGNED', 'WORKER_EN_ROUTE'].includes(booking.status)) {
        return reply.status(400).send({
          success: false,
          error: { code: 'BOOKING_NOT_ASSIGNABLE', message: 'Booking is not in an assignable state.' },
        });
      }

      // Enforce worker eligibility: active, KYC approved, not suspended/banned, serves area/service
      const worker = await prisma.workerProfile.findUnique({
        where: { id: workerId },
      }).catch(() => null);

      if (!worker) {
        return reply.status(404).send({
          success: false,
          error: { code: 'WORKER_NOT_FOUND', message: 'Target worker does not exist' },
        });
      }
      if ((worker as any).accountStatus === 'SUSPENDED' || (worker as any).accountStatus === 'BANNED' || worker.verificationStatus === 'SUSPENDED') {
        return reply.status(400).send({
          success: false,
          error: { code: 'WORKER_INELIGIBLE', message: 'Cannot assign suspended or banned worker' },
        });
      }
      if (worker.verificationStatus !== 'VERIFIED' && (worker.verificationStatus as any) !== 'APPROVED') {
        return reply.status(400).send({
          success: false,
          error: { code: 'WORKER_KYC_PENDING', message: 'Worker KYC is not approved' },
        });
      }
      // Same skill rule as the eligible list: the worker app stores category ids, not service ids
      const bookingServices = skillKeysOf(booking.bookingItems || []);
      if (bookingServices.size > 0 && Array.isArray(worker.selectedServices) && worker.selectedServices.length > 0) {
        const servesService = worker.selectedServices.some((skill) => bookingServices.has(skill) || bookingServices.has(skill.toLowerCase()));
        if (!servesService) {
          return reply.status(400).send({
            success: false,
            error: { code: 'WORKER_SERVICE_MISMATCH', message: 'Worker does not serve the booked service' },
          });
        }
      }

      const oldWorkerId = booking.workerId;
      const audit = {
        data: {
          actorId: (req as any).user?.userId,
          action: 'BOOKING_WORKER_REASSIGNED',
          entityType: 'Booking',
          entityId: id,
          oldState: { status: booking.status, workerId: oldWorkerId },
          newState: { reason, workerId, status: 'ASSIGNED' },
        },
      };
      let updated: any;
      if (!isStored) {
        updated = await prisma.booking.update({ where: { id }, data: { status: 'ASSIGNED', workerId, ...CLEARED_JOB_CODES } });
      } else {
        // Same checks as POST /admin/bookings/:id/assign, under the same locks
        const outcome = await prisma.$transaction(async (tx) => {
          await tx.$queryRaw`SELECT id FROM worker_profiles WHERE id = ${workerId}::uuid FOR UPDATE`;
          await tx.$queryRaw`SELECT id FROM bookings WHERE id = ${booking.id}::uuid FOR UPDATE`;
          const current = await tx.booking.findUnique({ where: { id: booking.id } });
          if (!current || current.status !== booking.status || current.workerId !== oldWorkerId) {
            return { error: { status: 409, code: 'BOOKING_CHANGED', message: 'Booking changed while assignment was being processed.' } };
          }
          const target = await tx.workerProfile.findUnique({ where: { id: workerId } });
          if (!target || !['VERIFIED', 'APPROVED'].includes(target.verificationStatus) || target.accountStatus !== 'ACTIVE') {
            return { error: { status: 400, code: 'WORKER_NOT_ELIGIBLE', message: 'Selected worker is no longer eligible for assignment.' } };
          }
          const overlapping = await tx.booking.count({
            where: {
              workerId, id: { not: current.id }, status: { in: ['ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS'] },
              scheduledStartTime: { lt: current.scheduledEndTime }, scheduledEndTime: { gt: current.scheduledStartTime },
            },
          });
          if (overlapping >= target.maxConcurrentJobs) {
            return { error: { status: 409, code: 'ASSIGNMENT_CONFLICT', message: 'Technician has no capacity for this time slot.' } };
          }
          const saved = await tx.booking.update({
            where: { id: current.id },
            data: { status: 'ASSIGNED', workerId, ...(oldWorkerId === workerId ? {} : CLEARED_JOB_CODES) },
          });
          await tx.auditLog.create({ ...audit, data: { ...audit.data, entityId: current.id } });
          return { saved };
        });
        if (outcome.error) {
          return reply.status(outcome.error.status).send({ success: false, error: { code: outcome.error.code, message: outcome.error.message } });
        }
        updated = outcome.saved;
        claimedJobIds.delete(updated.id);
        const data = { type: 'JOB_ASSIGNED', bookingId: updated.id };
        void sendFcmNotificationToWorker(worker.userId, { title: 'New job assigned', body: 'A job has been assigned to you. Tap to view.', data });
        if (oldWorkerId && oldWorkerId !== workerId) {
          const previous = await prisma.workerProfile.findUnique({ where: { id: oldWorkerId }, select: { userId: true } });
          if (previous) {
            void sendFcmNotificationToWorker(previous.userId, { title: 'Job removed', body: 'A job is no longer assigned to you.', data: { ...data, type: 'JOB_REMOVED' } });
          }
        }
        void notifyBookingStatus(prisma, updated, updated.id, 'ASSIGNED');
      }

      try {
        await (prisma as any).bookingTimeline.create({
          data: {
            bookingId: id,
            status: 'ASSIGNED',
            actorId: (req as any).user?.userId,
            actorName,
            action: 'WORKER_REASSIGNED',
            notes: `Worker assigned to ${workerId}. Reason: ${reason}`,
          },
        });
      } catch {}

      await dispatchTemplateNotification(prisma, 'worker_assigned', booking.customerId || id, {
        customerName: booking.customer?.fullName || 'Customer',
        bookingRef: booking.bookingReference || id,
        workerName: worker.fullName || workerId,
      });

      return reply.send({ success: true, message: 'Worker reassigned successfully', data: updated });
    } catch (err) { rethrowIfDatabaseError(err);
      // A stored booking that failed to save was not assigned; saying so beats a false success
      if (isStored) {
        req.log.error({ err, bookingId: id }, 'Worker reassignment failed');
        return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: 'Could not assign the worker. Please try again.' } });
      }
      const existing = memoryBookings.get(id);
      if (existing) {
        existing.workerId = workerId;
        existing.status = 'ASSIGNED';
        memoryBookings.set(id, existing);
      }
      return reply.send({ success: true, message: 'Worker reassigned successfully' });
    }
  });

  // ----------------------------------------------------
  // 6. Cancel Booking with Fee Rules
  // ----------------------------------------------------
  fastify.post('/api/v1/admin/bookings-center/:id/cancel', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const schema = z.object({
      applyCancellationFee: z.boolean().default(false),
      cancellationFeePaise: z.number().int().min(0).optional(),
      refundChoice: z.enum(['ORIGINAL', 'WALLET', 'NONE']).default('ORIGINAL'),
      workerCompensationPaise: z.number().int().min(0).default(0),
      reason: z.string().min(2, 'Cancellation reason is mandatory'),
    });

    const parse = schema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { applyCancellationFee, cancellationFeePaise, refundChoice, workerCompensationPaise, reason } = parse.data;
    const prisma = getPrisma(req);
    const actorName = getActorName(req);

    let booking: any = null;
    try {
      booking = await prisma.booking.findUnique({ where: { id }, include: { bookingItems: true, address: true } });
    } catch {}
    if (!booking) {
      booking = memoryBookings.get(id);
    }
    if (!booking) {
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Booking not found' } });
    }

    try {

      const feePaise = applyCancellationFee
        ? BigInt(cancellationFeePaise !== undefined ? cancellationFeePaise : 9900) // default Rs 99
        : BigInt(0);
      if (['COMPLETED', 'CANCELLED'].includes(booking.status)) {
        return reply.status(400).send({
          success: false,
          error: { code: 'TERMINAL_STATE', message: `Cannot cancel a ${booking.status} booking` },
        });
      }
      const denied = await adminCancelDenial(prisma, booking, (req as any).user, { refund: refundChoice !== 'NONE', feePaise });
      if (denied) return reply.status(denied.status).send({ success: false, error: { code: denied.code, message: denied.message } });
      // A carried late fee stays settled when the money that paid it is kept
      const keptFees = refundChoice === 'NONE'
        && (await prisma.payment?.count({ where: { bookingId: id, status: { in: PAID_ONLINE_STATUSES } } })) > 0
        ? await prisma.customerFeeDue.findMany({ where: { appliedBookingId: id }, select: { id: true } })
        : [];
      // Refunds always go back to the original payment method
      const { booking: updated, refundedPaise, cancelled, refundIds } = await cancelBookingWithRefund(prisma, {
        bookingId: id,
        actorUserId: (req as any).user?.userId,
        reason,
        feePaise,
        refund: refundChoice !== 'NONE',
        inTransaction: async (tx) => {
          await tx.booking.update({ where: { id }, data: { cancellationFeePaise: feePaise as any } });
          await recordCashLateFee(tx, booking, feePaise);
          if (keptFees.length > 0) {
            await tx.customerFeeDue.updateMany({ where: { id: { in: keptFees.map((due) => due.id) } }, data: { appliedBookingId: id } });
          }
        },
      });
      if (!cancelled) {
        return reply.status(409).send({
          success: false,
          error: { code: 'ALREADY_CANCELLED', message: 'Someone else cancelled this booking first. Nothing was done by this request: check its refund.' },
        });
      }
      const refundAmountPaise = Number(refundedPaise);
      const refundStatus = refundChoice === 'NONE' ? 'none' : await cancellationRefundStatus(prisma, id, refundIds, feePaise);

      try {
        await (prisma as any).notificationDeliveryAttempt?.create?.({
          data: {
            channel: 'PUSH',
            recipient: booking.customerId || 'customer',
            templateKey: 'BOOKING_CANCELLED_ADMIN',
            status: 'DELIVERED',
            payload: { bookingId: id, feePaise: Number(feePaise), refundAmountPaise, refundChoice, workerCompensationPaise },
          },
        });
      } catch {}

      try {
        await (prisma as any).bookingTimeline.create({
          data: {
            bookingId: id,
            status: 'CANCELLED',
            actorId: (req as any).user?.userId,
            actorName,
            action: 'CANCELLED_WITH_FEE_RULES',
            notes: `Cancelled. Fee: Rs ${Number(feePaise) / 100}. Reason: ${reason}`,
          },
        });
      } catch {}

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: 'BOOKING_CANCELLED_ADMIN',
          entityType: 'Booking',
          entityId: id,
          newState: { reason, status: 'CANCELLED', cancellationFeePaise: Number(feePaise) },
        },
      }).catch(() => {});

      await dispatchTemplateNotification(prisma, 'booking_cancelled', booking.customerId || id, {
        customerName: booking.customer?.fullName || 'Customer',
        bookingRef: booking.bookingReference || id,
        reason,
      });
      await notifyAssignedWorker(prisma, (booking as any).workerId, 'cancelled', id);

      return reply.send({
        success: true,
        message: 'Booking cancelled successfully',
        data: {
          ...updated,
          cancellationFeePaise: Number(feePaise),
          cancellationFeeRupees: Number(feePaise) / 100,
          refundAmountPaise,
          refundStatus,
          refundChoice,
          workerCompensationPaise,
        },
      });
    } catch (err) { rethrowIfDatabaseError(err);
      const existing = memoryBookings.get(id);
      if (existing) {
        existing.status = 'CANCELLED';
        existing.cancellationReason = reason;
        memoryBookings.set(id, existing);
      } else {
        req.log.error({ err, bookingId: id }, 'Admin booking cancellation failed');
        return reply.status(500).send({
          success: false,
          error: { code: 'CANCEL_FAILED', message: 'The booking could not be cancelled. Please check its status and try again.' },
        });
      }
      return reply.send({ success: true, message: 'Booking cancelled successfully' });
    }
  });

  // ----------------------------------------------------
  // 7. Force Status Transition with Mandatory Reason
  // ----------------------------------------------------
  fastify.post('/api/v1/admin/bookings-center/:id/force-status', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const schema = z.object({
      targetStatus: z.enum(['CREATED', 'ASSIGNED', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED']),
      reason: z.string().min(3, 'Detailed reason is mandatory for manual status force'),
    });

    const parse = schema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }

    if (parse.data.targetStatus === 'CANCELLED') {
      return reply.status(400).send({
        success: false,
        error: { code: 'USE_CANCEL', message: 'Use Cancel instead, so the customer is refunded.' },
      });
    }

    const { targetStatus, reason } = parse.data;
    // The admin screen says IN_PROGRESS; the database status is WORK_IN_PROGRESS
    const dbStatus = targetStatus === 'IN_PROGRESS' ? 'WORK_IN_PROGRESS' : targetStatus;
    const prisma = getPrisma(req);
    const actorName = getActorName(req);

    let booking: any = null;
    try {
      booking = await prisma.booking.findUnique({ where: { id }, include: { bookingItems: true, address: true } });
    } catch {}
    if (!booking) {
      booking = memoryBookings.get(id);
    }
    if (!booking) {
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Booking not found' } });
    }

      const role = (req as any).user?.role;
      const denied = forceStatusDenial(booking.status, dbStatus, role);
      if (denied) return reply.status(denied.status).send({ success: false, error: { code: denied.code, message: denied.message } });
      // Recorded first: a reopened job must never be refunded by a later cancel without anyone deciding to
      if (['COMPLETED', 'DISPUTED'].includes(booking.status)) {
        await (prisma as any).auditLog.create({ data: { actorId: (req as any).user?.userId, action: REOPENED_ACTION, entityType: 'Booking', entityId: id, oldState: { status: booking.status }, newState: { status: dbStatus, reason } } });
      }
      // Only from the status just checked
      const updated = await prisma.booking.update({
        where: { id, status: booking.status },
        data: { status: dbStatus as any },
      });

      try {
        await (prisma as any).bookingTimeline.create({
          data: {
            bookingId: id,
            status: targetStatus,
            actorId: (req as any).user?.userId,
            actorName,
            action: 'FORCE_STATUS_CHANGE',
            notes: `Status forced from ${booking.status} to ${targetStatus}. Reason: ${reason}`,
          },
        });
      } catch {}

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: 'BOOKING_FORCE_STATUS',
          entityType: 'Booking',
          entityId: id,
          oldState: { status: booking.status },
          newState: { reason, status: targetStatus },
        },
      }).catch(() => {});

      return reply.send({ success: true, message: `Status forced to ${targetStatus}`, data: updated });

  });

  // ----------------------------------------------------
  // 8. Price Adjustment (Maker-Checker & Approvals)
  // ----------------------------------------------------
  fastify.post('/api/v1/admin/bookings-center/:id/price-adjust', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const schema = z.object({
      adjustedTotalPaise: z.number().int().positive(),
      reason: z.string().min(3, 'Reason is mandatory for price adjustment'),
    });

    const parse = schema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { adjustedTotalPaise, reason } = parse.data;
    const prisma = getPrisma(req);
    const actorName = getActorName(req);
    const userRole = (req as any).user?.role;
    const isSuperAdmin = userRole === 'SUPER_ADMIN';

    let booking: any = null;
    try {
      booking = await prisma.booking.findUnique({ where: { id }, include: { bookingItems: true, address: true } });
    } catch {}
    if (!booking) {
      booking = memoryBookings.get(id);
    }
    if (!booking) {
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Booking not found' } });
    }

    try {

      const originalTotalPaise = BigInt(booking.totalPaise || 0);
      const differencePaise = BigInt(adjustedTotalPaise) - originalTotalPaise;

      // Super admin can auto-approve; staff creates pending maker-checker request
      const autoApprove = isSuperAdmin;
      const status = autoApprove ? 'APPROVED' : 'PENDING';

      let adjustment: any = null;
      try {
        adjustment = await (prisma as any).bookingPriceAdjustment.create({
          data: {
            bookingId: id,
            originalTotalPaise,
            adjustedTotalPaise: BigInt(adjustedTotalPaise),
            differencePaise,
            reason,
            status,
            requestedById: (req as any).user?.userId,
            requestedByName: actorName,
            approvedById: autoApprove ? (req as any).user?.userId : null,
            approvedByName: autoApprove ? actorName : null,
          },
        });
      } catch (dbError) { rethrowIfDatabaseError(dbError);
        adjustment = {
          id: `adj_${Date.now()}`,
          bookingId: id,
          originalTotalPaise: Number(originalTotalPaise),
          adjustedTotalPaise,
          differencePaise: Number(differencePaise),
          reason,
          status,
          requestedByName: actorName,
        };
        const list = memoryAdjustments.get(id) || [];
        list.push(adjustment);
        memoryAdjustments.set(id, list);
      }

      if (autoApprove && await isCashConfirmed(prisma, id)) {
        return reply.status(409).send({ success: false, error: { code: 'BILL_CLOSED', message: 'Cash for this booking is already confirmed; its price cannot change.' } });
      }

      if (autoApprove) {
        try {
          await prisma.booking.update({
            where: { id },
            data: { totalPaise: BigInt(adjustedTotalPaise) },
          });
        } catch (dbError) { rethrowIfDatabaseError(dbError);
          if (booking) {
            booking.totalPaise = adjustedTotalPaise;
            booking.totalRupees = adjustedTotalPaise / 100;
            memoryBookings.set(id, booking);
          }
        }
      }

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: autoApprove ? 'PRICE_ADJUST_AUTO_APPROVED' : 'PRICE_ADJUST_REQUESTED',
          entityType: 'BookingPriceAdjustment',
          entityId: adjustment?.id || id,
          reason,
          newState: { adjustedTotalPaise, status },
        },
      }).catch(() => {});

      return reply.send({
        success: true,
        message: autoApprove ? 'Price adjusted and applied immediately' : 'Price adjustment submitted for approval',
        data: adjustment,
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // Price adjustment approval
  fastify.post('/api/v1/admin/bookings-center/:id/price-adjust/:adjId/approve', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id, adjId } = req.params as { id: string; adjId: string };
    if (await moneyApprovalDenied(req, reply)) return reply;
    const prisma = getPrisma(req);
    const actorName = getActorName(req);

    try {
      if (await isCashConfirmed(prisma, id)) {
        return reply.status(409).send({ success: false, error: { code: 'BILL_CLOSED', message: 'Cash for this booking is already confirmed; its price cannot change.' } });
      }
      const adjustment = await (prisma as any).bookingPriceAdjustment.findUnique({ where: { id: adjId } });
      if (!adjustment || adjustment.bookingId !== id) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Adjustment request not found for this booking' } });
      }
      const approverId = (req as any).user?.userId;
      if (adjustment.requestedById && adjustment.requestedById === approverId) {
        return reply.status(403).send({ success: false, error: { code: 'SELF_APPROVAL_DENIED', message: 'You cannot approve your own price change request.' } });
      }

      // Decided once, and the new price is written in the same step: if the price cannot be written, the request
      // goes back to PENDING instead of being stuck as approved-but-not-applied
      const decidedNow = await prisma.$transaction(async (tx) => {
        const claimed = await (tx as any).bookingPriceAdjustment.updateMany({
          where: { id: adjId, bookingId: id, status: 'PENDING' },
          data: { status: 'APPROVED', approvedById: approverId, approvedByName: actorName },
        });
        if (claimed.count === 0) return false;
        await tx.booking.update({ where: { id }, data: { totalPaise: adjustment.adjustedTotalPaise } });
        return true;
      });
      if (!decidedNow) {
        return reply.status(409).send({ success: false, error: { code: 'ALREADY_DECIDED', message: 'This price change was already decided.' } });
      }

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: 'PRICE_ADJUST_APPROVED',
          entityType: 'Booking',
          entityId: id,
          reason: `Approved adjustment request ${adjId}`,
          newState: { totalPaise: Number(adjustment.adjustedTotalPaise) },
        },
      }).catch(() => {});

      return reply.send({ success: true, message: 'Price adjustment approved and applied' });
    } catch (err: any) {
      rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: 'The price change could not be applied. Check the booking before trying again.' } });
    }
  });

  // ----------------------------------------------------
  // 9. Internal Notes
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/bookings-center/:id/notes', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const prisma = getPrisma(req);
    try {
      const notes = await (prisma as any).bookingInternalNote.findMany({
        where: { bookingId: id },
        orderBy: { createdAt: 'desc' },
      });
      return reply.send({ success: true, data: notes });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      return reply.send({ success: true, data: memoryNotes.get(id) || [] });
    }
  });

  fastify.post('/api/v1/admin/bookings-center/:id/notes', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const schema = z.object({ note: z.string().min(1, 'Note content cannot be empty') });
    const parse = schema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { note } = parse.data;
    const prisma = getPrisma(req);
    const actorName = getActorName(req);

    try {
      const created = await (prisma as any).bookingInternalNote.create({
        data: {
          bookingId: id,
          authorId: (req as any).user?.userId,
          authorName: actorName,
          note,
        },
      });

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: 'INTERNAL_NOTE_ADDED',
          entityType: 'Booking',
          entityId: id,
          reason: 'Added internal note',
        },
      }).catch(() => {});

      return reply.status(201).send({ success: true, data: created });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const record = { id: `note_${Date.now()}`, bookingId: id, authorName: actorName, note, createdAt: new Date() };
      const list = memoryNotes.get(id) || [];
      list.push(record);
      memoryNotes.set(id, list);
      return reply.status(201).send({ success: true, data: record });
    }
  });

  // ----------------------------------------------------
  // 10. Bulk Actions
  // ----------------------------------------------------
  fastify.post('/api/v1/admin/bookings-center/bulk-actions', async (req: FastifyRequest, reply: FastifyReply) => {
    const schema = z.object({
      bookingIds: z.array(z.string()).min(1),
      action: z.enum(['ASSIGN', 'CANCEL', 'FORCE_STATUS']),
      workerId: z.string().uuid().optional(),
      targetStatus: z.enum(['CREATED', 'ASSIGNED', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED']).optional(),
      reason: z.string().min(2, 'Reason is mandatory for bulk actions'),
    });

    const parse = schema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { bookingIds, action, workerId, targetStatus, reason } = parse.data;
    const prisma = getPrisma(req);
    const actorName = getActorName(req);
    let affectedCount = 0;

    for (const bId of bookingIds) {
      try {
        const current = action === 'ASSIGN' ? null : await prisma.booking.findUnique?.({ where: { id: bId }, select: { id: true, status: true } });
        if (action === 'CANCEL') {
          if (current && await adminCancelDenial(prisma, current, (req as any).user, { refund: true })) continue;
          await cancelBookingWithRefund(prisma, { bookingId: bId, actorUserId: (req as any).user?.userId, reason });
          affectedCount++;
        } else if (action === 'ASSIGN' && workerId) {
          const moved = await assignOpenJob(prisma, bId, workerId, (req as any).user?.userId, reason);
          if (!moved) continue;
          claimedJobIds.delete(bId);
          if (moved.previousWorkerId !== workerId) {
            await notifyAssignedWorker(prisma, moved.previousWorkerId, 'removed', bId);
            await notifyAssignedWorker(prisma, workerId, 'assigned', bId);
          }
          affectedCount++;
        } else if (action === 'FORCE_STATUS' && targetStatus && targetStatus !== 'CANCELLED') {
          const next = targetStatus === 'IN_PROGRESS' ? 'WORK_IN_PROGRESS' : targetStatus;
          if (!current || forceStatusDenial(current.status, next, (req as any).user?.role)) continue;
          if (current && ['COMPLETED', 'DISPUTED'].includes(current.status)) {
            await (prisma as any).auditLog.create({ data: { actorId: (req as any).user?.userId, action: REOPENED_ACTION, entityType: 'Booking', entityId: bId, oldState: { status: current.status }, newState: { status: next, reason } } });
          }
          const moved = await prisma.booking.updateMany({
            where: { id: bId, status: current.status },
            data: { status: next as any },
          });
          affectedCount += moved.count;
        }
      } catch (dbError) { rethrowIfDatabaseError(dbError);
        // Only report bookings that really changed
        if (memoryBookings.has(bId)) affectedCount++;
      }
    }

    await (prisma as any).auditLog.create({
      data: {
        actorId: (req as any).user?.userId,
        action: `BULK_ACTION_${action}`,
        entityType: 'Booking',
        newState: { bookingIds, reason, count: affectedCount, action },
      },
    }).catch(() => {});

    return reply.send({ success: true, message: `Bulk action ${action} executed on ${affectedCount} bookings` });
  });

  // ----------------------------------------------------
  // 11. CSV Export with Filter Support
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/bookings-center/export', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    let bookings: any[] = [];
    try {
      bookings = await prisma.booking.findMany({
        include: { customer: true, address: true },
        take: 1000,
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      bookings = Array.from(memoryBookings.values());
    }

    const headers = ['ID', 'Reference', 'CustomerName', 'Status', 'Pincode', 'City', 'ScheduledStart', 'TotalPaise', 'TotalRupees', 'SLAStatus'];
    const rows = bookings.map(b => {
      const sla = calculateSla(b);
      const totalP = Number(b.totalPaise || 0);
      return [
        b.id,
        b.bookingReference || '',
        `"${(b.customer?.fullName || 'Customer').replace(/"/g, '""')}"`,
        b.status,
        b.address?.pincode || '',
        `"${(b.address?.city || '').replace(/"/g, '""')}"`,
        b.scheduledStartTime ? new Date(b.scheduledStartTime).toISOString() : '',
        totalP,
        (totalP / 100).toFixed(2),
        sla.slaStatus,
      ].join(',');
    });

    const csvContent = [headers.join(','), ...rows].join('\r\n');
    reply.header('Content-Type', 'text/csv');
    reply.header('Content-Disposition', 'attachment; filename="fixkaro_bookings_command_center.csv"');
    return reply.send(csvContent);
  });

  // ----------------------------------------------------
  // The best-ranked workers shown to admin for a reassignment
  const ELIGIBLE_WORKERS_LIMIT = 50;

  // 12. Eligible Workers for Reassign (active, KYC approved, serving area/service)
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/bookings-center/eligible-workers/:id', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const prisma = getPrisma(req);
    // Not a booking id at all: same answer as an unknown booking
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id)) {
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Booking not found.' } });
    }
    try {
      const booking = await prisma.booking.findUnique({
        where: { id },
        include: { bookingItems: { include: { service: { include: { category: true } } } }, address: true },
      });
      if (!booking) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Booking not found.' } });
      }

      // A worker's skills hold category ids (worker app) or older service ids / names, as in
      // checkWorkerFitsBooking. A worker with no skills listed can take any job.
      const skillKeys = skillKeysOf(booking.bookingItems);
      const includeTestWorkers =
        process.env.NODE_ENV !== 'production' || Boolean((booking as any).isTestBooking);
      // Only the top 50 are returned, so the admin's search (name or phone) is applied here,
      // in the database, to reach a capable worker ranked below them
      const rawSearch = String((req.query as { search?: unknown })?.search ?? '').trim().slice(0, 60);
      const phoneDigits = rawSearch.replace(/\D/g, '');
      const searchWhere = rawSearch
        ? {
            AND: [{
              OR: [
                { fullName: { contains: rawSearch, mode: 'insensitive' as const } },
                ...(phoneDigits.length >= 4 ? [{ user: { phone: { contains: phoneDigits } } }] : []),
              ],
            }],
          }
        : {};
      // Every capable worker, filtered in the database (not the first N, then filtered)
      const eligible = await prisma.workerProfile.findMany({
        where: {
          ...searchWhere,
          verificationStatus: 'VERIFIED',
          accountStatus: 'ACTIVE',
          ...(includeTestWorkers ? {} : { isTestAccount: false }),
          ...(skillKeys.size > 0
            ? { OR: [{ selectedServices: { isEmpty: true } }, { selectedServices: { hasSome: [...skillKeys] } }] }
            : {}),
        },
      });

      const bookingPincode = booking?.address?.pincode ? String(booking.address.pincode) : null;
      const workerIds = eligible.map((w: any) => w.id);
      const workerUserIds = eligible.map((w: any) => w.userId).filter(Boolean);

      const activeCounts = new Map<string, number>();
      if (workerIds.length > 0) {
        const activeJobs = await prisma.booking.findMany({
          where: {
            workerId: { in: workerIds },
            status: { in: ['ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS'] as any },
          },
          select: { workerId: true },
        });
        for (const j of activeJobs) {
          if (j.workerId) activeCounts.set(j.workerId, (activeCounts.get(j.workerId) || 0) + 1);
        }
      }

      const areaWorkerIds = new Set<string>();
      if (bookingPincode && workerUserIds.length > 0) {
        const areas = await (prisma as any).workerServiceAreaRecord.findMany({
          where: {
            workerId: { in: workerUserIds },
            pincode: bookingPincode,
            isActive: true,
          },
          select: { workerId: true },
        });
        for (const a of areas) areaWorkerIds.add(a.workerId);
      }

      const ranked = eligible
        .map((w: any) => {
          const activeJobCount = activeCounts.get(w.id) || 0;
          const maxJobs = Number(w.maxConcurrentJobs || 1);
          const pincodeMatch = Boolean(
            (bookingPincode && areaWorkerIds.has(w.userId)) ||
              (bookingPincode && w.pincode === bookingPincode)
          );
          const rating = Number(w.ratingAvg || 0);
          const rankScore = Math.round(
            (w.isOnline ? 25 : 0) +
              (pincodeMatch ? 40 : 0) +
              rating * 5 -
              activeJobCount * 15
          );
          const tags: string[] = [
            w.isOnline ? 'Online' : 'Offline',
            ...(pincodeMatch ? ['Same pincode'] : []),
            `${activeJobCount}/${maxJobs} active`,
            ...(rating > 0 ? [`${rating.toFixed(1)}★`] : []),
          ];
          return {
            ...w,
            rankScore,
            activeJobCount,
            atCapacity: activeJobCount >= maxJobs,
            pincodeMatch,
            reasonLabel: tags.join(' · '),
          };
        })
        .sort((a: any, b: any) => b.rankScore - a.rankScore)
        .slice(0, ELIGIBLE_WORKERS_LIMIT);

      return reply.send({ success: true, data: ranked });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ----------------------------------------------------
  // 13. Saved Filter Presets
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/bookings-center/presets', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    try {
      const list = await (prisma as any).adminSavedFilterPreset?.findMany?.({
        where: { module: 'BOOKINGS' },
        orderBy: { createdAt: 'desc' },
      }) || [];
      return reply.send({ success: true, data: list });
    } catch {
      return reply.send({ success: true, data: [] });
    }
  });

  fastify.post('/api/v1/admin/bookings-center/presets', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { name, filters } = (req.body as any) || {};
    if (!name) return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'Preset name required' } });
    try {
      const created = await (prisma as any).adminSavedFilterPreset.create({
        data: {
          module: 'BOOKINGS',
          name,
          filters: filters || {},
          createdById: (req as any).user?.userId || null,
          createdByName: getActorName(req),
        },
      });
      return reply.status(201).send({ success: true, data: created });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ----------------------------------------------------
  // 14. Redo Job, Escalate to Dispute, Mark Paid (with idempotency)
  // ----------------------------------------------------
  fastify.post('/api/v1/admin/bookings-center/:id/redo', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const { reason } = (req.body as any) || {};
    if (!reason || reason.length < 3) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'Reason is mandatory' } });
    }
    const prisma = getPrisma(req);
    const actorName = getActorName(req);
    try {
      const orig = await prisma.booking.findUnique({ where: { id }, include: { bookingItems: true } });
      if (!orig) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Booking not found' } });
      const redoRef = `REDO-${orig.bookingReference}`;
      const redo = await prisma.booking.create({
        data: {
          bookingReference: redoRef.substring(0, 20),
          customerId: orig.customerId,
          addressId: orig.addressId,
          status: 'CREATED',
          scheduledStartTime: new Date(Date.now() + 86400000),
          scheduledEndTime: new Date(Date.now() + 90000000),
          subtotalPaise: BigInt(0),
          taxPaise: BigInt(0),
          totalPaise: BigInt(0),
          source: 'ADMIN_REDO',
        } as any,
      });
      await (prisma as any).auditLog?.create?.({
        data: { actorId: (req as any).user?.userId, action: 'BOOKING_REDO_CREATED', entityType: 'Booking', entityId: redo.id, reason, newState: { originalBookingId: id, actorName } },
      }).catch(() => {});
      return reply.status(201).send({ success: true, data: redo, message: 'Redo job created' });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/bookings-center/:id/escalate', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const { reason, category = 'QUALITY' } = (req.body as any) || {};
    if (!reason || reason.length < 3) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'Reason is mandatory' } });
    }
    const prisma = getPrisma(req);
    try {
      const dispute = await (prisma as any).supportDispute?.create?.({
        data: {
          bookingId: id,
          category,
          description: reason,
          status: 'OPEN',
          priority: 'HIGH',
        },
      });
      await (prisma as any).auditLog?.create?.({
        data: { actorId: (req as any).user?.userId, action: 'BOOKING_ESCALATED_DISPUTE', entityType: 'Booking', entityId: id, reason, newState: { disputeId: dispute?.id } },
      }).catch(() => {});
      return reply.status(201).send({ success: true, data: dispute, message: 'Escalated to dispute' });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/bookings-center/:id/mark-paid', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    if (await moneyApprovalDenied(req, reply)) return reply;
    const { reason, idempotencyKey } = (req.body as any) || {};
    if (!reason || reason.length < 3) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'Reason is mandatory' } });
    }
    const prisma = getPrisma(req);
    try {
      const upi = await bookingUsedUpi(prisma, id);
      if (upi) return reply.status(400).send({ success: false, error: { code: 'USE_UPI_CONFIRM', message: 'UPI (YouPI) payments are confirmed only with the UTR and amount, under UPI pilot.' } });
      // Only the newest payment still waiting (created or authorized) can be marked paid: never a failed or refunded one.
      // The replay key is saved in the same step, so a refused first try does not use the key up.
      const outcome: string = await prisma.$transaction(async (tx) => {
        if (idempotencyKey) {
          const seen = await (tx as any).moneyIdempotencyKey?.findUnique?.({ where: { idempotencyKey } });
          if (seen) return 'REPLAY';
        }
        const waiting = await (tx as any).payment.findFirst({
          where: { bookingId: id, status: { in: ['CREATED', 'AUTHORIZED'] }, NOT: { gatewayOrderId: { startsWith: 'youpi_' } } },
          orderBy: { createdAt: 'desc' },
        });
        if (!waiting) return 'NOTHING';
        if (waiting.gateway === 'RAZORPAY' && waiting.gatewayOrderId) return 'GATEWAY';
        const marked = await (tx as any).payment.updateMany({ where: { id: waiting.id, status: waiting.status }, data: { status: 'CAPTURED' } });
        if (marked.count === 0) return 'NOTHING';
        if (idempotencyKey) await (tx as any).moneyIdempotencyKey?.create?.({ data: { idempotencyKey, entityType: 'BOOKING_MARK_PAID', entityId: id } });
        return 'MARKED';
      });
      if (outcome === 'REPLAY') return reply.send({ success: true, note: 'Idempotent replay: booking already marked paid' });
      if (outcome === 'GATEWAY') {
        return reply.status(400).send({ success: false, error: { code: 'USE_VERIFY_GATEWAY', message: 'This is an online payment. Use Verify with Gateway in Money Hub; it is marked paid only if the gateway has the money.' } });
      }
      if (outcome === 'NOTHING') {
        return reply.status(409).send({ success: false, error: { code: 'NOTHING_TO_MARK_PAID', message: 'This booking has no waiting payment to mark as paid.' } });
      }
      await (prisma as any).auditLog?.create?.({
        data: { actorId: (req as any).user?.userId, action: 'BOOKING_MARKED_PAID', entityType: 'Booking', entityId: id, reason, newState: { idempotencyKey } },
      }).catch(() => {});
      return reply.send({ success: true, message: 'Booking payment marked as paid' });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });
}
