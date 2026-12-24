import { sendFcmNotificationToWorker } from '../controllers/worker.controller.js';

const MESSAGES = {
  cancelled: { title: 'Job cancelled', body: 'A job assigned to you was cancelled. Do not travel for it.', type: 'JOB_CANCELLED' },
  rescheduled: { title: 'Job time changed', body: 'A job assigned to you has a new time. Tap to check.', type: 'JOB_RESCHEDULED' },
  removed: { title: 'Job removed', body: 'A job is no longer assigned to you.', type: 'JOB_REMOVED' },
  assigned: { title: 'New job assigned', body: 'A job has been assigned to you. Tap to view.', type: 'JOB_ASSIGNED' },
} as const;

/** Tells the professional on a booking what changed. Never fails the request that made the change. */
export async function notifyAssignedWorker(prisma: any, workerProfileId: string | null | undefined, kind: keyof typeof MESSAGES, bookingId: string): Promise<void> {
  if (!workerProfileId) return;
  try {
    const worker = await prisma.workerProfile.findUnique({ where: { id: workerProfileId }, select: { userId: true } });
    if (!worker) return;
    const { type, ...message } = MESSAGES[kind];
    void Promise.resolve(sendFcmNotificationToWorker(worker.userId, { ...message, data: { type, bookingId } })).catch(() => undefined);
  } catch {
    // The change stands; the worker app also polls
  }
}
