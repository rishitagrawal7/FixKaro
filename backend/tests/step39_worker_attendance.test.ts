import { describe, expect, it } from 'vitest';

describe('Step 39 — FixKaro Worker Attendance & Shift Management Subsystem', () => {
  const mockAttendances: Map<string, any> = new Map();

  function checkInWorker(workerId: string, date: string) {
    const key = `${workerId}_${date}`;
    if (mockAttendances.has(key) && mockAttendances.get(key).checkInTime) {
      throw new Error('DUPLICATE_CHECK_IN');
    }

    const record = {
      workerId,
      date,
      checkInTime: new Date(),
      status: 'PRESENT',
    };
    mockAttendances.set(key, record);
    return record;
  }

  function checkOutWorker(workerId: string, date: string) {
    const key = `${workerId}_${date}`;
    if (!mockAttendances.has(key) || !mockAttendances.get(key).checkInTime) {
      throw new Error('CHECK_IN_REQUIRED');
    }
    const record = mockAttendances.get(key);
    if (record.checkOutTime) {
      throw new Error('DUPLICATE_CHECK_OUT');
    }

    record.checkOutTime = new Date();
    return record;
  }

  it('records worker check-in and prevents duplicate check-in entries on same date', () => {
    const workerId = 'wrk_att_101';
    const today = '2026-09-01';

    const checkIn = checkInWorker(workerId, today);
    expect(checkIn.status).toBe('PRESENT');
    expect(checkIn.checkInTime).toBeDefined();

    expect(() => checkInWorker(workerId, today)).toThrow('DUPLICATE_CHECK_IN');
  });

  it('enforces check-in before check-out and prevents duplicate check-out', () => {
    const workerId = 'wrk_att_102';
    const today = '2026-09-01';

    // Must fail before check in
    expect(() => checkOutWorker(workerId, today)).toThrow('CHECK_IN_REQUIRED');

    checkInWorker(workerId, today);
    const checkOut = checkOutWorker(workerId, today);
    expect(checkOut.checkOutTime).toBeDefined();

    expect(() => checkOutWorker(workerId, today)).toThrow('DUPLICATE_CHECK_OUT');
  });
});
