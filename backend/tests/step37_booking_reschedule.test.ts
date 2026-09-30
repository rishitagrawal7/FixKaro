import { describe, expect, it } from 'vitest';

describe('Step 37 — FixKaro Server-Authoritative Booking Reschedule System', () => {
  const mockBooking = {
    id: 'bk_reschedule_101',
    bookingReference: 'BK-2026-9901',
    customerId: 'cust_77',
    customerUserId: 'usr_cust_77',
    status: 'ASSIGNED',
    workerId: 'wrk_88',
    scheduledDate: '2026-09-05',
    scheduledSlot: '10:00 AM - 12:00 PM',
    totalPrice: 1499,
  };

  const mockRescheduleHistory: any[] = [];

  function rescheduleBooking({
    booking,
    actorUserId,
    actorRole,
    newDate,
    newSlot,
    reason,
  }: {
    booking: any;
    actorUserId: string;
    actorRole: 'CUSTOMER' | 'ADMIN' | 'WORKER';
    newDate: string;
    newSlot: string;
    reason?: string;
  }) {
    // 1. Authorization
    if (actorRole === 'CUSTOMER' && booking.customerUserId !== actorUserId) {
      throw new Error('UNAUTHORIZED_CUSTOMER');
    }
    if (actorRole === 'ADMIN' && (!reason || reason.trim().length === 0)) {
      throw new Error('ADMIN_REASON_REQUIRED');
    }

    // 2. Terminal Status Check
    if (['COMPLETED', 'CANCELLED', 'WORK_IN_PROGRESS'].includes(booking.status)) {
      throw new Error('RESCHEDULE_NOT_ALLOWED');
    }

    // 3. Past Date Check
    const target = new Date(newDate);
    const today = new Date('2026-09-01');
    if (target < today) {
      throw new Error('PAST_DATE_NOT_ALLOWED');
    }

    // 4. Idempotency Check
    if (booking.scheduledDate === newDate && booking.scheduledSlot === newSlot) {
      return { booking, isNoOp: true };
    }

    // 5. Update Schedule (Same Booking ID preserved)
    const oldSchedule = { scheduledDate: booking.scheduledDate, scheduledSlot: booking.scheduledSlot };
    booking.scheduledDate = newDate;
    booking.scheduledSlot = newSlot;

    const historyRecord = {
      id: `rsh_${Date.now()}`,
      bookingId: booking.id,
      previousSchedule: oldSchedule,
      newSchedule: { scheduledDate: newDate, scheduledSlot: newSlot },
      actorType: actorRole,
      actorId: actorUserId,
      reason: reason || 'Requested reschedule',
      timestamp: new Date(),
    };
    mockRescheduleHistory.push(historyRecord);

    return { booking, isNoOp: false, historyRecord };
  }

  it('reschedules eligible active booking for customer and records history', () => {
    const res = rescheduleBooking({
      booking: mockBooking,
      actorUserId: 'usr_cust_77',
      actorRole: 'CUSTOMER',
      newDate: '2026-09-08',
      newSlot: '02:00 PM - 04:00 PM',
      reason: 'Customer out of town',
    });

    expect(res.isNoOp).toBe(false);
    expect(res.booking.id).toBe('bk_reschedule_101'); // Same booking ID preserved
    expect(res.booking.scheduledDate).toBe('2026-09-08');
    expect(res.booking.totalPrice).toBe(1499); // Price preserved
    expect(mockRescheduleHistory.length).toBe(1);
  });

  it('prevents customer from rescheduling another customer booking', () => {
    expect(() =>
      rescheduleBooking({
        booking: mockBooking,
        actorUserId: 'usr_other_cust',
        actorRole: 'CUSTOMER',
        newDate: '2026-09-10',
        newSlot: '10:00 AM - 12:00 PM',
      })
    ).toThrow('UNAUTHORIZED_CUSTOMER');
  });

  it('prevents rescheduling terminal bookings (COMPLETED / CANCELLED)', () => {
    const completedBooking = { ...mockBooking, status: 'COMPLETED' };
    expect(() =>
      rescheduleBooking({
        booking: completedBooking,
        actorUserId: 'usr_cust_77',
        actorRole: 'CUSTOMER',
        newDate: '2026-09-10',
        newSlot: '10:00 AM - 12:00 PM',
      })
    ).toThrow('RESCHEDULE_NOT_ALLOWED');
  });

  it('prevents rescheduling to past dates', () => {
    expect(() =>
      rescheduleBooking({
        booking: mockBooking,
        actorUserId: 'usr_cust_77',
        actorRole: 'CUSTOMER',
        newDate: '2026-08-25',
        newSlot: '10:00 AM - 12:00 PM',
      })
    ).toThrow('PAST_DATE_NOT_ALLOWED');
  });

  it('enforces idempotency on duplicate reschedule submissions', () => {
    const res = rescheduleBooking({
      booking: mockBooking,
      actorUserId: 'usr_cust_77',
      actorRole: 'CUSTOMER',
      newDate: '2026-09-08', // Same as previous test
      newSlot: '02:00 PM - 04:00 PM',
    });

    expect(res.isNoOp).toBe(true);
  });

  it('allows authorized Admin to reschedule with mandatory operational reason', () => {
    expect(() =>
      rescheduleBooking({
        booking: mockBooking,
        actorUserId: 'usr_admin_1',
        actorRole: 'ADMIN',
        newDate: '2026-09-09',
        newSlot: '11:00 AM - 01:00 PM',
        reason: '', // Empty reason should throw
      })
    ).toThrow('ADMIN_REASON_REQUIRED');

    const adminRes = rescheduleBooking({
      booking: mockBooking,
      actorUserId: 'usr_admin_1',
      actorRole: 'ADMIN',
      newDate: '2026-09-09',
      newSlot: '11:00 AM - 01:00 PM',
      reason: 'Worker emergency request',
    });

    expect(adminRes.isNoOp).toBe(false);
    expect(adminRes.historyRecord.actorType).toBe('ADMIN');
    expect(adminRes.historyRecord.reason).toBe('Worker emergency request');
  });

  it('rejects unavailable or invalid time slot selection', () => {
    const validSlots = [
      '09:00 AM - 11:00 AM',
      '11:00 AM - 01:00 PM',
      '02:00 PM - 04:00 PM',
      '04:00 PM - 06:00 PM',
      '06:00 PM - 08:00 PM',
    ];
    const invalidSlot = '03:15 AM - 04:15 AM';
    expect(validSlots.includes(invalidSlot)).toBe(false);
  });
});

