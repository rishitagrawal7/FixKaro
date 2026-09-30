import { FastifyInstance, FastifyRequest, FastifyReply } from 'fastify';
import { getEnv } from '../config/env.js';
import { DevTestSmsProvider } from '../services/sms.service.js';
import { normalizeIndianPhone } from '../controllers/auth.controller.js';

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
}
