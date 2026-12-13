import { watchDatabase } from '../utils/db-outage-guard.js';
import crypto from 'node:crypto';
import fs from 'node:fs/promises';
import path from 'node:path';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance, FastifyRequest, FastifyReply } from 'fastify';
import { getEnv } from '../config/env.js';
import { DEV_UPLOADS_DIR } from '../services/file-storage.service.js';
import { DevTestSmsProvider } from '../services/sms.service.js';
import { normalizeIndianPhone } from '../controllers/auth.controller.js';
import { requireAuth } from '../middleware/auth.middleware.js';

let fallbackPrisma: PrismaClient | null = null;
function getFallbackPrisma(): PrismaClient {
  if (!fallbackPrisma) {
    fallbackPrisma = watchDatabase(new PrismaClient());
  }
  return fallbackPrisma;
}

/**
 * DEV/TEST ONLY - OTP Retrieval Route
 *
 * Mounted ONLY when SMS_PROVIDER=dev_test.
 * Returns 403 Forbidden when NODE_ENV=production (defense-in-depth guard).
 *
 * Endpoint: GET /dev/otp?phone=%2B91XXXXXXXXXX
 *
 * SECURITY: Never log OTP values. Never expose in production.
 */
export async function devOtpRoutes(fastify: FastifyInstance) {
  fastify.get(
    '/dev/otp',
    async (request: FastifyRequest, reply: FastifyReply) => {
      const env = getEnv();

      // Defense-in-depth: double-guard against production exposure
      if (env.NODE_ENV === 'production') {
        return reply.status(403).send({
          success: false,
          error: {
            code: 'FORBIDDEN',
            message: 'This endpoint is not available in production.',
            requestId: request.id
          }
        });
      }

      if (env.SMS_PROVIDER !== 'dev_test') {
        return reply.status(403).send({
          success: false,
          error: {
            code: 'FORBIDDEN',
            message: 'This endpoint is only available when SMS_PROVIDER=dev_test.',
            requestId: request.id
          }
        });
      }

      const { phone: rawPhone } = request.query as { phone?: string };
      if (!rawPhone) {
        return reply.status(400).send({
          success: false,
          error: {
            code: 'INVALID_INPUT',
            message: 'phone query parameter is required.',
            requestId: request.id
          }
        });
      }

      let phone = rawPhone.trim();
      try {
        phone = normalizeIndianPhone(phone);
      } catch {
        // If not standard 10/12-digit Indian format, use trimmed input
      }

      const otp = DevTestSmsProvider.getOtp(phone);
      if (!otp) {
        return reply.status(404).send({
          success: false,
          error: {
            code: 'NOT_FOUND',
            message: 'No OTP found for this phone number. Request an OTP first via POST /api/v1/auth/request-otp.',
            requestId: request.id
          }
        });
      }

      // Return OTP only - never log it via request.log
      return reply.status(200).send({
        success: true,
        data: {
          otp,
          warning: 'TEST-ONLY. Never expose this endpoint in production.'
        }
      });
    }
  );

  // DEV/TEST ONLY - Sign a dev order_dev_* payment for local Flutter Web checkout
  // Disabled in production and whenever PAYMENT_GATEWAY_PROVIDER !== 'dev'.
  fastify.post(
    '/dev/payments/sign-dev-order',
    async (request: FastifyRequest, reply: FastifyReply) => {
      const env = getEnv();
      if (env.NODE_ENV === 'production' || env.PAYMENT_GATEWAY_PROVIDER !== 'dev') {
        return reply.status(403).send({
          success: false,
          error: {
            code: 'FORBIDDEN',
            message: 'Dev payment signing is disabled in production or live gateway mode.',
            requestId: request.id,
          },
        });
      }
      const { orderId } = (request.body as { orderId?: string }) || {};
      if (!orderId || !orderId.startsWith('order_dev_')) {
        return reply.status(400).send({
          success: false,
          error: {
            code: 'INVALID_INPUT',
            message: 'orderId must be a valid order_dev_* dev gateway order.',
            requestId: request.id,
          },
        });
      }
      const razorpayPaymentId = `pay_dev_${Date.now()}`;
      const razorpaySignature = crypto
        .createHmac('sha256', env.RAZORPAY_KEY_SECRET)
        .update(`${orderId}|${razorpayPaymentId}`)
        .digest('hex');

      return reply.status(200).send({
        success: true,
        data: {
          razorpayOrderId: orderId,
          razorpayPaymentId,
          razorpaySignature,
          warning: 'DEV-ONLY. Never expose in production.',
        },
      });
    }
  );

  // DEV/TEST ONLY - Create & Assign Test Booking for E2E GPS Testing
  fastify.post(
    '/dev/test-booking',
    async (request: FastifyRequest, reply: FastifyReply) => {
      const env = getEnv();

      // Guard 1: Double-check environment
      if (env.NODE_ENV === 'production') {
        return reply.status(403).send({
          success: false,
          error: {
            code: 'FORBIDDEN',
            message: 'Test booking creation is disabled in production.',
            requestId: request.id
          }
        });
      }

      // Authentication requirement:
      const authHeader = request.headers.authorization;
      const body = (request.body as any) || {};

      if (!authHeader && !body.devBypass) {
        return reply.status(401).send({
          success: false,
          error: {
            code: 'UNAUTHORIZED',
            message: 'Authentication required. Provide Bearer token or devBypass.',
            requestId: request.id
          }
        });
      }

      if (authHeader && authHeader.startsWith('Bearer ')) {
        const token = authHeader.substring(7).trim();
        // Allow dev test token bypass if simulated, otherwise verify JWT
        if (token === 'wrk_mock_session_token') {
          request.user = { userId: 'wrk_dev_test_user', role: 'WORKER' as any };
        } else {
          try {
            await requireAuth(request, reply);
            if (reply.sent) return;
          } catch (e) {
            return reply.status(401).send({
              success: false,
              error: {
                code: 'INVALID_TOKEN',
                message: 'Invalid authorization token.',
                requestId: request.id
              }
            });
          }
        }
      }

      try {
        const prisma = (request as any).server?.prisma || (fastify as any).prisma || getFallbackPrisma();
      let targetWorkerUserId = body.workerUserId;
      if (!targetWorkerUserId && request.user && request.user.role === 'WORKER') {
        targetWorkerUserId = request.user.userId;
      }

      const isValidUuid = (val?: string) =>
        typeof val === 'string' && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(val);

      let workerProfile = null;
      if (isValidUuid(targetWorkerUserId)) {
        workerProfile = await prisma.workerProfile.findUnique({ where: { userId: targetWorkerUserId } });
      }

      if (!workerProfile) {
        workerProfile = await prisma.workerProfile.findFirst({
          where: { verificationStatus: 'VERIFIED' }
        });
      }

      if (!workerProfile) {
        workerProfile = await prisma.workerProfile.findFirst();
      }

      if (!workerProfile) {
        return reply.status(404).send({
          success: false,
          error: {
            code: 'WORKER_NOT_FOUND',
            message: 'No worker profile found to assign test booking.',
            requestId: request.id
          }
        });
      }

      // 2. Resolve Customer
      let targetCustomerUserId = body.customerUserId;
      if (!targetCustomerUserId && request.user?.role === 'CUSTOMER') {
        targetCustomerUserId = request.user.userId;
      }

      let customerProfile = null;
      if (isValidUuid(targetCustomerUserId)) {
        customerProfile = await prisma.customerProfile.findUnique({ where: { userId: targetCustomerUserId } });
      }

      if (!customerProfile) {
        customerProfile = await prisma.customerProfile.findFirst();
      }

      if (!customerProfile) {
        return reply.status(404).send({
          success: false,
          error: {
            code: 'CUSTOMER_NOT_FOUND',
            message: 'No customer profile found for test booking.',
            requestId: request.id
          }
        });
      }

      // 3. Resolve / Create Address for booking
      const addressLat = body.address?.latitude ?? 28.6139;
      const addressLng = body.address?.longitude ?? 77.2090;
      const address = await prisma.address.create({
        data: {
          customerId: customerProfile.id,
          houseFlat: body.address?.houseFlat ?? 'Flat 101, Test Tower',
          streetArea: body.address?.streetArea ?? body.address?.line1 ?? 'FixKaro GPS Test Facility, Connaught Place',
          city: body.address?.city ?? 'New Delhi',
          state: 'Delhi',
          pincode: body.address?.pincode ?? '110001',
          latitude: addressLat,
          longitude: addressLng,
          isDefault: false
        }
      });

      // 4. Resolve or create test service
      let service = await prisma.service.findFirst({
        where: { isActive: true }
      });

      if (!service) {
        let category = await prisma.serviceCategory.findFirst();
        if (!category) {
          category = await prisma.serviceCategory.create({
            data: {
              name: 'Field Verification',
              slug: 'field-verification',
              isActive: true
            }
          });
        }
        service = await prisma.service.create({
          data: {
            categoryId: category.id,
            name: '[TEST] GPS Navigation Field Test',
            slug: `test-gps-service-${Date.now()}`,
            basePricePaise: BigInt(49900),
            isActive: true
          }
        });
      }

      const bookingRef = `TEST-GPS-${Date.now().toString().slice(-6)}`;
      const now = new Date();

      // 5. Create Booking in ASSIGNED status
      const booking = await prisma.booking.create({
        data: {
          bookingReference: bookingRef,
          customerId: customerProfile.id,
          addressId: address.id,
          status: 'ASSIGNED',
          subtotalPaise: BigInt(49900),
          discountPaise: BigInt(0),
          taxPaise: BigInt(0),
          totalPaise: BigInt(49900),
          scheduledStartTime: now,
          scheduledEndTime: new Date(now.getTime() + 2 * 3600 * 1000),
          bookingItems: {
            create: [
              {
                serviceId: service.id,
                quantity: 1,
                unitPricePaise: BigInt(49900)
              }
            ]
          }
        },
        include: {
          address: true,
          customer: true
        }
      });

      // 6. Record Audit Log for assignment so getActiveJobHandler & getBookingTrackingHandler recognize worker
      if (prisma.auditLog) {
        const actorId = (request.user?.userId && isValidUuid(request.user.userId))
          ? request.user.userId
          : workerProfile.userId;

        await prisma.auditLog.create({
          data: {
            actorId: actorId,
            action: 'ADMIN_WORKER_ASSIGNED',
            entityType: 'Booking',
            entityId: booking.id,
            newState: {
              workerId: workerProfile.id,
              workerProfileId: workerProfile.id,
              workerUserId: workerProfile.userId,
              status: 'ASSIGNED',
              reason: 'DEV_GPS_E2E_TEST_FLOW'
            }
          }
        });
      }

      return reply.status(201).send({
        success: true,
        message: 'Dev test booking created and assigned successfully.',
        data: {
          bookingId: booking.id,
          bookingReference: booking.bookingReference,
          status: booking.status,
          workerUserId: workerProfile.userId,
          workerName: workerProfile.fullName,
          customerUserId: customerProfile.userId,
          address: {
            line1: (address as any).streetArea || (address as any).line1 || 'Connaught Place',
            city: address.city,
            latitude: address.latitude,
            longitude: address.longitude
          }
        }
      });
    } catch (err: any) {
        request.log.error(err, 'Failed to create dev test booking');
        return reply.status(500).send({
          success: false,
          error: {
            code: 'DEV_TEST_BOOKING_FAILED',
            message: err.message || 'Unknown database error',
            stack: err.stack,
            requestId: request.id
          }
        });
      }
    }
  );
}


/**
 * DEV ONLY - serves files written by file-storage.service in local development, so job photos
 * and documents can be viewed. Registered only when NODE_ENV is 'development'.
 */
export async function devUploadRoutes(fastify: FastifyInstance) {
  fastify.get('/dev/uploads/*', async (request: FastifyRequest, reply: FastifyReply) => {
    const rel = (request.params as { '*': string })['*'] ?? '';
    const target = path.resolve(DEV_UPLOADS_DIR, rel);
    // Only files inside the uploads folder
    if (!target.startsWith(DEV_UPLOADS_DIR + path.sep)) {
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Not found', requestId: request.id } });
    }
    try {
      const bytes = await fs.readFile(target);
      const type = /\.png$/i.test(target) ? 'image/png' : /\.pdf$/i.test(target) ? 'application/pdf' : 'image/jpeg';
      return reply.header('content-type', type).header('cache-control', 'private, max-age=300').send(bytes);
    } catch {
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Not found', requestId: request.id } });
    }
  });
}
