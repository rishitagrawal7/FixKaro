import { FastifyReply, FastifyRequest } from 'fastify';
import { PrismaClient } from '@prisma/client';

/** Only the last two digits of a phone number may appear in a log. */
export const maskPhone = (phone: string): string => `********${String(phone).slice(-2)}`;

const minimumAge = () => Number(process.env.MINIMUM_AGE) || 18;

/** A request URL for the log: numbers as long as a phone number in the query (admin search) are masked. */
export function maskUrlForLog(url: string): string {
  const at = url.indexOf('?');
  if (at < 0) return url;
  const query = url
    .slice(at)
    // Search text can be a phone number typed any way (spaces, +91, dashes) or a name: drop all of it
    .replace(/([?&](?:search|q|query|phone|mobile)=)[^&]*/gi, '$1[masked]')
    .replace(/\d{8,}/g, (digits) => maskPhone(digits));
  return url.slice(0, at) + query;
}

/** True when the date of birth is a real date of someone at least MINIMUM_AGE (default 18) years old. */
export function isOldEnough(dateOfBirth: string, now = new Date()): boolean {
  const born = new Date(dateOfBirth);
  if (Number.isNaN(born.getTime())) return false;
  const latest = new Date(now);
  latest.setUTCFullYear(latest.getUTCFullYear() - minimumAge());
  return born.getTime() <= latest.getTime();
}

export const underAgeError = (requestId: string) => ({
  success: false,
  error: { code: 'AGE_UNDER_MINIMUM', message: `You must be ${minimumAge()} or older to use FixKaro.`, requestId }
});

/** Records that the person withdraws consent and switches off everything optional that depends on it. */
export async function withdrawConsentHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request.server as any).prisma as PrismaClient;
  const userId = request.user!.userId;
  await prisma.$transaction(async (tx) => {
    const customer = await tx.customerProfile.findUnique({ where: { userId }, select: { id: true } });
    if (customer) {
      // A customer who never saved a choice has the channels on by default, so the row is created
      const off = { marketingOptIn: false, channelSms: false, channelWhatsapp: false, channelEmail: false };
      await tx.customerConsentPreference.upsert({ where: { customerId: customer.id }, update: off, create: { customerId: customer.id, ...off } });
    }
    await tx.workerProfile.updateMany({ where: { userId }, data: { isOnline: false, currentLat: null, currentLng: null } });
    await tx.auditLog.create({
      data: { actorId: userId, action: 'CONSENT_WITHDRAWN', entityType: 'User', entityId: userId, newState: { ipAddress: request.ip } }
    });
  });
  return reply.send({
    success: true,
    data: { withdrawn: true, message: 'Your consent is withdrawn. Messages about your bookings still arrive. To delete your data, delete your account.' }
  });
}
