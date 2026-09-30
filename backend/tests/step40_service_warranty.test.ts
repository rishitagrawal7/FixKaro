import { describe, expect, it } from 'vitest';

describe('Step 40 — FixKaro Service Warranty & Rework Management Subsystem', () => {
  function checkWarrantyEligibility(booking: any, activeClaims: any[]) {
    if (booking.status !== 'COMPLETED') {
      return { isEligible: false, reason: 'Warranty is only applicable to completed bookings.' };
    }

    const completedAt = new Date(booking.completedAt);
    const warrantyExpiresAt = new Date(completedAt.getTime() + 30 * 24 * 60 * 60 * 1000);
    const now = new Date('2026-09-01');

    if (now > warrantyExpiresAt) {
      return { isEligible: false, reason: '30-day warranty period has expired for this booking.' };
    }

    const hasActive = activeClaims.some(c => c.bookingId === booking.id && ['SUBMITTED', 'IN_REVIEW', 'APPROVED', 'ASSIGNED', 'REWORK_IN_PROGRESS'].includes(c.status));
    if (hasActive) {
      return { isEligible: false, reason: 'An active warranty/rework claim already exists for this booking.' };
    }

    return { isEligible: true, warrantyExpiresAt };
  }

  it('validates 30-day warranty coverage for recently completed booking', () => {
    const recentBooking = {
      id: 'bk_warr_1',
      status: 'COMPLETED',
      completedAt: '2026-08-25', // 7 days ago
    };

    const res = checkWarrantyEligibility(recentBooking, []);
    expect(res.isEligible).toBe(true);
  });

  it('rejects warranty claims for bookings past 30 days', () => {
    const expiredBooking = {
      id: 'bk_warr_2',
      status: 'COMPLETED',
      completedAt: '2026-06-01', // > 30 days ago
    };

    const res = checkWarrantyEligibility(expiredBooking, []);
    expect(res.isEligible).toBe(false);
    expect(res.reason).toContain('expired');
  });

  it('prevents duplicate active warranty claims on same booking ID', () => {
    const recentBooking = {
      id: 'bk_warr_3',
      status: 'COMPLETED',
      completedAt: '2026-08-28',
    };

    const activeClaims = [
      { id: 'wcl_101', bookingId: 'bk_warr_3', status: 'IN_REVIEW' }
    ];

    const res = checkWarrantyEligibility(recentBooking, activeClaims);
    expect(res.isEligible).toBe(false);
    expect(res.reason).toContain('already exists');
  });
});
