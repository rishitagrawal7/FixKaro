import { PrismaClient } from '@prisma/client';

export type ProtectedResourceType =
  | 'booking'
  | 'address'
  | 'invoice'
  | 'review'
  | 'ticket'
  | 'warrantyClaim'
  | 'favorite'
  | 'notification'
  | 'workerJob'
  | 'kycDoc'
  | 'payout';

export interface UserContext {
  userId: string;
  role: string;
}

export async function verifyResourceOwnership(
  prisma: PrismaClient,
  resourceType: ProtectedResourceType,
  resourceId: string,
  user: UserContext
): Promise<{ allowed: boolean; reason?: string }> {
  if (user.role === 'ADMIN' || user.role === 'STAFF') {
    return { allowed: true };
  }

  try {
    switch (resourceType) {
      case 'booking':
      case 'invoice': {
        const booking = await prisma.booking.findUnique({
          where: { id: resourceId },
          include: { customer: true }
        });
        if (!booking) return { allowed: false, reason: 'NOT_FOUND' };
        if (booking.customer?.userId === user.userId) return { allowed: true };
        return { allowed: false, reason: 'FORBIDDEN' };
      }

      case 'address': {
        const address = await (prisma as any).address.findUnique({
          where: { id: resourceId },
          include: { customer: true }
        });
        if (!address) return { allowed: false, reason: 'NOT_FOUND' };
        if (address.customer?.userId === user.userId) return { allowed: true };
        return { allowed: false, reason: 'FORBIDDEN' };
      }

      case 'review': {
        const review = await (prisma as any).bookingReview?.findUnique?.({
          where: { id: resourceId },
          include: { customer: true }
        });
        if (!review) return { allowed: false, reason: 'NOT_FOUND' };
        if (review.customer?.userId === user.userId) return { allowed: true };
        return { allowed: false, reason: 'FORBIDDEN' };
      }

      case 'ticket': {
        const ticket = await (prisma as any).customerSupportTicket?.findUnique?.({
          where: { id: resourceId }
        });
        if (!ticket) return { allowed: false, reason: 'NOT_FOUND' };
        const custProfile = await prisma.customerProfile.findUnique({ where: { userId: user.userId } });
        if (ticket.customerId === user.userId || (custProfile && ticket.customerId === custProfile.id)) {
          return { allowed: true };
        }
        return { allowed: false, reason: 'FORBIDDEN' };
      }

      case 'warrantyClaim': {
        const claim = await (prisma as any).warrantyClaim?.findUnique?.({
          where: { id: resourceId }
        });
        if (!claim) return { allowed: false, reason: 'NOT_FOUND' };
        const cust = await prisma.customerProfile.findUnique({ where: { userId: user.userId } });
        if (cust && claim.customerId === cust.id) return { allowed: true };
        return { allowed: false, reason: 'FORBIDDEN' };
      }

      case 'favorite': {
        const fav = await (prisma as any).customerFavorite?.findUnique?.({
          where: { id: resourceId }
        });
        if (!fav) return { allowed: false, reason: 'NOT_FOUND' };
        const cust = await prisma.customerProfile.findUnique({ where: { userId: user.userId } });
        if (cust && fav.customerId === cust.id) return { allowed: true };
        return { allowed: false, reason: 'FORBIDDEN' };
      }

      case 'notification': {
        const notif = await (prisma as any).notification?.findUnique?.({
          where: { id: resourceId }
        });
        if (!notif) return { allowed: false, reason: 'NOT_FOUND' };
        if (notif.userId === user.userId || notif.recipientId === user.userId) return { allowed: true };
        return { allowed: false, reason: 'FORBIDDEN' };
      }

      case 'workerJob': {
        const job = await prisma.booking.findUnique({
          where: { id: resourceId },
          include: { worker: true }
        });
        if (!job) return { allowed: false, reason: 'NOT_FOUND' };
        const workerProf = await prisma.workerProfile.findUnique({ where: { userId: user.userId } });
        if (
          (job as any).assignedWorkerId === user.userId ||
          (job as any).workerId === workerProf?.id ||
          (job as any).worker?.userId === user.userId
        ) {
          return { allowed: true };
        }
        return { allowed: false, reason: 'FORBIDDEN' };
      }

      case 'kycDoc': {
        const kyc = await (prisma as any).workerKyc?.findUnique?.({
          where: { id: resourceId },
          include: { worker: true }
        });
        if (!kyc) return { allowed: false, reason: 'NOT_FOUND' };
        if (kyc.worker?.userId === user.userId) return { allowed: true };
        return { allowed: false, reason: 'FORBIDDEN' };
      }

      case 'payout': {
        const payout = await (prisma as any).workerPayout?.findUnique?.({
          where: { id: resourceId },
          include: { worker: true }
        });
        if (!payout) return { allowed: false, reason: 'NOT_FOUND' };
        if (payout.worker?.userId === user.userId) return { allowed: true };
        return { allowed: false, reason: 'FORBIDDEN' };
      }

      default:
        return { allowed: false, reason: 'UNKNOWN_RESOURCE_TYPE' };
    }
  } catch {
    return { allowed: false, reason: 'LOOKUP_FAILED' };
  }
}
