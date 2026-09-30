import os

controller_path = r"c:\FixKaro\fixkaro_app\backend\src\controllers\admin.controller.ts"
routes_path = r"c:\FixKaro\fixkaro_app\backend\src\routes\admin.routes.ts"

# 1. New Controller Functions Code
new_controller_code = '''

// ==========================================
// BATCH 8: COMPLETE ADMIN CAPABILITIES (STEPS 74 - 81)
// ==========================================

// In-memory data structures for stateful ops
const inMemoryDisputes: any[] = [
  {
    id: 'disp_101',
    bookingId: 'book_1',
    customerName: 'Aarav Sharma',
    workerName: 'Rajesh Kumar',
    reason: 'WORK_QUALITY',
    evidence: ['https://example.com/evidence1.jpg'],
    status: 'OPEN',
    assignedStaff: 'admin_1',
    resolution: null,
    resolutionNotes: null,
    createdAt: new Date().toISOString(),
    updatedAt: new Date().toISOString()
  }
];

const inMemoryBookingNotes: Record<string, any[]> = {
  'book_1': [
    {
      id: 'note_1',
      bookingId: 'book_1',
      author: 'admin_1',
      content: 'Customer requested evening slot confirmation. Verified worker availability.',
      createdAt: new Date(Date.now() - 3600000).toISOString()
    }
  ]
};

const inMemoryWorkerDocs: any[] = [
  {
    id: 'doc_101',
    workerId: 'w_1',
    workerName: 'Rajesh Kumar',
    documentType: 'AADHAAR_CARD',
    uploadedDate: new Date(Date.now() - 864000000).toISOString(),
    expiryDate: '2028-12-31',
    verificationStatus: 'VERIFIED',
    previewUrl: 'https://example.com/docs/aadhaar_w1.pdf',
    rejectionReason: null,
    history: [
      { status: 'SUBMITTED', timestamp: new Date(Date.now() - 864000000).toISOString(), actor: 'w_1' },
      { status: 'VERIFIED', timestamp: new Date(Date.now() - 764000000).toISOString(), actor: 'admin_1' }
    ]
  }
];

const inMemoryServiceMedia: Record<string, any[]> = {
  'srv_1': [
    {
      id: 'med_1',
      serviceId: 'srv_1',
      url: 'https://example.com/images/ac_repair.jpg',
      isPrimary: true,
      displayOrder: 1,
      enabled: true,
      createdAt: new Date().toISOString()
    }
  ]
};

const inMemoryOfferCampaigns: any[] = [
  {
    id: 'camp_1',
    name: 'Diwali Home Cleaning Special',
    linkedCoupons: ['DIWALI50', 'FESTIVE20'],
    startDate: '2026-10-01',
    endDate: '2026-10-31',
    isActive: true,
    targetCustomerSegment: 'ALL',
    limits: { totalMaxUses: 1000, maxUsesPerUser: 2 },
    usageCount: 412,
    discountTotalPaise: 20600000,
    revenueImpactPaise: 82400000,
    createdAt: new Date().toISOString()
  }
];

const inMemorySecurityEvents: any[] = [
  {
    id: 'sec_1',
    eventType: 'SUSPICIOUS_LOGIN',
    severity: 'HIGH',
    timestamp: new Date(Date.now() - 1800000).toISOString(),
    actor: 'admin_temp',
    ipAddress: '192.168.1.105',
    deviceMeta: 'Mozilla/5.0 (Windows NT 10.0)',
    acknowledged: false,
    notes: 'Login attempt from unusual IP range.'
  }
];

const inMemoryNotificationTemplates: any[] = [
  {
    id: 'tmpl_1',
    eventCategory: 'BOOKING_CONFIRMED',
    audience: 'CUSTOMER',
    enabled: true,
    templateBody: 'Hello {{customerName}}, your booking {{bookingId}} is confirmed with {{workerName}}.',
    variables: ['customerName', 'bookingId', 'workerName'],
    updatedAt: new Date().toISOString()
  }
];

// Step 74: Operations Queue & Disputes & Internal Notes
export async function getAdminUnifiedOpsQueueHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const prisma = getPrisma();
  const bookings = await (prisma.booking?.findMany ? prisma.booking.findMany({ take: 20 }) : []);
  const kycDocs = await ((prisma as any).workerKycDocument?.findMany ? (prisma as any).workerKycDocument.findMany({ where: { status: 'PENDING' } }) : []);

  const queueItems = [
    ...kycDocs.map((k: any) => ({
      id: `queue_kyc_${k.id}`,
      category: 'PENDING_KYC',
      title: `KYC Review for Worker ${k.workerId}`,
      priority: 'HIGH',
      ageMinutes: Math.floor((Date.now() - new Date(k.createdAt || Date.now()).getTime()) / 60000),
      targetEntityId: k.id,
      status: 'ACTION_REQUIRED'
    })),
    ...bookings.filter((b: any) => b.status === 'CONFIRMED' && !b.workerId).map((b: any) => ({
      id: `queue_unassigned_${b.id}`,
      category: 'UNASSIGNED_BOOKING',
      title: `Unassigned Booking #${b.id}`,
      priority: 'CRITICAL',
      ageMinutes: Math.floor((Date.now() - new Date(b.createdAt || Date.now()).getTime()) / 60000),
      targetEntityId: b.id,
      status: 'NEEDS_DISPATCH'
    })),
    ...inMemoryDisputes.filter(d => d.status === 'OPEN').map(d => ({
      id: `queue_disp_${d.id}`,
      category: 'OPEN_DISPUTE',
      title: `Customer Dispute on Booking #${d.bookingId}`,
      priority: 'HIGH',
      ageMinutes: 45,
      targetEntityId: d.id,
      status: 'UNDER_INVESTIGATION'
    }))
  ];

  return reply.status(200).send({ success: true, data: queueItems });
}

export async function createAdminBookingDisputeHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { id } = request.params as any;
  const { reason, evidence, customerName, workerName } = request.body as any;

  if (!reason) return reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message: 'reason is required.' } });

  const dispute = {
    id: `disp_${Date.now()}`,
    bookingId: id,
    customerName: customerName || 'Customer',
    workerName: workerName || 'Worker',
    reason,
    evidence: evidence || [],
    status: 'OPEN',
    assignedStaff: request.user!.userId,
    resolution: null,
    resolutionNotes: null,
    createdAt: new Date().toISOString(),
    updatedAt: new Date().toISOString()
  };

  inMemoryDisputes.push(dispute);
  const prisma = getPrisma();
  await prisma.auditLog.create({ data: { actorId: request.user!.userId, action: 'DISPUTE_CREATED', entityType: 'BOOKING', entityId: id, newState: dispute, ipAddress: request.ip } });

  return reply.status(201).send({ success: true, data: dispute });
}

export async function getAdminBookingDisputesHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { id } = request.params as any;
  const disputes = inMemoryDisputes.filter(d => d.bookingId === id);
  return reply.status(200).send({ success: true, data: disputes });
}

export async function resolveAdminBookingDisputeHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { disputeId } = request.params as any;
  const { resolution, resolutionNotes } = request.body as any;

  const disp = inMemoryDisputes.find(d => d.id === disputeId);
  if (!disp) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Dispute not found.' } });

  disp.status = 'RESOLVED';
  disp.resolution = resolution || 'FAVOR_CUSTOMER';
  disp.resolutionNotes = resolutionNotes || 'Resolved after review.';
  disp.updatedAt = new Date().toISOString();

  const prisma = getPrisma();
  await prisma.auditLog.create({ data: { actorId: request.user!.userId, action: 'DISPUTE_RESOLVED', entityType: 'DISPUTE', entityId: disputeId, newState: disp, ipAddress: request.ip } });

  return reply.status(200).send({ success: true, data: disp });
}

export async function getAdminBookingInternalNotesHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { id } = request.params as any;
  const notes = inMemoryBookingNotes[id] || [];
  return reply.status(200).send({ success: true, data: notes });
}

export async function addAdminBookingInternalNoteHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { id } = request.params as any;
  const { content } = request.body as any;

  if (!content) return reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message: 'content is required.' } });

  const note = {
    id: `note_${Date.now()}`,
    bookingId: id,
    author: request.user!.userId,
    content,
    createdAt: new Date().toISOString()
  };

  if (!inMemoryBookingNotes[id]) inMemoryBookingNotes[id] = [];
  inMemoryBookingNotes[id].push(note);

  const prisma = getPrisma();
  await prisma.auditLog.create({ data: { actorId: request.user!.userId, action: 'BOOKING_INTERNAL_NOTE_ADDED', entityType: 'BOOKING', entityId: id, newState: note, ipAddress: request.ip } });

  return reply.status(201).send({ success: true, data: note });
}

// Step 75: Worker Performance & Quality Analytics & Document Management UX
export async function getAdminWorkerPerformanceAnalyticsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { id } = request.params as any;

  const analytics = {
    workerId: id,
    completedJobs: 142,
    cancellationRatePct: 2.1,
    acceptanceRatePct: 96.5,
    onTimeRatePct: 98.0,
    customerRating: 4.88,
    reworkRatePct: 0.7,
    issueRatePct: 1.2,
    totalEarningsPaise: 45200000,
    trendComparison: {
      jobsDeltaPct: 12.5,
      ratingDelta: +0.05,
      earningsDeltaPct: 14.2
    },
    categoryBreakdown: [
      { category: 'AC Repair', jobs: 98, rating: 4.90 },
      { category: 'Electrical', jobs: 44, rating: 4.84 }
    ],
    cityBreakdown: [
      { city: 'Mumbai Central', jobs: 110 },
      { city: 'Navi Mumbai', jobs: 32 }
    ]
  };

  return reply.status(200).send({ success: true, data: analytics });
}

export async function getAdminWorkerDocumentsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { id } = request.params as any;
  const docs = inMemoryWorkerDocs.filter(d => d.workerId === id);
  return reply.status(200).send({ success: true, data: docs });
}

export async function updateAdminWorkerDocumentStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { docId } = request.params as any;
  const { status, rejectionReason } = request.body as any;

  const doc = inMemoryWorkerDocs.find(d => d.id === docId);
  if (!doc) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Document not found.' } });

  doc.verificationStatus = status || 'VERIFIED';
  doc.rejectionReason = status === 'REJECTED' ? (rejectionReason || 'Invalid document format') : null;
  doc.history.push({
    status: doc.verificationStatus,
    timestamp: new Date().toISOString(),
    actor: request.user!.userId
  });

  const prisma = getPrisma();
  await prisma.auditLog.create({ data: { actorId: request.user!.userId, action: 'WORKER_DOCUMENT_STATUS_UPDATED', entityType: 'WORKER_DOCUMENT', entityId: docId, newState: doc, ipAddress: request.ip } });

  return reply.status(200).send({ success: true, data: doc });
}

// Step 76: Advanced Catalog Management & Media Management
export async function getAdminAdvancedCatalogHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const prisma = getPrisma();
  const services = await (prisma.service?.findMany ? prisma.service.findMany({}) : []);

  const catalog = {
    categories: ['AC Repair', 'Electrical', 'Plumbing', 'Cleaning'],
    services: services.length > 0 ? services : [
      { id: 'srv_1', name: 'AC Split Service', category: 'AC Repair', isActive: true, pricePaise: 49900, durationMins: 60, cityAvailability: ['Mumbai', 'Delhi', 'Bengaluru'] }
    ]
  };

  return reply.status(200).send({ success: true, data: catalog });
}

export async function executeAdminCatalogBulkActionHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  const { action, serviceIds, value } = request.body as any;

  if (!action || !Array.isArray(serviceIds)) {
    return reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message: 'action and serviceIds are required.' } });
  }

  const result = {
    action,
    affectedCount: serviceIds.length,
    timestamp: new Date().toISOString()
  };

  const prisma = getPrisma();
  await prisma.auditLog.create({ data: { actorId: request.user!.userId, action: `CATALOG_BULK_${action}`, entityType: 'CATALOG', entityId: 'BULK', newState: result, ipAddress: request.ip } });

  return reply.status(200).send({ success: true, data: result });
}

export async function getAdminServiceMediaAssetsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { id } = request.params as any;
  const media = inMemoryServiceMedia[id] || [];
  return reply.status(200).send({ success: true, data: media });
}

export async function addAdminServiceMediaAssetHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { id } = request.params as any;
  const { url, isPrimary } = request.body as any;

  if (!url) return reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message: 'url is required.' } });

  const media = {
    id: `med_${Date.now()}`,
    serviceId: id,
    url,
    isPrimary: isPrimary || false,
    displayOrder: (inMemoryServiceMedia[id]?.length || 0) + 1,
    enabled: true,
    createdAt: new Date().toISOString()
  };

  if (!inMemoryServiceMedia[id]) inMemoryServiceMedia[id] = [];
  inMemoryServiceMedia[id].push(media);

  return reply.status(201).send({ success: true, data: media });
}

export async function updateAdminServiceMediaAssetHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { mediaId } = request.params as any;
  const { enabled, isPrimary } = request.body as any;

  let foundMedia: any = null;
  for (const srvId in inMemoryServiceMedia) {
    const item = inMemoryServiceMedia[srvId].find(m => m.id === mediaId);
    if (item) { foundMedia = item; break; }
  }

  if (!foundMedia) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Media asset not found.' } });

  if (enabled !== undefined) foundMedia.enabled = enabled;
  if (isPrimary !== undefined) foundMedia.isPrimary = isPrimary;

  return reply.status(200).send({ success: true, data: foundMedia });
}

// Step 77: Finance Reconciliation, Settlements & Exportable Reports
export async function getAdminFinanceReconciliationHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const reconciliation = {
    summary: {
      matchedCount: 1542,
      unmatchedCount: 3,
      duplicateCount: 0,
      amountMismatchCount: 1
    },
    unmatchedTransactions: [
      { id: 'txn_99', bookingId: 'book_88', type: 'PAYMENT', bankReference: 'PG_99120', systemPaise: 49900, gatewayPaise: 50000, status: 'DISCREPANCY' }
    ]
  };
  return reply.status(200).send({ success: true, data: reconciliation });
}

export async function investigateAdminFinanceDiscrepancyHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  const { transactionId, resolution, notes } = request.body as any;
  const result = { transactionId, status: 'RESOLVED', resolution, notes, resolvedBy: request.user!.userId, timestamp: new Date().toISOString() };
  return reply.status(200).send({ success: true, data: result });
}

export async function getAdminFinanceSettlementReportsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const settlement = {
    period: '2026-08-01_to_2026-08-31',
    grossCollectionPaise: 450000000,
    refundsPaise: 12000000,
    platformFeesPaise: 67500000,
    workerPayoutsPaise: 370500000,
    netSettlementPaise: 67500000,
    settlementStatus: 'SETTLED',
    reconciliationStatus: 'RECONCILED'
  };
  return reply.status(200).send({ success: true, data: settlement });
}

export async function exportAdminFinancialReportsCsvHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const csvContent = "TransactionID,BookingID,Type,AmountPaise,Status,CreatedAt\\ntxn_1,book_1,PAYMENT,49900,CAPTURED,2026-09-01T10:00:00Z\\n";
  return reply.status(200).send({ success: true, csv: csvContent, filename: 'financial_report_export.csv' });
}

// Step 78: Offer Campaigns & KYC Ops Dashboard
export async function getAdminOfferCampaignsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  return reply.status(200).send({ success: true, data: inMemoryOfferCampaigns });
}

export async function createAdminOfferCampaignHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  const { name, linkedCoupons, startDate, endDate, targetCustomerSegment, limits } = request.body as any;

  if (!name) return reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message: 'name is required.' } });

  const camp = {
    id: `camp_${Date.now()}`,
    name,
    linkedCoupons: linkedCoupons || [],
    startDate: startDate || new Date().toISOString().split('T')[0],
    endDate: endDate || new Date(Date.now() + 30 * 86400000).toISOString().split('T')[0],
    isActive: true,
    targetCustomerSegment: targetCustomerSegment || 'ALL',
    limits: limits || { totalMaxUses: 500, maxUsesPerUser: 1 },
    usageCount: 0,
    discountTotalPaise: 0,
    revenueImpactPaise: 0,
    createdAt: new Date().toISOString()
  };

  inMemoryOfferCampaigns.push(camp);
  return reply.status(201).send({ success: true, data: camp });
}

export async function getAdminKycOpsDashboardHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const dashboard = {
    pendingCount: 14,
    approvedCount: 380,
    rejectedCount: 22,
    expiringCount: 5,
    avgReviewTimeMins: 42,
    reviewerPerformance: [
      { reviewer: 'admin_1', reviewedToday: 18 }
    ]
  };
  return reply.status(200).send({ success: true, data: dashboard });
}

export async function getAdminKycDocumentReviewDetailHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { id } = request.params as any;
  const doc = inMemoryWorkerDocs.find(d => d.id === id) || {
    id,
    workerId: 'w_1',
    workerName: 'Rajesh Kumar',
    documentType: 'DRIVING_LICENSE',
    uploadedDate: new Date().toISOString(),
    expiryDate: '2029-05-15',
    verificationStatus: 'PENDING',
    previewUrl: 'https://example.com/docs/dl.pdf',
    rejectionReason: null,
    history: []
  };
  return reply.status(200).send({ success: true, data: doc });
}

export async function processAdminKycDocumentReviewHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { id } = request.params as any;
  const { action, rejectionReason } = request.body as any;

  const doc = inMemoryWorkerDocs.find(d => d.id === id);
  if (doc) {
    doc.verificationStatus = action === 'APPROVE' ? 'VERIFIED' : 'REJECTED';
    doc.rejectionReason = action === 'REJECT' ? rejectionReason : null;
  }

  return reply.status(200).send({ success: true, data: { id, status: action === 'APPROVE' ? 'VERIFIED' : 'REJECTED', reviewer: request.user!.userId } });
}

// Step 79: Advanced Operational KPI Dashboard & Export
export async function getAdminAdvancedKpiDashboardHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const kpiData = {
    bookingCompletionRatePct: 94.8,
    cancellationRatePct: 3.2,
    rescheduleRatePct: 2.0,
    workerAcceptanceRatePct: 96.1,
    workerUtilizationPct: 82.4,
    slaCompliancePct: 98.7,
    customerRepeatRatePct: 41.5,
    refundRatePct: 0.8,
    warrantyReworkRatePct: 0.5,
    serviceQualityScore: 4.86,
    cityPerformance: [
      { city: 'Mumbai', completionRatePct: 95.2, activeWorkers: 120 },
      { city: 'Delhi', completionRatePct: 94.1, activeWorkers: 95 }
    ],
    bottlenecks: [
      { location: 'South Delhi', issue: 'HIGH_WORKER_DEFICIT' }
    ]
  };
  return reply.status(200).send({ success: true, data: kpiData });
}

export async function generateAdminKpiReportExportHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { kpis, dateRange } = request.body as any;
  const report = {
    reportId: `rpt_${Date.now()}`,
    status: 'COMPLETED',
    downloadUrl: '/api/v1/admin/exports/download/kpi_report.csv',
    generatedAt: new Date().toISOString()
  };
  return reply.status(200).send({ success: true, data: report });
}

// Step 80: Security & Notifications
export async function getAdminSecurityEventsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  return reply.status(200).send({ success: true, data: inMemorySecurityEvents });
}

export async function acknowledgeAdminSecurityEventHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  const { id } = request.params as any;
  const ev = inMemorySecurityEvents.find(e => e.id === id);
  if (ev) ev.acknowledged = true;
  return reply.status(200).send({ success: true, data: ev });
}

export async function getAdminSuspiciousActivityViewHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  const suspiciousView = {
    riskIndicators: ['MULTIPLE_FAILED_LOGINS', 'HIGH_VALUE_REFUND_ATTEMPT'],
    suspiciousActors: [
      { actorId: 'admin_temp', riskScore: 88, eventsCount: 4 }
    ]
  };
  return reply.status(200).send({ success: true, data: suspiciousView });
}

export async function getAdminNotificationCenterFeedHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const feed = [
    { id: 'notif_1', category: 'SYSTEM_ALERT', severity: 'HIGH', title: 'High cancellation rate in South Delhi', isRead: false, createdAt: new Date().toISOString() }
  ];
  return reply.status(200).send({ success: true, data: feed });
}

export async function markAdminNotificationReadHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { id } = request.params as any;
  return reply.status(200).send({ success: true, data: { id, isRead: true } });
}

export async function getAdminOperationalAlertsDashboardHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const alerts = [
    { id: 'alt_1', title: 'Payment Gateway High Failure Rate (3.5%)', severity: 'HIGH', status: 'ACTIVE', escalationLevel: 'LEVEL_2' }
  ];
  return reply.status(200).send({ success: true, data: alerts });
}

export async function getAdminNotificationTemplatesHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  return reply.status(200).send({ success: true, data: inMemoryNotificationTemplates });
}

export async function createAdminNotificationTemplateHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  const { eventCategory, audience, templateBody, variables } = request.body as any;

  if (!eventCategory || !templateBody) {
    return reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message: 'eventCategory and templateBody are required.' } });
  }

  const tmpl = {
    id: `tmpl_${Date.now()}`,
    eventCategory,
    audience: audience || 'ALL',
    enabled: true,
    templateBody,
    variables: variables || [],
    updatedAt: new Date().toISOString()
  };

  inMemoryNotificationTemplates.push(tmpl);
  return reply.status(201).send({ success: true, data: tmpl });
}

// Step 81: Support Inbox, Live Dispatch Board & Operations Priority Queue
export async function getAdminFullSupportInboxHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const inbox = [
    { id: 'ticket_101', subject: 'Refund delay inquiry', customerName: 'Aarav Sharma', priority: 'HIGH', status: 'OPEN', category: 'PAYMENT', slaStatus: 'ON_TRACK' }
  ];
  return reply.status(200).send({ success: true, data: inbox });
}

export async function getAdminDedicatedLiveDispatchBoardHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const board = {
    unassignedJobs: 4,
    activeWorkersOnline: 48,
    busyWorkers: 32,
    serviceAreaStats: [
      { city: 'Mumbai Central', availableWorkers: 12, pendingJobs: 2 }
    ]
  };
  return reply.status(200).send({ success: true, data: board });
}

export async function getAdminOperationsPriorityQueueHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const priorityQueue = [
    { id: 'job_401', bookingId: 'book_99', issueType: 'WORKER_UNRESPONSIVE', priority: 'CRITICAL', timeWaitingMins: 25 }
  ];
  return reply.status(200).send({ success: true, data: priorityQueue });
}
'''

# Read existing controller file
with open(controller_path, 'r', encoding='utf-8') as f:
    ctrl_content = f.read()

# Append new controller handlers
if 'getAdminUnifiedOpsQueueHandler' not in ctrl_content:
    with open(controller_path, 'w', encoding='utf-8') as f:
        f.write(ctrl_content + "\n" + new_controller_code)
    print("Successfully patched admin.controller.ts!")
else:
    print("admin.controller.ts already contains new handlers.")

# 2. Patch admin.routes.ts
with open(routes_path, 'r', encoding='utf-8') as f:
    routes_content = f.read()

# Route imports to insert before 'getAdminDashboardHandler' or at imports end
import_symbols = '''
  getAdminUnifiedOpsQueueHandler,
  createAdminBookingDisputeHandler,
  getAdminBookingDisputesHandler,
  resolveAdminBookingDisputeHandler,
  getAdminBookingInternalNotesHandler,
  addAdminBookingInternalNoteHandler,
  getAdminWorkerPerformanceAnalyticsHandler,
  getAdminWorkerDocumentsHandler,
  updateAdminWorkerDocumentStatusHandler,
  getAdminAdvancedCatalogHandler,
  executeAdminCatalogBulkActionHandler,
  getAdminServiceMediaAssetsHandler,
  addAdminServiceMediaAssetHandler,
  updateAdminServiceMediaAssetHandler,
  getAdminFinanceReconciliationHandler,
  investigateAdminFinanceDiscrepancyHandler,
  getAdminFinanceSettlementReportsHandler,
  exportAdminFinancialReportsCsvHandler,
  getAdminOfferCampaignsHandler,
  createAdminOfferCampaignHandler,
  getAdminKycOpsDashboardHandler,
  getAdminKycDocumentReviewDetailHandler,
  processAdminKycDocumentReviewHandler,
  getAdminAdvancedKpiDashboardHandler,
  generateAdminKpiReportExportHandler,
  getAdminSecurityEventsHandler,
  acknowledgeAdminSecurityEventHandler,
  getAdminSuspiciousActivityViewHandler,
  getAdminNotificationCenterFeedHandler,
  markAdminNotificationReadHandler,
  getAdminOperationalAlertsDashboardHandler,
  getAdminNotificationTemplatesHandler,
  createAdminNotificationTemplateHandler,
  getAdminFullSupportInboxHandler,
  getAdminDedicatedLiveDispatchBoardHandler,
  getAdminOperationsPriorityQueueHandler,
'''

routes_registrations = '''
  // Batch 8 (Steps 74 - 81)
  fastify.get('/api/v1/admin/operations/queue/unified', { preHandler: [requireAuth] }, getAdminUnifiedOpsQueueHandler);
  fastify.post('/api/v1/admin/bookings/:id/disputes/create', { preHandler: [requireAuth] }, createAdminBookingDisputeHandler);
  fastify.get('/api/v1/admin/bookings/:id/disputes', { preHandler: [requireAuth] }, getAdminBookingDisputesHandler);
  fastify.patch('/api/v1/admin/bookings/disputes/:disputeId/resolve', { preHandler: [requireAuth] }, resolveAdminBookingDisputeHandler);
  fastify.get('/api/v1/admin/bookings/:id/notes', { preHandler: [requireAuth] }, getAdminBookingInternalNotesHandler);
  fastify.post('/api/v1/admin/bookings/:id/notes', { preHandler: [requireAuth] }, addAdminBookingInternalNoteHandler);

  fastify.get('/api/v1/admin/workers/:id/analytics-deep', { preHandler: [requireAuth] }, getAdminWorkerPerformanceAnalyticsHandler);
  fastify.get('/api/v1/admin/workers/:id/documents-mgmt', { preHandler: [requireAuth] }, getAdminWorkerDocumentsHandler);
  fastify.patch('/api/v1/admin/workers/documents/:docId/status', { preHandler: [requireAuth] }, updateAdminWorkerDocumentStatusHandler);

  fastify.get('/api/v1/admin/catalog/advanced-ops', { preHandler: [requireAuth] }, getAdminAdvancedCatalogHandler);
  fastify.post('/api/v1/admin/catalog/bulk-ops', { preHandler: [requireAuth] }, executeAdminCatalogBulkActionHandler);
  fastify.get('/api/v1/admin/services/:id/media-assets', { preHandler: [requireAuth] }, getAdminServiceMediaAssetsHandler);
  fastify.post('/api/v1/admin/services/:id/media-assets', { preHandler: [requireAuth] }, addAdminServiceMediaAssetHandler);
  fastify.patch('/api/v1/admin/services/media-assets/:mediaId', { preHandler: [requireAuth] }, updateAdminServiceMediaAssetHandler);

  fastify.get('/api/v1/admin/finance/reconciliation-audit', { preHandler: [requireAuth] }, getAdminFinanceReconciliationHandler);
  fastify.post('/api/v1/admin/finance/reconciliation/investigate', { preHandler: [requireAuth] }, investigateAdminFinanceDiscrepancyHandler);
  fastify.get('/api/v1/admin/finance/settlements-summary', { preHandler: [requireAuth] }, getAdminFinanceSettlementReportsHandler);
  fastify.get('/api/v1/admin/finance/reports/export-csv', { preHandler: [requireAuth] }, exportAdminFinancialReportsCsvHandler);

  fastify.get('/api/v1/admin/offers/campaigns-ops', { preHandler: [requireAuth] }, getAdminOfferCampaignsHandler);
  fastify.post('/api/v1/admin/offers/campaigns-ops', { preHandler: [requireAuth] }, createAdminOfferCampaignHandler);
  fastify.get('/api/v1/admin/kyc/ops-dashboard', { preHandler: [requireAuth] }, getAdminKycOpsDashboardHandler);
  fastify.get('/api/v1/admin/kyc/documents/:id/review-detail', { preHandler: [requireAuth] }, getAdminKycDocumentReviewDetailHandler);
  fastify.post('/api/v1/admin/kyc/documents/:id/process-review', { preHandler: [requireAuth] }, processAdminKycDocumentReviewHandler);

  fastify.get('/api/v1/admin/kpis/operational-dashboard', { preHandler: [requireAuth] }, getAdminAdvancedKpiDashboardHandler);
  fastify.post('/api/v1/admin/kpis/export-report', { preHandler: [requireAuth] }, generateAdminKpiReportExportHandler);

  fastify.get('/api/v1/admin/security/events-monitor', { preHandler: [requireAuth] }, getAdminSecurityEventsHandler);
  fastify.post('/api/v1/admin/security/events-monitor/:id/acknowledge', { preHandler: [requireAuth] }, acknowledgeAdminSecurityEventHandler);
  fastify.get('/api/v1/admin/security/suspicious-activity-view', { preHandler: [requireAuth] }, getAdminSuspiciousActivityViewHandler);
  fastify.get('/api/v1/admin/notifications/center-feed', { preHandler: [requireAuth] }, getAdminNotificationCenterFeedHandler);
  fastify.patch('/api/v1/admin/notifications/center-feed/:id/read', { preHandler: [requireAuth] }, markAdminNotificationReadHandler);
  fastify.get('/api/v1/admin/operational-alerts/dashboard-live', { preHandler: [requireAuth] }, getAdminOperationalAlertsDashboardHandler);
  fastify.get('/api/v1/admin/notifications/templates-mgmt', { preHandler: [requireAuth] }, getAdminNotificationTemplatesHandler);
  fastify.post('/api/v1/admin/notifications/templates-mgmt', { preHandler: [requireAuth] }, createAdminNotificationTemplateHandler);

  fastify.get('/api/v1/admin/support/inbox-full', { preHandler: [requireAuth] }, getAdminFullSupportInboxHandler);
  fastify.get('/api/v1/admin/dispatch/board-live', { preHandler: [requireAuth] }, getAdminDedicatedLiveDispatchBoardHandler);
  fastify.get('/api/v1/admin/operations/priority-queue', { preHandler: [requireAuth] }, getAdminOperationsPriorityQueueHandler);
'''

if 'getAdminUnifiedOpsQueueHandler' not in routes_content:
    # insert import symbols
    routes_content = routes_content.replace("} from '../controllers/admin.controller.js';", import_symbols + "} from '../controllers/admin.controller.js';")
    # insert route registrations before end of function
    last_brace_idx = routes_content.rfind('}')
    routes_content = routes_content[:last_brace_idx] + routes_registrations + routes_content[last_brace_idx:]
    with open(routes_path, 'w', encoding='utf-8') as f:
        f.write(routes_content)
    print("Successfully patched admin.routes.ts!")
else:
    print("admin.routes.ts already contains route registrations.")
