import { CLEARED_JOB_CODES } from './service-otp.service.js';

const ASSIGNABLE = ['CONFIRMED', 'ASSIGNING_WORKER', 'ASSIGNED', 'WORKER_EN_ROUTE'];

/**
 * Gives a job to a worker with the same checks as a single reassign, under the same locks. False when the
 * job is finished or started, or the worker cannot take it: nothing is written then.
 */
export async function assignOpenJob(prisma: any, bookingId: string, workerId: string, actorId: string | undefined, reason: string): Promise<{ previousWorkerId: string | null } | false> {
  return prisma.$transaction(async (tx: any) => {
    await tx.$queryRaw`SELECT id FROM worker_profiles WHERE id = ${workerId}::uuid FOR UPDATE`;
    await tx.$queryRaw`SELECT id FROM bookings WHERE id = ${bookingId}::uuid FOR UPDATE`;
    const current = await tx.booking.findUnique({ where: { id: bookingId } });
    if (!current || !ASSIGNABLE.includes(current.status)) return false;
    const target = await tx.workerProfile.findUnique({ where: { id: workerId } });
    if (!target || !['VERIFIED', 'APPROVED'].includes(target.verificationStatus) || target.accountStatus !== 'ACTIVE') return false;
    const overlapping = await tx.booking.count({
      where: {
        workerId, id: { not: bookingId }, status: { in: ['ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS'] },
        scheduledStartTime: { lt: current.scheduledEndTime }, scheduledEndTime: { gt: current.scheduledStartTime },
      },
    });
    if (overlapping >= target.maxConcurrentJobs) return false;
    await tx.booking.update({ where: { id: bookingId }, data: { status: 'ASSIGNED', workerId, ...(current.workerId === workerId ? {} : CLEARED_JOB_CODES) } });
    await tx.auditLog.create({
      data: { actorId, action: 'BOOKING_WORKER_REASSIGNED', entityType: 'Booking', entityId: bookingId, newState: { reason, workerProfileId: workerId, workerUserId: target.userId } },
    });
    return { previousWorkerId: current.workerId };
  });
}
