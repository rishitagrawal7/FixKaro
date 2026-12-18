import crypto from 'node:crypto';
import { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import { requireAuth } from '../middleware/auth.middleware.js';
import { createRateLimiter } from '../middleware/rate-limit.middleware.js';
import { storeFile, StorageNotConfiguredError } from '../services/file-storage.service.js';
import { validateMagicBytes } from '../utils/file-upload.js';

export const MAX_UPLOAD_BYTES = 5 * 1024 * 1024;

const IMAGE_TYPES = ['image/jpeg', 'image/png', 'image/webp'];
const ACCEPTED_TYPES = [...IMAGE_TYPES, 'application/pdf'];

interface UploadKind {
  folder: string;
  role: 'CUSTOMER' | 'WORKER';
  needsBooking: boolean;
  allowPdf: boolean;
  /** Smaller than the general limit where a small file is enough */
  maxBytes?: number;
}

const UPLOAD_KINDS: Record<string, UploadKind> = {
  review: { folder: 'reviews', role: 'CUSTOMER', needsBooking: true, allowPdf: false },
  'job-proof': { folder: 'worker-proof', role: 'WORKER', needsBooking: true, allowPdf: false },
  kyc: { folder: 'kyc-documents', role: 'WORKER', needsBooking: false, allowPdf: true },
  support: { folder: 'support-tickets', role: 'WORKER', needsBooking: false, allowPdf: false },
  // A professional's own profile photo (registration and profile). Stored under avatars/<userId>/ and
  // opened only through short-lived signed links, like every other upload
  avatar: { folder: 'avatars', role: 'WORKER', needsBooking: false, allowPdf: false, maxBytes: 2 * 1024 * 1024 }
};

/** POST /api/v1/uploads/:kind[?bookingId=] with the raw file as the body. */
export async function uploadRoutes(fastify: FastifyInstance) {
  // Scoped to this plugin, so no other route accepts binary or large bodies
  fastify.addContentTypeParser(ACCEPTED_TYPES, { parseAs: 'buffer', bodyLimit: MAX_UPLOAD_BYTES }, (_req, body, done) =>
    done(null, body)
  );

  const fail = (request: FastifyRequest, reply: FastifyReply, status: number, code: string, message: string) =>
    reply.status(status).send({ success: false, error: { code, message, requestId: request.id } });

  fastify.post(
    '/api/v1/uploads/:kind',
    {
      bodyLimit: MAX_UPLOAD_BYTES,
      // Before the body is read, so strangers cannot make the server buffer files
      onRequest: [requireAuth, createRateLimiter({ maxRequests: 30, windowMs: 60_000 })]
    },
    async (request, reply) => {
      const { kind } = request.params as { kind: string };
      const { bookingId } = request.query as { bookingId?: string };
      const rule = Object.hasOwn(UPLOAD_KINDS, kind) ? UPLOAD_KINDS[kind] : undefined;
      const user = request.user!;
      const prisma = (fastify as any).prisma;

      if (!rule) return fail(request, reply, 404, 'NOT_FOUND', 'Unknown upload type.');
      if (user.role !== rule.role) return fail(request, reply, 403, 'FORBIDDEN', 'Access denied.');

      if (!Buffer.isBuffer(request.body)) {
        return fail(request, reply, 415, 'UNSUPPORTED_FILE', 'Send a JPEG, PNG or WebP image.');
      }
      // Trust the file's own signature, not the header the client sent
      const file = validateMagicBytes(request.body);
      if (!file.isValid || (file.mimeType === 'application/pdf' && !rule.allowPdf)) {
        return fail(request, reply, 415, 'UNSUPPORTED_FILE', 'Send a JPEG, PNG or WebP image.');
      }

      if (rule.maxBytes && request.body.length > rule.maxBytes) {
        return fail(request, reply, 413, 'FILE_TOO_LARGE', `The photo must be smaller than ${Math.floor(rule.maxBytes / 1024 / 1024)} MB.`);
      }

      let owner = user.userId;
      if (rule.needsBooking) {
        if (!bookingId) return fail(request, reply, 400, 'INVALID_INPUT', 'bookingId is required.');
        const booking = await prisma.booking.findUnique({
          where: { id: bookingId },
          include: { customer: true, assignedWorker: true }
        });
        const ownerId = rule.role === 'CUSTOMER' ? booking?.customer?.userId : booking?.assignedWorker?.userId;
        if (ownerId !== user.userId) return fail(request, reply, 403, 'FORBIDDEN', 'This is not your booking.');
        owner = `${user.userId}/${booking.id}`;
      }

      try {
        const path = `${rule.folder}/${owner}/${crypto.randomUUID()}.${file.extension}`;
        const url = await storeFile(path, request.body, file.mimeType!);
        return reply.status(201).send({ success: true, data: { url } });
      } catch (err) {
        if (err instanceof StorageNotConfiguredError) {
          request.log.error('Upload refused: Firebase Storage is not configured');
          return fail(request, reply, 503, 'UPLOADS_UNAVAILABLE', 'Uploads are not available right now.');
        }
        request.log.error({ err }, 'File upload failed');
        return fail(request, reply, 502, 'UPLOAD_FAILED', 'Upload failed. Please try again.');
      }
    }
  );
}
