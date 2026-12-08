import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient, VerificationStatus, UserRole, BookingStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

const prisma = new PrismaClient();

describe('Worker Job Security & IDOR Enforcement', () => {
  let app: FastifyInstance;
  let assignedWorkerToken: string;
  let intruderWorkerToken: string;
  let adminToken: string;

  const suffix = Date.now().toString().slice(-6);
  let assignedWorkerUserId: string;
  let intruderWorkerUserId: string;
  let adminUserId: string;
  let assignedWorkerProfileId: string;
  let bookingId: string;

  beforeAll(async () => {
    const env = getEnv();
    app = buildApp(prisma);
    await app.ready();

    // Assigned Worker
    const assignedUser = await prisma.user.create({
      data: { phone: `+91987${suffix}1`, role: UserRole.WORKER, isActive: true },
    });
    assignedWorkerUserId = assignedUser.id;

    const assignedProfile = await prisma.workerProfile.create({
      data: {
        userId: assignedWorkerUserId,
        fullName: 'Assigned Partner',
        verificationStatus: VerificationStatus.VERIFIED,
        isOnline: true,
        accountStatus: 'ACTIVE',
      },
    });
    assignedWorkerProfileId = assignedProfile.id;

    // Intruder Worker
    const intruderUser = await prisma.user.create({
      data: { phone: `+91987${suffix}2`, role: UserRole.WORKER, isActive: true },
    });
    intruderWorkerUserId = intruderUser.id;

    await prisma.workerProfile.create({
      data: {
        userId: intruderWorkerUserId,
        fullName: 'Intruder Partner',
        verificationStatus: VerificationStatus.VERIFIED,
        isOnline: true,
        accountStatus: 'ACTIVE',
      },
    });

    // Admin
    const adminUser = await prisma.user.create({
      data: { phone: `+91987${suffix}3`, role: UserRole.ADMIN, isActive: true },
    });
    adminUserId = adminUser.id;

    // Customer for booking
    const customerUser = await prisma.user.create({
      data: { phone: `+91987${suffix}4`, role: UserRole.CUSTOMER, isActive: true },
    });
    const customerProfile = await prisma.customerProfile.create({
      data: { userId: customerUser.id, fullName: 'Target Customer', referralCode: `TGTC${suffix}` },
    });
    const address = await prisma.address.create({
      data: {
        customerId: customerProfile.id,
        houseFlat: '10', streetArea: 'Main St', city: 'Delhi', state: 'Delhi', pincode: '110001', label: 'HOME', isDefault: true,
      },
    });

    // Booking assigned exclusively to assignedWorkerUserId
    const booking = await prisma.booking.create({
      data: {
        bookingReference: `BK-SEC-${suffix}`,
        customerId: customerProfile.id,
        addressId: address.id,
        status: BookingStatus.WORK_IN_PROGRESS,
        workerId: assignedWorkerProfileId,
        totalPaise: 89900n,
        subtotalPaise: 89900n,
        discountPaise: 0n,
        taxPaise: 0n,
        scheduledStartTime: new Date(),
        scheduledEndTime: new Date(Date.now() + 3600000),
      },
    });
    bookingId = booking.id;

    assignedWorkerToken = signJwt({ userId: assignedWorkerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
    intruderWorkerToken = signJwt({ userId: intruderWorkerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
    adminToken = signJwt({ userId: adminUserId, role: 'ADMIN' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    try {
      // Delete in FK order
      await prisma.jobExpense.deleteMany({ where: { bookingId } }).catch(() => {});
      await prisma.extraWorkQuote.deleteMany({ where: { bookingId } }).catch(() => {});
      await prisma.bookingChatMessage.deleteMany({ where: { bookingId } }).catch(() => {});
      await prisma.bookingItem.deleteMany({ where: { bookingId } }).catch(() => {});
      await prisma.booking.deleteMany({ where: { bookingReference: { startsWith: `BK-SEC-${suffix}` } } });
      await prisma.address.deleteMany({ where: { pincode: '110001', city: 'Delhi' } }).catch(() => {});
      const customerIds = await prisma.customerProfile.findMany({ where: { referralCode: `TGTC${suffix}` } });
      for (const cp of customerIds) {
        await prisma.customerProfile.delete({ where: { id: cp.id } }).catch(() => {});
        await prisma.user.deleteMany({ where: { id: cp.userId } }).catch(() => {});
      }
      await prisma.workerProfile.deleteMany({ where: { userId: { in: [assignedWorkerUserId, intruderWorkerUserId] } } });
      await prisma.user.deleteMany({ where: { id: { in: [assignedWorkerUserId, intruderWorkerUserId, adminUserId] } } });
    } catch (_) {}
    await prisma.$disconnect();
    await app.close();
  });

  it('1. IDOR Defense — intruder worker cannot inject chat photos into another worker booking', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/messages/photo`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: { photoUrl: 'https://fixkaro.in/proof.jpg', caption: 'Unauthorized chat injection' },
    });
    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('FORBIDDEN');
  });

  it('2. IDOR Defense — intruder worker cannot create extra work quotes on another worker booking', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: {
        title: 'Fraudulent Extra Work',
        description: 'Unauthorized charge injection',
        partsCostPaise: 50000,
        laborCostPaise: 20000,
      },
    });
    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('FORBIDDEN');
  });

  it('3. IDOR Defense — intruder worker cannot view extra work quotes of another worker booking', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('FORBIDDEN');
  });

  it('4. IDOR Defense — intruder worker cannot create or view material requests for another worker booking', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: { itemName: 'Spare Motor', quantity: 1, estimatedCostPaise: 40000 },
    });
    expect(createRes.statusCode).toBe(403);

    const getRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(getRes.statusCode).toBe(403);
  });

  it('5. IDOR Defense — intruder worker cannot submit or view before/after proof on another worker booking', async () => {
    const postRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/before-after-proof`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: {
        beforePhotos: ['https://fixkaro.in/b.jpg'],
        afterPhotos: ['https://fixkaro.in/a.jpg'],
      },
    });
    expect(postRes.statusCode).toBe(403);

    const getRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/before-after-proof`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(getRes.statusCode).toBe(403);
  });

  it('6. IDOR Defense — intruder worker cannot tamper with time tracker on another worker booking', async () => {
    const postRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/time-tracker/action`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: { action: 'START' },
    });
    expect(postRes.statusCode).toBe(403);

    const getRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/time-tracker`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(getRes.statusCode).toBe(403);
  });

  it('7. Financial Fraud Defense — intruder worker cannot trigger no-show compensation on another worker booking', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/no-show-resolve`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('FORBIDDEN');
  });

  it('8. Non-Existent Booking — returns 404 NOT_FOUND instead of creating orphan records', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/jobs/00000000-0000-4000-8000-000000000999/messages/photo',
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { photoUrl: 'https://fixkaro.in/photo.jpg', caption: 'Testing non existent' },
    });
    expect(res.statusCode).toBe(404);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('NOT_FOUND');
  });

  it('9. Authorized Access — assigned worker can post chat photo and create quote', async () => {
    const photoRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/messages/photo`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { photoUrl: 'https://fixkaro.in/verified.jpg', caption: 'Verified technician arrival' },
    });
    expect(photoRes.statusCode).toBe(200);

    const quoteRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: {
        title: 'Legitimate Copper Pipe Replacement',
        description: 'Authorized quote for copper pipe',
        partsCostPaise: 30000,
        laborCostPaise: 15000,
      },
    });
    expect(quoteRes.statusCode).toBe(201);
  });

  it('10. Admin Override — admin role can view quotes and time tracker for inspection', async () => {
    const quotesRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(quotesRes.statusCode).toBe(200);

    const trackerRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/time-tracker`,
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(trackerRes.statusCode).toBe(200);
  });

  it('11. IDOR Defense — intruder worker cannot view customer preferences (gate code) or inject notes', async () => {
    const getRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/customer-preferences`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(getRes.statusCode).toBe(403);
    const getBody = JSON.parse(getRes.payload);
    expect(getBody.success).toBe(false);
    expect(getBody.error.code).toBe('FORBIDDEN');

    const postRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/service-notes`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: { note: 'Malicious note from intruder' },
    });
    expect(postRes.statusCode).toBe(403);
    const postBody = JSON.parse(postRes.payload);
    expect(postBody.success).toBe(false);
    expect(postBody.error.code).toBe('FORBIDDEN');
  });

  it('12. IDOR Defense — intruder worker cannot access smart earnings preview of another worker booking', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/earnings-preview`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('FORBIDDEN');
  });

  it('13. IDOR Defense — intruder worker cannot request or view emergency replacement for another booking', async () => {
    const postRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/request-replacement`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: { reason: 'Fake emergency replacement' },
    });
    expect(postRes.statusCode).toBe(403);

    const getRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/replacement-status`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(getRes.statusCode).toBe(403);
  });

  it('14. IDOR Defense — intruder worker cannot submit or read job quality reports on another booking', async () => {
    const postRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/quality-report`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: { category: 'UNSAFE_CONDITION', description: 'Intruder submitting unauthorized report' },
    });
    expect(postRes.statusCode).toBe(403);

    const getRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/quality-reports`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(getRes.statusCode).toBe(403);
  });

  it('15. Cross-Job Defense — worker cannot mutate an extra work quote belonging to a different booking', async () => {
    // Assigned worker creates legitimate quote on bookingId
    const quoteRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: {
        title: 'Cross Job Quote',
        description: 'Test quote',
        partsCostPaise: 10000,
        laborCostPaise: 5000,
      },
    });
    expect(quoteRes.statusCode).toBe(201);
    const quoteId = JSON.parse(quoteRes.payload).quote.id;

    // Create another booking also assigned to the same worker
    const customerProfile2 = await prisma.customerProfile.findFirst({ where: { referralCode: `TGTC${suffix}` } });
    const anotherBooking = await prisma.booking.create({
      data: {
        bookingReference: `BK-SEC2-${suffix}`,
        customerId: customerProfile2!.id,
        addressId: (await prisma.address.findFirst({ where: { customerId: customerProfile2!.id } }))!.id,
        status: BookingStatus.WORK_IN_PROGRESS,
        workerId: assignedWorkerProfileId,
        totalPaise: 49900n,
        subtotalPaise: 49900n,
        discountPaise: 0n,
        taxPaise: 0n,
        scheduledStartTime: new Date(),
        scheduledEndTime: new Date(Date.now() + 3600000),
      },
    });

    // Attempt to update quoteId under anotherBookingId URL
    const tamperRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${anotherBooking.id}/extra-work-quotes/${quoteId}/status`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { status: 'APPROVED' },
    });
    expect(tamperRes.statusCode).toBe(404);

    // Cleanup another booking
    await prisma.booking.deleteMany({ where: { id: anotherBooking.id } });
  });

  it('16. Financial Double-Claim Defense — extra work quote cannot be executed and credited twice', async () => {
    const quoteRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: {
        title: 'Single Execution Job',
        description: 'Testing double execute prevention',
        partsCostPaise: 20000,
        laborCostPaise: 10000,
      },
    });
    const quoteId = JSON.parse(quoteRes.payload).quote.id;

    await prisma.workerExtraWorkQuote.update({ where: { id: quoteId }, data: { status: 'APPROVED' } }); // customer approval

    // First execution -> success
    const execRes1 = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { status: 'EXECUTED' },
    });
    expect(execRes1.statusCode).toBe(200);

    // Second execution attempt -> 409 conflict
    const execRes2 = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { status: 'EXECUTED' },
    });
    expect(execRes2.statusCode).toBe(409);
    const body2 = JSON.parse(execRes2.payload);
    expect(body2.error.code).toBe('ALREADY_EXECUTED');
  });

  it('17. Financial Double-Claim Defense — material request cannot be marked purchased twice', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { itemName: 'Switchboard', quantity: 2, estimatedCostPaise: 12000 },
    });
    expect(createRes.statusCode).toBe(201);
    const reqId = JSON.parse(createRes.payload).materialRequest.id;

    // First purchase -> success
    const purchaseRes1 = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests/${reqId}/status`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { status: 'PURCHASED', actualCostPaise: 11500 },
    });
    expect(purchaseRes1.statusCode).toBe(200);

    // Duplicate purchase attempt -> 409 conflict
    const purchaseRes2 = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests/${reqId}/status`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { status: 'PURCHASED', actualCostPaise: 11500 },
    });
    expect(purchaseRes2.statusCode).toBe(409);
    const body2 = JSON.parse(purchaseRes2.payload);
    expect(body2.error.code).toBe('ALREADY_PURCHASED');
  });

  it('18. Financial Double-Claim Defense — customer no-show compensation cannot be claimed twice', async () => {
    // Create a booking in WORKER_ARRIVED state
    const customerProfile2 = await prisma.customerProfile.findFirst({ where: { referralCode: `TGTC${suffix}` } });
    const noShowBooking = await prisma.booking.create({
      data: {
        bookingReference: `BK-NOSHOW-${suffix}`,
        customerId: customerProfile2!.id,
        addressId: (await prisma.address.findFirst({ where: { customerId: customerProfile2!.id } }))!.id,
        status: BookingStatus.ASSIGNED,
        workerId: assignedWorkerProfileId,
        totalPaise: 35000n,
        subtotalPaise: 35000n,
        discountPaise: 0n,
        taxPaise: 0n,
        scheduledStartTime: new Date(Date.now() - 15 * 60_000),
        scheduledEndTime: new Date(Date.now() + 3600000),
      },
    });

    await prisma.auditLog.create({
      data: { actorId: assignedWorkerUserId, action: 'WORKER_ARRIVED', entityType: 'Booking', newState: { distanceMeters: 20 }, entityId: noShowBooking.id, createdAt: new Date(Date.now() - 15 * 60_000) },
    });
    for (let i = 0; i < 2; i++) {
      await prisma.auditLog.create({
        data: { actorId: assignedWorkerUserId, action: 'NO_SHOW_CONTACT_ATTEMPT', entityType: 'Booking', entityId: noShowBooking.id },
      });
    }

    // First resolve -> success
    const resolveRes1 = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${noShowBooking.id}/no-show-resolve`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
    });
    expect(resolveRes1.statusCode).toBe(200);
    const body1 = JSON.parse(resolveRes1.payload);
    expect(body1.success).toBe(true);

    // Second resolve attempt -> 409 conflict
    const resolveRes2 = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${noShowBooking.id}/no-show-resolve`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
    });
    expect(resolveRes2.statusCode).toBe(409);
    const body2 = JSON.parse(resolveRes2.payload);
    expect(body2.error.code).toBe('ALREADY_RESOLVED');

    await prisma.booking.deleteMany({ where: { id: noShowBooking.id } });
  });

  it('19. Concurrent Financial Operations — Simultaneous extra-work quote executions result in exactly 1 credit and 409 for races', async () => {
    const quoteRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: {
        title: 'Concurrent Race Test Quote',
        description: 'Simultaneous requests test',
        partsCostPaise: 50000,
        laborCostPaise: 25000,
      },
    });
    const quoteId = JSON.parse(quoteRes.payload).quote.id;

    await prisma.workerExtraWorkQuote.update({ where: { id: quoteId }, data: { status: 'APPROVED' } }); // customer approval

    // Fire 5 concurrent execution requests simultaneously
    const concurrentRequests = Array.from({ length: 5 }, () =>
      app.inject({
        method: 'PATCH',
        url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
        headers: { authorization: `Bearer ${assignedWorkerToken}` },
        payload: { status: 'EXECUTED' },
      })
    );

    const results = await Promise.all(concurrentRequests);
    const successes = results.filter((r) => r.statusCode === 200);
    const conflicts = results.filter((r) => r.statusCode === 409);

    expect(successes.length).toBe(1);
    expect(conflicts.length).toBe(4);

    // Verify real DB ledger has EXACTLY ONE entry for this quote
    const ledgerEntries = await prisma.financialLedger.findMany({
      where: { bookingId, description: { contains: `[quote:${quoteId}]` } },
    });
    expect(ledgerEntries.length).toBe(1);
  });

  it('20. Concurrent Financial Operations — Simultaneous material request purchases result in exactly 1 expense and 409 for races', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { itemName: 'Copper Coil', quantity: 1, estimatedCostPaise: 45000 },
    });
    const reqId = JSON.parse(createRes.payload).materialRequest.id;

    // Fire 5 concurrent purchase requests simultaneously
    const concurrentRequests = Array.from({ length: 5 }, () =>
      app.inject({
        method: 'PATCH',
        url: `/api/v1/worker/jobs/${bookingId}/material-requests/${reqId}/status`,
        headers: { authorization: `Bearer ${assignedWorkerToken}` },
        payload: { status: 'PURCHASED', actualCostPaise: 44000 },
      })
    );

    const results = await Promise.all(concurrentRequests);
    const successes = results.filter((r) => r.statusCode === 200);
    const conflicts = results.filter((r) => r.statusCode === 409);

    expect(successes.length).toBe(1);
    expect(conflicts.length).toBe(4);

    // Verify real DB workerJobExpense contains EXACTLY ONE record for this material request
    const expenseEntries = await prisma.workerJobExpense.findMany({
      where: { bookingId, description: { contains: `[req:${reqId}]` } },
    });
    expect(expenseEntries.length).toBe(1);
  });

  it('21. Concurrent Financial Operations — Simultaneous no-show resolutions result in exactly 1 visiting compensation credit and 409 for races', async () => {
    const customerProfile2 = await prisma.customerProfile.findFirst({ where: { referralCode: `TGTC${suffix}` } });
    const concurrentNoShowBooking = await prisma.booking.create({
      data: {
        bookingReference: `BK-NSRACE-${suffix}`,
        customerId: customerProfile2!.id,
        addressId: (await prisma.address.findFirst({ where: { customerId: customerProfile2!.id } }))!.id,
        status: BookingStatus.ASSIGNED,
        workerId: assignedWorkerProfileId,
        totalPaise: 25000n,
        subtotalPaise: 25000n,
        discountPaise: 0n,
        taxPaise: 0n,
        scheduledStartTime: new Date(Date.now() - 15 * 60_000),
        scheduledEndTime: new Date(Date.now() + 3600000),
      },
    });

    await prisma.auditLog.create({
      data: { actorId: assignedWorkerUserId, action: 'WORKER_ARRIVED', entityType: 'Booking', newState: { distanceMeters: 20 }, entityId: concurrentNoShowBooking.id, createdAt: new Date(Date.now() - 15 * 60_000) },
    });
    for (let i = 0; i < 2; i++) {
      await prisma.auditLog.create({
        data: { actorId: assignedWorkerUserId, action: 'NO_SHOW_CONTACT_ATTEMPT', entityType: 'Booking', entityId: concurrentNoShowBooking.id },
      });
    }

    // Fire 5 concurrent resolve requests simultaneously
    const concurrentRequests = Array.from({ length: 5 }, () =>
      app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${concurrentNoShowBooking.id}/no-show-resolve`,
        headers: { authorization: `Bearer ${assignedWorkerToken}` },
      })
    );

    const results = await Promise.all(concurrentRequests);
    const successes = results.filter((r) => r.statusCode === 200);
    const conflicts = results.filter((r) => r.statusCode === 409);

    expect(successes.length).toBe(1);
    expect(conflicts.length).toBe(4);

    // Verify real DB ledger contains EXACTLY ONE compensation record for this booking
    const ledgerEntries = await prisma.financialLedger.findMany({
      where: { bookingId: concurrentNoShowBooking.id, description: { contains: `[noshow:${concurrentNoShowBooking.id}]` } },
    });
    expect(ledgerEntries.length).toBe(1);

    await prisma.booking.deleteMany({ where: { id: concurrentNoShowBooking.id } });
  });
});
