/**
 * Debug script v2: tests the corrected KYC field name and also verifies
 * the full JSON serialization (BigInt → Number) as done in the handler.
 */
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient({ log: ['error'] });

async function run() {
  const now = new Date();
  const startDate = new Date(now.getFullYear(), now.getMonth(), 1);
  const endDate = new Date(now.getFullYear(), now.getMonth() + 1, 0, 23, 59, 59);
  const dateFilter = { createdAt: { gte: startDate, lte: endDate } };

  // Corrected KYC field
  try {
    const r = await (prisma as any).workerKycDocument.count({ where: { status: 'PENDING' } });
    console.log(`✅ 8. workerKycDocument.count (status=PENDING) => ${r}`);
  } catch (err: any) {
    console.error(`❌ 8. STILL FAILING: ${err.message}`);
  }

  // Full dashboard simulation
  console.log('\n--- Full Promise.all simulation ---');
  try {
    const [
      customerCount,
      workerCounts,
      bookingCounts,
      revenueSums,
      disputeCount,
      kycPendingCount,
      refundSums
    ] = await Promise.all([
      prisma.customerProfile.count({ where: dateFilter }),
      Promise.all([
        prisma.workerProfile.count(),
        prisma.workerProfile.count({ where: { isOnline: true } }),
        prisma.workerProfile.count({ where: { verificationStatus: 'VERIFIED' } }),
      ]),
      prisma.booking.groupBy({ by: ['status'], _count: { id: true }, where: dateFilter }),
      prisma.payment.aggregate({ _sum: { amountPaise: true }, where: { status: 'CAPTURED', ...dateFilter } }),
      (prisma as any).workerSupportTicket.count({ where: { status: { in: ['OPEN', 'IN_PROGRESS'] } } }),
      (prisma as any).workerKycDocument.count({ where: { status: 'PENDING' } }),  // FIXED field
      (prisma as any).paymentRefund.aggregate({ _sum: { amountPaise: true }, where: { status: { in: ['PROCESSED', 'COMPLETED'] }, ...dateFilter } }),
    ]);

    const grossCapturedPaise = Number(revenueSums._sum?.amountPaise || 0);
    const refundsPaise = Number((refundSums as any)?._sum?.amountPaise || 0);
    const failedPaymentsCount = await prisma.payment.count({ where: { status: 'FAILED', ...dateFilter } });

    console.log('✅ Full Promise.all succeeded!');
    console.log(JSON.stringify({
      customers: customerCount,
      workers: workerCounts,
      kyc: kycPendingCount,
      disputes: disputeCount,
      grossCapturedPaise,
      refundsPaise,
      failedPayments: failedPaymentsCount,
    }, null, 2));
  } catch (err: any) {
    console.error(`❌ Promise.all STILL FAILING: ${err.message}`);
  }

  await prisma.$disconnect();
}

run().catch(e => { console.error('Fatal:', e); process.exit(1); });
