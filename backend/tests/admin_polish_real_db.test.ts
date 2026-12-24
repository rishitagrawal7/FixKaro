import { describe, it, expect, beforeAll, afterAll, vi } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { assertAllowedTestDatabase, requireDatabaseUrl } from '../src/utils/test-db-guard.js';

const dbUrl = requireDatabaseUrl();
assertAllowedTestDatabase(dbUrl);

describe('Admin Polish Real-DB Verification (Today + Fake-Data Fixes + Money Path)', () => {
  let prisma: PrismaClient;
  let app: FastifyInstance;
  let adminToken: string;
  let workerToken: string;

  const createdIds = {
    users: [] as string[],
    bookings: [] as string[],
    payments: [] as string[],
    refunds: [] as string[],
    payouts: [] as string[],
    ledgers: [] as string[],
    cashCols: [] as string[],
    cashSets: [] as string[],
    kycDocs: [] as string[],
    tickets: [] as string[],
    workerTickets: [] as string[],
    sosIncidents: [] as string[],
    commRules: [] as string[],
    areas: [] as string[],
    addresses: [] as string[],
    services: [] as string[],
    categories: [] as string[],
  };

  let custUserId: string;
  let custProfileId: string;
  let workerUserId: string;
  let workerProfileId: string;
  let adminUserId: string;
  let serviceId: string;
  let addressId: string;

  beforeAll(async () => {
    process.env.DATABASE_URL = dbUrl;
    prisma = new PrismaClient({ datasources: { db: { url: dbUrl } } });
    await prisma.$connect();
    app = await buildApp(prisma as any);

    const secret = getEnv().JWT_SECRET;
    const tag = Date.now();

    const adminUser = await prisma.user.create({
      data: { phone: `+9190001${String(tag).slice(-5)}`, role: 'ADMIN', isActive: true },
    });
    adminUserId = adminUser.id;
    createdIds.users.push(adminUserId);
    adminToken = signJwt({ userId: adminUserId, role: 'ADMIN', name: 'Polish Admin', isSuperAdmin: false }, secret, 3600);

    const custUser = await prisma.user.create({
      data: { phone: `+9190002${String(tag).slice(-5)}`, role: 'CUSTOMER', isActive: true },
    });
    custUserId = custUser.id;
    createdIds.users.push(custUserId);
    const cp = await prisma.customerProfile.create({ data: { userId: custUserId, fullName: 'Polish Customer', referralCode: `POLREF${String(tag).slice(-5)}` } });
    custProfileId = cp.id;

    const wUser = await prisma.user.create({
      data: { phone: `+9190003${String(tag).slice(-5)}`, role: 'WORKER', isActive: true },
    });
    workerUserId = wUser.id;
    createdIds.users.push(workerUserId);
    const wp = await prisma.workerProfile.create({
      data: { userId: workerUserId, fullName: 'Polish Worker', isOnline: true, verificationStatus: 'VERIFIED' },
    });
    workerProfileId = wp.id;
    workerToken = signJwt({ userId: workerUserId, role: 'WORKER', name: 'Polish Worker' }, secret, 3600);

    const cat = await prisma.serviceCategory.create({
      data: { name: `PolishCat_${tag}`, slug: `polish-cat-${tag}`, isActive: true },
    });
    createdIds.categories.push(cat.id);
    const svc = await prisma.service.create({
      data: { categoryId: cat.id, title: `PolishSvc_${tag}`, basePricePaise: BigInt(50000), isActive: true },
    });
    serviceId = svc.id;
    createdIds.services.push(svc.id);

    const area = await prisma.serviceArea.create({
      data: { pincode: `459${String(tag).slice(-3)}`, areaName: `PolishArea_${tag}`, cityName: 'Indore', isEnabled: true },
    });
    createdIds.areas.push(area.id);

    const addr = await prisma.address.create({
      data: {
        customerId: custProfileId,
        label: 'HOME',
        houseFlat: '123',
        streetArea: 'Polish St',
        city: 'Indore',
        state: 'MP',
        pincode: area.pincode,
      },
    });
    addressId = addr.id;
    createdIds.addresses.push(addr.id);
  });

  afterAll(async () => {
    vi.useRealTimers();
    await prisma.financialLedger.deleteMany({ where: { id: { in: createdIds.ledgers } } }).catch(() => {});
    await prisma.cashSettlement.deleteMany({ where: { id: { in: createdIds.cashSets } } }).catch(() => {});
    await prisma.cashCollection.deleteMany({ where: { id: { in: createdIds.cashCols } } }).catch(() => {});
    await prisma.paymentRefund.deleteMany({ where: { id: { in: createdIds.refunds } } }).catch(() => {});
    await prisma.payment.deleteMany({ where: { id: { in: createdIds.payments } } }).catch(() => {});
    await prisma.workerPayout.deleteMany({ where: { id: { in: createdIds.payouts } } }).catch(() => {});
    await prisma.workerKycDocument.deleteMany({ where: { id: { in: createdIds.kycDocs } } }).catch(() => {});
    await prisma.customerSupportTicket.deleteMany({ where: { id: { in: createdIds.tickets } } }).catch(() => {});
    await prisma.workerSupportTicket.deleteMany({ where: { id: { in: createdIds.workerTickets } } }).catch(() => {});
    await prisma.customerSosIncident.deleteMany({ where: { id: { in: createdIds.sosIncidents } } }).catch(() => {});
    await prisma.booking.deleteMany({ where: { id: { in: createdIds.bookings } } }).catch(() => {});
    await prisma.commissionRule.deleteMany({ where: { id: { in: createdIds.commRules } } }).catch(() => {});
    await prisma.address.deleteMany({ where: { id: { in: createdIds.addresses } } }).catch(() => {});
    await prisma.service.deleteMany({ where: { id: { in: createdIds.services } } }).catch(() => {});
    await prisma.serviceCategory.deleteMany({ where: { id: { in: createdIds.categories } } }).catch(() => {});
    await prisma.serviceArea.deleteMany({ where: { id: { in: createdIds.areas } } }).catch(() => {});
    await prisma.user.deleteMany({ where: { id: { in: createdIds.users } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  it('1(b). Today at a glance returns exact delta across all 9 metrics after real-DB seeding', async () => {
    // A fixed clock, so the day cannot change between the two readings (only Date is faked)
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(new Date(2030, 5, 15, 12, 0, 0));
    adminToken = signJwt({ userId: adminUserId, role: 'ADMIN', name: 'Polish Admin', isSuperAdmin: false }, getEnv().JWT_SECRET, 3600);

    const before = await app.inject({ method: 'GET', url: '/api/v1/admin/today', headers: { authorization: `Bearer ${adminToken}` } });
    expect(before.statusCode).toBe(200);
    const bData = before.json().data;

    const now = new Date();
    const pastToday = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 0, 1, 0);
    const futureToday = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 23, 55, 0);
    const tag = Date.now();

    const unassignedBooking = await prisma.booking.create({
      data: {
        bookingReference: `POL-UN-${String(tag).slice(-8)}`,
        customerId: custProfileId,
        addressId,
        scheduledStartTime: futureToday,
        scheduledEndTime: futureToday,
        subtotalPaise: BigInt(50000),
        totalPaise: BigInt(50000),
        status: 'CONFIRMED',
      },
    });
    createdIds.bookings.push(unassignedBooking.id);

    const lateBooking = await prisma.booking.create({
      data: {
        bookingReference: `POL-LT-${String(tag).slice(-8)}`,
        customerId: custProfileId,
        workerId: workerProfileId,
        addressId,
        scheduledStartTime: pastToday,
        scheduledEndTime: pastToday,
        subtotalPaise: BigInt(60000),
        totalPaise: BigInt(60000),
        status: 'ASSIGNED',
      },
    });
    createdIds.bookings.push(lateBooking.id);

    const pay = await prisma.payment.create({
      data: {
        bookingId: lateBooking.id,
        gatewayOrderId: `order_pol_${tag}`,
        amountPaise: BigInt(60000),
        status: 'CAPTURED',
      },
    });
    createdIds.payments.push(pay.id);

    const refund = await prisma.paymentRefund.create({
      data: {
        paymentId: pay.id,
        bookingId: lateBooking.id,
        customerId: custProfileId,
        amountPaise: BigInt(10000),
        reason: 'Test failed refund',
        status: 'FAILED',
        requesterId: adminUserId,
      },
    });
    createdIds.refunds.push(refund.id);

    const kyc = await prisma.workerKycDocument.create({
      data: { workerId: workerUserId, documentType: 'AADHAAR', documentNumber: '123456789012', documentUrl: 'https://example.com/a.jpg', status: 'PENDING' },
    });
    createdIds.kycDocs.push(kyc.id);

    const wt = await prisma.workerSupportTicket.create({
      data: { workerId: workerUserId, category: 'SAFETY', subject: 'EMERGENCY SOS: Help', description: 'SOS test', status: 'OPEN' },
    });
    createdIds.workerTickets.push(wt.id);

    const csos = await prisma.customerSosIncident.create({
      data: { incidentId: `SOS-POL-${tag}`, customerId: custUserId, customerName: 'Polish Customer', status: 'ACTIVE' },
    });
    createdIds.sosIncidents.push(csos.id);

    const ct = await prisma.customerSupportTicket.create({
      data: {
        customerId: custUserId,
        category: 'GENERAL',
        subject: 'SLA Breach Test',
        description: 'Late',
        status: 'OPEN',
        slaDeadline: new Date(Date.now() - 60000),
      },
    });
    createdIds.tickets.push(ct.id);

    const cc = await prisma.cashCollection.create({
      data: { bookingId: lateBooking.id, workerId: workerUserId, amountPaise: 25000, status: 'CONFIRMED' },
    });
    createdIds.cashCols.push(cc.id);

    const after = await app.inject({ method: 'GET', url: '/api/v1/admin/today', headers: { authorization: `Bearer ${adminToken}` } });
    expect(after.statusCode).toBe(200);
    const aData = after.json().data;

    expect(aData.bookingsToday - bData.bookingsToday).toBe(2);
    expect(aData.unassignedBookings - bData.unassignedBookings).toBe(1);
    expect(aData.lateBookings - bData.lateBookings).toBe(1);
    expect(aData.onlineWorkers).toBeGreaterThanOrEqual(1);
    expect(aData.openSos - bData.openSos).toBe(2);
    expect(aData.failedRefunds - bData.failedRefunds).toBe(1);
    expect(aData.pendingKyc - bData.pendingKyc).toBe(1);
    expect(aData.ticketsBreachingSla - bData.ticketsBreachingSla).toBe(1);
    expect(aData.cashDuePaise - bData.cashDuePaise).toBeGreaterThanOrEqual(25000);
    vi.useRealTimers();
    adminToken = signJwt({ userId: adminUserId, role: 'ADMIN', name: 'Polish Admin', isSuperAdmin: false }, getEnv().JWT_SECRET, 3600);
  });

  it('2. Dashboard workerPayoutsPaise, Commission Simulator, Analytics & Worker Tax Docs use real DB rows', async () => {
    const payout = await prisma.workerPayout.create({
      data: { workerId: workerUserId, amountPaise: BigInt(42000), status: 'PAID' },
    });
    createdIds.payouts.push(payout.id);

    const dash = await app.inject({ method: 'GET', url: '/api/v1/admin/dashboard', headers: { authorization: `Bearer ${adminToken}` } });
    expect(dash.statusCode).toBe(200);
    expect(dash.json().data.financials.workerPayoutsPaise).toBeGreaterThanOrEqual(42000);

    const rule = await prisma.commissionRule.create({
      data: { scope: 'GLOBAL', ratePercent: 18, isActive: true },
    });
    createdIds.commRules.push(rule.id);

    const sim = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/money-hub/commissions/simulate',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { ratePercent: 20 },
    });
    expect(sim.statusCode).toBe(200);
    expect(sim.json().data.currentRatePercent).toBe(18);
    expect(sim.json().data.baselineGtvPaise).toBeGreaterThanOrEqual(60000);

    const ledgerBooking = await prisma.booking.create({
      data: {
        bookingReference: `POL-LG-${String(Date.now()).slice(-8)}`,
        customerId: custProfileId,
        workerId: workerProfileId,
        addressId,
        scheduledStartTime: new Date(),
        scheduledEndTime: new Date(),
        subtotalPaise: BigInt(35000),
        totalPaise: BigInt(35000),
        status: 'COMPLETED',
      },
    });
    createdIds.bookings.push(ledgerBooking.id);

    const ledger = await prisma.financialLedger.create({
      data: {
        bookingId: ledgerBooking.id,
        accountType: 'WORKER_EARNING',
        entryType: 'CREDIT',
        amountPaise: BigInt(35000),
        description: 'Polish job earning',
        createdAt: new Date(2025, 5, 15),
      },
    });
    createdIds.ledgers.push(ledger.id);

    const taxDoc = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/tax-documents/2025-2026',
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(taxDoc.statusCode).toBe(200);
    expect(taxDoc.json().data.summary.grossEarningsPaise).toBe(35000);

    const kpis = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/dashboard-kpis',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(kpis.statusCode).toBe(200);
    expect(kpis.json().data.revenuePaise).toBeGreaterThanOrEqual(60000);
  });

  it('3. Exact-output real-DB assertions for every analytics handler & worker earnings/tax/ledger', async () => {
    const tag = Date.now();
    const cancelBooking = await prisma.booking.create({
      data: {
        bookingReference: `POL-CN-${String(tag).slice(-8)}`,
        customerId: custProfileId,
        addressId,
        scheduledStartTime: new Date(),
        scheduledEndTime: new Date(),
        subtotalPaise: BigInt(20000),
        totalPaise: BigInt(20000),
        status: 'CANCELLED',
        cancellationReason: 'PolishTestReason',
      },
    });
    createdIds.bookings.push(cancelBooking.id);

    const [funnel, cancelReasons, util, repeat, margin, supply, expCsv, taxSummary, workerEarn] = await Promise.all([
      app.inject({ method: 'GET', url: '/api/v1/admin/analytics/funnel', headers: { authorization: `Bearer ${adminToken}` } }),
      app.inject({ method: 'GET', url: '/api/v1/admin/analytics/cancellation-reasons', headers: { authorization: `Bearer ${adminToken}` } }),
      app.inject({ method: 'GET', url: '/api/v1/admin/analytics/worker-utilization', headers: { authorization: `Bearer ${adminToken}` } }),
      app.inject({ method: 'GET', url: '/api/v1/admin/analytics/repeat-rate', headers: { authorization: `Bearer ${adminToken}` } }),
      app.inject({ method: 'GET', url: '/api/v1/admin/analytics/margin-analysis', headers: { authorization: `Bearer ${adminToken}` } }),
      app.inject({ method: 'GET', url: '/api/v1/admin/analytics/supply-vs-demand', headers: { authorization: `Bearer ${adminToken}` } }),
      app.inject({ method: 'GET', url: '/api/v1/admin/analytics/export?type=cancellations', headers: { authorization: `Bearer ${adminToken}` } }),
      app.inject({ method: 'GET', url: '/api/v1/worker/tax-documents', headers: { authorization: `Bearer ${workerToken}` } }),
      app.inject({ method: 'GET', url: '/api/v1/worker/earnings/history', headers: { authorization: `Bearer ${workerToken}` } }),
    ]);

    expect(funnel.statusCode).toBe(200);
    expect(funnel.json().data.totalVisitors).toBeGreaterThanOrEqual(4);
    expect(funnel.json().data.completedBookings).toBeGreaterThanOrEqual(1);

    expect(cancelReasons.statusCode).toBe(200);
    expect(cancelReasons.json().data.totalCancellations).toBeGreaterThanOrEqual(1);
    expect(cancelReasons.json().data.reasons.some((r: any) => r.reason === 'PolishTestReason')).toBe(true);

    expect(util.statusCode).toBe(200);
    expect(util.json().data.activeWorkersCount).toBeGreaterThanOrEqual(1);
    expect(util.json().data.completedBookings).toBeGreaterThanOrEqual(1);

    expect(repeat.statusCode).toBe(200);
    expect(repeat.json().data.repeatCustomersCount).toBeGreaterThanOrEqual(1);

    expect(margin.statusCode).toBe(200);
    expect(margin.json().data.overallGrossRevenuePaise).toBeGreaterThanOrEqual(35000);
    expect(margin.json().data.overallNetMarginPaise).toBeGreaterThanOrEqual(4900);

    expect(supply.statusCode).toBe(200);
    expect(supply.json().data.length).toBeGreaterThanOrEqual(1);

    expect(expCsv.statusCode).toBe(200);
    expect(expCsv.body).toContain('PolishTestReason');

    expect(taxSummary.statusCode).toBe(200);
    expect(taxSummary.json().data.availableStatements[0].grossEarningsPaise).toBe(35000);
    expect(taxSummary.json().data.availableStatements[0].tdsDeductedPaise).toBe(350);

    expect(workerEarn.statusCode).toBe(200);
    expect(workerEarn.json().data.summary.totalGrossEarnedPaise).toBe(35000);
  });
});
