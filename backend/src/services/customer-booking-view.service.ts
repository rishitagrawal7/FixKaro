import { PAID_ONLINE_STATUSES } from './worker-balance.service.js';

/** Relations `toCustomerBooking` reads. */
export const customerBookingInclude = {
  customer: true,
  address: true,
  bookingItems: { include: { service: true } },
  payments: { include: { refunds: true } },
  assignedWorker: true
};

const sumPaise = (rows: Array<{ amountPaise: bigint | number }>) => rows.reduce((sum, r) => sum + Number(r.amountPaise), 0);

const photoUrls = (proofs: any[] | undefined, type: string): string[] =>
  (proofs ?? []).filter((p) => p.proofType === type).map((p) => p.fileUrl);

/**
 * The one shape in which customers see a booking, in the list, the details and after booking.
 * `extras` come from tables with no relation to Booking.
 */
export function toCustomerBooking(
  booking: any,
  extras: { cash?: { status: string | null } | null; rating?: any; proofs?: any[] } = {}
) {
  const payments: any[] = booking.payments ?? [];
  const totalPaise = Number(booking.totalPaise);
  const paidPaise = sumPaise(payments.filter((p) => (PAID_ONLINE_STATUSES as string[]).includes(p.status)));
  const isCashPaid = extras.cash?.status === 'CONFIRMED';
  const amountDuePaise = isCashPaid ? 0 : Math.max(0, totalPaise - paidPaise);

  // A failed refund only matters while nothing has replaced it
  const allRefunds: any[] = payments.flatMap((p) => p.refunds ?? []);
  const good = allRefunds.filter((r) => r.status !== 'FAILED');
  const refunds = good.length > 0 ? good : allRefunds;
  const refund = refunds.length > 0
    ? {
        amountPaise: sumPaise(refunds),
        status: refunds.some((r) => r.status === 'FAILED') ? 'FAILED'
          : refunds.some((r) => r.status === 'PENDING') ? 'PENDING'
          : 'PROCESSED'
      }
    : null;

  let paymentStatus = 'Pending';
  if (refund && booking.status === 'CANCELLED') paymentStatus = refund.status === 'PROCESSED' ? 'Refunded' : 'Refund Processing';
  else if (isCashPaid) paymentStatus = 'Paid in Cash';
  else if (paidPaise > 0 && amountDuePaise === 0) paymentStatus = 'Paid Online';
  else if (paidPaise > 0) paymentStatus = 'Partially Paid';
  else if (booking.status === 'PAYMENT_FAILED') paymentStatus = 'Payment Failed';

  const worker = booking.assignedWorker;
  const address = booking.address;
  return {
    id: booking.id,
    bookingReference: booking.bookingReference,
    status: booking.status,
    scheduledStartTime: booking.scheduledStartTime,
    scheduledEndTime: booking.scheduledEndTime,
    createdAt: booking.createdAt,
    subtotalPaise: Number(booking.subtotalPaise),
    discountPaise: Number(booking.discountPaise),
    expressFeePaise: Number(booking.expressFeePaise ?? 0),
    taxPaise: Number(booking.taxPaise),
    carriedFeePaise: Number(booking.carriedFeePaise ?? 0),
    totalPaise,
    totalRupees: Number((totalPaise / 100).toFixed(2)),
    amountDuePaise,
    isExpress: booking.isExpress === true,
    couponCode: booking.couponCode ?? null,
    cancellationReason: booking.status === 'CANCELLED' ? booking.cancellationReason ?? null : null,
    cancellationFeePaise: Number(booking.cancellationFeePaise ?? 0),
    paymentStatus,
    paymentMethod: payments.length > 0 ? 'Online' : 'Pay on Completion',
    refund,
    address: address
      ? {
          id: address.id,
          label: address.label,
          houseFlat: address.houseFlat,
          streetArea: address.streetArea,
          landmark: address.landmark ?? null,
          city: address.city,
          state: address.state,
          pincode: address.pincode,
          latitude: address.latitude ?? null,
          longitude: address.longitude ?? null
        }
      : null,
    items: (booking.bookingItems ?? []).map((item: any) => ({
      serviceId: item.serviceId,
      title: item.service?.title ?? null,
      categoryId: item.service?.categoryId ?? null,
      durationMinutes: item.service?.durationMinutes ?? null,
      quantity: item.quantity,
      unitPricePaise: Number(item.unitPricePaise)
    })),
    itemsCount: (booking.bookingItems ?? []).length,
    // Never the worker's phone number: customers reach them through in-app chat
    assignedProfessional: worker
      ? {
          id: worker.id,
          name: worker.fullName,
          avatarUrl: worker.avatarUrl ?? null,
          rating: Number(worker.ratingAvg ?? 0),
          completedJobs: worker.totalJobs ?? 0,
          isVerified: worker.verificationStatus === 'VERIFIED'
        }
      : null,
    photos: {
      before: photoUrls(extras.proofs, 'BEFORE_PHOTO'),
      after: photoUrls(extras.proofs, 'AFTER_PHOTO')
    },
    review: extras.rating
      ? { rating: extras.rating.score, comment: extras.rating.reviewText ?? null, createdAt: extras.rating.createdAt }
      : null
  };
}

/** Loads `extras` for several bookings at once, keyed by booking id. */
export async function loadBookingExtras(prisma: any, bookingIds: string[]) {
  const where = { bookingId: { in: bookingIds } };
  const load = (model: string): Promise<any[]> =>
    typeof prisma[model]?.findMany === 'function' ? prisma[model].findMany({ where }) : Promise.resolve([]);
  const [cash, ratings, proofs] = await Promise.all([load('cashCollection'), load('workerRating'), load('workerJobProof')]);
  return (bookingId: string) => ({
    cash: cash.find((c) => c.bookingId === bookingId) ?? null,
    rating: ratings.find((r) => r.bookingId === bookingId) ?? null,
    proofs: proofs.filter((p) => p.bookingId === bookingId)
  });
}
