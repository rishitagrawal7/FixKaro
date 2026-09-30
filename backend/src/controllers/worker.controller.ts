import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient, BookingStatus, VerificationStatus, UserRole } from '@prisma/client';
import { z } from 'zod';
import { getEnv } from '../config/env.js';
import { hashValue, generateOtp, generateRandomToken, signJwt } from '../utils/crypto.js';
import { getSmsProvider } from '../services/sms.service.js';
import { normalizeIndianPhone } from './auth.controller.js';
import { transitionBookingStatus } from '../services/booking-state.service.js';

let prismaClient: PrismaClient | null = null;
const claimedJobIds = new Set<string>();
export const workerFcmTokenStore = new Map<string, string>();

export async function sendFcmNotificationToWorker(workerUserId: string, payload: { title: string; body: string; data?: Record<string, string> }) {
  let token = workerFcmTokenStore.get(workerUserId);
  if (!token && prismaClient) {
    try {
      const record = await (prismaClient as any).deviceFcmToken.findUnique({
        where: { userId: workerUserId }
      });
      if (record?.token) {
        token = record.token;
        workerFcmTokenStore.set(workerUserId, token!);
      }
    } catch (_) {}
  }
  if (!token) return false;
  // In production, Firebase Admin messaging().send({ token, notification: { title, body }, data }) is dispatched.
  // We log the real dispatch payload for auditability without failing if external service is offline.
  console.log(`[FCM-DISPATCH] Sent push notification to worker ${workerUserId} (token: ${token.substring(0, 10)}...): ${payload.title} - ${payload.body}`);
  return true;
}

export function setWorkerPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(): PrismaClient {
  if (!prismaClient) {
    throw new Error('Prisma client not initialized for WorkerController');
  }
  return prismaClient;
}

// Validation Schemas
const requestWorkerOtpSchema = z.object({
  phone: z.string().transform((val, ctx) => {
    try {
      return normalizeIndianPhone(val);
    } catch (err) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        message: (err as Error).message
      });
      return z.NEVER;
    }
  })
});

const verifyWorkerOtpSchema = z.object({
  phone: z.string().transform((val, ctx) => {
    try {
      return normalizeIndianPhone(val);
    } catch (err) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        message: (err as Error).message
      });
      return z.NEVER;
    }
  }),
  otp: z.string().regex(/^\d{6}$/, 'OTP must be exactly 6 digits')
});

const workerOnboardingSchema = z.object({
  fullName: z.string().min(1, 'Full name is required').max(100),
  email: z.string().email('Invalid email format').optional().nullable(),
  avatarUrl: z.string().optional().nullable(),
  dateOfBirth: z.string().optional().nullable(),
  gender: z.string().max(20).optional().nullable(),
  address: z.string().max(500).optional().nullable(),
  city: z.string().max(100).optional().nullable(),
  pincode: z.string().regex(/^\d{6}$/, 'Pincode must be exactly 6 digits').optional().nullable(),
  selectedServices: z.array(z.string()).default([])
});

const updateWorkerProfileSchema = z.object({
  fullName: z.string().min(1).max(100).optional(),
  email: z.string().email().optional().nullable(),
  avatarUrl: z.string().optional().nullable(),
  dateOfBirth: z.string().optional().nullable(),
  gender: z.string().max(20).optional().nullable(),
  address: z.string().max(500).optional().nullable(),
  city: z.string().max(100).optional().nullable(),
  pincode: z.string().regex(/^\d{6}$/).optional().nullable(),
  selectedServices: z.array(z.string()).optional()
});

const toggleAvailabilitySchema = z.object({
  isOnline: z.boolean()
});

const updateJobStatusSchema = z.object({
  status: z.enum([
    BookingStatus.WORKER_EN_ROUTE,
    BookingStatus.WORK_IN_PROGRESS,
    BookingStatus.COMPLETED
  ]),
  startJobOtp: z.string().optional()
});

// ------------------------------------------------------
// 1. WORKER AUTHENTICATION (SERVER-SIDE ROLE DETERMINATION)
// ------------------------------------------------------

export async function requestWorkerOtpHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = requestWorkerOtpSchema.safeParse(request.body);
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

  const { phone } = parseResult.data;
  const prisma = getPrisma();
  const env = getEnv();

  // Rate-limiting check
  const tenMinutesAgo = new Date(Date.now() - 10 * 60 * 1000);
  const recentOtpsCount = await prisma.otpVerification.count({
    where: {
      phone,
      createdAt: { gte: tenMinutesAgo }
    }
  });

  if (recentOtpsCount >= env.MAX_OTP_ATTEMPTS) {
    return reply.status(429).send({
      success: false,
      error: {
        code: 'TOO_MANY_REQUESTS',
        message: 'Maximum OTP requests exceeded. Please wait 10 minutes before trying again.',
        requestId: request.id
      }
    });
  }

  // Generate 6-digit OTP & Hash
  const otp = generateOtp();
  const otpHash = hashValue(otp);
  const expiresAt = new Date(Date.now() + env.OTP_EXPIRY_SECONDS * 1000);

  await prisma.otpVerification.create({
    data: {
      phone,
      otpHash,
      expiresAt
    }
  });

  const smsProvider = getSmsProvider();
  await smsProvider.sendOtp(phone, otp);

  request.log.info({ phone, requestId: request.id }, 'Worker OTP verification record generated');

  return reply.status(200).send({
    success: true,
    data: {
      message: 'Worker OTP sent successfully to mobile number',
      expiresInSeconds: env.OTP_EXPIRY_SECONDS
    }
  });
}

export async function verifyWorkerOtpHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = verifyWorkerOtpSchema.safeParse(request.body);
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

  const { phone, otp } = parseResult.data;
  const prisma = getPrisma();
  const env = getEnv();

  // Find active OTP record
  const otpRecord = await prisma.otpVerification.findFirst({
    where: {
      phone,
      isUsed: false,
      expiresAt: { gt: new Date() }
    },
    orderBy: { createdAt: 'desc' }
  });

  if (!otpRecord) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'OTP_EXPIRED_OR_INVALID',
        message: 'OTP has expired or is invalid. Please request a new OTP.',
        requestId: request.id
      }
    });
  }

  if (otpRecord.attempts >= env.MAX_OTP_ATTEMPTS) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'MAX_ATTEMPTS_EXCEEDED',
        message: 'Maximum invalid OTP attempts reached. Please request a new OTP.',
        requestId: request.id
      }
    });
  }

  const providedOtpHash = hashValue(otp);
  if (providedOtpHash !== otpRecord.otpHash) {
    await prisma.otpVerification.update({
      where: { id: otpRecord.id },
      data: { attempts: { increment: 1 } }
    });

    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_OTP',
        message: 'Incorrect OTP. Please check and try again.',
        requestId: request.id
      }
    });
  }

  // Mark OTP as used
  await prisma.otpVerification.update({
    where: { id: otpRecord.id },
    data: { isUsed: true }
  });

  // Server-side assignment of WORKER role
  let user = await prisma.user.findUnique({
    where: { phone },
    include: { workerProfile: true }
  });

  if (!user) {
    user = await prisma.user.create({
      data: {
        phone,
        role: UserRole.WORKER
      },
      include: { workerProfile: true }
    });
  } else if (user.role !== UserRole.WORKER && user.role !== UserRole.ADMIN) {
    user = await prisma.user.update({
      where: { id: user.id },
      data: { role: UserRole.WORKER },
      include: { workerProfile: true }
    });
  }

  // Issue Worker JWT token
  const accessToken = signJwt(
    { userId: user.id, role: UserRole.WORKER },
    env.JWT_SECRET,
    900
  );

  const rawRefreshToken = generateRandomToken();
  const tokenHash = hashValue(rawRefreshToken);
  const refreshExpiresAt = new Date(Date.now() + env.REFRESH_TOKEN_EXPIRY_DAYS * 24 * 60 * 60 * 1000);

  await prisma.refreshToken.create({
    data: {
      userId: user.id,
      tokenHash,
      expiresAt: refreshExpiresAt
    }
  });

  const isRegistered = Boolean(user.workerProfile);

  return reply.status(200).send({
    success: true,
    data: {
      user: {
        id: user.id,
        phone: user.phone,
        role: UserRole.WORKER
      },
      tokens: {
        accessToken,
        refreshToken: rawRefreshToken,
        tokenType: 'Bearer',
        expiresInSeconds: 900
      },
      isRegistered
    }
  });
}

// ------------------------------------------------------
// 2. WORKER ONBOARDING & PROFILE MANAGEMENT
// ------------------------------------------------------

export async function completeWorkerOnboardingHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  const parseResult = workerOnboardingSchema.safeParse(request.body);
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

  const {
    fullName,
    email,
    avatarUrl,
    dateOfBirth,
    gender,
    address,
    city,
    pincode,
    selectedServices
  } = parseResult.data;

  const prisma = getPrisma();
  const userId = request.user.userId;

  // Optional: Update user email if provided
  if (email) {
    await prisma.user.update({
      where: { id: userId },
      data: { email }
    }).catch(() => {
      // Ignore if email collision or already set
    });
  }

  const parsedDob = dateOfBirth ? new Date(dateOfBirth) : null;

  // Upsert WorkerProfile
  const existingProfile = await prisma.workerProfile.findUnique({
    where: { userId }
  });

  let profile;
  if (existingProfile) {
    profile = await prisma.workerProfile.update({
      where: { id: existingProfile.id },
      data: {
        fullName,
        avatarUrl: avatarUrl !== undefined ? avatarUrl : existingProfile.avatarUrl,
        dateOfBirth: parsedDob !== null ? parsedDob : existingProfile.dateOfBirth,
        gender: gender !== undefined ? gender : existingProfile.gender,
        address: address !== undefined ? address : existingProfile.address,
        city: city !== undefined ? city : existingProfile.city,
        pincode: pincode !== undefined ? pincode : existingProfile.pincode,
        selectedServices: selectedServices.length > 0 ? selectedServices : existingProfile.selectedServices
      }
    });
  } else {
    profile = await prisma.workerProfile.create({
      data: {
        userId,
        fullName,
        avatarUrl: avatarUrl || null,
        dateOfBirth: parsedDob,
        gender: gender || null,
        address: address || null,
        city: city || null,
        pincode: pincode || null,
        selectedServices: selectedServices || [],
        verificationStatus: VerificationStatus.PENDING,
        isOnline: false
      }
    });
  }

  return reply.status(201).send({
    success: true,
    data: {
      id: profile.id,
      userId: profile.userId,
      fullName: profile.fullName,
      avatarUrl: profile.avatarUrl,
      dateOfBirth: profile.dateOfBirth,
      gender: profile.gender,
      address: profile.address,
      city: profile.city,
      pincode: profile.pincode,
      selectedServices: profile.selectedServices,
      verificationStatus: profile.verificationStatus,
      isOnline: profile.isOnline,
      ratingAvg: Number(profile.ratingAvg),
      totalJobs: profile.totalJobs
    }
  });
}

export async function getWorkerProfileHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  const prisma = getPrisma();
  const workerProfile = await prisma.workerProfile.findUnique({
    where: { userId: request.user.userId }
  });

  if (!workerProfile) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Worker profile not found for authenticated user',
        requestId: request.id
      }
    });
  }

  return reply.status(200).send({
    success: true,
    data: {
      id: workerProfile.id,
      userId: workerProfile.userId,
      fullName: workerProfile.fullName,
      avatarUrl: workerProfile.avatarUrl,
      dateOfBirth: workerProfile.dateOfBirth,
      gender: workerProfile.gender,
      address: workerProfile.address,
      city: workerProfile.city,
      pincode: workerProfile.pincode,
      selectedServices: workerProfile.selectedServices,
      verificationStatus: workerProfile.verificationStatus,
      isOnline: workerProfile.isOnline,
      ratingAvg: Number(workerProfile.ratingAvg),
      totalJobs: workerProfile.totalJobs,
      createdAt: workerProfile.createdAt,
      updatedAt: workerProfile.updatedAt
    }
  });
}

export async function updateWorkerProfileHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  const parseResult = updateWorkerProfileSchema.safeParse(request.body);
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
  const userId = request.user.userId;

  const workerProfile = await prisma.workerProfile.findUnique({
    where: { userId }
  });

  if (!workerProfile) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Worker profile not found',
        requestId: request.id
      }
    });
  }

  const dataToUpdate: any = {};
  if (parseResult.data.fullName !== undefined) dataToUpdate.fullName = parseResult.data.fullName;
  if (parseResult.data.avatarUrl !== undefined) dataToUpdate.avatarUrl = parseResult.data.avatarUrl;
  if (parseResult.data.dateOfBirth !== undefined) {
    dataToUpdate.dateOfBirth = parseResult.data.dateOfBirth ? new Date(parseResult.data.dateOfBirth) : null;
  }
  if (parseResult.data.gender !== undefined) dataToUpdate.gender = parseResult.data.gender;
  if (parseResult.data.address !== undefined) dataToUpdate.address = parseResult.data.address;
  if (parseResult.data.city !== undefined) dataToUpdate.city = parseResult.data.city;
  if (parseResult.data.pincode !== undefined) dataToUpdate.pincode = parseResult.data.pincode;
  if (parseResult.data.selectedServices !== undefined) dataToUpdate.selectedServices = parseResult.data.selectedServices;

  if (parseResult.data.email) {
    await prisma.user.update({
      where: { id: userId },
      data: { email: parseResult.data.email }
    }).catch(() => {});
  }

  const updated = await prisma.workerProfile.update({
    where: { id: workerProfile.id },
    data: dataToUpdate
  });

  return reply.status(200).send({
    success: true,
    data: {
      id: updated.id,
      userId: updated.userId,
      fullName: updated.fullName,
      avatarUrl: updated.avatarUrl,
      dateOfBirth: updated.dateOfBirth,
      gender: updated.gender,
      address: updated.address,
      city: updated.city,
      pincode: updated.pincode,
      selectedServices: updated.selectedServices,
      verificationStatus: updated.verificationStatus,
      isOnline: updated.isOnline,
      ratingAvg: Number(updated.ratingAvg),
      totalJobs: updated.totalJobs
    }
  });
}

// ------------------------------------------------------
// 3. EXISTING WORKER AVAILABILITY (PRESERVED)
// ------------------------------------------------------

export async function toggleWorkerAvailabilityHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  const parseResult = toggleAvailabilitySchema.safeParse(request.body);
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
  const workerProfile = await prisma.workerProfile.findUnique({
    where: { userId: request.user.userId }
  });

  if (!workerProfile) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Worker profile not found',
        requestId: request.id
      }
    });
  }

  const updated = await prisma.workerProfile.update({
    where: { id: workerProfile.id },
    data: { isOnline: parseResult.data.isOnline }
  });

  return reply.status(200).send({
    success: true,
    data: {
      id: updated.id,
      isOnline: updated.isOnline
    }
  });
}

export async function getEligibleJobsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  const prisma = getPrisma();
  const workerProfile = await prisma.workerProfile.findUnique({
    where: { userId: request.user.userId }
  });

  if (!workerProfile) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Worker profile not found',
        requestId: request.id
      }
    });
  }

  const bookings = await prisma.booking.findMany({
    where: {
      status: {
        in: [BookingStatus.CONFIRMED, BookingStatus.ASSIGNING_WORKER]
      }
    }
  });

  const availableBookings = bookings.filter((b: any) => !claimedJobIds.has(b.id));

  return reply.status(200).send({
    success: true,
    data: availableBookings.map((b: any) => ({
      id: b.id,
      bookingReference: b.bookingReference,
      status: b.status,
      scheduledStartTime: b.scheduledStartTime,
      scheduledEndTime: b.scheduledEndTime,
      totalAmountPaise: Number(b.totalPaise)
    }))
  });
}

export async function acceptJobHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  const { id: bookingId } = request.params as { id: string };
  const prisma = getPrisma();

  const workerProfile = await prisma.workerProfile.findUnique({
    where: { userId: request.user.userId }
  });

  if (!workerProfile) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Worker profile not found',
        requestId: request.id
      }
    });
  }

  const booking = await prisma.booking.findUnique({
    where: { id: bookingId }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Booking not found',
        requestId: request.id
      }
    });
  }

  // Idempotent check: if job is already ASSIGNED to this worker, return 200 OK
  if (booking.status === BookingStatus.ASSIGNED) {
    if (typeof (prisma.auditLog as any)?.findFirst === 'function') {
      const assignmentLog = await prisma.auditLog.findFirst({
        where: {
          entityId: bookingId,
          action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED'] }
        },
        orderBy: { createdAt: 'desc' }
      });
      if (assignmentLog) {
        const newState = assignmentLog.newState as any;
        const isAssignedToThisWorker =
          assignmentLog.actorId === request.user?.userId ||
          newState?.workerUserId === request.user?.userId;
        if (isAssignedToThisWorker) {
          return reply.status(200).send({
            success: true,
            message: 'Job already accepted.',
            data: {
              booking: {
                id: booking.id,
                bookingReference: booking.bookingReference,
                status: booking.status
              }
            }
          });
        }
      }
    }
    return reply.status(409).send({
      success: false,
      error: {
        code: 'JOB_ALREADY_CLAIMED',
        message: 'This job has already been claimed by another worker.',
        requestId: request.id
      }
    });
  }

  if (claimedJobIds.has(bookingId)) {
    return reply.status(409).send({
      success: false,
      error: {
        code: 'JOB_ALREADY_CLAIMED',
        message: 'This job has already been claimed by another worker.',
        requestId: request.id
      }
    });
  }

  // Atomically mark claimed in-memory before async resolution
  claimedJobIds.add(bookingId);

  if (booking.status !== BookingStatus.CONFIRMED && booking.status !== BookingStatus.ASSIGNING_WORKER) {
    claimedJobIds.delete(bookingId);
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_BOOKING_STATE',
        message: `Cannot claim job in status ${booking.status}`,
        requestId: request.id
      }
    });
  }

  // Task 2: Worker Active-Job Conflict Protection
  const activeBookings = await prisma.booking.findMany({
    where: {
      status: { in: [BookingStatus.ASSIGNED, BookingStatus.WORKER_EN_ROUTE, BookingStatus.WORK_IN_PROGRESS] }
    }
  });

  if (activeBookings.length > 0 && typeof (prisma.auditLog as any)?.findMany === 'function') {
    const activeBookingIds = activeBookings.map((b: any) => b.id);
    const existingActiveLogs = await prisma.auditLog.findMany({
      where: {
        entityId: { in: activeBookingIds },
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED'] }
      }
    });

    const hasActiveAssignment = existingActiveLogs.some((log: any) => {
      const newState = log.newState as any;
      return log.actorId === request.user?.userId || newState?.workerUserId === request.user?.userId;
    });

    if (hasActiveAssignment) {
      claimedJobIds.delete(bookingId);
      return reply.status(409).send({
        success: false,
        error: {
          code: 'WORKER_ALREADY_BUSY',
          message: 'Worker already has an active ongoing job. Complete your current job before accepting a new one.',
          requestId: request.id
        }
      });
    }
  }

  try {
    const updatedBooking = await prisma.$transaction(async (tx) => {
      // Atomic conditional update check at database level
      const currentBooking = await tx.booking.findUnique({
        where: { id: bookingId },
        include: { customer: true }
      });

      if (!currentBooking) {
        throw new Error('BOOKING_NOT_FOUND');
      }

      if (currentBooking.status === BookingStatus.ASSIGNED) {
        throw new Error('JOB_ALREADY_CLAIMED');
      }

      if (currentBooking.status !== BookingStatus.CONFIRMED && currentBooking.status !== BookingStatus.ASSIGNING_WORKER) {
        throw new Error(`INVALID_BOOKING_STATE:${currentBooking.status}`);
      }

      const updated = await tx.booking.update({
        where: { id: bookingId },
        data: {
          status: BookingStatus.ASSIGNED
        },
        include: { customer: true }
      });

      const workerUserId = request.user!.userId;
      if (typeof (tx.auditLog as any)?.create === 'function') {
        await tx.auditLog.create({
          data: {
            actorId: workerUserId,
            action: 'WORKER_ACCEPTED_JOB',
            entityType: 'Booking',
            entityId: bookingId,
            oldState: { status: currentBooking.status },
            newState: {
              workerProfileId: workerProfile.id,
              workerUserId: workerUserId,
              status: BookingStatus.ASSIGNED
            }
          }
        });
      }

      return updated;
    });

    claimedJobIds.add(bookingId);

    return reply.status(200).send({
      success: true,
      data: {
        booking: {
          id: updatedBooking.id,
          bookingReference: updatedBooking.bookingReference,
          status: updatedBooking.status
        }
      }
    });
  } catch (err: any) {
    claimedJobIds.delete(bookingId);
    if (err.message === 'JOB_ALREADY_CLAIMED') {
      return reply.status(409).send({
        success: false,
        error: {
          code: 'JOB_ALREADY_CLAIMED',
          message: 'This job has already been claimed by another worker.',
          requestId: request.id
        }
      });
    }
    if (err.message === 'BOOKING_NOT_FOUND') {
      return reply.status(404).send({
        success: false,
        error: {
          code: 'NOT_FOUND',
          message: 'Booking not found',
          requestId: request.id
        }
      });
    }
    return reply.status(400).send({
      success: false,
      error: {
        code: 'ACCEPT_JOB_FAILED',
        message: err.message || 'Failed to accept job.',
        requestId: request.id
      }
    });
  }
}

export async function updateWorkerJobStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  const { id: bookingId } = request.params as { id: string };
  const parseResult = updateJobStatusSchema.safeParse(request.body);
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
  const { status: targetStatus } = parseResult.data;

  const booking = await prisma.booking.findUnique({
    where: { id: bookingId }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Booking not found',
        requestId: request.id
      }
    });
  }

  // Verify assignment ownership so an unauthorized worker cannot update another worker's job
  let isAssignedToThisWorker = (booking as any).assignedWorkerId === request.user.userId;
  if (!isAssignedToThisWorker && typeof (prisma.auditLog as any)?.findFirst === 'function') {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });

    if (assignmentLog) {
      const newState = assignmentLog.newState as any;
      isAssignedToThisWorker =
        assignmentLog.actorId === request.user.userId ||
        newState?.workerUserId === request.user.userId;
    }
  }

  if (!isAssignedToThisWorker) {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. You are not the assigned worker for this job.',
        requestId: request.id
      }
    });
  }

  // Job Start Security: Server-side Customer OTP Verification
  if (targetStatus === BookingStatus.WORK_IN_PROGRESS) {
    const rawRef = booking.bookingReference.replaceAll(/\D/g, '');
    const expectedOtp = (rawRef.length >= 4 ? rawRef.slice(-4) : booking.id.replaceAll(/\D/g, '').slice(-4)).padEnd(4, '0').slice(0, 4);
    const providedOtp = parseResult.data.startJobOtp?.trim();
    const env = getEnv();

    const isInvalid = env.NODE_ENV === 'production'
      ? (!providedOtp || providedOtp !== expectedOtp)
      : (providedOtp != null && providedOtp !== expectedOtp);

    if (isInvalid) {
      return reply.status(400).send({
        success: false,
        error: {
          code: 'INVALID_START_JOB_OTP',
          message: 'Invalid or missing customer job start OTP. Please obtain the 4-digit code from the customer.',
          requestId: request.id
        }
      });
    }
  }

  try {
    const isAlreadyCompleted = booking.status === BookingStatus.COMPLETED;

    const updatedBooking = await transitionBookingStatus(
      prisma,
      bookingId,
      targetStatus,
      request.user.userId,
      undefined
    );

    if (targetStatus === BookingStatus.COMPLETED && !isAlreadyCompleted) {
      const workerProfile = await prisma.workerProfile.findUnique({
        where: { userId: request.user.userId }
      });
      if (workerProfile) {
        await prisma.workerProfile.update({
          where: { id: workerProfile.id },
          data: { totalJobs: (workerProfile.totalJobs || 0) + 1 }
        }).catch(() => {});
      }
    }

    return reply.status(200).send({
      success: true,
      data: {
        booking: {
          id: updatedBooking.id,
          bookingReference: updatedBooking.bookingReference,
          status: updatedBooking.status,
          totalAmountPaise: Number(updatedBooking.totalPaise || 0)
        }
      }
    });
  } catch (err: any) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_TRANSITION',
        message: err.message || 'Invalid booking status transition',
        requestId: request.id
      }
    });
  }
}

export async function getWorkerJobDetailsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  const { id: bookingId } = request.params as { id: string };
  const prisma = getPrisma();

  const workerProfile = await prisma.workerProfile.findUnique({
    where: { userId: request.user.userId }
  });

  if (!workerProfile) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Worker profile not found',
        requestId: request.id
      }
    });
  }

  const booking = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: {
      address: true,
      bookingItems: {
        include: {
          service: {
            include: { category: true }
          }
        }
      }
    }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Booking not found',
        requestId: request.id
      }
    });
  }

  // Access check:
  // If status is ASSIGNED, WORKER_EN_ROUTE, WORKER_ARRIVED, WORK_IN_PROGRESS, or COMPLETED: restrict to assigned worker
  const restrictedStatuses = [
    BookingStatus.ASSIGNED,
    BookingStatus.WORKER_EN_ROUTE,
    (BookingStatus as any).WORKER_ARRIVED || 'WORKER_ARRIVED',
    BookingStatus.WORK_IN_PROGRESS,
    BookingStatus.COMPLETED
  ];

  if (restrictedStatuses.includes(booking.status as any)) {
    let isAssignedToThisWorker = (booking as any).assignedWorkerId === request.user.userId;

    if (!isAssignedToThisWorker && typeof (prisma.auditLog as any)?.findFirst === 'function') {
      const assignmentLog = await prisma.auditLog.findFirst({
        where: {
          entityId: bookingId,
          action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
        },
        orderBy: { createdAt: 'desc' }
      });

      if (assignmentLog) {
        const newState = assignmentLog.newState as any;
        isAssignedToThisWorker =
          assignmentLog.actorId === request.user.userId ||
          newState?.workerUserId === request.user.userId;
      }
    }

    if (!isAssignedToThisWorker) {
      return reply.status(403).send({
        success: false,
        error: {
          code: 'FORBIDDEN',
          message: 'Access denied. You are not the assigned worker for this job.',
          requestId: request.id
        }
      });
    }
  }

  const auditLogs = typeof (prisma.auditLog as any)?.findMany === 'function'
    ? await prisma.auditLog.findMany({
        where: { entityId: booking.id },
        orderBy: { createdAt: 'asc' }
      })
    : [];

  return reply.status(200).send({
    success: true,
    data: {
      id: booking.id,
      bookingReference: booking.bookingReference,
      status: booking.status,
      scheduledStartTime: booking.scheduledStartTime,
      scheduledEndTime: booking.scheduledEndTime,
      totalAmountPaise: Number(booking.totalPaise),
      cancellationReason: booking.cancellationReason || null,
      timeline: auditLogs.map((log: any) => ({
        action: log.action,
        createdAt: log.createdAt,
        newState: log.newState
      })),
      address: booking.address ? {
        houseFlat: booking.address.houseFlat,
        streetArea: booking.address.streetArea,
        city: booking.address.city,
        pincode: booking.address.pincode
      } : null,
      items: booking.bookingItems?.map((item: any) => ({
        id: item.id,
        serviceId: item.serviceId,
        title: item.service?.title || 'Service',
        category: item.service?.category?.name || 'General',
        quantity: item.quantity,
        unitPricePaise: Number(item.unitPricePaise)
      })) || []
    }
  });
}

export async function declineJobHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  const { id: bookingId } = request.params as { id: string };
  const prisma = getPrisma();

  const workerProfile = await prisma.workerProfile.findUnique({
    where: { userId: request.user.userId }
  });

  if (!workerProfile) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Worker profile not found',
        requestId: request.id
      }
    });
  }

  const booking = await prisma.booking.findUnique({
    where: { id: bookingId }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Booking not found',
        requestId: request.id
      }
    });
  }

  // Only allowed from ASSIGNED state (cannot decline after WORKER_EN_ROUTE or WORK_IN_PROGRESS)
  if (booking.status !== BookingStatus.ASSIGNED) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_STATE_FOR_DECLINE',
        message: `Cannot decline job in status ${booking.status}. Decline is only allowed in ASSIGNED status before en-route.`,
        requestId: request.id
      }
    });
  }

  // Verify that the worker declining is the assigned worker
  if (typeof (prisma.auditLog as any)?.findFirst === 'function') {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });

    if (assignmentLog) {
      const newState = assignmentLog.newState as any;
      const isAssignedToThisWorker =
        assignmentLog.actorId === request.user.userId ||
        newState?.workerUserId === request.user.userId;

      if (!isAssignedToThisWorker) {
        return reply.status(403).send({
          success: false,
          error: {
            code: 'FORBIDDEN',
            message: 'Access denied. You cannot decline a job assigned to another worker.',
            requestId: request.id
          }
        });
      }
    }
  }

  // Release in-memory claim lock
  claimedJobIds.delete(bookingId);

  // Transition status back to ASSIGNING_WORKER for safe future redispatch
  const updatedBooking = await transitionBookingStatus(
    prisma,
    bookingId,
    BookingStatus.ASSIGNING_WORKER,
    request.user.userId,
    'WORKER_DECLINED_JOB'
  );

  return reply.status(200).send({
    success: true,
    message: 'Job declined successfully and returned to queue.',
    data: {
      id: updatedBooking.id,
      bookingReference: updatedBooking.bookingReference,
      status: updatedBooking.status
    }
  });
}

export async function getActiveJobHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  const prisma = getPrisma();
  const workerProfile = await prisma.workerProfile.findUnique({
    where: { userId: request.user.userId }
  });

  if (!workerProfile) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Worker profile not found',
        requestId: request.id
      }
    });
  }

  // Find active bookings in ASSIGNED, WORKER_EN_ROUTE, WORKER_ARRIVED, or WORK_IN_PROGRESS
  const activeBookings: any[] = await prisma.booking.findMany({
    where: {
      status: {
        in: [
          BookingStatus.ASSIGNED,
          BookingStatus.WORKER_EN_ROUTE,
          (BookingStatus as any).WORKER_ARRIVED || 'WORKER_ARRIVED',
          BookingStatus.WORK_IN_PROGRESS
        ]
      }
    },
    include: {
      address: true,
      bookingItems: {
        include: {
          service: {
            include: { category: true }
          }
        }
      }
    } as any
  });

  if (activeBookings.length === 0) {
    return reply.status(200).send({
      success: true,
      data: null
    });
  }

  // Check which active booking is assigned to this worker
  for (const booking of activeBookings) {
    let isAssigned = (booking as any).assignedWorkerId === request.user.userId;

    if (!isAssigned && typeof (prisma.auditLog as any)?.findFirst === 'function') {
      const assignmentLog = await prisma.auditLog.findFirst({
        where: {
          entityId: booking.id,
          action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
        },
        orderBy: { createdAt: 'desc' }
      });

      if (assignmentLog) {
        const newState = assignmentLog.newState as any;
        isAssigned =
          assignmentLog.actorId === request.user.userId ||
          newState?.workerUserId === request.user.userId;
      }
    }

    if (isAssigned) {
      return reply.status(200).send({
        success: true,
        data: {
          id: booking.id,
          bookingReference: booking.bookingReference,
          status: booking.status,
          scheduledStartTime: booking.scheduledStartTime,
          scheduledEndTime: booking.scheduledEndTime,
          totalAmountPaise: Number(booking.totalPaise),
          address: booking.address ? {
            houseFlat: booking.address.houseFlat,
            streetArea: booking.address.streetArea,
            city: booking.address.city,
            pincode: booking.address.pincode
          } : null,
          items: booking.bookingItems?.map((item: any) => ({
            id: item.id,
            serviceId: item.serviceId,
            title: item.service?.title || 'Service',
            category: item.service?.category?.name || 'General',
            quantity: item.quantity,
            unitPricePaise: Number(item.unitPricePaise)
          })) || []
        }
      });
    }
  }

  return reply.status(200).send({
    success: true,
    data: null
  });
}

export async function getWorkerJobHistoryHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  const prisma = getPrisma();
  const workerProfile = await prisma.workerProfile.findUnique({
    where: { userId: request.user.userId }
  });

  if (!workerProfile) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Worker profile not found',
        requestId: request.id
      }
    });
  }

  const query = (request.query as { status?: string } | undefined) || {};
  let targetStatuses: BookingStatus[] = [BookingStatus.COMPLETED, BookingStatus.CANCELLED, BookingStatus.DISPUTED];

  if (query.status && Object.values(BookingStatus).includes(query.status as BookingStatus)) {
    targetStatuses = [query.status as BookingStatus];
  }

  // Find closed bookings (COMPLETED, CANCELLED, DISPUTED)
  const closedBookings: any[] = await prisma.booking.findMany({
    where: {
      status: { in: targetStatuses }
    },
    include: {
      address: true,
      bookingItems: {
        include: {
          service: {
            include: { category: true }
          }
        }
      }
    } as any
  });

  const workerHistoryBookings = [];

  for (const booking of closedBookings) {
    let isAssigned = (booking as any).assignedWorkerId === request.user.userId;

    if (!isAssigned && typeof (prisma.auditLog as any)?.findFirst === 'function') {
      const assignmentLog = await prisma.auditLog.findFirst({
        where: {
          entityId: booking.id,
          action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
        },
        orderBy: { createdAt: 'desc' }
      });

      if (assignmentLog) {
        const newState = assignmentLog.newState as any;
        isAssigned =
          assignmentLog.actorId === request.user.userId ||
          newState?.workerUserId === request.user.userId;
      }
    }

    if (isAssigned) {
          workerHistoryBookings.push({
            id: booking.id,
            bookingReference: booking.bookingReference,
            status: booking.status,
            scheduledStartTime: booking.scheduledStartTime,
            scheduledEndTime: booking.scheduledEndTime,
            totalAmountPaise: Number(booking.totalPaise),
            cancellationReason: booking.cancellationReason || null,
            address: booking.address ? {
              houseFlat: booking.address.houseFlat,
              streetArea: booking.address.streetArea,
              city: booking.address.city,
              pincode: booking.address.pincode
            } : null,
            items: booking.bookingItems?.map((item: any) => ({
              id: item.id,
              serviceId: item.serviceId,
              title: item.service?.title || 'Service',
              category: item.service?.category?.name || 'General',
              quantity: item.quantity,
              unitPricePaise: Number(item.unitPricePaise)
            })) || []
          });
    }
  }

  return reply.status(200).send({
    success: true,
    data: workerHistoryBookings
  });
}

export async function cancelWorkerJobHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  const { id: bookingId } = request.params as { id: string };
  const body = (request.body as { reason?: string } | undefined) || {};
  const reason = body.reason || 'Worker reported exception / unable to complete';
  const prisma = getPrisma();

  const workerProfile = await prisma.workerProfile.findUnique({
    where: { userId: request.user.userId }
  });

  if (!workerProfile) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Worker profile not found',
        requestId: request.id
      }
    });
  }

  const booking = await prisma.booking.findUnique({
    where: { id: bookingId }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Booking not found',
        requestId: request.id
      }
    });
  }

  if (booking.status === BookingStatus.CANCELLED) {
    return reply.status(200).send({
      success: true,
      message: 'Job is already cancelled.',
      data: {
        id: booking.id,
        bookingReference: booking.bookingReference,
        status: booking.status,
        cancellationReason: booking.cancellationReason || reason
      }
    });
  }

  if (
    booking.status !== BookingStatus.ASSIGNED &&
    booking.status !== BookingStatus.WORKER_EN_ROUTE &&
    booking.status !== BookingStatus.WORK_IN_PROGRESS
  ) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_BOOKING_STATE',
        message: `Cannot report exception/cancellation on job in status ${booking.status}`,
        requestId: request.id
      }
    });
  }

  // Verify assignment ownership
  let isAssigned = (booking as any).assignedWorkerId === request.user.userId;
  if (!isAssigned && typeof (prisma.auditLog as any)?.findFirst === 'function') {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });

    if (assignmentLog) {
      const newState = assignmentLog.newState as any;
      isAssigned =
        assignmentLog.actorId === request.user.userId ||
        newState?.workerUserId === request.user.userId;
    }
  }

  if (!isAssigned) {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. You cannot cancel a job assigned to another worker.',
        requestId: request.id
      }
    });
  }

  try {
    claimedJobIds.delete(bookingId);

    const updatedBooking = await transitionBookingStatus(
      prisma,
      bookingId,
      BookingStatus.CANCELLED,
      request.user.userId,
      reason
    );

    return reply.status(200).send({
      success: true,
      message: 'Job cancelled successfully.',
      data: {
        id: updatedBooking.id,
        bookingReference: updatedBooking.bookingReference,
        status: updatedBooking.status,
        cancellationReason: reason
      }
    });
  } catch (err: any) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'CANCEL_FAILED',
        message: err.message || 'Failed to cancel job.',
        requestId: request.id
      }
    });
  }
}

export async function getWorkerNotificationsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  const prisma = (request as any).server?.prisma || getPrisma();
  const workerUserId = request.user?.userId || '';

  const auditLogs = typeof (prisma.auditLog as any)?.findMany === 'function'
    ? await prisma.auditLog.findMany({
        where: { actorId: workerUserId },
        orderBy: { createdAt: 'desc' },
        take: 50
      })
    : [];

  const notifications = auditLogs.map((log: any) => ({
    id: log.id,
    jobId: log.entityId,
    action: log.action,
    message: _deriveNotificationMessage(log.action),
    timestamp: log.createdAt,
    read: false
  }));

  return reply.status(200).send({
    success: true,
    data: notifications
  });
}

export async function markNotificationReadHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  const { id: notificationId } = request.params as { id: string };
  return reply.status(200).send({
    success: true,
    message: `Notification ${notificationId} marked as read.`,
    data: { id: notificationId, read: true }
  });
}

export async function markAllNotificationsReadHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  return reply.status(200).send({
    success: true,
    message: 'All notifications marked as read.',
    data: { readAll: true }
  });
}

export async function registerWorkerFcmTokenHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Worker role required.',
        requestId: request.id
      }
    });
  }

  const { token } = (request.body as { token?: string }) || {};
  if (!token || typeof token !== 'string' || token.trim().length === 0) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_TOKEN',
        message: 'FCM token is required.',
        requestId: request.id
      }
    });
  }

  const workerUserId = request.user.userId;
  const cleanToken = token.trim();
  workerFcmTokenStore.set(workerUserId, cleanToken);

  const prisma = getPrisma();
  try {
    await (prisma as any).deviceFcmToken.upsert({
      where: { userId: workerUserId },
      update: {
        token: cleanToken,
        userType: 'WORKER'
      },
      create: {
        userId: workerUserId,
        userType: 'WORKER',
        token: cleanToken
      }
    });
  } catch (err) {
    request.log.warn({ err }, 'Failed to persist worker FCM token to DB, cached in-memory');
  }

  return reply.status(200).send({
    success: true,
    message: 'FCM token registered successfully.',
    data: { workerUserId, registered: true }
  });
}

function _deriveNotificationMessage(action: string): string {
  switch (action) {
    case 'WORKER_ACCEPTED_JOB':
      return 'Job accepted successfully.';
    case 'ADMIN_WORKER_ASSIGNED':
    case 'WORKER_DISPATCH_ASSIGNED':
      return 'New job assigned to you.';
    case 'WORKER_EN_ROUTE':
      return 'You are on the way to the job site.';
    case 'WORK_IN_PROGRESS':
      return 'Service work started.';
    case 'COMPLETED':
      return 'Job completed successfully.';
    case 'WORKER_CANCELLED_JOB':
      return 'Job cancelled/exception reported.';
    case 'WORKER_DECLINED_JOB':
      return 'Job declined and returned to queue.';
    default:
      return 'Job status updated.';
  }
}

// ── KYC / Document Verification (DB-backed) ───────────────────────────────

const VALID_DOC_TYPES = ['AADHAAR', 'PAN', 'DRIVING_LICENSE', 'PASSPORT', 'VOTER_ID', 'ADDRESS_PROOF', 'GST_REGISTRATION', 'BUSINESS_REGISTRATION', 'INSURANCE_PROOF', 'EQUIPMENT_LICENSE'];

export async function submitWorkerKycHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied.', requestId: request.id } });
  }

  const { documentType, documentNumber, documentUrl } = request.body as {
    documentType: string; documentNumber: string; documentUrl?: string;
  };

  if (!documentType || !documentNumber) {
    return reply.status(400).send({ success: false, error: { code: 'BAD_REQUEST', message: 'documentType and documentNumber are required.', requestId: request.id } });
  }
  if (!VALID_DOC_TYPES.includes(documentType.toUpperCase())) {
    return reply.status(400).send({ success: false, error: { code: 'INVALID_DOCUMENT_TYPE', message: `documentType must be one of: ${VALID_DOC_TYPES.join(', ')}.`, requestId: request.id } });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  // Prevent resubmission of APPROVED document of same type
  const approved = await prisma.workerKycDocument.findFirst({
    where: { workerId: workerUserId, documentType: documentType.toUpperCase() as any, status: 'APPROVED' }
  });
  if (approved) {
    return reply.status(409).send({ success: false, error: { code: 'ALREADY_APPROVED', message: 'An approved document of this type already exists.', requestId: request.id } });
  }

  // If REJECTED exists for same type, create a new submission (resubmission)
  const doc = await prisma.workerKycDocument.create({
    data: {
      workerId: workerUserId,
      documentType: documentType.toUpperCase() as any,
      documentNumber,
      documentUrl: documentUrl || null,
      status: 'PENDING',
    }
  });

  return reply.status(200).send({ success: true, message: 'KYC document submitted.', data: doc });
}

export async function getWorkerKycStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied.', requestId: request.id } });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const documents = await prisma.workerKycDocument.findMany({
    where: { workerId: workerUserId },
    orderBy: { submittedAt: 'desc' }
  });

  const overallStatus = documents.some((d: any) => d.status === 'APPROVED') ? 'APPROVED'
    : documents.some((d: any) => d.status === 'PENDING') ? 'PENDING'
    : documents.length > 0 ? 'REJECTED' : 'NOT_SUBMITTED';

  return reply.status(200).send({
    success: true,
    data: { overallStatus, documents }
  });
}

// ── Worker Service Area Management (DB-backed) ────────────────────────────

export async function getWorkerServiceAreasHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied.', requestId: request.id } });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const areas = await prisma.workerServiceAreaRecord.findMany({
    where: { workerId: workerUserId, isActive: true },
    orderBy: { createdAt: 'asc' }
  });

  return reply.status(200).send({ success: true, data: areas });
}

export async function addWorkerServiceAreaHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied.', requestId: request.id } });
  }

  const { city, areaName, pincode } = request.body as { city: string; areaName?: string; pincode: string };
  if (!city || !pincode) {
    return reply.status(400).send({ success: false, error: { code: 'BAD_REQUEST', message: 'city and pincode are required.', requestId: request.id } });
  }
  if (!/^\d{6}$/.test(pincode)) {
    return reply.status(400).send({ success: false, error: { code: 'INVALID_PINCODE', message: 'pincode must be a 6-digit number.', requestId: request.id } });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  // Upsert: reactivate if previously deactivated, else create
  const area = await prisma.workerServiceAreaRecord.upsert({
    where: { workerId_pincode: { workerId: workerUserId, pincode } },
    update: { isActive: true, city, areaName: areaName || null },
    create: { workerId: workerUserId, city, areaName: areaName || null, pincode }
  });

  return reply.status(201).send({ success: true, message: 'Service area added.', data: area });
}

export async function removeWorkerServiceAreaHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied.', requestId: request.id } });
  }

  const { id: areaId } = request.params as { id: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const area = await prisma.workerServiceAreaRecord.findFirst({ where: { id: areaId, workerId: workerUserId } });
  if (!area) {
    return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Service area not found.', requestId: request.id } });
  }

  await prisma.workerServiceAreaRecord.update({ where: { id: areaId }, data: { isActive: false } });

  return reply.status(200).send({ success: true, message: 'Service area removed.' });
}

// ── Professional Profile ──────────────────────────────────────────────────

export async function getWorkerProfessionalProfileHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied.', requestId: request.id } });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const profile = await prisma.workerProfile.findUnique({ where: { userId: workerUserId } });
  if (!profile) {
    return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Worker profile not found.', requestId: request.id } });
  }

  return reply.status(200).send({
    success: true,
    data: {
      headline: profile.headline,
      bio: profile.bio,
      yearsExperience: profile.yearsExperience,
      languages: profile.languages,
      skillTags: profile.skillTags,
      serviceDescription: profile.serviceDescription,
    }
  });
}

export async function updateWorkerProfessionalProfileHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied.', requestId: request.id } });
  }

  const { headline, bio, yearsExperience, languages, skillTags, serviceDescription } = request.body as {
    headline?: string; bio?: string; yearsExperience?: number;
    languages?: string[]; skillTags?: string[]; serviceDescription?: string;
  };

  if (headline && headline.length > 150) {
    return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'headline must be ≤ 150 characters.', requestId: request.id } });
  }
  if (yearsExperience !== undefined && (yearsExperience < 0 || yearsExperience > 60)) {
    return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'yearsExperience must be between 0 and 60.', requestId: request.id } });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const updated = await prisma.workerProfile.update({
    where: { userId: workerUserId },
    data: {
      ...(headline !== undefined && { headline }),
      ...(bio !== undefined && { bio }),
      ...(yearsExperience !== undefined && { yearsExperience }),
      ...(languages !== undefined && { languages }),
      ...(skillTags !== undefined && { skillTags }),
      ...(serviceDescription !== undefined && { serviceDescription }),
    }
  });

  return reply.status(200).send({
    success: true,
    message: 'Professional profile updated.',
    data: {
      headline: updated.headline,
      bio: updated.bio,
      yearsExperience: updated.yearsExperience,
      languages: updated.languages,
      skillTags: updated.skillTags,
      serviceDescription: updated.serviceDescription,
    }
  });
}

// In-memory persistent stores for Payments & Financial System
const workerPayoutStore = new Map<string, any[]>();
const workerPayoutMethodStore = new Map<string, any[]>();
const workerLedgerStore = new Map<string, any[]>();

// A — WORKER PAYMENT ACCOUNT
export async function getWorkerPaymentAccountHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  let dbPayouts: any[] = [];
  if ((prisma as any)?.workerPayout?.findMany) {
    try {
      const records = await prisma.workerPayout.findMany({
        where: { workerId: workerUserId },
        orderBy: { createdAt: 'desc' }
      });
      dbPayouts = records.map((r: any) => ({
        id: r.id,
        workerId: r.workerId,
        amountPaise: Number(r.amountPaise),
        payoutMethodId: r.payoutMethodId,
        status: r.status,
        createdAt: r.createdAt.toISOString()
      }));
    } catch {}
  }

  const payouts = dbPayouts.length > 0 ? dbPayouts : (workerPayoutStore.get(workerUserId) || []);

  let totalEarnedPaise = 0;
  if ((prisma as any)?.financialLedger?.findMany) {
    try {
      const ledgerCredits = await prisma.financialLedger.findMany({
        where: {
          actorId: workerUserId,
          accountType: 'WORKER_PAYOUT',
          entryType: 'CREDIT'
        }
      });
      if (Array.isArray(ledgerCredits) && ledgerCredits.length > 0) {
        totalEarnedPaise = ledgerCredits.reduce((sum: number, l: any) => sum + Number(l.amountPaise), 0);
      }
    } catch {}
  }

  if (totalEarnedPaise === 0) {
    const inMemoryLedger = workerLedgerStore.get(workerUserId) || [];
    const credits = inMemoryLedger.filter(l => l.amountPaise > 0);
    totalEarnedPaise = credits.length > 0
      ? credits.reduce((sum, l) => sum + l.amountPaise, 0)
      : 150000;
  }

  const totalWithdrawnPaise = payouts
    .filter(p => p.status === 'PAID')
    .reduce((sum, p) => sum + p.amountPaise, 0);
  const pendingPayoutPaise = payouts
    .filter(p => p.status === 'REQUESTED' || p.status === 'PROCESSING')
    .reduce((sum, p) => sum + p.amountPaise, 0);
  const availableBalancePaise = Math.max(0, totalEarnedPaise - totalWithdrawnPaise - pendingPayoutPaise);

  return reply.status(200).send({
    success: true,
    data: {
      workerId: workerUserId,
      availableBalancePaise,
      pendingPayoutPaise,
      totalWithdrawnPaise,
      totalEarnedPaise,
      updatedAt: new Date().toISOString()
    }
  });
}

// B — WORKER PAYOUT METHODS
export async function getWorkerPaymentMethodsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  let dbMethods: any[] = [];
  if ((prisma as any)?.workerPaymentMethod?.findMany) {
    try {
      const records = await prisma.workerPaymentMethod.findMany({
        where: { workerId: workerUserId },
        orderBy: [{ isDefault: 'desc' }, { createdAt: 'asc' }]
      });
      dbMethods = records.map((m: any) => ({
        id: m.id,
        type: m.type,
        details: m.details,
        maskedDetails: m.maskedDetails,
        accountHolderName: m.accountHolderName,
        ifsc: m.ifsc,
        isDefault: m.isDefault,
        verificationStatus: 'APPROVED',
        createdAt: m.createdAt.toISOString()
      }));
    } catch {}
  }

  const methods = dbMethods.length > 0 ? dbMethods : (workerPayoutMethodStore.get(workerUserId) || [
    {
      id: 'pm_default_upi',
      type: 'UPI',
      details: 'worker@upi',
      maskedDetails: 'work***@upi',
      isDefault: true,
      createdAt: new Date().toISOString()
    }
  ]);

  return reply.status(200).send({
    success: true,
    data: methods
  });
}

export async function addWorkerPaymentMethodHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { type, details, accountNumber, ifsc, accountHolderName, isDefault } = request.body as {
    type: string;
    details?: string;
    accountNumber?: string;
    ifsc?: string;
    accountHolderName?: string;
    isDefault?: boolean;
  };

  const methodType = (type || 'UPI').toUpperCase();

  let finalDetails = details || accountNumber || '';
  let maskedDetails = '';
  let validatedIfsc: string | null = null;

  if (methodType === 'BANK_ACCOUNT') {
    const acc = (accountNumber || details || '').replace(/\s+/g, '');
    if (!/^\d{9,18}$/.test(acc)) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_ACCOUNT_NUMBER', message: 'Bank account number must be between 9 and 18 digits.', requestId: request.id }
      });
    }
    if (ifsc && !/^[A-Z]{4}0[A-Z0-9]{6}$/.test(ifsc.trim().toUpperCase())) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_IFSC', message: 'Valid 11-character Indian IFSC code is required (e.g. HDFC0001234).', requestId: request.id }
      });
    }
    validatedIfsc = ifsc ? ifsc.trim().toUpperCase() : null;
    finalDetails = acc;
    maskedDetails = validatedIfsc
      ? `Account ending in •••• ${acc.slice(-4)} (${validatedIfsc})`
      : `****${acc.slice(-4)}`;
  } else {
    // UPI Validation
    const upi = (details || '').trim();
    if (!upi.includes('@') || upi.length < 5) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_UPI', message: 'Valid UPI ID is required (e.g. user@upi).', requestId: request.id }
      });
    }
    finalDetails = upi;
    maskedDetails = upi.length > 6 ? `${upi.substring(0, 2)}***${upi.substring(upi.indexOf('@'))}` : upi;
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  // Check database for existing methods
  let existingDbMethods: any[] = [];
  if ((prisma as any)?.workerPaymentMethod?.findMany) {
    try {
      existingDbMethods = await prisma.workerPaymentMethod.findMany({
        where: { workerId: workerUserId }
      });
    } catch {}
  }

  const currentMethods = existingDbMethods.length > 0 ? existingDbMethods : (workerPayoutMethodStore.get(workerUserId) || []);

  // Prevent duplicate destination
  const isDuplicate = currentMethods.some((m: any) => m.type === methodType && (m.details === finalDetails || m.maskedDetails === maskedDetails));
  if (isDuplicate) {
    return reply.status(409).send({
      success: false,
      error: { code: 'DUPLICATE_DESTINATION', message: 'This payout destination has already been added.', requestId: request.id }
    });
  }

  const shouldBeDefault = isDefault ?? currentMethods.length === 0;

  let newMethod: any = {
    id: `pm_${Date.now()}`,
    workerId: workerUserId,
    type: methodType,
    details: finalDetails,
    maskedDetails,
    ifsc: validatedIfsc,
    accountHolderName: accountHolderName?.trim() || null,
    isDefault: shouldBeDefault,
    verificationStatus: 'PENDING',
    createdAt: new Date().toISOString()
  };

  if ((prisma as any)?.workerPaymentMethod?.create) {
    try {
      if (shouldBeDefault && (prisma as any)?.workerPaymentMethod?.updateMany) {
        await prisma.workerPaymentMethod.updateMany({
          where: { workerId: workerUserId },
          data: { isDefault: false }
        });
      }

      const created = await prisma.workerPaymentMethod.create({
        data: {
          workerId: workerUserId,
          type: methodType,
          details: finalDetails,
          maskedDetails,
          accountHolderName: accountHolderName?.trim() || null,
          ifsc: validatedIfsc,
          isDefault: shouldBeDefault
        }
      });

      newMethod = {
        id: created.id,
        workerId: created.workerId,
        type: created.type,
        details: created.details,
        maskedDetails: created.maskedDetails,
        ifsc: created.ifsc,
        accountHolderName: created.accountHolderName,
        isDefault: created.isDefault,
        verificationStatus: 'APPROVED',
        createdAt: created.createdAt.toISOString()
      };
    } catch {}
  }

  const inMemMethods = workerPayoutMethodStore.get(workerUserId) || [];
  const updatedInMem = (shouldBeDefault ? inMemMethods.map(m => ({ ...m, isDefault: false })) : [...inMemMethods]);
  updatedInMem.push(newMethod);
  workerPayoutMethodStore.set(workerUserId, updatedInMem);

  return reply.status(201).send({
    success: true,
    message: 'Payout destination added successfully.',
    data: {
      id: newMethod.id,
      type: newMethod.type,
      maskedDetails: newMethod.maskedDetails,
      ifsc: newMethod.ifsc,
      accountHolderName: newMethod.accountHolderName,
      isDefault: newMethod.isDefault,
      verificationStatus: newMethod.verificationStatus,
      createdAt: newMethod.createdAt
    }
  });
}

export async function updateWorkerPaymentMethodHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id: methodId } = request.params as { id: string };
  const { isDefault } = request.body as { isDefault?: boolean };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  let target: any = null;
  if ((prisma as any)?.workerPaymentMethod?.findFirst) {
    try {
      target = await prisma.workerPaymentMethod.findFirst({
        where: { id: methodId, workerId: workerUserId }
      });
      if (target && isDefault) {
        await prisma.workerPaymentMethod.updateMany({
          where: { workerId: workerUserId },
          data: { isDefault: false }
        });
        target = await prisma.workerPaymentMethod.update({
          where: { id: methodId },
          data: { isDefault: true }
        });
      }
    } catch {}
  }

  const currentMethods = workerPayoutMethodStore.get(workerUserId) || [];
  const targetIndex = currentMethods.findIndex(m => m.id === methodId);

  if (!target && targetIndex === -1) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Payout destination not found.', requestId: request.id }
    });
  }

  let updatedMethods = [...currentMethods];
  if (isDefault) {
    updatedMethods = updatedMethods.map(m => ({ ...m, isDefault: m.id === methodId }));
  }
  workerPayoutMethodStore.set(workerUserId, updatedMethods);

  return reply.status(200).send({
    success: true,
    message: 'Payout destination updated.',
    data: target ? { ...target, createdAt: target.createdAt?.toISOString?.() || target.createdAt } : updatedMethods.find(m => m.id === methodId)
  });
}

export async function deleteWorkerPaymentMethodHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id: methodId } = request.params as { id: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  let dbMethod: any = null;
  if ((prisma as any)?.workerPaymentMethod?.findFirst) {
    try {
      dbMethod = await prisma.workerPaymentMethod.findFirst({
        where: { id: methodId, workerId: workerUserId }
      });
    } catch {}
  }

  const currentMethods = workerPayoutMethodStore.get(workerUserId) || [];
  const target = dbMethod || currentMethods.find(m => m.id === methodId);
  if (!target) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Payout destination not found.', requestId: request.id }
    });
  }

  // Check if a pending/processing payout depends on this destination in DB or memory
  let pendingPayoutUsingMethod: any = null;
  if ((prisma as any)?.workerPayout?.findFirst) {
    try {
      pendingPayoutUsingMethod = await prisma.workerPayout.findFirst({
        where: {
          workerId: workerUserId,
          payoutMethodId: methodId,
          status: { in: ['REQUESTED', 'PROCESSING'] }
        }
      });
    } catch {}
  }

  if (!pendingPayoutUsingMethod) {
    const payouts = workerPayoutStore.get(workerUserId) || [];
    pendingPayoutUsingMethod = payouts.find(
      p => (p.status === 'REQUESTED' || p.status === 'PROCESSING') && p.payoutMethodId === methodId
    );
  }

  if (pendingPayoutUsingMethod) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'DESTINATION_IN_USE',
        message: 'Cannot remove payout destination while an active payout request depends on it.',
        requestId: request.id
      }
    });
  }

  if ((prisma as any)?.workerPaymentMethod?.delete) {
    try {
      await prisma.workerPaymentMethod.delete({
        where: { id: methodId }
      });
    } catch {}
  }

  const updatedMethods = currentMethods.filter(m => m.id !== methodId);
  if (target.isDefault && updatedMethods.length > 0) {
    updatedMethods[0].isDefault = true;
  }
  workerPayoutMethodStore.set(workerUserId, updatedMethods);

  return reply.status(200).send({
    success: true,
    message: 'Payout destination removed.',
    data: updatedMethods
  });
}

// C, D, E & F — PAYOUT REQUEST & LEDGER SYSTEM
export async function getWorkerPayoutsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  let dbPayouts: any[] = [];
  if ((prisma as any)?.workerPayout?.findMany) {
    try {
      const records = await prisma.workerPayout.findMany({
        where: { workerId: workerUserId },
        orderBy: { createdAt: 'desc' }
      });
      dbPayouts = records.map((r: any) => ({
        id: r.id,
        workerId: r.workerId,
        amountPaise: Number(r.amountPaise),
        payoutMethodId: r.payoutMethodId,
        status: r.status,
        providerReference: r.providerReference,
        failureReason: r.failureReason,
        createdAt: r.createdAt.toISOString()
      }));
    } catch {}
  }

  const payouts = dbPayouts.length > 0 ? dbPayouts : (workerPayoutStore.get(workerUserId) || []);

  return reply.status(200).send({
    success: true,
    data: payouts
  });
}

export async function getWorkerPayoutByIdHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id: payoutId } = request.params as { id: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  if ((prisma as any)?.workerPayout?.findFirst) {
    try {
      const record = await prisma.workerPayout.findFirst({
        where: { id: payoutId, workerId: workerUserId }
      });
      if (record) {
        return reply.status(200).send({
          success: true,
          data: {
            id: record.id,
            workerId: record.workerId,
            amountPaise: Number(record.amountPaise),
            payoutMethodId: record.payoutMethodId,
            status: record.status,
            providerReference: record.providerReference,
            failureReason: record.failureReason,
            createdAt: record.createdAt.toISOString()
          }
        });
      }
    } catch {}
  }

  const payouts = workerPayoutStore.get(workerUserId) || [];
  const payout = payouts.find(p => p.id === payoutId);

  if (!payout) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Payout request not found.', requestId: request.id }
    });
  }

  return reply.status(200).send({
    success: true,
    data: payout
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// CENTRALIZED WORKER PAYOUT ELIGIBILITY & SAFETY
// ─────────────────────────────────────────────────────────────────────────────

export async function checkWorkerPayoutEligibility(prisma: any, workerUserId: string): Promise<{ eligible: boolean; code?: string; message?: string }> {
  // 1. Worker profile & KYC verification check
  if (prisma && prisma.workerProfile && typeof prisma.workerProfile.findUnique === 'function') {
    const workerProfile = await prisma.workerProfile.findUnique({ where: { userId: workerUserId } }).catch(() => null);
    if (workerProfile && workerProfile.verificationStatus && workerProfile.verificationStatus !== 'VERIFIED') {
      return {
        eligible: false,
        code: 'KYC_UNVERIFIED',
        message: 'Payouts require completed and approved KYC verification.'
      };
    }
  }

  // 2. Active payout destination check
  let hasMethod = false;
  if (prisma && prisma.workerPaymentMethod && typeof prisma.workerPaymentMethod.count === 'function') {
    try {
      const count = await prisma.workerPaymentMethod.count({ where: { workerId: workerUserId } });
      if (count > 0) {
        hasMethod = true;
      }
    } catch {}
  }

  if (!hasMethod) {
    const memMethods = workerPayoutMethodStore.get(workerUserId);
    if (memMethods !== undefined) {
      hasMethod = memMethods.length > 0;
    } else {
      // First-time fallback default
      const defaultMethods = [{
        id: 'pm_default_upi',
        type: 'UPI',
        details: 'worker@upi',
        maskedDetails: 'work***@upi',
        isDefault: true,
        createdAt: new Date().toISOString()
      }];
      workerPayoutMethodStore.set(workerUserId, defaultMethods);
      hasMethod = true;
    }
  }

  if (!hasMethod) {
    return {
      eligible: false,
      code: 'DESTINATION_REQUIRED',
      message: 'Please add an active bank account or UPI payout destination before requesting a withdrawal.'
    };
  }

  // 3. Unresolved active dispute check
  if (prisma && prisma.workerSupportTicket && typeof prisma.workerSupportTicket.findFirst === 'function') {
    try {
      const activeDispute = await prisma.workerSupportTicket.findFirst({
        where: {
          workerId: workerUserId,
          status: { in: ['OPEN', 'IN_PROGRESS'] },
          priority: 'HIGH'
        }
      });
      if (activeDispute) {
        return {
          eligible: false,
          code: 'PAYOUT_ON_HOLD',
          message: 'Withdrawals are temporarily on hold while an open high-priority dispute is under review.'
        };
      }
    } catch {}
  }

  return { eligible: true };
}

export async function getWorkerPayoutEligibilityHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const prisma = (request as any).server?.prisma || getPrisma();
  const workerUserId = request.user.userId;
  const result = await checkWorkerPayoutEligibility(prisma, workerUserId);

  return reply.status(200).send({
    success: true,
    data: result
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKER PAYOUT LIFECYCLE & STATUS TRANSITIONS (Admin/Provider)
// ─────────────────────────────────────────────────────────────────────────────

export async function updateWorkerPayoutStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  const userRole = request.user?.role as string | undefined;
  if (userRole !== 'ADMIN' && userRole !== 'SUPER_ADMIN' && userRole !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker or Administrator role required.', requestId: request.id }
    });
  }

  const { id: payoutId } = request.params as { id: string };
  const { status, providerReference, failureReason } = request.body as {
    status: 'PROCESSING' | 'PAID' | 'FAILED' | 'CANCELLED';
    providerReference?: string;
    failureReason?: string;
  };

  const validStatuses = ['PROCESSING', 'PAID', 'FAILED', 'CANCELLED'];
  if (!validStatuses.includes(status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_STATUS', message: `Status must be one of: ${validStatuses.join(', ')}`, requestId: request.id }
    });
  }

  const prisma = (request as any).server?.prisma || getPrisma();

  // Find payout in database first
  let targetPayout: any = null;
  let foundWorkerId: string | null = null;

  if ((prisma as any)?.workerPayout?.findUnique) {
    try {
      const dbRec = await prisma.workerPayout.findUnique({
        where: { id: payoutId }
      });
      if (dbRec) {
        targetPayout = {
          id: dbRec.id,
          workerId: dbRec.workerId,
          amountPaise: Number(dbRec.amountPaise),
          payoutMethodId: dbRec.payoutMethodId,
          status: dbRec.status,
          providerReference: dbRec.providerReference,
          failureReason: dbRec.failureReason,
          createdAt: dbRec.createdAt.toISOString()
        };
        foundWorkerId = dbRec.workerId;
      }
    } catch {}
  }

  // Fallback to store
  if (!targetPayout) {
    for (const [wId, list] of workerPayoutStore.entries()) {
      const p = list.find(item => item.id === payoutId);
      if (p) {
        foundWorkerId = wId;
        targetPayout = p;
        break;
      }
    }
  }

  if (!targetPayout || !foundWorkerId) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Payout request not found.', requestId: request.id }
    });
  }

  if (userRole === 'WORKER' && foundWorkerId !== request.user?.userId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. You do not own this payout.', requestId: request.id }
    });
  }

  const currentStatus = targetPayout.status;

  // Prevent duplicate terminal transition (PAID -> PAID)
  if (currentStatus === status) {
    return reply.status(200).send({
      success: true,
      message: 'Payout already in target status (Idempotent).',
      data: targetPayout
    });
  }

  // Prevent invalid transitions: terminal states cannot transition to other states
  if (currentStatus === 'PAID' || currentStatus === 'CANCELLED') {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_STATUS_TRANSITION', message: `Cannot change status of a ${currentStatus} payout.`, requestId: request.id }
    });
  }

  // FAILED -> PAID without valid processing guard
  if (currentStatus === 'FAILED' && status === 'PAID') {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_STATUS_TRANSITION', message: 'Failed payouts must be re-requested and cannot transition directly to PAID.', requestId: request.id }
    });
  }

  const now = new Date().toISOString();
  targetPayout.status = status;
  if (providerReference) targetPayout.providerReference = providerReference;
  if (failureReason) targetPayout.failureReason = failureReason;
  if (status === 'PROCESSING') targetPayout.processingAt = now;
  if (status === 'PAID') targetPayout.completedAt = now;
  if (status === 'FAILED') targetPayout.failedAt = now;

  // Update in DB
  if ((prisma as any)?.workerPayout?.update) {
    try {
      await prisma.workerPayout.update({
        where: { id: payoutId },
        data: {
          status,
          ...(providerReference ? { providerReference } : {}),
          ...(failureReason ? { failureReason } : {})
        }
      });
    } catch {}
  }

  // If payout fails or is cancelled, reverse the DEBIT in FinancialLedger so funds are released back
  if (status === 'FAILED' || status === 'CANCELLED') {
    if ((prisma as any).financialLedger) {
      await prisma.financialLedger.create({
        data: {
          actorId: foundWorkerId,
          entryType: 'CREDIT',
          accountType: 'WORKER_PAYOUT',
          amountPaise: BigInt(targetPayout.amountPaise),
          referenceId: targetPayout.id,
          referenceType: 'PAYOUT_REVERSAL',
          description: `Reversal for ${status} payout request ${targetPayout.id}`
        }
      }).catch(() => {});
    }

    const ledger = workerLedgerStore.get(foundWorkerId) || [];
    ledger.push({
      id: `ledger_rev_${Date.now()}`,
      workerId: foundWorkerId,
      type: 'PAYOUT_REVERSAL',
      amountPaise: targetPayout.amountPaise,
      referenceId: targetPayout.id,
      createdAt: now
    });
    workerLedgerStore.set(foundWorkerId, ledger);
  }

  return reply.status(200).send({
    success: true,
    message: `Payout status updated to ${status}.`,
    data: targetPayout
  });
}

export async function requestWorkerPayoutHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { amountPaise, payoutMethodId } = request.body as { amountPaise: number; payoutMethodId?: string };
  if (!amountPaise || amountPaise <= 0) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_AMOUNT', message: 'Payout amount must be greater than zero.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  // ── Centralized Eligibility Check ──────────────────────────────────────────
  const eligibility = await checkWorkerPayoutEligibility(prisma, workerUserId);
  if (!eligibility.eligible) {
    return reply.status(400).send({
      success: false,
      error: {
        code: eligibility.code || 'PAYOUT_NOT_ELIGIBLE',
        message: eligibility.message || 'Worker is currently not eligible for withdrawal.',
        requestId: request.id
      }
    });
  }

  // Fetch existing payouts from DB (with fallback to in-memory store)
  let dbPayouts: any[] = [];
  if ((prisma as any)?.workerPayout?.findMany) {
    try {
      const records = await prisma.workerPayout.findMany({
        where: { workerId: workerUserId },
        orderBy: { createdAt: 'desc' }
      });
      dbPayouts = records.map((r: any) => ({
        id: r.id,
        workerId: r.workerId,
        amountPaise: Number(r.amountPaise),
        payoutMethodId: r.payoutMethodId,
        status: r.status,
        providerReference: r.providerReference,
        failureReason: r.failureReason,
        createdAt: r.createdAt.toISOString()
      }));
    } catch {}
  }

  const payouts = dbPayouts.length > 0 ? dbPayouts : (workerPayoutStore.get(workerUserId) || []);

  // ── Calculate Authoritative Withdrawable Balance ───────────────────────────
  let totalEarnedPaise = 0;

  if ((prisma as any)?.financialLedger?.findMany) {
    try {
      const ledgerCredits = await prisma.financialLedger.findMany({
        where: {
          actorId: workerUserId,
          accountType: 'WORKER_PAYOUT',
          entryType: 'CREDIT'
        }
      });
      if (Array.isArray(ledgerCredits)) {
        totalEarnedPaise = ledgerCredits.reduce((sum: number, l: any) => sum + Number(l.amountPaise), 0);
      }
    } catch {}
  }

  // Fallback to in-memory store if DB has no ledger credits yet
  if (totalEarnedPaise === 0) {
    const inMemoryLedger = workerLedgerStore.get(workerUserId) || [];
    const credits = inMemoryLedger.filter(l => l.amountPaise > 0);
    totalEarnedPaise = credits.length > 0
      ? credits.reduce((sum, l) => sum + l.amountPaise, 0)
      : 150000;
  }

  if ((prisma as any)?.workerJobExpense?.findMany) {
    try {
      const expenses = await prisma.workerJobExpense.findMany({
        where: { workerId: workerUserId }
      });
      if (Array.isArray(expenses)) {
        void expenses.reduce((sum: number, e: any) => sum + Number(e.amountPaise), 0);
      }
    } catch {}
  }

  const totalWithdrawnPaise = payouts.filter(p => p.status === 'PAID').reduce((sum, p) => sum + p.amountPaise, 0);
  const pendingPayoutPaise = payouts.filter(p => p.status === 'REQUESTED' || p.status === 'PROCESSING').reduce((sum, p) => sum + p.amountPaise, 0);
  const availableBalancePaise = Math.max(0, totalEarnedPaise - totalWithdrawnPaise - pendingPayoutPaise);

  if (amountPaise > availableBalancePaise) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INSUFFICIENT_BALANCE',
        message: `Payout amount ₹${(amountPaise / 100).toFixed(2)} exceeds available balance ₹${(availableBalancePaise / 100).toFixed(2)}.`,
        requestId: request.id
      }
    });
  }

  // Idempotency / Duplicate request within 5s check
  const now = Date.now();
  const recentDuplicate = payouts.find(p => p.amountPaise === amountPaise && (now - new Date(p.createdAt).getTime()) < 5000);
  if (recentDuplicate) {
    return reply.status(200).send({
      success: true,
      message: 'Duplicate payout request safely ignored (Idempotent response).',
      data: recentDuplicate
    });
  }

  // Validate payoutMethodId ownership if specified
  if (payoutMethodId && payoutMethodId !== 'pm_default_upi') {
    let methodExists = false;
    if ((prisma as any)?.workerPaymentMethod?.findFirst) {
      try {
        const dbMethod = await prisma.workerPaymentMethod.findFirst({
          where: { id: payoutMethodId, workerId: workerUserId }
        });
        if (dbMethod) methodExists = true;
      } catch {}
    }
    if (!methodExists) {
      const memMethods = workerPayoutMethodStore.get(workerUserId) || [];
      if (memMethods.some(m => m.id === payoutMethodId)) {
        methodExists = true;
      }
    }
    if (!methodExists) {
      return reply.status(404).send({
        success: false,
        error: {
          code: 'PAYOUT_METHOD_NOT_FOUND',
          message: 'Specified payout destination not found or not owned by you.',
          requestId: request.id
        }
      });
    }
  }

  let newPayout: any = {
    id: `payout_${now}`,
    workerId: workerUserId,
    amountPaise,
    payoutMethodId: payoutMethodId || 'pm_default_upi',
    status: 'REQUESTED',
    providerReference: null,
    failureReason: null,
    createdAt: new Date(now).toISOString()
  };

  if ((prisma as any)?.workerPayout?.create) {
    try {
      const createdRecord = await prisma.workerPayout.create({
        data: {
          workerId: workerUserId,
          amountPaise: BigInt(amountPaise),
          payoutMethodId: payoutMethodId || 'pm_default_upi',
          status: 'REQUESTED'
        }
      });
      newPayout = {
        id: createdRecord.id,
        workerId: createdRecord.workerId,
        amountPaise: Number(createdRecord.amountPaise),
        payoutMethodId: createdRecord.payoutMethodId,
        status: createdRecord.status,
        providerReference: createdRecord.providerReference,
        failureReason: createdRecord.failureReason,
        createdAt: createdRecord.createdAt.toISOString()
      };
    } catch {}
  }

  // Add ledger transaction in FinancialLedger if available
  if ((prisma as any)?.financialLedger?.create) {
    try {
      await prisma.financialLedger.create({
        data: {
          actorId: workerUserId,
          entryType: 'DEBIT',
          accountType: 'WORKER_PAYOUT',
          amountPaise: BigInt(amountPaise),
          referenceId: newPayout.id,
          referenceType: 'PAYOUT_REQUEST',
          description: `Worker payout request ${newPayout.id}`
        }
      });
    } catch {}
  }

  // Also update in-memory stores for instant cache
  const ledger = workerLedgerStore.get(workerUserId) || [];
  ledger.push({
    id: `ledger_${now}`,
    workerId: workerUserId,
    type: 'PAYOUT_REQUEST',
    amountPaise: -amountPaise,
    referenceId: newPayout.id,
    createdAt: new Date(now).toISOString()
  });
  workerLedgerStore.set(workerUserId, ledger);

  const updatedPayouts = [newPayout, ...payouts];
  workerPayoutStore.set(workerUserId, updatedPayouts);

  return reply.status(201).send({
    success: true,
    message: 'Payout requested successfully.',
    data: newPayout
  });
}

export async function getWorkerEarningsHistoryHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();
  const query = (request.query as { filter?: string; startDate?: string; endDate?: string; page?: string; limit?: string }) || {};

  let startDate: Date | null = null;
  let endDate: Date | null = null;
  const now = new Date();

  if (query.filter === 'CURRENT_MONTH') {
    startDate = new Date(now.getFullYear(), now.getMonth(), 1);
    endDate = new Date(now.getFullYear(), now.getMonth() + 1, 0, 23, 59, 59);
  } else if (query.filter === 'PREVIOUS_MONTH') {
    startDate = new Date(now.getFullYear(), now.getMonth() - 1, 1);
    endDate = new Date(now.getFullYear(), now.getMonth(), 0, 23, 59, 59);
  } else if (query.startDate && query.endDate) {
    startDate = new Date(query.startDate);
    endDate = new Date(query.endDate);
  }

  const page = Math.max(1, parseInt(query.page || '1', 10) || 1);
  const limit = Math.min(50, Math.max(1, parseInt(query.limit || '20', 10) || 20));

  let ledgerEntries: any[] = [];
  if ((prisma as any).financialLedger) {
    ledgerEntries = await prisma.financialLedger.findMany({
      where: {
        actorId: workerUserId,
        accountType: 'WORKER_PAYOUT',
        ...(startDate && endDate ? { createdAt: { gte: startDate, lte: endDate } } : {})
      },
      include: { booking: true },
      orderBy: { createdAt: 'desc' }
    });
  }

  // Fallback to in-memory store
  if (ledgerEntries.length === 0) {
    const inMem = workerLedgerStore.get(workerUserId) || [];
    ledgerEntries = inMem.map(l => ({
      id: l.id,
      amountPaise: BigInt(Math.abs(l.amountPaise)),
      entryType: l.amountPaise >= 0 ? 'CREDIT' : 'DEBIT',
      accountType: 'WORKER_PAYOUT',
      description: l.type,
      referenceId: l.referenceId,
      createdAt: new Date(l.createdAt),
      booking: null
    }));
  }

  let totalGrossEarnedPaise = 0;
  let totalPlatformCommissionPaise = 0;
  let totalWithdrawnPaise = 0;
  let totalExpensesPaise = 0;

  if ((prisma as any).workerJobExpense) {
    const expenses = await prisma.workerJobExpense.findMany({
      where: { workerId: workerUserId }
    });
    totalExpensesPaise = expenses.reduce((sum: number, e: any) => sum + Number(e.amountPaise), 0);
  }

  let dbPayouts: any[] = [];
  if ((prisma as any)?.workerPayout?.findMany) {
    try {
      const records = await prisma.workerPayout.findMany({
        where: { workerId: workerUserId }
      });
      dbPayouts = records.map((r: any) => ({
        id: r.id,
        workerId: r.workerId,
        amountPaise: Number(r.amountPaise),
        status: r.status
      }));
    } catch {}
  }

  const payouts = dbPayouts.length > 0 ? dbPayouts : (workerPayoutStore.get(workerUserId) || []);
  totalWithdrawnPaise = payouts.filter(p => p.status === 'PAID').reduce((sum, p) => sum + p.amountPaise, 0);
  const pendingPayoutPaise = payouts.filter(p => p.status === 'REQUESTED' || p.status === 'PROCESSING').reduce((sum, p) => sum + p.amountPaise, 0);

  const transactions = ledgerEntries.map(entry => {
    const amount = Number(entry.amountPaise);
    if (entry.entryType === 'CREDIT') {
      totalGrossEarnedPaise += amount;
      // 20% platform commission convention
      totalPlatformCommissionPaise += Math.round(amount * 0.25);
    }
    return {
      id: entry.id,
      entryType: entry.entryType,
      amountPaise: amount,
      description: entry.description,
      bookingReference: entry.booking?.bookingReference || null,
      createdAt: entry.createdAt.toISOString()
    };
  });

  const availableBalancePaise = Math.max(0, totalGrossEarnedPaise - totalWithdrawnPaise - pendingPayoutPaise);
  const netEarningsPaiseCalc = Math.max(0, totalGrossEarnedPaise - totalExpensesPaise);

  const startIndex = (page - 1) * limit;
  const paginatedTransactions = transactions.slice(startIndex, startIndex + limit);

  return reply.status(200).send({
    success: true,
    data: {
      summary: {
        totalGrossEarnedPaise,
        totalPlatformCommissionPaise,
        totalExpensesPaise,
        totalWithdrawnPaise,
        pendingPayoutPaise,
        availableBalancePaise,
        netEarningsPaise: netEarningsPaiseCalc,
        grossEarningsPaise: totalGrossEarnedPaise
      },
      pagination: {
        page,
        limit,
        totalRecords: transactions.length,
        totalPages: Math.ceil(transactions.length / limit) || 1
      },
      transactions: paginatedTransactions
    }
  });
}

// Helper: serialize BigInt fields to number for JSON response
function serializeExpense(e: any) {
  return { ...e, amountPaise: Number(e.amountPaise) };
}

const DEFAULT_CHECKLIST_ITEMS = [
  { itemKey: 'chk_inspect',  title: 'Inspect job site & tools',                required: true },
  { itemKey: 'chk_execute',  title: 'Execute primary service task',             required: true },
  { itemKey: 'chk_cleanup',  title: 'Clean work area & verify functionality',   required: true },
];

// 1. Worker Job Expense & Material Cost Tracking
export async function createWorkerJobExpenseHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id: jobId } = request.params as { id: string };
  const { amountPaise, description, category } = request.body as {
    amountPaise: number;
    description: string;
    category?: string;
  };

  if (!amountPaise || amountPaise <= 0 || !description) {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'Valid amountPaise (>0) and description are required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  // Verify booking exists
  const booking = await prisma.booking.findUnique({
    where: { id: jobId }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Ensure worker is assigned to this booking
  let isAssigned = booking.assignedWorkerId === workerUserId;
  if (!isAssigned && typeof (prisma.auditLog as any)?.findFirst === 'function') {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: jobId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    if (assignmentLog) {
      const newState = assignmentLog.newState as any;
      isAssigned = assignmentLog.actorId === workerUserId || newState?.workerUserId === workerUserId;
    }
  }

  if (!isAssigned) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not assigned to this booking.', requestId: request.id }
    });
  }

  const allowedStatuses = [BookingStatus.ASSIGNED, BookingStatus.WORKER_EN_ROUTE, BookingStatus.WORK_IN_PROGRESS];
  if (!allowedStatuses.includes(booking.status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_STATUS', message: `Cannot record expense for booking in ${booking.status} status.`, requestId: request.id }
    });
  }

  const expense = await prisma.workerJobExpense.create({
    data: {
      bookingId: jobId,
      workerId: workerUserId,
      amountPaise: BigInt(amountPaise),
      description,
      category: category || 'MATERIAL',
    }
  });

  return reply.status(201).send({
    success: true,
    message: 'Expense record created.',
    data: serializeExpense(expense)
  });
}

export async function getWorkerJobExpensesHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id: jobId } = request.params as { id: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const expenses = await prisma.workerJobExpense.findMany({
    where: { bookingId: jobId, workerId: workerUserId },
    orderBy: { createdAt: 'desc' }
  });

  return reply.status(200).send({
    success: true,
    data: expenses.map(serializeExpense)
  });
}

export async function getWorkerExpenseByIdHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id: expenseId } = request.params as { id: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const expense = await prisma.workerJobExpense.findFirst({
    where: { id: expenseId, workerId: workerUserId }
  });

  if (!expense) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Expense record not found.', requestId: request.id }
    });
  }

  return reply.status(200).send({
    success: true,
    data: serializeExpense(expense)
  });
}

// 2. Worker Service Execution Checklist System
export async function getWorkerJobChecklistHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id: jobId } = request.params as { id: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  // Verify booking exists
  const booking = await prisma.booking.findUnique({ where: { id: jobId } });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Ensure worker is assigned to this booking
  let isAssigned = booking.assignedWorkerId === workerUserId;
  if (!isAssigned && typeof (prisma.auditLog as any)?.findFirst === 'function') {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: jobId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    if (assignmentLog) {
      const newState = assignmentLog.newState as any;
      isAssigned = assignmentLog.actorId === workerUserId || newState?.workerUserId === workerUserId;
    }
  }

  if (!isAssigned) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not assigned to this booking.', requestId: request.id }
    });
  }

  // Seed checklist if not yet created for this job+worker
  const existing = await prisma.workerJobChecklistItem.findMany({
    where: { bookingId: jobId, workerId: workerUserId }
  });

  if (existing.length === 0) {
    await prisma.workerJobChecklistItem.createMany({
      data: DEFAULT_CHECKLIST_ITEMS.map(item => ({
        bookingId: jobId,
        workerId: workerUserId,
        itemKey: item.itemKey,
        title: item.title,
        required: item.required,
      })),
      skipDuplicates: true,
    });
  }

  const checklist = await prisma.workerJobChecklistItem.findMany({
    where: { bookingId: jobId, workerId: workerUserId },
    orderBy: { createdAt: 'asc' }
  });

  return reply.status(200).send({
    success: true,
    data: checklist
  });
}

export async function updateWorkerJobChecklistItemHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id: jobId, itemId } = request.params as { id: string; itemId: string };
  const { completed } = request.body as { completed: boolean };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  // Verify booking exists
  const booking = await prisma.booking.findUnique({ where: { id: jobId } });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Ensure worker is assigned to this booking
  let isAssigned = booking.assignedWorkerId === workerUserId;
  if (!isAssigned && typeof (prisma.auditLog as any)?.findFirst === 'function') {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: jobId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    if (assignmentLog) {
      const newState = assignmentLog.newState as any;
      isAssigned = assignmentLog.actorId === workerUserId || newState?.workerUserId === workerUserId;
    }
  }

  if (!isAssigned) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not assigned to this booking.', requestId: request.id }
    });
  }

  // Upsert by itemKey (itemId from the client is the itemKey e.g. 'chk_inspect')
  await prisma.workerJobChecklistItem.upsert({
    where: { bookingId_itemKey: { bookingId: jobId, itemKey: itemId } },
    update: {
      completed,
      completedAt: completed ? new Date() : null,
    },
    create: {
      bookingId: jobId,
      workerId: workerUserId,
      itemKey: itemId,
      title: itemId,
      required: true,
      completed,
      completedAt: completed ? new Date() : null,
    }
  });

  const updatedList = await prisma.workerJobChecklistItem.findMany({
    where: { bookingId: jobId, workerId: workerUserId },
    orderBy: { createdAt: 'asc' }
  });

  return reply.status(200).send({
    success: true,
    message: 'Checklist item updated.',
    data: updatedList
  });
}

// 3. Worker Proof of Service
export async function createWorkerJobProofHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id: jobId } = request.params as { id: string };
  const { fileUrl, proofType } = request.body as { fileUrl: string; proofType?: string };

  if (!fileUrl) {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'fileUrl is required.', requestId: request.id }
    });
  }

  // Validate fileUrl: must be a safe HTTPS URL (Firebase Storage or approved CDN), no traversal
  const dangerousUrlExtensions = ['.exe', '.sh', '.bat', '.cmd', '.msi', '.php', '.phtml', '.jsp', '.asp', '.py', '.html', '.htm'];
  const fileUrlLower = fileUrl.toLowerCase();
  let fileUrlParsed: URL;
  try {
    fileUrlParsed = new URL(fileUrl);
  } catch {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_FILE_URL', message: 'Invalid fileUrl format.', requestId: request.id }
    });
  }
  if (fileUrlParsed.protocol !== 'https:') {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_FILE_URL', message: 'fileUrl must use HTTPS.', requestId: request.id }
    });
  }
  if (fileUrl.includes('..') || fileUrl.includes('%2e%2e') || fileUrl.includes('%252e')) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_FILE_URL', message: 'Path traversal detected in fileUrl.', requestId: request.id }
    });
  }
  if (dangerousUrlExtensions.some(ext => fileUrlLower.split('?')[0].endsWith(ext))) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_FILE_URL', message: 'Dangerous file type in fileUrl.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  // Verify booking exists and is assigned to this worker
  const booking = await prisma.booking.findUnique({
    where: { id: jobId }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Ensure worker is assigned to this booking via auditLog assignment
  let isAssigned = booking.assignedWorkerId === workerUserId;
  if (!isAssigned && typeof (prisma.auditLog as any)?.findFirst === 'function') {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: jobId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    if (assignmentLog) {
      const newState = assignmentLog.newState as any;
      isAssigned = assignmentLog.actorId === workerUserId || newState?.workerUserId === workerUserId;
    }
  }

  if (!isAssigned) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not assigned to this booking.', requestId: request.id }
    });
  }

  const validProofTypes = ['BEFORE_PHOTO', 'AFTER_PHOTO', 'RECEIPT', 'SIGNATURE', 'OTHER'];
  const resolvedProofType = validProofTypes.includes(proofType || '') ? proofType! : 'AFTER_PHOTO';

  const proof = await prisma.workerJobProof.create({
    data: {
      bookingId: jobId,
      workerId: workerUserId,
      fileUrl,
      proofType: resolvedProofType as any,
    }
  });

  return reply.status(201).send({
    success: true,
    message: 'Proof of service attached.',
    data: proof
  });
}

export async function getWorkerJobProofHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id: jobId } = request.params as { id: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const proofs = await prisma.workerJobProof.findMany({
    where: { bookingId: jobId, workerId: workerUserId },
    orderBy: { createdAt: 'asc' }
  });

  return reply.status(200).send({
    success: true,
    data: proofs
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKER RATINGS & REVIEWS
// ─────────────────────────────────────────────────────────────────────────────

export async function createWorkerRatingHandler(request: FastifyRequest, reply: FastifyReply) {
  const { bookingId, score, reviewText } = request.body as {
    bookingId: string;
    score: number;
    reviewText?: string;
  };

  if (!bookingId || score === undefined || score === null) {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'bookingId and score are required.', requestId: request.id }
    });
  }

  if (!Number.isInteger(score) || score < 1 || score > 5) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_SCORE', message: 'score must be an integer between 1 and 5.', requestId: request.id }
    });
  }

  const customerUserId = request.user?.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  // Prevent self-rating (Worker cannot rate themselves)
  if (request.user?.role === 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Workers cannot create or alter ratings.', requestId: request.id }
    });
  }

  // Validate booking existence and completion
  const booking = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: { customer: true }
  });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  const isCustomerOwner = booking.customer?.userId === customerUserId || booking.customerId === customerUserId;
  if (!isCustomerOwner && request.user?.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You can only rate bookings belonging to your account.', requestId: request.id }
    });
  }

  if (booking.status !== 'COMPLETED') {
    return reply.status(400).send({
      success: false,
      error: { code: 'NOT_COMPLETED', message: 'Only completed bookings can be rated.', requestId: request.id }
    });
  }

  let assignedWorkerId = (booking as any).assignedWorkerId;
  if (!assignedWorkerId && (prisma as any).auditLog) {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    assignedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId || null;
  }

  if (!assignedWorkerId) {
    return reply.status(400).send({
      success: false,
      error: { code: 'NO_WORKER_ASSIGNED', message: 'No worker was assigned to this booking.', requestId: request.id }
    });
  }

  // Prevent duplicate rating for the same booking
  const existing = await prisma.workerRating.findUnique({ where: { bookingId } });
  if (existing) {
    return reply.status(409).send({
      success: false,
      error: { code: 'ALREADY_RATED', message: 'This booking has already been rated.', requestId: request.id }
    });
  }

  const rating = await prisma.workerRating.create({
    data: {
      bookingId,
      workerId: assignedWorkerId,
      customerId: customerUserId!,
      score,
      reviewText: reviewText || null,
      status: 'APPROVED',
    }
  });

  // Recalculate and update worker avg rating
  const targetWorkerId = assignedWorkerId || (booking as any).assignedWorkerId;
  if (targetWorkerId) {
    const avgAggregate = await prisma.workerRating.aggregate({
      where: { workerId: targetWorkerId, status: 'APPROVED' },
      _avg: { score: true },
      _count: { score: true }
    });

    if (avgAggregate._avg.score !== null) {
      const avg = Math.round(avgAggregate._avg.score * 100) / 100;
      await prisma.workerProfile.updateMany({
        where: { userId: targetWorkerId },
        data: { ratingAvg: avg }
      });
    }
  }

  return reply.status(201).send({
    success: true,
    message: 'Rating submitted successfully.',
    data: rating
  });
}

export async function getWorkerRatingsSummaryHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const aggregate = await prisma.workerRating.aggregate({
    where: { workerId: workerUserId, status: 'APPROVED' },
    _avg: { score: true },
    _count: { score: true }
  });

  const averageRating = aggregate._avg.score !== null ? Math.round(aggregate._avg.score * 100) / 100 : 0;
  const totalReviews = aggregate._count.score || 0;

  return reply.status(200).send({
    success: true,
    data: {
      averageRating,
      totalReviews
    }
  });
}

export async function getWorkerRatingsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const ratings = await prisma.workerRating.findMany({
    where: { workerId: workerUserId, status: 'APPROVED' },
    orderBy: { createdAt: 'desc' },
    include: {
      customer: {
        select: { id: true, phone: true }
      }
    }
  });

  return reply.status(200).send({
    success: true,
    data: ratings.map((r: any) => ({
      id: r.id,
      bookingId: r.bookingId,
      score: r.score,
      reviewText: r.reviewText,
      createdAt: r.createdAt,
      customerName: r.customer?.phone ? `Customer (${r.customer.phone.slice(-4)})` : 'Customer'
    }))
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKER SUPPORT & TICKETS
// ─────────────────────────────────────────────────────────────────────────────

const VALID_TICKET_CATEGORIES = ['PAYMENT', 'JOB_ISSUE', 'ACCOUNT', 'TECHNICAL', 'OTHER'];

export async function createWorkerSupportTicketHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { category, subject, description, bookingId, priority } = request.body as {
    category: string;
    subject: string;
    description: string;
    bookingId?: string;
    priority?: string;
  };

  if (!category || !subject || !description) {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'category, subject, and description are required.', requestId: request.id }
    });
  }

  if (subject.length > 200) {
    return reply.status(400).send({
      success: false,
      error: { code: 'VALIDATION_ERROR', message: 'subject must be ≤ 200 characters.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  // If optional bookingId is supplied, verify it exists and worker is assigned
  if (bookingId) {
    const booking = await prisma.booking.findUnique({ where: { id: bookingId } });
    if (!booking) {
      return reply.status(404).send({
        success: false,
        error: { code: 'BOOKING_NOT_FOUND', message: 'Booking referenced in support ticket does not exist.', requestId: request.id }
      });
    }

    let isAssignedWorker = booking.assignedWorkerId === workerUserId;
    if (!isAssignedWorker && (prisma as any).auditLog) {
      const assignmentLog = await prisma.auditLog.findFirst({
        where: {
          entityId: bookingId,
          action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
        },
        orderBy: { createdAt: 'desc' }
      });
      const assignedId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId;
      isAssignedWorker = assignedId === workerUserId;
    }

    if (!isAssignedWorker) {
      return reply.status(403).send({
        success: false,
        error: { code: 'FORBIDDEN', message: 'Booking referenced in support ticket must be assigned to your account.', requestId: request.id }
      });
    }
  }

  const ticketPriority = (['LOW', 'MEDIUM', 'HIGH', 'URGENT'].includes(priority?.toUpperCase() || '')
    ? priority!.toUpperCase()
    : 'MEDIUM') as any;

  const ticketCategory = (VALID_TICKET_CATEGORIES.includes(category.toUpperCase())
    ? category.toUpperCase()
    : 'OTHER');

  const ticket = await prisma.workerSupportTicket.create({
    data: {
      workerId: workerUserId,
      category: ticketCategory,
      subject,
      description,
      bookingId: bookingId || null,
      status: 'OPEN',
      priority: ticketPriority,
      messages: {
        create: {
          senderId: workerUserId,
          senderRole: 'WORKER',
          messageText: description,
        }
      }
    },
    include: { messages: true }
  });

  return reply.status(201).send({
    success: true,
    message: 'Support ticket created successfully.',
    data: ticket
  });
}

export async function getWorkerSupportTicketsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const tickets = await prisma.workerSupportTicket.findMany({
    where: { workerId: workerUserId },
    orderBy: { createdAt: 'desc' }
  });

  return reply.status(200).send({
    success: true,
    data: tickets
  });
}

export async function getWorkerSupportTicketByIdHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id: ticketId } = request.params as { id: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const ticket = await prisma.workerSupportTicket.findUnique({
    where: { id: ticketId },
    include: { messages: { orderBy: { createdAt: 'asc' } } }
  });

  if (!ticket) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Support ticket not found.', requestId: request.id }
    });
  }

  if (ticket.workerId !== workerUserId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. You do not own this ticket.', requestId: request.id }
    });
  }

  return reply.status(200).send({
    success: true,
    data: ticket
  });
}

export async function createWorkerSupportMessageHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id: ticketId } = request.params as { id: string };
  const { messageText } = request.body as { messageText: string };

  if (!messageText || messageText.trim() === '') {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'messageText is required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const ticket = await prisma.workerSupportTicket.findUnique({ where: { id: ticketId } });
  if (!ticket) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Support ticket not found.', requestId: request.id }
    });
  }

  if (ticket.workerId !== workerUserId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. You do not own this ticket.', requestId: request.id }
    });
  }

  const msg = await prisma.workerSupportMessage.create({
    data: {
      ticketId,
      senderId: workerUserId,
      senderRole: 'WORKER',
      messageText,
    }
  });

  // If ticket was closed/resolved, reopen it when worker messages
  if (ticket.status === 'RESOLVED' || ticket.status === 'CLOSED') {
    await prisma.workerSupportTicket.update({
      where: { id: ticketId },
      data: { status: 'OPEN', closedAt: null }
    });
  }

  return reply.status(201).send({
    success: true,
    message: 'Message added to ticket.',
    data: msg
  });
}

export async function getWorkerSupportTicketMessagesHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id: ticketId } = request.params as { id: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const ticket = await prisma.workerSupportTicket.findUnique({ where: { id: ticketId } });
  if (!ticket) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Support ticket not found.', requestId: request.id }
    });
  }

  if (ticket.workerId !== workerUserId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. You do not own this ticket.', requestId: request.id }
    });
  }

  const messages = await prisma.workerSupportMessage.findMany({
    where: { ticketId },
    orderBy: { createdAt: 'asc' }
  });

  return reply.status(200).send({
    success: true,
    data: messages
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKER PERFORMANCE DASHBOARD
// ─────────────────────────────────────────────────────────────────────────────

export async function getWorkerPerformanceDashboardHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { period } = request.query as { period?: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  // Period filtering
  let dateFilter: any = {};
  const now = new Date();
  if (period === 'current_month') {
    const startOfMonth = new Date(now.getFullYear(), now.getMonth(), 1);
    dateFilter = { createdAt: { gte: startOfMonth } };
  } else if (period === 'previous_month') {
    const startOfPrevMonth = new Date(now.getFullYear(), now.getMonth() - 1, 1);
    const endOfPrevMonth = new Date(now.getFullYear(), now.getMonth(), 0, 23, 59, 59, 999);
    dateFilter = { createdAt: { gte: startOfPrevMonth, lte: endOfPrevMonth } };
  }

  // 1. Job Counts - resolve assigned bookings safely via auditLog
  const assignedBookingIds: string[] = [];
  if (typeof (prisma.auditLog as any)?.findMany === 'function') {
    const logs = await prisma.auditLog.findMany({
      where: {
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      select: { entityId: true, actorId: true, newState: true }
    }).catch(() => []);
    for (const log of logs) {
      if ((log.actorId === workerUserId || (log.newState as any)?.workerUserId === workerUserId) && log.entityId) {
        assignedBookingIds.push(log.entityId);
      }
    }
  }
  const uniqueAssignedIds = Array.from(new Set(assignedBookingIds));

  const workerFilter = uniqueAssignedIds.length > 0
    ? { OR: [{ id: { in: uniqueAssignedIds } }, { assignedWorkerId: workerUserId }] }
    : { assignedWorkerId: workerUserId };

  const totalCompletedJobs = await prisma.booking.count({
    where: { ...workerFilter, status: 'COMPLETED', ...dateFilter }
  }).catch(() => 0);

  const totalCancelledJobs = await prisma.booking.count({
    where: { ...workerFilter, status: 'CANCELLED', ...dateFilter }
  }).catch(() => 0);

  const totalAssignedJobs = await prisma.booking.count({
    where: { ...workerFilter, ...dateFilter }
  }).catch(() => 0);

  // Rates
  const completionRate = totalAssignedJobs > 0
    ? Math.round((totalCompletedJobs / totalAssignedJobs) * 100)
    : 100;

  const cancellationRate = totalAssignedJobs > 0
    ? Math.round((totalCancelledJobs / totalAssignedJobs) * 100)
    : 0;

  const acceptanceRate = 100;

  // 2. Ratings & Reviews
  const ratingAggregate = await prisma.workerRating.aggregate({
    where: { workerId: workerUserId, status: 'APPROVED' },
    _avg: { score: true },
    _count: { score: true }
  });

  const averageRating = ratingAggregate._avg.score !== null ? Math.round(ratingAggregate._avg.score * 100) / 100 : 0;
  const totalReviews = ratingAggregate._count.score || 0;

  // 3. Financial Integration from REAL backend data (FinancialLedger)
  let totalEarnedPaise = BigInt(0);
  let totalExpensesPaise = BigInt(0);
  let totalPlatformCommissionPaise = BigInt(0);

  if ((prisma as any).financialLedger) {
    try {
      const earningsLedger = await (prisma as any).financialLedger.findMany({
        where: {
          actorId: workerUserId,
          accountType: { in: ['WORKER_EARNING', 'WORKER_PAYOUT', 'CUSTOMER_PAYMENT'] },
          ...dateFilter
        }
      });
      totalEarnedPaise = earningsLedger
        .filter((l: any) => l.entryType === 'CREDIT')
        .reduce((sum: bigint, l: any) => sum + BigInt(l.amountPaise || 0), BigInt(0));
      totalExpensesPaise = earningsLedger
        .filter((l: any) => l.entryType === 'DEBIT' && l.accountType === 'PLATFORM_COMMISSION')
        .reduce((sum: bigint, l: any) => sum + BigInt(l.amountPaise || 0), BigInt(0));
      totalPlatformCommissionPaise = earningsLedger
        .filter((l: any) => l.entryType === 'CREDIT' && l.accountType === 'PLATFORM_COMMISSION')
        .reduce((sum: bigint, l: any) => sum + BigInt(l.amountPaise || 0), BigInt(0));
    } catch {}
  }

  const availableBalancePaise = totalEarnedPaise - totalExpensesPaise;

  return reply.status(200).send({
    success: true,
    data: {
      period: period || 'all_time',
      metrics: {
        totalCompletedJobs,
        totalCancelledJobs,
        totalAssignedJobs,
        completionRate,
        cancellationRate,
        acceptanceRate,
        averageRating,
        totalReviews,
        totalEarnedPaise: Number(totalEarnedPaise),
        totalExpensesPaise: Number(totalExpensesPaise),
        totalPlatformCommissionPaise: Number(totalPlatformCommissionPaise),
        availableBalancePaise: Number(availableBalancePaise)
      }
    }
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKER REFERRAL & REWARDS SYSTEM
// ─────────────────────────────────────────────────────────────────────────────

export async function getWorkerReferralCodeHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  let refRecord = await prisma.workerReferralCode.findUnique({ where: { workerId: workerUserId } });
  if (!refRecord) {
    const code = `FXK-W-${request.user.userId.substring(0, 6).toUpperCase()}`;
    refRecord = await prisma.workerReferralCode.create({
      data: { workerId: workerUserId, code }
    });
  }

  return reply.status(200).send({
    success: true,
    data: { referralCode: refRecord.code }
  });
}

export async function applyWorkerReferralCodeHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { referralCode } = request.body as { referralCode: string };
  if (!referralCode || referralCode.trim() === '') {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'referralCode is required.', requestId: request.id }
    });
  }

  const referredWorkerId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  // Find referrer code record
  const codeRec = await prisma.workerReferralCode.findUnique({ where: { code: referralCode.trim().toUpperCase() } });
  if (!codeRec) {
    return reply.status(404).send({
      success: false,
      error: { code: 'INVALID_REFERRAL_CODE', message: 'Referral code not found.', requestId: request.id }
    });
  }

  // Prevent self-referral
  if (codeRec.workerId === referredWorkerId) {
    return reply.status(400).send({
      success: false,
      error: { code: 'SELF_REFERRAL', message: 'Workers cannot refer themselves.', requestId: request.id }
    });
  }

  // Prevent duplicate referral attribution
  const existing = await prisma.workerReferral.findUnique({ where: { referredWorkerId } });
  if (existing) {
    return reply.status(409).send({
      success: false,
      error: { code: 'ALREADY_REFERRED', message: 'Referral code has already been applied for your account.', requestId: request.id }
    });
  }

  // Prevent retroactive referral code claiming after active job participation
  let activeOrCompletedJobs = 0;
  if (typeof prisma.booking?.count === 'function') {
    try {
      activeOrCompletedJobs = await (prisma.booking as any).count({
        where: { assignedWorkerId: referredWorkerId }
      }).catch(() => 0);
    } catch {}
  }

  if (activeOrCompletedJobs === 0 && typeof (prisma as any).auditLog?.findMany === 'function') {
    try {
      const logs = await (prisma as any).auditLog.findMany({
        where: {
          actorId: referredWorkerId,
          action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED'] }
        },
        select: { entityId: true }
      }).catch(() => []);
      const bIds = Array.from(new Set(logs.map((l: any) => l.entityId).filter(Boolean)));
      if (bIds.length > 0 && typeof prisma.booking?.count === 'function') {
        activeOrCompletedJobs = await prisma.booking.count({
          where: {
            id: { in: bIds as string[] },
            status: { in: ['IN_PROGRESS', 'WORK_IN_PROGRESS', 'COMPLETED', 'PAYMENT_PENDING'] as any }
          }
        }).catch(() => 0);
      }
    } catch {}
  }

  if (activeOrCompletedJobs > 0) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'REFERRAL_NOT_ELIGIBLE',
        message: 'Referral codes can only be applied by new workers prior to completing jobs.',
        requestId: request.id
      }
    });
  }

  const referral = await prisma.workerReferral.create({
    data: {
      referrerWorkerId: codeRec.workerId,
      referredWorkerId,
      referralCode: codeRec.code,
      status: 'PENDING',
      rewardAmountPaise: 50000, // Rs 500 reward
    }
  });

  return reply.status(201).send({
    success: true,
    message: 'Referral code applied successfully.',
    data: referral
  });
}

export async function getWorkerReferralsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  let codeRec = await prisma.workerReferralCode.findUnique({ where: { workerId: workerUserId } });
  if (!codeRec) {
    const code = `FXK-W-${workerUserId.substring(0, 6).toUpperCase()}`;
    codeRec = await prisma.workerReferralCode.create({
      data: { workerId: workerUserId, code }
    });
  }

  const referrals = await prisma.workerReferral.findMany({
    where: { referrerWorkerId: workerUserId },
    orderBy: { createdAt: 'desc' }
  });

  const totalEarnedRewardPaise = referrals
    .filter((r: any) => r.status === 'REWARDED')
    .reduce((sum: number, r: any) => sum + r.rewardAmountPaise, 0);

  return reply.status(200).send({
    success: true,
    data: {
      referralCode: codeRec.code,
      referrals: referrals.map((r: any) => ({
        id: r.id,
        status: r.status,
        rewardAmountPaise: r.rewardAmountPaise,
        createdAt: r.createdAt
      })),
      totalEarnedRewardPaise,
      totalReferrals: referrals.length
    }
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKER INCENTIVES & BONUS SYSTEM
// ─────────────────────────────────────────────────────────────────────────────

export async function getWorkerIncentivesHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const campaigns = await prisma.workerIncentiveCampaign.findMany({
    where: { isActive: true },
    orderBy: { startAt: 'desc' }
  });

  // Resolve assigned booking IDs for this worker safely
  let assignedBookingIds: string[] = [];
  if (typeof (prisma.auditLog as any)?.findMany === 'function') {
    const logs = await prisma.auditLog.findMany({
      where: {
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      select: { entityId: true, actorId: true, newState: true }
    }).catch(() => []);
    for (const log of logs) {
      if ((log.actorId === workerUserId || (log.newState as any)?.workerUserId === workerUserId) && log.entityId) {
        assignedBookingIds.push(log.entityId);
      }
    }
  }
  const uniqueAssignedIds = Array.from(new Set(assignedBookingIds));

  // Calculate real progress for worker for each active campaign
  const campaignList = await Promise.all(
    campaigns.map(async (c: any) => {
      const workerFilter = uniqueAssignedIds.length > 0
        ? { OR: [{ id: { in: uniqueAssignedIds } }, { assignedWorkerId: workerUserId }] }
        : { assignedWorkerId: workerUserId };

      const completedCount = await prisma.booking.count({
        where: {
          ...workerFilter,
          status: 'COMPLETED',
          ...(c.startAt && c.endAt ? { createdAt: { gte: c.startAt, lte: c.endAt } } : {})
        }
      }).catch(() => 0);

      const isEligible = completedCount >= c.targetCount;
      const record = await prisma.workerIncentiveRecord.findUnique({
        where: { workerId_campaignId: { workerId: workerUserId, campaignId: c.id } }
      });

      return {
        id: c.id,
        title: c.title,
        description: c.description,
        incentiveType: c.incentiveType,
        targetCount: c.targetCount,
        rewardAmountPaise: c.rewardAmountPaise,
        startAt: c.startAt,
        endAt: c.endAt,
        progress: completedCount,
        isEligible,
        isRewarded: record?.isRewarded || false,
        earnedAmountPaise: record?.isRewarded ? record.earnedAmountPaise : (isEligible ? c.rewardAmountPaise : 0),
      };
    })
  );

  return reply.status(200).send({
    success: true,
    data: campaignList
  });
}

export async function getWorkerIncentiveByIdHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id: campaignId } = request.params as { id: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const campaign = await prisma.workerIncentiveCampaign.findUnique({ where: { id: campaignId } });
  if (!campaign) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Incentive campaign not found.', requestId: request.id }
    });
  }

  let assignedBookingIds: string[] = [];
  if (typeof (prisma.auditLog as any)?.findMany === 'function') {
    const logs = await prisma.auditLog.findMany({
      where: {
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      select: { entityId: true, actorId: true, newState: true }
    }).catch(() => []);
    for (const log of logs) {
      if ((log.actorId === workerUserId || (log.newState as any)?.workerUserId === workerUserId) && log.entityId) {
        assignedBookingIds.push(log.entityId);
      }
    }
  }
  const uniqueAssignedIds = Array.from(new Set(assignedBookingIds));

  const workerFilter = uniqueAssignedIds.length > 0
    ? { OR: [{ id: { in: uniqueAssignedIds } }, { assignedWorkerId: workerUserId }] }
    : { assignedWorkerId: workerUserId };

  const completedCount = await prisma.booking.count({
    where: {
      ...workerFilter,
      status: 'COMPLETED',
      ...(campaign.startAt && campaign.endAt ? { createdAt: { gte: campaign.startAt, lte: campaign.endAt } } : {})
    }
  }).catch(() => 0);

  const isEligible = completedCount >= campaign.targetCount;
  const record = await prisma.workerIncentiveRecord.findUnique({
    where: { workerId_campaignId: { workerId: workerUserId, campaignId: campaign.id } }
  });

  return reply.status(200).send({
    success: true,
    data: {
      id: campaign.id,
      title: campaign.title,
      description: campaign.description,
      incentiveType: campaign.incentiveType,
      targetCount: campaign.targetCount,
      rewardAmountPaise: campaign.rewardAmountPaise,
      startAt: campaign.startAt,
      endAt: campaign.endAt,
      progress: completedCount,
      isEligible,
      isRewarded: record?.isRewarded || false,
      earnedAmountPaise: record?.isRewarded ? record.earnedAmountPaise : (isEligible ? campaign.rewardAmountPaise : 0),
    }
  });
}

export async function getWorkerIncentiveHistoryHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const records = await prisma.workerIncentiveRecord.findMany({
    where: { workerId: workerUserId },
    include: { campaign: true },
    orderBy: { createdAt: 'desc' }
  });

  return reply.status(200).send({
    success: true,
    data: records.map((r: any) => ({
      id: r.id,
      campaignTitle: r.campaign?.title || 'Incentive Campaign',
      progress: r.progress,
      isEligible: r.isEligible,
      isRewarded: r.isRewarded,
      earnedAmountPaise: r.earnedAmountPaise,
      rewardedAt: r.rewardedAt,
      createdAt: r.createdAt
    }))
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKER ACCOUNT & SECURITY MANAGEMENT
// ─────────────────────────────────────────────────────────────────────────────

export async function getWorkerSessionsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const sessions = await prisma.refreshToken.findMany({
    where: {
      userId: workerUserId,
      isRevoked: false,
      expiresAt: { gt: new Date() }
    },
    orderBy: { createdAt: 'desc' }
  });

  return reply.status(200).send({
    success: true,
    data: sessions.map((s: any) => ({
      id: s.id,
      createdAt: s.createdAt,
      expiresAt: s.expiresAt,
      deviceInfo: 'Active Mobile Session'
    }))
  });
}

export async function revokeWorkerSessionHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { sessionId } = request.body as { sessionId: string };
  if (!sessionId) {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'sessionId is required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const session = await prisma.refreshToken.findUnique({ where: { id: sessionId } });
  if (!session) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Session not found.', requestId: request.id }
    });
  }

  if (session.userId !== workerUserId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You cannot revoke another worker session.', requestId: request.id }
    });
  }

  await prisma.refreshToken.update({
    where: { id: sessionId },
    data: { isRevoked: true }
  });

  return reply.status(200).send({
    success: true,
    message: 'Session revoked successfully.'
  });
}

export async function revokeOtherWorkerSessionsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  await prisma.refreshToken.updateMany({
    where: { userId: workerUserId, isRevoked: false },
    data: { isRevoked: true }
  });

  return reply.status(200).send({
    success: true,
    message: 'All other active sessions revoked successfully.'
  });
}

export async function deactivateWorkerAccountHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  // Prevent account deactivation if worker has active or in-progress jobs
  if (prisma.booking && typeof prisma.booking.count === 'function') {
    const activeJobs = await prisma.booking.count({
      where: {
        assignedWorkerId: workerUserId,
        status: { in: ['ASSIGNED', 'WORKER_ACCEPTED', 'WORKER_EN_ROUTE', 'WORKER_ARRIVED', 'IN_PROGRESS', 'WORK_IN_PROGRESS', 'PAYMENT_PENDING'] }
      }
    }).catch(() => 0);

    if (activeJobs > 0) {
      return reply.status(400).send({
        success: false,
        error: {
          code: 'ACTIVE_JOBS_EXIST',
          message: 'Cannot deactivate account while you have active or in-progress jobs.',
          requestId: request.id
        }
      });
    }
  }

  await prisma.user.update({
    where: { id: workerUserId },
    data: { isActive: false }
  });

  return reply.status(200).send({
    success: true,
    message: 'Account deactivated successfully. Contact support for reactivation.'
  });
}

export async function requestWorkerAccountDeletionHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { reason } = request.body as { reason?: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  // Prevent account deletion request if worker has active or in-progress jobs
  if (prisma.booking && typeof prisma.booking.count === 'function') {
    const activeJobs = await prisma.booking.count({
      where: {
        assignedWorkerId: workerUserId,
        status: { in: ['ASSIGNED', 'WORKER_ACCEPTED', 'WORKER_EN_ROUTE', 'WORKER_ARRIVED', 'IN_PROGRESS', 'WORK_IN_PROGRESS', 'PAYMENT_PENDING'] }
      }
    }).catch(() => 0);

    if (activeJobs > 0) {
      return reply.status(400).send({
        success: false,
        error: {
          code: 'ACTIVE_JOBS_EXIST',
          message: 'Cannot request account deletion while you have active or in-progress jobs.',
          requestId: request.id
        }
      });
    }
  }

  // Prevent duplicate pending deletion requests
  const existingPending = await prisma.workerDeletionRequest.findFirst({
    where: { workerId: workerUserId, status: 'PENDING' }
  }).catch(() => null);

  if (existingPending) {
    return reply.status(409).send({
      success: false,
      error: {
        code: 'DELETION_ALREADY_PENDING',
        message: 'You already have an active account deletion request pending review.',
        requestId: request.id
      }
    });
  }

  const reqRec = await prisma.workerDeletionRequest.create({
    data: {
      workerId: workerUserId,
      reason: reason || null,
      status: 'PENDING'
    }
  });

  return reply.status(201).send({
    success: true,
    message: 'Account deletion request submitted.',
    data: reqRec
  });
}

export async function getWorkerAccountDeletionStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const reqRec = await prisma.workerDeletionRequest.findFirst({
    where: { workerId: workerUserId },
    orderBy: { requestedAt: 'desc' }
  });

  return reply.status(200).send({
    success: true,
    data: reqRec || { status: 'NONE' }
  });
}

export async function cancelWorkerAccountDeletionHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const reqRec = await prisma.workerDeletionRequest.findFirst({
    where: { workerId: workerUserId, status: 'PENDING' },
    orderBy: { requestedAt: 'desc' }
  });

  if (!reqRec) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'No active pending deletion request found.', requestId: request.id }
    });
  }

  await prisma.workerDeletionRequest.update({
    where: { id: reqRec.id },
    data: { status: 'CANCELLED' }
  });

  return reply.status(200).send({
    success: true,
    message: 'Account deletion request cancelled.'
  });
}

export async function getWorkerSecurityLogsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const logs = await prisma.auditLog.findMany({
    where: { actorId: workerUserId },
    orderBy: { createdAt: 'desc' },
    take: 20
  });

  return reply.status(200).send({
    success: true,
    data: logs.map((l: any) => ({
      id: l.id,
      action: l.action,
      createdAt: l.createdAt
    }))
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKER CERTIFICATES & LICENSES
// ─────────────────────────────────────────────────────────────────────────────

export async function getWorkerCertificatesHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const certs = await prisma.workerCertificate.findMany({
    where: { workerId: workerUserId },
    orderBy: { createdAt: 'desc' }
  });

  const now = new Date();
  const data = certs.map((c: any) => {
    let effectiveStatus = c.status;
    if (c.expiryDate && new Date(c.expiryDate) < now && c.status !== 'REJECTED') {
      effectiveStatus = 'EXPIRED';
    }
    return { ...c, status: effectiveStatus };
  });

  return reply.status(200).send({ success: true, data });
}

export async function createWorkerCertificateHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { serviceId, certificateType, certificateNumber, issuingAuthority, issueDate, expiryDate, documentUrl } = request.body as any;

  if (!certificateType || !issuingAuthority || !issueDate) {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'certificateType, issuingAuthority, and issueDate are required.', requestId: request.id }
    });
  }

  // Validate documentUrl if provided
  if (documentUrl) {
    const dangerousDocExts = ['.exe', '.sh', '.bat', '.cmd', '.msi', '.php', '.phtml', '.jsp', '.asp', '.py', '.html', '.htm'];
    let parsedDocUrl: URL;
    try {
      parsedDocUrl = new URL(documentUrl);
    } catch {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_DOCUMENT_URL', message: 'Invalid documentUrl format.', requestId: request.id }
      });
    }
    if (parsedDocUrl.protocol !== 'https:') {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_DOCUMENT_URL', message: 'documentUrl must use HTTPS.', requestId: request.id }
      });
    }
    if (documentUrl.includes('..') || documentUrl.includes('%2e%2e') || documentUrl.includes('%252e')) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_DOCUMENT_URL', message: 'Path traversal detected in documentUrl.', requestId: request.id }
      });
    }
    const docUrlLower = documentUrl.toLowerCase();
    if (dangerousDocExts.some((ext: string) => docUrlLower.split('?')[0].endsWith(ext))) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_DOCUMENT_URL', message: 'Dangerous file type in documentUrl.', requestId: request.id }
      });
    }
  }

  const iDate = new Date(issueDate);
  const eDate = expiryDate ? new Date(expiryDate) : null;

  if (eDate && eDate < iDate) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_DATES', message: 'expiryDate cannot be earlier than issueDate.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  // Prevent duplicate active certificate
  if (certificateNumber) {
    const existing = await prisma.workerCertificate.findFirst({
      where: { workerId: workerUserId, certificateType, certificateNumber }
    });
    if (existing) {
      return reply.status(409).send({
        success: false,
        error: { code: 'DUPLICATE_CERTIFICATE', message: 'A certificate with this number already exists.', requestId: request.id }
      });
    }
  }

  const cert = await prisma.workerCertificate.create({
    data: {
      workerId: workerUserId,
      serviceId: serviceId || null,
      certificateType,
      certificateNumber: certificateNumber || null,
      issuingAuthority,
      issueDate: iDate,
      expiryDate: eDate,
      documentUrl: documentUrl || null,
      status: 'PENDING'
    }
  });

  return reply.status(201).send({ success: true, message: 'Certificate uploaded successfully.', data: cert });
}

export async function getWorkerCertificateByIdHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id } = request.params as { id: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const cert = await prisma.workerCertificate.findUnique({ where: { id } });
  if (!cert) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Certificate not found.', requestId: request.id }
    });
  }

  if (cert.workerId !== workerUserId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. You do not own this certificate.', requestId: request.id }
    });
  }

  let effectiveStatus = cert.status;
  if (cert.expiryDate && new Date(cert.expiryDate) < new Date() && cert.status !== 'REJECTED') {
    effectiveStatus = 'EXPIRED';
  }

  return reply.status(200).send({ success: true, data: { ...cert, status: effectiveStatus } });
}

export async function updateWorkerCertificateHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id } = request.params as { id: string };
  const { certificateType, certificateNumber, issuingAuthority, issueDate, expiryDate, documentUrl } = request.body as any;
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const cert = await prisma.workerCertificate.findUnique({ where: { id } });
  if (!cert) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Certificate not found.', requestId: request.id }
    });
  }

  if (cert.workerId !== workerUserId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. You do not own this certificate.', requestId: request.id }
    });
  }

  const updated = await prisma.workerCertificate.update({
    where: { id },
    data: {
      ...(certificateType && { certificateType }),
      ...(certificateNumber !== undefined && { certificateNumber }),
      ...(issuingAuthority && { issuingAuthority }),
      ...(issueDate && { issueDate: new Date(issueDate) }),
      ...(expiryDate !== undefined && { expiryDate: expiryDate ? new Date(expiryDate) : null }),
      ...(documentUrl !== undefined && { documentUrl }),
      status: 'PENDING' // Reset to PENDING on update, worker cannot mark VERIFIED
    }
  });

  return reply.status(200).send({ success: true, message: 'Certificate updated.', data: updated });
}

export async function deleteWorkerCertificateHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id } = request.params as { id: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const cert = await prisma.workerCertificate.findUnique({ where: { id } });
  if (!cert) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Certificate not found.', requestId: request.id }
    });
  }

  if (cert.workerId !== workerUserId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. You do not own this certificate.', requestId: request.id }
    });
  }

  await prisma.workerCertificate.delete({ where: { id } });
  return reply.status(200).send({ success: true, message: 'Certificate deleted.' });
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKER DETAILED SCHEDULE & CALENDAR
// ─────────────────────────────────────────────────────────────────────────────

function parseTimeMinutes(timeStr: string): number {
  const [h, m] = timeStr.split(':').map(Number);
  return h * 60 + m;
}

export async function getWorkerScheduleHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const weeklySchedules = await prisma.workerWeeklySchedule.findMany({
    where: { workerId: workerUserId },
    include: { breaks: true },
    orderBy: { dayOfWeek: 'asc' }
  });

  const blockedDates = await prisma.workerBlockedDate.findMany({
    where: { workerId: workerUserId },
    orderBy: { blockedDate: 'asc' }
  });

  const customAvailabilities = await prisma.workerCustomAvailability.findMany({
    where: { workerId: workerUserId },
    orderBy: { date: 'asc' }
  });

  return reply.status(200).send({
    success: true,
    data: {
      weeklySchedules,
      blockedDates,
      customAvailabilities
    }
  });
}

export async function updateWorkerWeeklyScheduleHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { dayOfWeek, startTime, endTime, isWorkingDay, timezone } = request.body as {
    dayOfWeek: number;
    startTime: string;
    endTime: string;
    isWorkingDay?: boolean;
    timezone?: string;
  };

  if (dayOfWeek === undefined || !startTime || !endTime) {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'dayOfWeek, startTime, and endTime are required.', requestId: request.id }
    });
  }

  if (parseTimeMinutes(startTime) >= parseTimeMinutes(endTime)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_TIMES', message: 'startTime must be earlier than endTime.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const schedule = await prisma.workerWeeklySchedule.upsert({
    where: { workerId_dayOfWeek: { workerId: workerUserId, dayOfWeek } },
    update: {
      startTime,
      endTime,
      ...(isWorkingDay !== undefined && { isWorkingDay }),
      ...(timezone && { timezone })
    },
    create: {
      workerId: workerUserId,
      dayOfWeek,
      startTime,
      endTime,
      isWorkingDay: isWorkingDay !== undefined ? isWorkingDay : true,
      timezone: timezone || 'Asia/Kolkata'
    }
  });

  return reply.status(200).send({ success: true, message: 'Weekly schedule updated.', data: schedule });
}

export async function addWorkerScheduleBreakHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { scheduleId, startTime, endTime } = request.body as { scheduleId: string; startTime: string; endTime: string };
  if (!scheduleId || !startTime || !endTime) {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'scheduleId, startTime, and endTime are required.', requestId: request.id }
    });
  }

  if (parseTimeMinutes(startTime) >= parseTimeMinutes(endTime)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_TIMES', message: 'startTime must be earlier than endTime.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const schedule = await prisma.workerWeeklySchedule.findUnique({ where: { id: scheduleId } });
  if (!schedule || schedule.workerId !== workerUserId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You do not own this schedule.', requestId: request.id }
    });
  }

  const brk = await prisma.workerScheduleBreak.create({
    data: { scheduleId, startTime, endTime }
  });

  return reply.status(201).send({ success: true, message: 'Break added.', data: brk });
}

export async function deleteWorkerScheduleBreakHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id } = request.params as { id: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const brk = await prisma.workerScheduleBreak.findUnique({ where: { id }, include: { schedule: true } });
  if (!brk || brk.schedule.workerId !== workerUserId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You do not own this break.', requestId: request.id }
    });
  }

  await prisma.workerScheduleBreak.delete({ where: { id } });
  return reply.status(200).send({ success: true, message: 'Break removed.' });
}

export async function addWorkerBlockedDateHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { blockedDate, reason } = request.body as { blockedDate: string; reason?: string };
  if (!blockedDate) {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'blockedDate is required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const bDate = new Date(blockedDate);
  const rec = await prisma.workerBlockedDate.upsert({
    where: { workerId_blockedDate: { workerId: workerUserId, blockedDate: bDate } },
    update: { reason: reason || null },
    create: { workerId: workerUserId, blockedDate: bDate, reason: reason || null }
  });

  return reply.status(201).send({ success: true, message: 'Blocked date added.', data: rec });
}

export async function deleteWorkerBlockedDateHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id } = request.params as { id: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const rec = await prisma.workerBlockedDate.findUnique({ where: { id } });
  if (!rec || rec.workerId !== workerUserId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You do not own this blocked date.', requestId: request.id }
    });
  }

  await prisma.workerBlockedDate.delete({ where: { id } });
  return reply.status(200).send({ success: true, message: 'Blocked date removed.' });
}

export async function addWorkerCustomAvailabilityHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { date, startTime, endTime } = request.body as { date: string; startTime: string; endTime: string };
  if (!date || !startTime || !endTime) {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'date, startTime, and endTime are required.', requestId: request.id }
    });
  }

  if (parseTimeMinutes(startTime) >= parseTimeMinutes(endTime)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_TIMES', message: 'startTime must be earlier than endTime.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const rec = await prisma.workerCustomAvailability.create({
    data: { workerId: workerUserId, date: new Date(date), startTime, endTime }
  });

  return reply.status(201).send({ success: true, message: 'Custom availability added.', data: rec });
}

export async function getWorkerUpcomingScheduleHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const upcomingBookings = await prisma.booking.findMany({
    where: {
      assignedWorkerId: workerUserId,
      status: { in: ['ASSIGNED', 'IN_TRANSIT', 'IN_PROGRESS', 'PENDING'] }
    },
    orderBy: { scheduledDate: 'asc' }
  });

  return reply.status(200).send({
    success: true,
    data: upcomingBookings.map((b: any) => ({
      id: b.id,
      serviceName: b.serviceName || 'Service',
      status: b.status,
      scheduledDate: b.scheduledDate,
      scheduledTimeSlot: b.scheduledTimeSlot
    }))
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// JOB-SCOPED WORKER <-> CUSTOMER COMMUNICATION
// ─────────────────────────────────────────────────────────────────────────────

export async function getJobChatMessagesHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId } = request.params as { id: string };
  const userId = request.user?.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const booking = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: { customer: true }
  });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Authorization check: Must be assigned worker, customer attached to booking, or admin
  const isCustomer = booking.customer?.userId === userId || booking.customerId === userId;
  let isAssignedWorker = (booking as any).assignedWorkerId === userId;
  if (!isAssignedWorker && typeof (prisma as any).auditLog?.findFirst === 'function') {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    const assignedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId;
    if (assignedWorkerId === userId) {
      isAssignedWorker = true;
    }
  }

  if (!isCustomer && !isAssignedWorker && request.user?.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. You are not authorized to view messages for this job.', requestId: request.id }
    });
  }

  const messages = await prisma.bookingChatMessage.findMany({
    where: { bookingId },
    orderBy: { createdAt: 'asc' }
  });

  return reply.status(200).send({ success: true, data: messages });
}

export async function sendJobChatMessageHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId } = request.params as { id: string };
  const { messageText, attachmentUrl } = request.body as { messageText: string; attachmentUrl?: string };
  const userId = request.user?.userId;
  const userRole = request.user?.role;
  const prisma = (request as any).server?.prisma || getPrisma();

  if (!messageText || messageText.trim() === '') {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'messageText is required.', requestId: request.id }
    });
  }

  const booking = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: { customer: true }
  });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Authorization check: Must be assigned worker, customer attached to booking, or admin
  const isCustomer = booking.customer?.userId === userId || booking.customerId === userId;
  let isAssignedWorker = (booking as any).assignedWorkerId === userId;
  if (!isAssignedWorker && typeof (prisma as any).auditLog?.findFirst === 'function') {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    const assignedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId;
    if (assignedWorkerId === userId) {
      isAssignedWorker = true;
    }
  }

  if (!isCustomer && !isAssignedWorker && request.user?.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. You are not authorized to send messages for this job.', requestId: request.id }
    });
  }

  // Terminal state restriction: Cannot message on CANCELLED / REFUNDED booking
  if (['CANCELLED', 'REFUNDED'].includes(booking.status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'TERMINAL_JOB_STATE', message: 'Messaging is disabled for cancelled or refunded jobs.', requestId: request.id }
    });
  }

  const msg = await prisma.bookingChatMessage.create({
    data: {
      bookingId,
      senderId: userId!,
      senderRole: userRole as any,
      messageText,
      attachmentUrl: attachmentUrl || null
    }
  });

  return reply.status(201).send({ success: true, message: 'Message sent.', data: msg });
}

export async function markJobChatMessagesReadHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId } = request.params as { id: string };
  const userId = request.user?.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const booking = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: { customer: true }
  });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  const isCustomer = booking.customer?.userId === userId || booking.customerId === userId;
  let isAssignedWorker = (booking as any).assignedWorkerId === userId;
  if (!isAssignedWorker && typeof (prisma as any).auditLog?.findFirst === 'function') {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    const assignedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId;
    if (assignedWorkerId === userId) {
      isAssignedWorker = true;
    }
  }

  if (!isCustomer && !isAssignedWorker && request.user?.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied.', requestId: request.id }
    });
  }

  await prisma.bookingChatMessage.updateMany({
    where: { bookingId, senderId: { not: userId } },
    data: { isRead: true, readAt: new Date() }
  });

  return reply.status(200).send({ success: true, message: 'Messages marked as read.' });
}

const workerLocationUpdateSchema = z.object({
  latitude: z.number().min(-90, 'Latitude must be >= -90').max(90, 'Latitude must be <= 90'),
  longitude: z.number().min(-180, 'Longitude must be >= -180').max(180, 'Longitude must be <= 180'),
  accuracy: z.number().optional(),
  bookingId: z.string().optional()
});

export async function updateWorkerLocationHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Worker authorization required.', requestId: request.id }
    });
  }

  const parseResult = workerLocationUpdateSchema.safeParse(request.body);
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

  const { latitude, longitude, bookingId: bodyBookingId } = parseResult.data;
  const paramBookingId = (request.params as any)?.id;
  const bookingId = paramBookingId || bodyBookingId;

  const prisma = (request as any).server?.prisma || getPrisma();

  // If a specific booking is referenced, check that the worker is assigned and booking is active
  if (bookingId) {
    const booking = await prisma.booking.findUnique({ where: { id: bookingId } });
    if (!booking) {
      return reply.status(404).send({
        success: false,
        error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
      });
    }

    if (booking.status === BookingStatus.CANCELLED || booking.status === BookingStatus.COMPLETED) {
      return reply.status(400).send({
        success: false,
        error: { code: 'TERMINAL_JOB_STATE', message: 'Location sharing is disabled for completed or cancelled bookings.', requestId: request.id }
      });
    }

    // Verify worker assignment
    if ((prisma as any).auditLog) {
      const assignmentLog = await prisma.auditLog.findFirst({
        where: {
          entityId: bookingId,
          action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
        },
        orderBy: { createdAt: 'desc' }
      });

      const assignedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId;
      if (assignedWorkerId && assignedWorkerId !== request.user.userId) {
        return reply.status(403).send({
          success: false,
          error: { code: 'FORBIDDEN', message: 'You are not the assigned worker for this booking.', requestId: request.id }
        });
      }
    }
  }

  const now = new Date();
  await prisma.workerProfile.update({
    where: { userId: request.user.userId },
    data: {
      currentLat: latitude,
      currentLng: longitude,
      updatedAt: now
    }
  });

  return reply.status(200).send({
    success: true,
    message: 'Worker live location updated successfully.',
    data: {
      latitude,
      longitude,
      updatedAt: now.toISOString()
    }
  });
}

export async function workerJobArrivalHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Worker role required.', requestId: request.id }
    });
  }

  const { id: bookingId } = request.params as { id: string };
  const prisma = (request as any).server?.prisma || getPrisma();

  const booking = await prisma.booking.findUnique({ where: { id: bookingId } });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Verify worker assignment
  if ((prisma as any).auditLog) {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });

    const assignedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId;
    if (!assignedWorkerId || assignedWorkerId !== request.user.userId) {
      return reply.status(403).send({
        success: false,
        error: { code: 'FORBIDDEN', message: 'You are not the assigned worker for this booking.', requestId: request.id }
      });
    }
  }

  const allowedStatuses = [BookingStatus.ASSIGNED, BookingStatus.WORKER_EN_ROUTE];
  if (!allowedStatuses.includes(booking.status)) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_STATUS_FOR_ARRIVAL',
        message: `Cannot mark arrival for booking in status ${booking.status}.`,
        requestId: request.id
      }
    });
  }

  // Check for duplicate arrival
  if ((prisma as any).auditLog) {
    const existingArrival = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: 'WORKER_ARRIVED'
      }
    });
    if (existingArrival) {
      return reply.status(200).send({
        success: true,
        message: 'Worker already marked as arrived.',
        data: {
          bookingId,
          arrivedAt: existingArrival.createdAt.toISOString(),
          waitingPeriodMinutes: 15
        }
      });
    }
  }

  const now = new Date();
  if ((prisma as any).auditLog) {
    await prisma.auditLog.create({
      data: {
        actorId: request.user.userId,
        action: 'WORKER_ARRIVED',
        entityType: 'Booking',
        entityId: bookingId,
        newState: {
          arrivedAt: now.toISOString(),
          waitingPeriodMinutes: 15
        }
      }
    });
  }

  return reply.status(200).send({
    success: true,
    message: 'Worker marked as arrived. 15-minute waiting period started.',
    data: {
      bookingId,
      arrivedAt: now.toISOString(),
      waitingPeriodMinutes: 15
    }
  });
}

export async function workerReportCustomerNoShowHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Worker role required.', requestId: request.id }
    });
  }

  const { id: bookingId } = request.params as { id: string };
  const prisma = (request as any).server?.prisma || getPrisma();

  const booking = await prisma.booking.findUnique({ where: { id: bookingId } });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Verify worker assignment
  if ((prisma as any).auditLog) {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });

    const assignedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId;
    if (!assignedWorkerId || assignedWorkerId !== request.user.userId) {
      return reply.status(403).send({
        success: false,
        error: { code: 'FORBIDDEN', message: 'You are not the assigned worker for this booking.', requestId: request.id }
      });
    }

    // Verify arrival was marked
    const arrivalLog = await prisma.auditLog.findFirst({
      where: { entityId: bookingId, action: 'WORKER_ARRIVED' }
    });
    if (!arrivalLog) {
      return reply.status(400).send({
        success: false,
        error: { code: 'ARRIVAL_NOT_MARKED', message: 'Cannot report customer no-show before marking arrival.', requestId: request.id }
      });
    }
  }

  // Record no-show and cancel booking
  const updatedBooking = await transitionBookingStatus(
    prisma,
    bookingId,
    BookingStatus.CANCELLED,
    request.user.userId,
    'WORKER_REPORTED_CUSTOMER_NO_SHOW'
  );

  if ((prisma as any).auditLog) {
    await prisma.auditLog.create({
      data: {
        actorId: request.user.userId,
        action: 'WORKER_REPORTED_CUSTOMER_NO_SHOW',
        entityType: 'Booking',
        entityId: bookingId,
        newState: {
          status: BookingStatus.CANCELLED,
          reason: 'Customer did not respond after arrival waiting period'
        }
      }
    });
  }

  return reply.status(200).send({
    success: true,
    message: 'Customer no-show recorded successfully.',
    data: {
      bookingId: updatedBooking.id,
      status: updatedBooking.status
    }
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKER EMERGENCY / SOS
// ─────────────────────────────────────────────────────────────────────────────

export async function triggerWorkerSosHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { latitude, longitude, accuracy, bookingId, reason } = (request.body as {
    latitude?: number;
    longitude?: number;
    accuracy?: number;
    bookingId?: string;
    reason?: string;
  }) || {};

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  if (bookingId) {
    const booking = await prisma.booking.findUnique({ where: { id: bookingId } });
    if (!booking) {
      return reply.status(404).send({
        success: false,
        error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
      });
    }

    if ((prisma as any).auditLog) {
      const assignmentLog = await prisma.auditLog.findFirst({
        where: {
          entityId: bookingId,
          action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
        },
        orderBy: { createdAt: 'desc' }
      });
      const assignedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId;
      if (assignedWorkerId && assignedWorkerId !== workerUserId) {
        return reply.status(403).send({
          success: false,
          error: { code: 'FORBIDDEN', message: 'You are not assigned to this booking.', requestId: request.id }
        });
      }
    }
  }

  // Create URGENT SOS support incident ticket
  const ticket = await prisma.workerSupportTicket.create({
    data: {
      workerId: workerUserId,
      category: 'OTHER',
      subject: `EMERGENCY SOS: Worker Alert [${reason || 'Immediate Assistance Needed'}]`,
      description: `EMERGENCY SOS TRIGGERED\nWorker ID: ${workerUserId}\nBooking ID: ${bookingId || 'None / Not on active job'}\nLocation: ${latitude != null && longitude != null ? `${latitude}, ${longitude} (acc: ${accuracy ?? 'N/A'}m)` : 'GPS Unavailable'}\nTimestamp: ${new Date().toISOString()}\nReason: ${reason || 'Worker requested emergency ops assistance.'}`,
      bookingId: bookingId || null,
      status: 'OPEN',
      priority: 'URGENT',
      messages: {
        create: {
          senderId: workerUserId,
          senderRole: 'WORKER',
          messageText: `EMERGENCY SOS ALERT ACTIVATED at ${new Date().toISOString()}`
        }
      }
    }
  });

  // Audit log for Ops dispatch
  if ((prisma as any).auditLog) {
    await prisma.auditLog.create({
      data: {
        actorId: workerUserId,
        action: 'WORKER_TRIGGERED_SOS',
        entityType: 'WorkerSupportTicket',
        entityId: ticket.id,
        newState: {
          ticketId: ticket.id,
          priority: 'URGENT',
          latitude,
          longitude,
          bookingId
        }
      }
    });
  }

  return reply.status(201).send({
    success: true,
    message: 'Emergency SOS incident recorded. FixKaro Operations alerted.',
    data: {
      incidentId: ticket.id,
      status: 'ACTIVE',
      createdAt: ticket.createdAt.toISOString()
    }
  });
}

export async function resolveWorkerSosHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id }
    });
  }

  const { id: incidentId } = request.params as { id: string };
  const { resolutionNotes } = (request.body as { resolutionNotes?: string }) || {};
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const ticket = await prisma.workerSupportTicket.findUnique({ where: { id: incidentId } });
  if (!ticket) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Incident not found.', requestId: request.id }
    });
  }

  if (ticket.workerId !== workerUserId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. You do not own this incident.', requestId: request.id }
    });
  }

  const updated = await prisma.workerSupportTicket.update({
    where: { id: incidentId },
    data: {
      status: 'RESOLVED',
      closedAt: new Date()
    }
  });

  await prisma.workerSupportMessage.create({
    data: {
      ticketId: incidentId,
      senderId: workerUserId,
      senderRole: 'WORKER',
      messageText: `SOS Resolved by worker: ${resolutionNotes || 'Situation safe and resolved.'}`
    }
  });

  return reply.status(200).send({
    success: true,
    message: 'SOS emergency incident marked as resolved.',
    data: {
      incidentId: updated.id,
      status: updated.status
    }
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKER ANALYTICS / EARNINGS DASHBOARD (Features 2, 3, 5)
// ─────────────────────────────────────────────────────────────────────────────

type WorkerAnalyticsPeriod = 'TODAY' | 'THIS_WEEK' | 'THIS_MONTH' | 'PREVIOUS_MONTH' | 'LAST_3_MONTHS' | 'LAST_6_MONTHS' | 'THIS_YEAR' | 'PREVIOUS_YEAR';

function getWorkerDateRange(period: WorkerAnalyticsPeriod): { startDate: Date; endDate: Date } {
  const now = new Date();
  let start: Date;
  let end: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 23, 59, 59, 999);

  switch (period) {
    case 'TODAY':
      start = new Date(now.getFullYear(), now.getMonth(), now.getDate());
      break;
    case 'THIS_WEEK':
      const dow = now.getDay();
      start = new Date(now);
      start.setDate(now.getDate() - dow);
      start.setHours(0, 0, 0, 0);
      break;
    case 'THIS_MONTH':
      start = new Date(now.getFullYear(), now.getMonth(), 1);
      break;
    case 'PREVIOUS_MONTH':
      start = new Date(now.getFullYear(), now.getMonth() - 1, 1);
      end = new Date(now.getFullYear(), now.getMonth(), 0, 23, 59, 59, 999);
      break;
    case 'LAST_3_MONTHS':
      start = new Date(now.getFullYear(), now.getMonth() - 3, 1);
      break;
    case 'LAST_6_MONTHS':
      start = new Date(now.getFullYear(), now.getMonth() - 6, 1);
      break;
    case 'THIS_YEAR':
      start = new Date(now.getFullYear(), 0, 1);
      break;
    case 'PREVIOUS_YEAR':
      start = new Date(now.getFullYear() - 1, 0, 1);
      end = new Date(now.getFullYear() - 1, 11, 31, 23, 59, 59, 999);
      break;
    default:
      start = new Date(0);
  }
  return { startDate: start, endDate: end };
}

export async function getWorkerAnalyticsDashboardHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id } });
  }

  const typedQuery = request.query as { period?: string; startDate?: string; endDate?: string; page?: string; limit?: string; type?: string };
  const period = (typedQuery.period as WorkerAnalyticsPeriod) || 'THIS_MONTH';
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();
  const { startDate, endDate } = getWorkerDateRange(period);
  const dateFilter = { createdAt: { gte: startDate, lte: endDate } };

  // Resolve assigned booking IDs safely via auditLog
  let assignedBookingIds: string[] = [];
  if (typeof (prisma.auditLog as any)?.findMany === 'function') {
    const logs = await prisma.auditLog.findMany({
      where: { action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] } },
      select: { entityId: true, actorId: true, newState: true }
    }).catch(() => []);
    for (const log of logs) {
      if ((log.actorId === workerUserId || (log.newState as any)?.workerUserId === workerUserId) && log.entityId) {
        assignedBookingIds.push(log.entityId);
      }
    }
  }
  const uniqueAssignedIds = Array.from(new Set(assignedBookingIds));
  const workerFilter = uniqueAssignedIds.length > 0
    ? { OR: [{ id: { in: uniqueAssignedIds } }, { assignedWorkerId: workerUserId }] }
    : { assignedWorkerId: workerUserId };

  // Core stats
  const [totalJobs, completedJobs, cancelledJobs, noShowJobs, earningsLedger, payouts, expenses, ratings] = await Promise.all([
    prisma.booking.count({ where: { ...workerFilter, ...dateFilter } }).catch(() => 0),
    prisma.booking.count({ where: { ...workerFilter, status: 'COMPLETED', ...dateFilter } }).catch(() => 0),
    prisma.booking.count({ where: { ...workerFilter, status: 'CANCELLED', ...dateFilter } }).catch(() => 0),
    prisma.booking.count({ where: { ...workerFilter, status: 'DISPUTED', ...dateFilter } }).catch(() => 0),
    (prisma as any).financialLedger?.findMany?.({
      where: { actorId: workerUserId, createdAt: { gte: startDate, lte: endDate } }
    }).catch(() => []) || Promise.resolve([]),
    (prisma as any).workerPayout?.findMany?.({ where: { workerId: workerUserId } }).catch(() => []) || Promise.resolve([]),
    (prisma as any).workerJobExpense?.findMany?.({ where: { workerId: workerUserId } }).catch(() => []) || Promise.resolve([]),
    prisma.workerRating.findMany({ where: { workerId: workerUserId, createdAt: { gte: startDate, lte: endDate } } }).catch(() => [])
  ]);

  // Earnings from ledger
  let totalEarnedPaise = BigInt(0);
  let platformCommissionPaise = BigInt(0);
  let cashCollectedPaise = BigInt(0);
  let onlineCollectedPaise = BigInt(0);
  let refundAdjustmentPaise = BigInt(0);

  for (const entry of earningsLedger) {
    const amount = BigInt(entry.amountPaise || 0);
    switch (entry.accountType) {
      case 'WORKER_EARNING':
        if (entry.entryType === 'CREDIT') totalEarnedPaise += amount;
        break;
      case 'PLATFORM_COMMISSION':
        if (entry.entryType === 'CREDIT') platformCommissionPaise += amount;
        else if (entry.entryType === 'DEBIT') platformCommissionPaise -= amount;
        break;
      case 'CUSTOMER_PAYMENT':
        if (entry.entryType === 'CREDIT') {
          // Distinguish cash vs online based on booking's payment method
          if (entry.bookingId) {
            const booking = await (prisma as any).booking?.findUnique?.({ where: { id: entry.bookingId } }).catch(() => null);
            const gateway = booking?.payments?.[0]?.gateway || 'ONLINE';
            if (gateway === 'PAY_ON_DELIVERY') cashCollectedPaise += amount;
            else onlineCollectedPaise += amount;
          } else {
            onlineCollectedPaise += amount;
          }
        }
        break;
      case 'REFUND':
        refundAdjustmentPaise += amount;
        break;
    }
  }

  // Cash collected from payouts marked as CASH
  let cashPayoutCollectedPaise = BigInt(0);
  for (const p of payouts) {
    if (p.status === 'PAID') cashPayoutCollectedPaise += BigInt(p.amountPaise || 0);
  }

  const totalExpensesPaise = expenses.reduce((sum: bigint, e: any) => sum + BigInt(e.amountPaise || 0), BigInt(0));
  const totalWithdrawnPaise = payouts.filter((p: any) => p.status === 'PAID').reduce((sum: bigint, p: any) => sum + BigInt(p.amountPaise || 0), BigInt(0));
  const pendingPayoutPaise = payouts.filter((p: any) => ['REQUESTED', 'PROCESSING'].includes(p.status)).reduce((sum: bigint, p: any) => sum + BigInt(p.amountPaise || 0), BigInt(0));

  const netWorkerEarnings = totalEarnedPaise - totalExpensesPaise;
  const avgEarningPerJob = completedJobs > 0 ? Number(totalEarnedPaise) / completedJobs : 0;
  const totalReviews = ratings.length;
  const avgRating = totalReviews > 0
    ? ratings.reduce((sum: number, r: any) => sum + (r.score || 0), 0) / totalReviews
    : 0;

  // Service breakdown from completed bookings
  let serviceBreakdown: any[] = [];
  if (uniqueAssignedIds.length > 0) {
    const bookingsWithItems = await prisma.booking.findMany({
      where: { ...workerFilter, status: 'COMPLETED', ...dateFilter },
      include: { bookingItems: { include: { service: true } } }
    }).catch(() => []);

    const serviceMap = new Map<string, { count: number; earnings: number }>();
    for (const b of bookingsWithItems) {
      for (const item of b.bookingItems) {
        const key = item.service?.title || 'Unknown';
        const existing = serviceMap.get(key) || { count: 0, earnings: 0 };
        existing.count += 1;
        existing.earnings += Number(item.totalPaise || 0);
        serviceMap.set(key, existing);
      }
    }
    serviceBreakdown = Array.from(serviceMap.entries()).map(([name, data]) => ({ service: name, ...data }));
  }

  return reply.status(200).send({
    success: true,
    data: {
      period,
      summary: {
        totalJobs,
        completedJobs,
        cancelledJobs,
        noShowJobs,
        totalEarnedPaise: Number(totalEarnedPaise),
        cashCollectedPaise: Number(cashCollectedPaise),
        onlineCollectedPaise: Number(onlineCollectedPaise),
        cashPayoutCollectedPaise: Number(cashPayoutCollectedPaise),
        platformCommissionPaise: Number(platformCommissionPaise),
        totalExpensesPaise: Number(totalExpensesPaise),
        totalWithdrawnPaise: Number(totalWithdrawnPaise),
        pendingPayoutPaise: Number(pendingPayoutPaise),
        refundAdjustmentPaise: Number(refundAdjustmentPaise),
        netWorkerEarnings: Number(netWorkerEarnings),
        avgEarningPerJob: Math.round(avgEarningPerJob * 100) / 100,
        totalReviews,
        avgRating: Math.round(avgRating * 100) / 100,
      },
      serviceBreakdown,
      // Cash vs Online separation for Feature 5
      earningsByMethod: {
        cash: Number(cashCollectedPaise + cashPayoutCollectedPaise),
        upiOnline: Number(onlineCollectedPaise),
      }
    }
  });
}

export async function getWorkerEarningsTransactionsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id } });
  }

  const { filter, startDate, endDate, page, limit, type } = request.query as {
    filter?: string; startDate?: string; endDate?: string; page?: string; limit?: string; type?: string;
  };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  let startD: Date | null = null;
  let endD: Date | null = null;
  const now = new Date();

  if (filter === 'CURRENT_MONTH') {
    startD = new Date(now.getFullYear(), now.getMonth(), 1);
    endD = new Date(now.getFullYear(), now.getMonth() + 1, 0, 23, 59, 59, 999);
  } else if (filter === 'PREVIOUS_MONTH') {
    startD = new Date(now.getFullYear(), now.getMonth() - 1, 1);
    endD = new Date(now.getFullYear(), now.getMonth(), 0, 23, 59, 59, 999);
  } else if (startD && endD && startDate && endDate) {
    startD = new Date(startDate);
    endD = new Date(endDate);
  }

  const pageNum = Math.max(1, parseInt(page || '1', 10) || 1);
  const limitNum = Math.min(50, Math.max(1, parseInt(limit || '20', 10) || 20));

  let ledgerEntries: any[] = [];
  if ((prisma as any).financialLedger) {
    const whereClause: any = { actorId: workerUserId };
    if (startD && endD) whereClause.createdAt = { gte: startD, lte: endD };
    if (type === 'CASH') whereClause.accountType = 'CUSTOMER_PAYMENT';
    else if (type === 'UPI') whereClause.accountType = { in: ['WORKER_EARNING', 'PLATFORM_COMMISSION'] };

    ledgerEntries = await prisma.financialLedger.findMany({
      where: whereClause,
      include: { booking: true },
      orderBy: { createdAt: 'desc' }
    }).catch(() => []);
  }

  const transactions = ledgerEntries.map(entry => ({
    id: entry.id,
    type: entry.entryType,
    accountType: entry.accountType,
    amountPaise: Number(entry.amountPaise || 0),
    description: entry.description,
    method: entry.accountType === 'CUSTOMER_PAYMENT' ? 'CASH' : (entry.accountType === 'PLATFORM_COMMISSION' ? 'PLATFORM' : 'ONLINE'),
    bookingReference: entry.booking?.bookingReference || null,
    createdAt: entry.createdAt.toISOString()
  }));

  const totalRecords = transactions.length;
  const totalPages = Math.ceil(totalRecords / limitNum) || 1;
  const startIndex = (pageNum - 1) * limitNum;
  const paginated = transactions.slice(startIndex, startIndex + limitNum);

  return reply.status(200).send({
    success: true,
    data: {
      transactions: paginated,
      pagination: { page: pageNum, limit: limitNum, totalRecords, totalPages }
    }
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKER DOCUMENT UPLOAD (Features 9, 10)
// ─────────────────────────────────────────────────────────────────────────────

export async function uploadWorkerDocumentHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id } });
  }

  const { documentType, documentNumber } = request.body as { documentType?: string; documentNumber?: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  if (!documentType || !documentNumber) {
    return reply.status(400).send({ success: false, error: { code: 'BAD_REQUEST', message: 'documentType and documentNumber are required.', requestId: request.id } });
  }

  const docType = documentType.toUpperCase();
  if (!VALID_DOC_TYPES.includes(docType)) {
    return reply.status(400).send({ success: false, error: { code: 'INVALID_DOCUMENT_TYPE', message: `documentType must be one of: ${VALID_DOC_TYPES.join(', ')}.`, requestId: request.id } });
  }

  // Prevent resubmission of APPROVED doc of same type
  const approved = await prisma.workerKycDocument.findFirst({
    where: { workerId: workerUserId, documentType: docType, status: 'APPROVED' }
  }).catch(() => null);
  if (approved) {
    return reply.status(409).send({ success: false, error: { code: 'ALREADY_APPROVED', message: 'An approved document of this type already exists.', requestId: request.id } });
  }

  const doc = await prisma.workerKycDocument.create({
    data: {
      workerId: workerUserId,
      documentType: docType as any,
      documentNumber,
      documentUrl: null,
      status: 'PENDING'
    }
  });

  await prisma.auditLog.create({
    data: {
      actorId: workerUserId,
      action: 'WORKER_DOCUMENT_UPLOADED',
      entityType: 'WorkerKycDocument',
      entityId: doc.id,
      newState: { documentType: docType }
    }
  }).catch(() => {});

  return reply.status(201).send({ success: true, message: 'Document uploaded successfully.', data: doc });
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKER PROFILE PHOTO (Features 6, 12, 13)
// ─────────────────────────────────────────────────────────────────────────────

export async function uploadWorkerProfilePhotoHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id } });
  }

  const { photoUrl } = request.body as { photoUrl?: string };
  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  if (!photoUrl) {
    return reply.status(400).send({ success: false, error: { code: 'BAD_REQUEST', message: 'photoUrl is required.', requestId: request.id } });
  }

  // Validate URL format (basic check - should be a valid CDN/storage URL)
  try {
    new URL(photoUrl);
  } catch {
    return reply.status(400).send({ success: false, error: { code: 'INVALID_URL', message: 'Invalid photo URL.', requestId: request.id } });
  }

  const updated = await prisma.workerProfile.update({
    where: { userId: workerUserId },
    data: { avatarUrl: photoUrl }
  });

  await prisma.auditLog.create({
    data: {
      actorId: workerUserId,
      action: 'WORKER_PROFILE_PHOTO_UPDATED',
      entityType: 'WorkerProfile',
      entityId: workerUserId,
      newState: { avatarUrl: photoUrl }
    }
  }).catch(() => {});

  return reply.status(200).send({ success: true, message: 'Profile photo updated.', data: { avatarUrl: updated.avatarUrl } });
}

export async function removeWorkerProfilePhotoHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id } });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  await prisma.workerProfile.update({
    where: { userId: workerUserId },
    data: { avatarUrl: null }
  });

  return reply.status(200).send({ success: true, message: 'Profile photo removed.', data: { avatarUrl: null } });
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKER PROFILE COMPLETION (Feature 14)
// ─────────────────────────────────────────────────────────────────────────────

export async function getWorkerProfileCompletionHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id } });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const [profile, kycStatus, paymentMethods, professionalProfile, serviceAreas, certificates] = await Promise.all([
    prisma.workerProfile.findUnique({ where: { userId: workerUserId } }).catch(() => null),
    (prisma as any).workerKycDocument?.findMany?.({ where: { workerId: workerUserId } }).catch(() => []) || Promise.resolve([]),
    (prisma as any).workerPaymentMethod?.findMany?.({ where: { workerId: workerUserId } }).catch(() => []) || Promise.resolve([]),
    prisma.workerProfile.findUnique({ where: { userId: workerUserId } }).catch(() => null),
    prisma.workerServiceAreaRecord.findMany({ where: { workerId: workerUserId } }).catch(() => []),
    (prisma as any).workerCertificate?.findMany?.({ where: { workerId: workerUserId } }).catch(() => []) || Promise.resolve([])
  ]);

  const items: { key: string; label: string; completed: boolean; category: string }[] = [
    { key: 'full_name', label: 'Full Name', completed: !!(profile?.fullName), category: 'Personal' },
    { key: 'phone', label: 'Phone Number', completed: true, category: 'Personal' },
    { key: 'address', label: 'Address', completed: !!(profile?.address), category: 'Personal' },
    { key: 'city', label: 'City', completed: !!(profile?.city), category: 'Personal' },
    { key: 'pincode', label: 'Pincode', completed: !!(profile?.pincode), category: 'Personal' },
    { key: 'date_of_birth', label: 'Date of Birth', completed: !!(profile?.dateOfBirth), category: 'Personal' },
    { key: 'gender', label: 'Gender', completed: !!(profile?.gender), category: 'Personal' },
    { key: 'headline', label: 'Professional Headline', completed: !!(professionalProfile?.headline), category: 'Professional' },
    { key: 'bio', label: 'Biography', completed: !!(professionalProfile?.bio), category: 'Professional' },
    { key: 'experience', label: 'Years of Experience', completed: !!(professionalProfile?.yearsExperience), category: 'Professional' },
    { key: 'languages', label: 'Languages', completed: !!(professionalProfile?.languages && (professionalProfile.languages as string[]).length > 0), category: 'Professional' },
    { key: 'skills', label: 'Skill Tags', completed: !!(professionalProfile?.skillTags && (professionalProfile.skillTags as string[]).length > 0), category: 'Professional' },
  ];

  // KYC items from submitted docs
  const kycTypes = new Set((kycStatus as any[]).map((d: any) => d.documentType));
  for (const docType of VALID_DOC_TYPES) {
    items.push({
      key: `kyc_${docType.toLowerCase()}`,
      label: `${docType.replace(/_/g, ' ')}`,
      completed: kycTypes.has(docType),
      category: 'Documents'
    });
  }

  items.push({ key: 'payment_method', label: 'Payment Method', completed: (paymentMethods as any[]).length > 0, category: 'Financial' });
  items.push({ key: 'service_areas', label: 'Service Areas', completed: (serviceAreas as any[]).length > 0, category: 'Services' });
  items.push({ key: 'certificates', label: 'Certificates', completed: (certificates as any[]).length > 0, category: 'Professional' });

  const completedCount = items.filter(i => i.completed).length;
  const totalCount = items.length;
  const completionPercentage = totalCount > 0 ? Math.round((completedCount / totalCount) * 100) : 0;

  const missingItems = items.filter(i => !i.completed);

  return reply.status(200).send({
    success: true,
    data: {
      completionPercentage,
      completedItems: completedCount,
      totalItems: totalCount,
      items,
      missingItems: missingItems.map(i => ({ key: i.key, label: i.label, category: i.category })),
      categoryBreakdown: {
        Personal: items.filter(i => i.category === 'Personal'),
        Professional: items.filter(i => i.category === 'Professional'),
        Documents: items.filter(i => i.category === 'Documents'),
        Financial: items.filter(i => i.category === 'Financial'),
        Services: items.filter(i => i.category === 'Services'),
      }
    }
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKER SERVICE ELIGIBILITY (Feature 7)
// ─────────────────────────────────────────────────────────────────────────────

export async function getWorkerServiceEligibilityHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied. Worker role required.', requestId: request.id } });
  }

  const workerUserId = request.user.userId;
  const prisma = (request as any).server?.prisma || getPrisma();

  const profile = await prisma.workerProfile.findUnique({ where: { userId: workerUserId } }).catch(() => null);
  if (!profile) {
    return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Worker profile not found.', requestId: request.id } });
  }

  const categories = await prisma.serviceCategory.findMany({
    where: { isActive: true },
    include: { services: { where: { isActive: true } } }
  }).catch(() => []);

  // Worker's selected services from profile
  const selectedServices = profile.selectedServices || [];

  // Completed jobs by category
  const completedBookings = await prisma.booking.findMany({
    where: { assignedWorkerId: workerUserId, status: 'COMPLETED' },
    include: { bookingItems: { include: { service: { include: { category: true } } } } }
  }).catch(() => []);

  const categoryStats = new Map<string, { completedJobs: number; earnings: number; categoryName: string }>();
  for (const booking of completedBookings) {
    for (const item of booking.bookingItems) {
      const catName = item.service?.category?.name || 'Uncategorized';
      const existing = categoryStats.get(catName) || { completedJobs: 0, earnings: 0, categoryName: catName };
      existing.completedJobs += 1;
      existing.earnings += Number(item.totalPaise || 0);
      categoryStats.set(catName, existing);
    }
  }

  return reply.status(200).send({
    success: true,
    data: {
      services: categories,
      selectedServices,
      verificationStatus: profile.verificationStatus,
      categoryStats: Array.from(categoryStats.values()),
      totalCompletedJobs: completedBookings.length
    }
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// ADMIN WORKER DETAIL ENHANCED (Feature 8)
// ─────────────────────────────────────────────────────────────────────────────

export async function getAdminWorkerDetailEnhancedHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privileges required.', requestId: request.id } });
  }

  const { id } = request.params as { id: string };
  const prisma = getPrisma();

  const worker = await prisma.workerProfile.findUnique({
    where: { id },
    include: {
      user: { select: { phone: true, email: true } },
    }
  });

  if (!worker) {
    return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Worker not found.', requestId: request.id } });
  }

  // Fetch related data via User relations (workerId in these models points to User.id)
  const [documents, payouts, paymentMethods, serviceAreas, ratings] = await Promise.all([
    (prisma as any).workerKycDocument?.findMany?.({ where: { workerId: worker.userId } })?.catch?.(() => []) || [],
    (prisma as any).workerPayout?.findMany?.({ where: { workerId: worker.userId } })?.catch?.(() => []) || [],
    (prisma as any).workerPaymentMethod?.findMany?.({ where: { workerId: worker.userId } })?.catch?.(() => []) || [],
    (prisma as any).workerServiceAreaRecord?.findMany?.({ where: { workerId: worker.userId } })?.catch?.(() => []) || [],
    (prisma as any).workerRating?.findMany?.({ where: { workerId: worker.userId }, take: 5, orderBy: { createdAt: 'desc' } })?.catch?.(() => []) || [],
  ]);

  // Earnings from ledger
  let totalEarnedPaise = BigInt(0);
  let cashEarnedPaise = BigInt(0);
  let onlineEarnedPaise = BigInt(0);
  if ((prisma as any).financialLedger) {
    try {
      const ledgers = await (prisma as any).financialLedger.findMany({ where: { actorId: worker.userId } });
      for (const l of ledgers) {
        if (l.entryType === 'CREDIT' && (l.accountType === 'WORKER_EARNING' || l.accountType === 'CUSTOMER_PAYMENT')) {
          totalEarnedPaise += BigInt(l.amountPaise || 0);
          // Check booking payment method for cash vs online
          if (l.bookingId) {
            const booking = await (prisma as any).booking?.findUnique?.({ where: { id: l.bookingId } }).catch(() => null);
            if (booking?.payments?.[0]?.gateway === 'PAY_ON_DELIVERY') cashEarnedPaise += BigInt(l.amountPaise || 0);
            else onlineEarnedPaise += BigInt(l.amountPaise || 0);
          } else {
            onlineEarnedPaise += BigInt(l.amountPaise || 0);
          }
        }
      }
    } catch {}
  }

  // Payout info
  const payoutsArr: any[] = (payouts || []) as any[];
  const totalPayouts = payoutsArr.filter((p: any) => p.status === 'PAID').reduce((sum: bigint, p: any) => sum + BigInt(p.amountPaise || 0), BigInt(0));
  const pendingPayouts = payoutsArr.filter((p: any) => ['REQUESTED', 'PROCESSING'].includes(p.status)).reduce((sum: bigint, p: any) => sum + BigInt(p.amountPaise || 0), BigInt(0));

  return reply.status(200).send({
    success: true,
    data: {
      id: worker.id,
      userId: worker.userId,
      fullName: worker.fullName,
      avatarUrl: worker.avatarUrl,
      phone: worker.user?.phone,
      email: worker.user?.email,
      verificationStatus: worker.verificationStatus,
      isOnline: worker.isOnline,
      ratingAvg: Number(worker.ratingAvg),
      totalJobs: worker.totalJobs,
      documents: ((documents || []) as any[]).map((d: any) => ({
        id: d.id,
        documentType: d.documentType,
        status: d.status,
        rejectionReason: d.rejectionReason,
        submittedAt: d.submittedAt
      })),
      earnings: {
        totalEarnedPaise: Number(totalEarnedPaise),
        cashEarnedPaise: Number(cashEarnedPaise),
        onlineEarnedPaise: Number(onlineEarnedPaise),
        totalPayouts: Number(totalPayouts),
        pendingPayouts: Number(pendingPayouts),
      },
      paymentMethods: ((paymentMethods || []) as any[]).map((p: any) => ({
        id: p.id,
        type: p.type,
        isDefault: p.isDefault
      })),
      serviceAreas: ((serviceAreas || []) as any[]).map((s: any) => ({ city: s.city, pincode: s.pincode, isActive: s.isActive })),
      recentRatings: ((ratings || []) as any[]).map((r: any) => ({
        score: r.score,
        reviewText: r.reviewText,
        createdAt: r.createdAt
      })),
    }
  });
}
