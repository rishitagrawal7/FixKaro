import { PrismaClient } from '@prisma/client';

export interface RiskEvaluationResult {
  riskLevel: 'LOW' | 'MEDIUM' | 'HIGH';
  riskCodes: string[];
  recommendedAction: 'ALLOW' | 'FLAG_FOR_REVIEW' | 'TEMPORARY_HOLD';
  detectedAt: string;
  entityType?: string;
  entityId?: string;
}

export async function evaluateRisk(
  prisma: any,
  actorId: string,
  actionType: 'BOOKING_CREATE' | 'PAYMENT_ATTEMPT' | 'PAYOUT_REQUEST' | 'REFUND_REQUEST' | 'DISPUTE_CREATE' | 'RATING_SUBMIT'
): Promise<RiskEvaluationResult> {
  const riskCodes: string[] = [];
  const now = new Date();
  const detectedAt = now.toISOString();

  if (!prisma || !prisma.auditLog || typeof prisma.auditLog.findMany !== 'function') {
    return {
      riskLevel: 'LOW',
      riskCodes: [],
      recommendedAction: 'ALLOW',
      detectedAt
    };
  }

  const oneHourAgo = new Date(now.getTime() - 60 * 60 * 1000);
  const oneDayAgo = new Date(now.getTime() - 24 * 60 * 60 * 1000);

  try {
    const recentLogs = await prisma.auditLog.findMany({
      where: {
        actorId,
        createdAt: { gte: oneDayAgo }
      }
    });

    if (actionType === 'BOOKING_CREATE') {
      const cancellations = recentLogs.filter(
        (l: any) => (l.action === 'CUSTOMER_CANCELLED_BOOKING' || l.action === 'BOOKING_CANCELLED') &&
                    new Date(l.createdAt).getTime() >= oneHourAgo.getTime()
      );
      if (cancellations.length >= 3) {
        riskCodes.push('RAPID_CANCELLATIONS_DETECTED');
      }
    }

    if (actionType === 'PAYMENT_ATTEMPT') {
      const failedPayments = recentLogs.filter(
        (l: any) => l.action === 'PAYMENT_FAILED' &&
                    new Date(l.createdAt).getTime() >= oneHourAgo.getTime()
      );
      if (failedPayments.length >= 4) {
        riskCodes.push('REPEATED_PAYMENT_FAILURES');
      }
    }

    if (actionType === 'PAYOUT_REQUEST') {
      const recentPayouts = recentLogs.filter(
        (l: any) => l.action === 'WORKER_PAYOUT_REQUESTED' &&
                    new Date(l.createdAt).getTime() >= oneHourAgo.getTime()
      );
      if (recentPayouts.length >= 5) {
        riskCodes.push('RAPID_PAYOUT_REQUESTS');
      }
    }

    if (actionType === 'DISPUTE_CREATE') {
      const recentDisputes = recentLogs.filter(
        (l: any) => l.action === 'CUSTOMER_OPENED_DISPUTE' &&
                    new Date(l.createdAt).getTime() >= oneDayAgo.getTime()
      );
      if (recentDisputes.length >= 4) {
        riskCodes.push('EXCESSIVE_DISPUTE_CREATION');
      }
    }

    if (actionType === 'RATING_SUBMIT') {
      const ratings = recentLogs.filter(
        (l: any) => l.action === 'WORKER_RATING_SUBMITTED' &&
                    new Date(l.createdAt).getTime() >= oneHourAgo.getTime()
      );
      if (ratings.length >= 6) {
        riskCodes.push('ABNORMAL_RATING_FREQUENCY');
      }
    }
  } catch {}

  let riskLevel: 'LOW' | 'MEDIUM' | 'HIGH' = 'LOW';
  let recommendedAction: 'ALLOW' | 'FLAG_FOR_REVIEW' | 'TEMPORARY_HOLD' = 'ALLOW';

  if (riskCodes.length >= 2) {
    riskLevel = 'HIGH';
    recommendedAction = 'TEMPORARY_HOLD';
  } else if (riskCodes.length === 1) {
    riskLevel = 'MEDIUM';
    recommendedAction = 'FLAG_FOR_REVIEW';
  }

  return {
    riskLevel,
    riskCodes,
    recommendedAction,
    detectedAt
  };
}
