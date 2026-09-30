import os

# 1. Update admin.controller.ts
controller_path = r"c:\FixKaro\fixkaro_app\backend\src\controllers\admin.controller.ts"
with open(controller_path, "r", encoding="utf-8") as f:
    ctrl_content = f.read()

index57_controller_code = '''
// ==========================================
// INDEX 57: Tax / GST Compliance & Reconciliation Handlers
// ==========================================

const inMemoryTaxLedger: any[] = [
  {
    id: 'gst_tx_001',
    bookingId: 'book_801',
    invoiceRef: 'INV-2026-0801',
    taxableAmountPaise: 100000, // ₹1,000.00
    cgstPaise: 9000,            // ₹90.00 (9%)
    sgstPaise: 9000,            // ₹90.00 (9%)
    igstPaise: 0,               // ₹0.00
    totalGstPaise: 18000,       // ₹180.00 (18%)
    taxRatePct: 18.0,
    hsnSacCode: '998713',       // Electrical Repair SAC
    customerState: 'Maharashtra',
    providerState: 'Maharashtra',
    transactionDate: '2026-09-01T10:00:00Z',
    taxStatus: 'PAID'
  },
  {
    id: 'gst_tx_002',
    bookingId: 'book_802',
    invoiceRef: 'INV-2026-0802',
    taxableAmountPaise: 250000, // ₹2,500.00
    cgstPaise: 0,
    sgstPaise: 0,
    igstPaise: 45000,           // ₹450.00 (18% IGST Inter-state)
    totalGstPaise: 45000,
    taxRatePct: 18.0,
    hsnSacCode: '998714',       // Plumbing SAC
    customerState: 'Karnataka',
    providerState: 'Maharashtra',
    transactionDate: '2026-09-02T14:30:00Z',
    taxStatus: 'PAID'
  }
];

const inMemoryTaxExceptions: any[] = [
  {
    id: 'tax_exc_001',
    bookingId: 'book_909',
    invoiceRef: 'INV-2026-0909',
    exceptionType: 'MISSING_TAX_RECORD',
    description: 'Booking completed but GST ledger entry was not posted.',
    status: 'OPEN',
    assignedTo: 'tax_officer_1',
    notes: ['Initial automated flag raised by GST Reconciliation engine.']
  }
];

export async function getAdminTaxDashboardHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;

  let totalTaxablePaise = 0;
  let totalCgstPaise = 0;
  let totalSgstPaise = 0;
  let totalIgstPaise = 0;

  inMemoryTaxLedger.forEach(item => {
    totalTaxablePaise += item.taxableAmountPaise || 0;
    totalCgstPaise += item.cgstPaise || 0;
    totalSgstPaise += item.sgstPaise || 0;
    totalIgstPaise += item.igstPaise || 0;
  });

  const dashboard = {
    taxableRevenuePaise: totalTaxablePaise,
    cgstPaise: totalCgstPaise,
    sgstPaise: totalSgstPaise,
    igstPaise: totalIgstPaise,
    totalTaxPaise: totalCgstPaise + totalSgstPaise + totalIgstPaise,
    refundTaxAdjustmentsPaise: 4500, // ₹45.00
    reconciledCount: inMemoryTaxLedger.length,
    unreconciledCount: inMemoryTaxExceptions.length,
    stateBreakdown: [
      { state: 'Maharashtra', taxablePaise: 100000, taxPaise: 18000 },
      { state: 'Karnataka', taxablePaise: 250000, taxPaise: 45000 }
    ],
    serviceBreakdown: [
      { serviceCategory: 'Electrical', taxablePaise: 100000, taxPaise: 18000 },
      { serviceCategory: 'Plumbing', taxablePaise: 250000, taxPaise: 45000 }
    ]
  };

  return reply.status(200).send({ success: true, data: dashboard });
}

export async function getAdminTaxLedgerHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  return reply.status(200).send({ success: true, data: inMemoryTaxLedger });
}

export async function getAdminTaxReconciliationHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;

  const discrepancies = [
    {
      bookingId: 'book_909',
      issueType: 'MISSING_TAX_RECORD',
      expectedTaxPaise: 1800,
      actualTaxPaise: 0,
      details: 'Payment recorded without matching GST ledger entry.'
    }
  ];

  return reply.status(200).send({ success: true, data: discrepancies });
}

export async function createAdminTaxAdjustmentHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdmin(request, reply)) return;
  const { bookingId, refundId, refundAmountPaise, customerState, providerState } = request.body as any;

  if (!bookingId || !refundAmountPaise) {
    return reply.status(400).send({ success: false, error: { code: 'INVALID_INPUT', message: 'bookingId and refundAmountPaise are required.' } });
  }

  const isInterState = (customerState && providerState && customerState !== providerState);
  const taxRatePct = 18.0;
  const taxAdjustmentPaise = Math.round(refundAmountPaise * (taxRatePct / 100));

  const adjustmentRecord = {
    id: `gst_adj_${Date.now()}`,
    bookingId,
    refundId: refundId || `ref_${Date.now()}`,
    taxableAmountPaise: -refundAmountPaise,
    cgstPaise: isInterState ? 0 : -Math.round(taxAdjustmentPaise / 2),
    sgstPaise: isInterState ? 0 : -Math.round(taxAdjustmentPaise / 2),
    igstPaise: isInterState ? -taxAdjustmentPaise : 0,
    totalGstPaise: -taxAdjustmentPaise,
    taxRatePct,
    hsnSacCode: '998713',
    customerState: customerState || 'Maharashtra',
    providerState: providerState || 'Maharashtra',
    transactionDate: new Date().toISOString(),
    taxStatus: 'ADJUSTED'
  };

  inMemoryTaxLedger.push(adjustmentRecord);

  return reply.status(201).send({ success: true, data: adjustmentRecord });
}

export async function getAdminTaxExceptionsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  return reply.status(200).send({ success: true, data: inMemoryTaxExceptions });
}

export async function updateAdminTaxExceptionStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;
  const { id } = request.params as any;
  const { status, note, assignedTo } = request.body as any;

  const exc = inMemoryTaxExceptions.find(e => e.id === id);
  if (!exc) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Tax exception record not found.' } });

  if (status) exc.status = status;
  if (assignedTo) exc.assignedTo = assignedTo;
  if (note) exc.notes.push(`${new Date().toISOString()}: ${note}`);

  return reply.status(200).send({ success: true, data: exc });
}

export async function generateAdminTaxReportHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!assertAdminOrStaff(request, reply)) return;

  const csvContent = [
    'Booking ID,Invoice Ref,Taxable (INR),CGST (INR),SGST (INR),IGST (INR),Total GST (INR),State,Status',
    ...inMemoryTaxLedger.map(item =>
      `${item.bookingId},${item.invoiceRef || 'N/A'},${(item.taxableAmountPaise / 100).toFixed(2)},${(item.cgstPaise / 100).toFixed(2)},${(item.sgstPaise / 100).toFixed(2)},${(item.igstPaise / 100).toFixed(2)},${(item.totalGstPaise / 100).toFixed(2)},${item.customerState},${item.taxStatus}`
    )
  ].join('\\n');

  return reply.status(200).send({
    success: true,
    data: {
      reportType: 'GST_SUMMARY_CSV',
      generatedAt: new Date().toISOString(),
      csvContent
    }
  });
}
'''

if "INDEX 57: Tax / GST Compliance" not in ctrl_content:
    ctrl_content += "\n\n" + index57_controller_code
    with open(controller_path, "w", encoding="utf-8") as f:
        f.write(ctrl_content)
    print("Updated admin.controller.ts with Index 57 handlers")

# 2. Update admin.routes.ts
routes_path = r"c:\FixKaro\fixkaro_app\backend\src\routes\admin.routes.ts"
with open(routes_path, "r", encoding="utf-8") as f:
    routes_content = f.read()

index57_routes_import = ''',
  // Index 57
  getAdminTaxDashboardHandler,
  getAdminTaxLedgerHandler,
  getAdminTaxReconciliationHandler,
  createAdminTaxAdjustmentHandler,
  getAdminTaxExceptionsHandler,
  updateAdminTaxExceptionStatusHandler,
  generateAdminTaxReportHandler'''

index57_routes_body = '''
  // Index 57: Tax / GST Compliance & Reconciliation Center
  fastify.get('/api/v1/admin/tax/dashboard', { preHandler: [requireAuth] }, getAdminTaxDashboardHandler);
  fastify.get('/api/v1/admin/tax/ledger', { preHandler: [requireAuth] }, getAdminTaxLedgerHandler);
  fastify.get('/api/v1/admin/tax/reconciliation', { preHandler: [requireAuth] }, getAdminTaxReconciliationHandler);
  fastify.post('/api/v1/admin/tax/adjustments', { preHandler: [requireAuth] }, createAdminTaxAdjustmentHandler);
  fastify.get('/api/v1/admin/tax/exceptions', { preHandler: [requireAuth] }, getAdminTaxExceptionsHandler);
  fastify.patch('/api/v1/admin/tax/exceptions/:id', { preHandler: [requireAuth] }, updateAdminTaxExceptionStatusHandler);
  fastify.get('/api/v1/admin/tax/reports/generate', { preHandler: [requireAuth] }, generateAdminTaxReportHandler);
'''

if "Index 57: Tax / GST Compliance" not in routes_content:
    # Add to imports
    routes_content = routes_content.replace(
        "  // Index 59: Contract & Legal Agreement Management",
        index57_routes_import + "\n} from '../controllers/admin.controller';\n\n  // Index 59: Contract & Legal Agreement Management"
    )
    # Deduplicate imports closing
    routes_content = routes_content.replace("} from '../controllers/admin.controller';\n\n} from '../controllers/admin.controller';", "} from '../controllers/admin.controller';")
    
    # Add to routes body
    routes_content = routes_content.replace(
        "  // Index 59: Contract & Legal Agreement Management\n  fastify.get('/api/v1/admin/contracts'",
        index57_routes_body + "\n  // Index 59: Contract & Legal Agreement Management\n  fastify.get('/api/v1/admin/contracts'"
    )
    with open(routes_path, "w", encoding="utf-8") as f:
        f.write(routes_content)
    print("Updated admin.routes.ts with Index 57 routes")

# 3. Update admin_repository.dart
repo_path = r"c:\FixKaro\fixkaro_app\lib\features\admin\data\admin_repository.dart"
with open(repo_path, "r", encoding="utf-8") as f:
    repo_content = f.read()

index57_repo_code = '''
  // Index 57: Tax & GST Compliance
  Future<Map<String, dynamic>?> fetchTaxDashboard() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/tax/dashboard');
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchTaxDashboard failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchTaxLedger() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/tax/ledger');
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchTaxLedger failed: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchTaxReconciliation() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/tax/reconciliation');
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchTaxReconciliation failed: $e');
    }
    return [];
  }

  Future<bool> createTaxAdjustment({required String bookingId, required int refundAmountPaise, String? customerState, String? providerState}) async {
    try {
      final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/tax/adjustments', body: {
        'bookingId': bookingId,
        'refundAmountPaise': refundAmountPaise,
        'customerState': customerState,
        'providerState': providerState,
      });
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createTaxAdjustment failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchTaxExceptions() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/tax/exceptions');
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => e as Map<String, dynamic>).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchTaxExceptions failed: $e');
    }
    return [];
  }

  Future<bool> updateTaxExceptionStatus(String id, {String? status, String? note, String? assignedTo}) async {
    try {
      final res = await ApiClient().patch('${ApiConfig.baseUrl}/api/v1/admin/tax/exceptions/$id', body: {
        'status': status,
        'note': note,
        'assignedTo': assignedTo,
      });
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateTaxExceptionStatus failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> generateTaxReport() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/tax/reports/generate');
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: generateTaxReport failed: $e');
    }
    return null;
  }
'''

if "Index 57: Tax & GST Compliance" not in repo_content:
    last_brace = repo_content.rfind("}")
    repo_content = repo_content[:last_brace] + index57_repo_code + "\n}\n"
    with open(repo_path, "w", encoding="utf-8") as f:
        f.write(repo_content)
    print("Updated admin_repository.dart with Index 57 methods")

print("Patching complete!")
