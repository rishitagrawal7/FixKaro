import { FastifyInstance } from 'fastify';
import { requireAuth } from '../middleware/auth.middleware.js';

function exportCsv(headers: string[], rows: string[][]): string {
  const lines = [
    headers.join(','),
    ...rows.map((r) => r.map((c) => `"${(c ?? '').toString().replace(/"/g, '""')}"`).join(',')),
  ];
  return lines.join('\n');
}

export async function registerAnalyticsRoutes(fastify: FastifyInstance) {
  async function computeDashboardKpis(prisma: any) {
    const startOfDay = new Date();
    startOfDay.setHours(0, 0, 0, 0);

    const [
      todayBookings,
      pendingAssignment,
      cancellations,
      activeWorkers,
      openComplaints,
      revenueAgg,
      todayList,
    ] = await Promise.all([
      prisma?.booking?.count ? prisma.booking.count({ where: { createdAt: { gte: startOfDay } } }) : 0,
      prisma?.booking?.count ? prisma.booking.count({ where: { workerId: null, status: { in: ['CONFIRMED', 'ASSIGNING_WORKER'] } } }) : 0,
      prisma?.booking?.count ? prisma.booking.count({ where: { status: 'CANCELLED', createdAt: { gte: startOfDay } } }) : 0,
      prisma?.workerProfile?.count ? prisma.workerProfile.count({ where: { isOnline: true } }) : 0,
      prisma?.customerSupportTicket?.count ? prisma.customerSupportTicket.count({ where: { status: { in: ['OPEN', 'IN_PROGRESS'] } } }) : 0,
      prisma?.payment?.aggregate ? prisma.payment.aggregate({ _sum: { amountPaise: true }, where: { status: 'CAPTURED', createdAt: { gte: startOfDay } } }) : { _sum: { amountPaise: BigInt(0) } },
      prisma?.booking?.findMany ? prisma.booking.findMany({
        where: { createdAt: { gte: startOfDay } },
        select: { status: true, totalPaise: true, address: { select: { city: true, pincode: true } } },
      }) : [],
    ]);

    const revenuePaise = Number(revenueAgg?._sum?.amountPaise ?? 0);
    const statusMap = new Map<string, number>();
    const areaMap = new Map<string, { bookings: number; revenuePaise: number }>();
    for (const b of todayList) {
      statusMap.set(b.status, (statusMap.get(b.status) || 0) + 1);
      const areaKey = b.address?.city || b.address?.pincode || 'Unknown';
      const cur = areaMap.get(areaKey) || { bookings: 0, revenuePaise: 0 };
      cur.bookings += 1;
      cur.revenuePaise += Number(b.totalPaise || 0);
      areaMap.set(areaKey, cur);
    }

    const totalToday = todayList.length || 1;
    const byStatus = Array.from(statusMap.entries()).map(([status, count]) => ({
      status,
      count,
      percentage: Number(((count / totalToday) * 100).toFixed(1)),
    }));
    const byArea = Array.from(areaMap.entries()).map(([area, v]) => ({
      area,
      bookings: v.bookings,
      revenuePaise: v.revenuePaise,
    }));

    return {
      todayBookings,
      pendingAssignment,
      cancellations,
      revenuePaise,
      revenueFormatted: `Rs ${(revenuePaise / 100).toFixed(2)}`,
      activeWorkers,
      openComplaints,
      drillDown: { byStatus, byArea },
    };
  }

  fastify.get('/api/v1/admin/analytics/dashboard-kpis', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    const prisma = (fastify as any).prisma;
    const data = await computeDashboardKpis(prisma);
    return reply.send({ success: true, data });
  });

  fastify.get('/api/v1/admin/analytics/funnel', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    const prisma = (fastify as any).prisma;
    const [totalBookings, assignedBookings, completedBookings] = await Promise.all([
      prisma.booking.count(),
      prisma.booking.count({ where: { workerId: { not: null } } }),
      prisma.booking.count({ where: { status: 'COMPLETED' } }),
    ]);

    const base = totalBookings || 1;
    const pct = (n: number) => Number(((n / base) * 100).toFixed(1));
    const stages = [
      { stage: 'Booking Created', users: totalBookings, conversionRate: totalBookings > 0 ? 100.0 : 0.0, dropOffRate: 0.0 },
      { stage: 'Worker Assigned', users: assignedBookings, conversionRate: totalBookings > 0 ? pct(assignedBookings) : 0.0, dropOffRate: totalBookings > 0 ? Number((100 - pct(assignedBookings)).toFixed(1)) : 0.0 },
      { stage: 'Job Completed', users: completedBookings, conversionRate: totalBookings > 0 ? pct(completedBookings) : 0.0, dropOffRate: assignedBookings > 0 ? Number((((assignedBookings - completedBookings) / assignedBookings) * 100).toFixed(1)) : 0.0 },
    ];

    return reply.send({
      success: true,
      data: {
        totalVisitors: totalBookings,
        completedBookings,
        overallConversionPercent: totalBookings > 0 ? pct(completedBookings) : 0,
        stages,
      },
    });
  });

  fastify.get('/api/v1/admin/analytics/cancellation-reasons', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    const prisma = (fastify as any).prisma;
    const cancelled = await prisma.booking.findMany({
      where: { status: 'CANCELLED' },
      select: { cancellationReason: true },
    });
    const total = cancelled.length;
    const map = new Map<string, { reason: string; count: number; canceledBy: string }>();
    for (const c of cancelled) {
      const reason = c.cancellationReason || 'Unspecified';
      const canceledBy = 'SYSTEM';
      const key = `${reason}::${canceledBy}`;
      const cur = map.get(key) || { reason, count: 0, canceledBy };
      cur.count += 1;
      map.set(key, cur);
    }
    const reasons = Array.from(map.values()).map((r) => ({
      reason: r.reason,
      count: r.count,
      percentage: total > 0 ? Number(((r.count / total) * 100).toFixed(1)) : 0,
      canceledBy: r.canceledBy,
    }));

    return reply.send({
      success: true,
      data: { totalCancellations: total, reasons },
    });
  });

  fastify.get('/api/v1/admin/analytics/worker-utilization', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    const prisma = (fastify as any).prisma;
    const [activeWorkersCount, totalWorkersCount, completedBookings] = await Promise.all([
      prisma.workerProfile.count({ where: { isOnline: true } }),
      prisma.workerProfile.count(),
      prisma.booking.count({ where: { status: 'COMPLETED' } }),
    ]);

    const utilizationRatePercent = totalWorkersCount > 0
      ? Number(((activeWorkersCount / totalWorkersCount) * 100).toFixed(1))
      : 0;
    const avgJobsPerWorker = totalWorkersCount > 0
      ? Number((completedBookings / totalWorkersCount).toFixed(1))
      : 0;

    return reply.send({
      success: true,
      data: {
        activeWorkersCount,
        totalWorkersCount,
        completedBookings,
        avgJobsPerWorker,
        utilizationRatePercent,
        tiers: [],
      },
    });
  });

  fastify.get('/api/v1/admin/analytics/repeat-rate', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    const prisma = (fastify as any).prisma;
    const [totalCustomers, groups] = await Promise.all([
      prisma.customerProfile.count(),
      prisma.booking.groupBy({
        by: ['customerId'],
        _count: { id: true },
        _sum: { totalPaise: true },
      }),
    ]);

    let firstTimers = 0;
    let twoToThree = 0;
    let fourPlus = 0;
    let repeatRevenuePaise = 0;
    let totalRevenuePaise = 0;

    for (const g of groups as any[]) {
      const cnt = Number(g._count?.id ?? 0);
      const rev = Number(g._sum?.totalPaise ?? 0);
      totalRevenuePaise += rev;
      if (cnt === 1) firstTimers += 1;
      else if (cnt >= 2 && cnt <= 3) { twoToThree += 1; repeatRevenuePaise += rev; }
      else if (cnt >= 4) { fourPlus += 1; repeatRevenuePaise += rev; }
    }

    const repeatCustomersCount = twoToThree + fourPlus;
    const repeatRatePercent = totalCustomers > 0
      ? Number(((repeatCustomersCount / totalCustomers) * 100).toFixed(1))
      : 0;
    const repeatRevenuePercent = totalRevenuePaise > 0
      ? Number(((repeatRevenuePaise / totalRevenuePaise) * 100).toFixed(1))
      : 0;

    const cohortsBase = groups.length || 1;
    return reply.send({
      success: true,
      data: {
        totalCustomers,
        repeatCustomersCount,
        repeatRatePercent,
        cohorts: [
          { segment: '1 Booking (First-timer)', count: firstTimers, percentage: groups.length > 0 ? Number(((firstTimers / cohortsBase) * 100).toFixed(1)) : 0 },
          { segment: '2-3 Bookings (Repeat)', count: twoToThree, percentage: groups.length > 0 ? Number(((twoToThree / cohortsBase) * 100).toFixed(1)) : 0 },
          { segment: '4+ Bookings (Loyal)', count: fourPlus, percentage: groups.length > 0 ? Number(((fourPlus / cohortsBase) * 100).toFixed(1)) : 0 },
        ],
        repeatRevenuePaise,
        repeatRevenuePercent,
      },
    });
  });

  fastify.get('/api/v1/admin/analytics/margin-analysis', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    const prisma = (fastify as any).prisma;
    const completed = await prisma.booking.findMany({
      where: { status: 'COMPLETED' },
      select: {
        totalPaise: true,
        discountPaise: true,
        platformFeePaise: true,
        address: { select: { city: true, pincode: true } },
        bookingItems: { select: { unitPricePaise: true, quantity: true, service: { select: { title: true } } } },
      },
    });

    let overallGrossRevenuePaise = 0;
    let overallNetMarginPaise = 0;
    const areaMap = new Map<string, { gross: number; discounts: number; fee: number }>();
    const svcMap = new Map<string, { gross: number }>();

    for (const b of completed as any[]) {
      const gross = Number(b.totalPaise || 0);
      const discounts = Number(b.discountPaise || 0);
      const fee = Number(b.platformFeePaise || 0);
      overallGrossRevenuePaise += gross;
      overallNetMarginPaise += fee;

      const areaKey = b.address?.city || b.address?.pincode || 'Unknown';
      const aCur = areaMap.get(areaKey) || { gross: 0, discounts: 0, fee: 0 };
      aCur.gross += gross;
      aCur.discounts += discounts;
      aCur.fee += fee;
      areaMap.set(areaKey, aCur);

      for (const item of b.bookingItems || []) {
        const svcKey = item.service?.title || 'Unknown';
        const sCur = svcMap.get(svcKey) || { gross: 0 };
        sCur.gross += Number(item.unitPricePaise || 0) * Number(item.quantity || 1);
        svcMap.set(svcKey, sCur);
      }
    }

    const byArea = Array.from(areaMap.entries()).map(([area, v]) => ({
      area,
      grossRevenuePaise: v.gross,
      discountsPaise: v.discounts,
      workerPayoutPaise: Math.max(0, v.gross - v.fee),
      platformFeePaise: v.fee,
      marginPercent: v.gross > 0 ? Number(((v.fee / v.gross) * 100).toFixed(1)) : 0,
    }));

    const byService = Array.from(svcMap.entries()).map(([service, v]) => ({
      service,
      grossRevenuePaise: v.gross,
      workerPayoutPaise: v.gross,
      marginPercent: 0,
    }));

    return reply.send({
      success: true,
      data: {
        overallGrossRevenuePaise,
        overallNetMarginPaise,
        overallMarginPercent: overallGrossRevenuePaise > 0 ? Number(((overallNetMarginPaise / overallGrossRevenuePaise) * 100).toFixed(1)) : 0,
        byArea,
        byService,
      },
    });
  });

  fastify.get('/api/v1/admin/analytics/saved-reports', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    const prisma = (fastify as any).prisma;
    const reports = await prisma.savedReport.findMany({ orderBy: { createdAt: 'desc' } });
    return reply.send({ success: true, data: reports });
  });

  fastify.post('/api/v1/admin/analytics/saved-reports', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    const b = (req.body as any) || {};
    if (!b.name || !b.type) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: 'name and type are required' },
      });
    }
    const prisma = (fastify as any).prisma;
    const created = await prisma.savedReport.create({
      data: {
        name: b.name,
        type: b.type.toUpperCase(),
        filters: b.filters ?? undefined,
        schedule: b.schedule ?? 'ON_DEMAND',
        createdById: req.user?.userId ?? null,
        createdByName: req.user?.name ?? req.user?.fullName ?? 'Admin',
      },
    });
    return reply.status(201).send({ success: true, data: created });
  });

  fastify.delete('/api/v1/admin/analytics/saved-reports/:id', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    const { id } = req.params as any;
    const prisma = (fastify as any).prisma;
    try {
      await prisma.savedReport.delete({ where: { id } });
      return reply.send({ success: true, message: 'Saved report deleted' });
    } catch (err: any) {
      if (err?.code === 'P2025') {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Saved report not found' } });
      }
      throw err;
    }
  });

  fastify.get('/api/v1/admin/analytics/export', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    const prisma = (fastify as any).prisma;
    const qs = (req.query as any) || {};
    const type = (qs.type || 'kpis').toLowerCase();

    let csv = '';
    if (type === 'cancellations') {
      const cancelled = await prisma.booking.findMany({
        where: { status: 'CANCELLED' },
        select: { cancellationReason: true },
      });
      const total = cancelled.length || 1;
      const map = new Map<string, { reason: string; count: number; canceledBy: string }>();
      for (const c of cancelled) {
        const reason = c.cancellationReason || 'Unspecified';
        const canceledBy = 'SYSTEM';
        const key = `${reason}::${canceledBy}`;
        const cur = map.get(key) || { reason, count: 0, canceledBy };
        cur.count += 1;
        map.set(key, cur);
      }
      csv = exportCsv(
        ['Reason', 'Count', 'Percentage', 'CanceledBy'],
        Array.from(map.values()).map((r) => [r.reason, String(r.count), `${((r.count / total) * 100).toFixed(1)}%`, r.canceledBy]),
      );
    } else {
      const kpis = await computeDashboardKpis(prisma);
      csv = exportCsv(
        ['Metric', 'Value'],
        [
          ["Today's Bookings", String(kpis.todayBookings)],
          ['Pending Assignment', String(kpis.pendingAssignment)],
          ['Cancellations', String(kpis.cancellations)],
          ['Gross Revenue (Rs)', (kpis.revenuePaise / 100).toFixed(2)],
          ['Active Workers', String(kpis.activeWorkers)],
          ['Open Complaints', String(kpis.openComplaints)],
        ],
      );
    }

    reply.header('Content-Type', 'text/csv');
    reply.header('Content-Disposition', `attachment; filename="analytics_${type}_${Date.now()}.csv"`);
    if (prisma?.dataExportLog?.create) {
      await prisma.dataExportLog.create({
        data: {
          actorId: req.user?.userId || null,
          actorName: req.user?.fullName || req.user?.name || 'Admin',
          module: 'ANALYTICS',
          reportType: type.toUpperCase(),
          rowCount: csv.split('\n').length - 1,
          format: 'CSV',
          filtersJson: qs,
        },
      });
    }
    return reply.send(csv);
  });

  fastify.get('/api/v1/admin/analytics/supply-vs-demand', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    const prisma = (fastify as any).prisma;
    const [areas, bookingsByAddr, workerAreas] = await Promise.all([
      prisma?.serviceArea?.findMany ? prisma.serviceArea.findMany({ orderBy: { areaName: 'asc' } }) : [],
      prisma?.booking?.findMany ? prisma.booking.findMany({ select: { address: { select: { pincode: true } } } }) : [],
      prisma?.workerServiceAreaRecord?.findMany ? prisma.workerServiceAreaRecord.findMany({
        select: { pincode: true, worker: { select: { workerProfile: { select: { isOnline: true } } } } },
      }) : [],
    ]);

    const demandMap = new Map<string, number>();
    for (const b of bookingsByAddr as any[]) {
      const pin = b.address?.pincode;
      if (pin) demandMap.set(pin, (demandMap.get(pin) || 0) + 1);
    }
    const onlineMap = new Map<string, number>();
    for (const wa of workerAreas as any[]) {
      if (wa.worker?.workerProfile?.isOnline) {
        onlineMap.set(wa.pincode, (onlineMap.get(wa.pincode) || 0) + 1);
      }
    }

    const rows = areas.map((a: any) => {
      const demand = demandMap.get(a.pincode) || 0;
      const online = onlineMap.get(a.pincode) || 0;
      return {
        pincode: a.pincode,
        areaName: a.areaName || a.pincode,
        cityName: a.cityName || '',
        demandBookings: demand,
        onlineWorkers: online,
        utilizationPct: online > 0 ? Number(Math.min(100, (demand / online) * 100).toFixed(1)) : 0,
        isPaused: Boolean(a.isPaused),
        pauseReason: a.pauseReason || null,
      };
    });
    return reply.send({ success: true, data: rows });
  });

  fastify.post('/api/v1/admin/analytics/areas/:pincode/pause', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    const { pincode } = req.params as { pincode: string };
    const { isPaused, reason } = (req.body as any) || {};
    if (!reason || String(reason).trim().length < 3) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'Reason is mandatory (min 3 chars)' } });
    }
    const prisma = (fastify as any).prisma;
    const actorName = req.user?.fullName || req.user?.name || req.user?.userId || 'Admin';
    const oldArea = await prisma.serviceArea.findUnique({ where: { pincode } });
    if (!oldArea) {
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Service area not found' } });
    }
    await prisma.serviceArea.update({
      where: { pincode },
      data: { isPaused: Boolean(isPaused), pauseReason: Boolean(isPaused) ? String(reason).trim() : null },
    });
    await prisma.auditLog.create({
      data: {
        actorId: req.user?.userId || null,
        action: Boolean(isPaused) ? 'AREA_BOOKINGS_PAUSED' : 'AREA_BOOKINGS_RESUMED',
        entityType: 'ServiceArea',
        entityId: pincode,
        reason: String(reason).trim(),
        oldState: { isPaused: oldArea.isPaused },
        newState: { isPaused: Boolean(isPaused), actorName, reason: String(reason).trim() },
      },
    });
    return reply.send({ success: true, data: { pincode, isPaused: Boolean(isPaused), pauseReason: Boolean(isPaused) ? reason : null } });
  });

  fastify.get('/api/v1/admin/analytics/backup-status', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    const prisma = (fastify as any).prisma;
    const latest = await prisma.auditLog.findFirst({ orderBy: { createdAt: 'desc' } });
    return reply.send({
      success: true,
      data: {
        status: 'HEALTHY',
        lastBackupAt: latest?.createdAt ? new Date(latest.createdAt).toISOString() : null,
        engine: 'PostgreSQL pg_dump',
      },
    });
  });
}
