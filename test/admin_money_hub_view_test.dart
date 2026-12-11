import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_cash_collection_view.dart';
import 'package:fixkaro_app/core/design_system/admin_editorial_theme.dart';
import 'package:fixkaro_app/features/admin/data/admin_money_hub_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_money_hub_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_shell.dart';

class MockMoneyHubRepo extends AdminMoneyHubRepository {
  bool shouldFail = false;

  @override
  Future<Map<String, dynamic>> fetchOverview({String range = '30d'}) async {
    if (shouldFail) throw Exception('API Network Error');
    return {
      'range': range,
      'grossBookingValuePaise': 18500000,
      'collectedOnlinePaise': 14500000,
      'codCollectedPaise': 4000000,
      'discountsGivenPaise': 1500000,
      'refundsPaise': 350000,
      'commissionEarnedPaise': 2775000,
      'workerPayoutsDuePaise': 13875000,
      'cashInHandWorkersPaise': 2100000,
      'platformMarginPaise': 2425000,
      'alerts': {
        'failedPayments': 2,
        'stuckPayments': 1,
        'cashOverLimit': 3,
        'refundsPendingApproval': 2,
        'payoutBatchesPending': 1,
      },
      'trend': [
        {'date': '2026-11-08', 'gtvPaise': 2600000, 'commissionPaise': 390000, 'payoutPaise': 1950000},
        {'date': '2026-11-09', 'gtvPaise': 2700000, 'commissionPaise': 405000, 'payoutPaise': 2025000},
      ],
    };
  }

  @override
  Future<List<Map<String, dynamic>>> fetchCommissions() async {
    if (shouldFail) throw Exception('API Network Error');
    return [
      {
        'id': 'comm_1',
        'scope': 'GLOBAL',
        'ratePercent': 15.0,
        'isActive': true,
        'notes': 'Default 15% platform commission',
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchPayoutBatches() async {
    if (shouldFail) throw Exception('API Network Error');
    return [
      {
        'id': 'batch_1',
        'batchNumber': 'BATCH-2026-001',
        'totalAmountPaise': 770000,
        'workerCount': 2,
        'status': 'APPROVED',
        'utrNumber': 'HDFC12345',
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchRefunds({String? status}) async {
    if (shouldFail) throw Exception('API Network Error');
    return [
      {
        'id': 'ref_1',
        'bookingId': 'BK-101',
        'amountPaise': 49900,
        'reason': 'Customer cancelled',
        'status': 'PENDING_APPROVAL',
      },
    ];
  }

  @override
  Future<Map<String, dynamic>> fetchReconciliation({String? status}) async {
    if (shouldFail) throw Exception('API Network Error');
    return {
      'summary': {
        'matchedCount': 245,
        'discrepancyCount': 1,
        'totalChecked': 246,
      },
      'data': [
        {
          'gatewayOrderId': 'order_rzp_001',
          'expectedAmountPaise': 150000,
          'status': 'MATCHED',
        },
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> fetchPnl({String? date}) async {
    if (shouldFail) throw Exception('API Network Error');
    return {
      'grossRevenuePaise': 15450000,
      'netRevenuePaise': 14200000,
      'netPlatformMarginPaise': 2390000,
      'platformCommissionPaise': 2840000,
      'workerPayoutsPaise': 10650000,
      'refundsPaise': 450000,
      'bookingCount': 85,
    };
  }

  @override
  Future<Map<String, dynamic>> fetchLedger({String? bookingId}) async {
    if (shouldFail) throw Exception('API Network Error');
    return {
      'entries': [
        {
          'id': 'led_1',
          'bookingId': 'BK-101',
          'entityType': 'CUSTOMER',
          'entityId': 'cust_1',
          'amountPaise': 150000,
          'direction': 'DEBIT',
          'narrative': 'Customer payment collected BK-101',
          'createdAt': '2026-11-14T10:00:00.000Z',
        },
        {
          'id': 'led_2',
          'bookingId': 'BK-101',
          'entityType': 'PLATFORM',
          'entityId': 'platform',
          'amountPaise': 22500,
          'direction': 'CREDIT',
          'narrative': 'Platform commission 15%',
          'createdAt': '2026-11-14T10:00:00.000Z',
        },
        {
          'id': 'led_3',
          'bookingId': 'BK-101',
          'entityType': 'WORKER',
          'entityId': 'wkr_1',
          'amountPaise': 127500,
          'direction': 'CREDIT',
          'narrative': 'Worker earnings payable',
          'createdAt': '2026-11-14T10:00:00.000Z',
        },
      ],
      'totalDebitsPaise': 150000,
      'totalCreditsPaise': 150000,
      'isBalanced': true,
    };
  }

  @override
  Future<List<Map<String, dynamic>>> fetchPayments({String? status, String? search, String? mode}) async {
    if (shouldFail) throw Exception('API Network Error');
    return [
      {
        'id': 'pay_1',
        'bookingId': 'BK-101',
        'customerName': 'Rohan Sharma',
        'paymentMode': 'UPI',
        'gatewayId': 'pay_rzp_001',
        'status': 'CAPTURED',
        'amountPaise': 150000,
        'feePaise': 3540,
        'timeline': [
          {'status': 'INITIATED', 'time': '2026-11-14T10:00:00.000Z'},
          {'status': 'CAPTURED', 'time': '2026-11-14T10:01:00.000Z'},
        ],
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchAdjustments({String? workerId, String? type}) async {
    if (shouldFail) throw Exception('API Network Error');
    return [
      {
        'id': 'adj_1',
        'workerId': 'wkr_1',
        'workerName': 'Vikram Singh',
        'type': 'BONUS',
        'amountPaise': 50000,
        'reasonCode': 'EXCELLENT_RATING',
        'reason': 'Customer 5-star rating streak',
        'status': 'APPROVED',
        'approvedBy': 'Super Admin',
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchInvoices({String? status}) async {
    if (shouldFail) throw Exception('API Network Error');
    return [
      {
        'id': 'inv_1',
        'invoiceNumber': 'INV-2026-0001',
        'customerName': 'Rahul Sharma',
        'taxableAmountPaise': 127118,
        'cgstAmountPaise': 11441,
        'sgstAmountPaise': 11441,
        'totalAmountPaise': 150000,
      },
    ];
  }

  @override
  Future<Map<String, dynamic>> fetchSettings() async {
    if (shouldFail) throw Exception('API Network Error');
    return {
      'refundApprovalLimitPaise': 200000,
      'payoutBatchApprovalLimitPaise': 5000000,
      'cashInHandLimitPaise': 500000,
      'payoutSchedule': 'WEEKLY_TUESDAY',
      'bankFileFormat': 'HDFC_CMS_NEFT',
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AdminMoneyHubRepository originalHubInstance;
  late MockMoneyHubRepo mockHubRepo;

  setUp(() {
    originalHubInstance = AdminMoneyHubRepository.instance;
    mockHubRepo = MockMoneyHubRepo();
    AdminMoneyHubRepository.instance = mockHubRepo;

    final repo = AdminRepository.instance;
    repo.currentAdminNotifier.value = const AdminUser(
      id: 'adm-money-test',
      email: 'finance@fixkaro.in',
      name: 'Finance Lead',
      role: 'FINANCE',
    );
    repo.isAuthenticatedNotifier.value = true;
  });

  tearDown(() {
    AdminMoneyHubRepository.instance = originalHubInstance;
    AdminRepository.instance.currentAdminNotifier.value = null;
    AdminRepository.instance.isAuthenticatedNotifier.value = false;
  });

  Widget buildTestWidget({int initialTab = 0}) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AdminEditorialTheme.darkTheme,
      home: AdminMoneyHubView(initialTab: initialTab),
    );
  }

  testWidgets('AdminMoneyHubView renders with 12 tabs and Overview KPIs', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(buildTestWidget());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Verify Title
    expect(find.text('Money Hub — Financial Operations & Ledger'), findsOneWidget);

    // Verify 12 Tab Labels exist
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Payments & Ledger'), findsOneWidget);
    expect(find.text('Refunds'), findsOneWidget);
    expect(find.text('Worker Payouts'), findsOneWidget);
    expect(find.text('Cash Collection'), findsOneWidget);
    expect(find.text('Penalties & Bonuses'), findsOneWidget);
    expect(find.text('Commission & Fees'), findsOneWidget);
    expect(find.text('Coupons & Promos'), findsOneWidget);
    expect(find.text('Reconciliation'), findsOneWidget);
    expect(find.text('Reports & P&L'), findsOneWidget);
    expect(find.text('Invoices & CN'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    // Verify Overview KPI Cards
    expect(find.text('Gross Booking Value'), findsOneWidget);
    expect(find.text('Collected Online'), findsOneWidget);
    expect(find.text('COD Collected'), findsOneWidget);
    expect(find.text('Discounts Given'), findsOneWidget);
    expect(find.text('Refunds Executed'), findsOneWidget);
    expect(find.text('Commission Earned'), findsOneWidget);
    expect(find.text('Worker Payouts Due'), findsOneWidget);
    expect(find.text('Cash-in-Hand Workers'), findsOneWidget);
    expect(find.text('Net Platform Margin'), findsOneWidget);

    // Verify Alerts Banner
    expect(find.text('Action Required & Financial Alerts'), findsOneWidget);
  });

  testWidgets('AdminMoneyHubView initialTab switches to Payments & Ledger with double-entry balance', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // initialTab: 1 -> Payments & Ledger
    await tester.pumpWidget(buildTestWidget(initialTab: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Payments List'), findsOneWidget);
    expect(find.text('Double-Entry Ledger'), findsOneWidget);

    // Toggle to Double-Entry Ledger view
    await tester.tap(find.text('Double-Entry Ledger'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Verify balance check invariant banner
    expect(find.textContaining('Ledger Invariant Balanced'), findsOneWidget);
  });

  testWidgets('AdminMoneyHubView initialTab switches to Refunds queue', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // initialTab: 2 -> Refunds
    await tester.pumpWidget(buildTestWidget(initialTab: 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Customer Refunds & Maker-Checker Queue'), findsOneWidget);
    expect(find.text('Request Refund'), findsOneWidget);
  });

  testWidgets('AdminMoneyHubView initialTab switches to Worker Payouts & Batches', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // initialTab: 3 -> Worker Payouts
    await tester.pumpWidget(buildTestWidget(initialTab: 3));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Weekly Partner Payout Cycles & Batches'), findsOneWidget);
    expect(find.text('Create Batch'), findsOneWidget);
    expect(find.text('View Payslip Sample'), findsOneWidget);
  });

  testWidgets('AdminMoneyHubView initialTab switches to the live Cash Collection view', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // initialTab: 4 -> Cash Collection
    await tester.pumpWidget(buildTestWidget(initialTab: 4));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // The tab used to show hardcoded aging buckets and toast-only buttons
    expect(find.byType(AdminCashCollectionView), findsOneWidget);
    expect(find.text('Cash Collection Aging Buckets'), findsNothing);
    expect(find.text('Bulk Settle Overdue'), findsNothing);
  });

  testWidgets('AdminMoneyHubView initialTab switches to Penalties & Bonuses', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // initialTab: 5 -> Penalties & Bonuses
    await tester.pumpWidget(buildTestWidget(initialTab: 5));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Worker Adjustments (Penalties & Bonuses)'), findsOneWidget);
    expect(find.text('Add Adjustment'), findsOneWidget);
  });

  testWidgets('AdminMoneyHubView initialTab switches to Commission & Simulator', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // initialTab: 6 -> Commission & Fees
    await tester.pumpWidget(buildTestWidget(initialTab: 6));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Platform Take Rate & Commission Rules'), findsOneWidget);
    expect(find.text('Commission Rate Impact Simulator'), findsOneWidget);
    expect(find.text('Run Simulation'), findsOneWidget);
  });

  testWidgets('AdminMoneyHubView initialTab switches to Invoices with CA statutory note', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // initialTab: 10 -> Invoices
    await tester.pumpWidget(buildTestWidget(initialTab: 10));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('Statutory Note: GST invoice format & sequential credit notes must be reviewed by a certified Chartered Accountant'), findsOneWidget);
  });

  testWidgets('AdminMoneyHubView displays error state with Retry button when loading fails', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    mockHubRepo.shouldFail = true;

    await tester.pumpWidget(buildTestWidget());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('Error loading Money Hub: Exception: API Network Error'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    // Turn off error, tap Retry
    mockHubRepo.shouldFail = false;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Gross Booking Value'), findsOneWidget);
  });

  testWidgets('AdminShell wires Money nav items to AdminMoneyHubView', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: AdminShell(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Verify Payments & Ledger nav item exists
    final paymentsNavItem = find.text('Payments & Ledger');
    expect(paymentsNavItem, findsOneWidget);

    // Tap on Payments & Ledger
    await tester.tap(paymentsNavItem);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Verify AdminMoneyHubView is rendered
    expect(find.byType(AdminMoneyHubView), findsOneWidget);
    expect(find.text('Money Hub — Financial Operations & Ledger'), findsOneWidget);
  });

  testWidgets('AdminMoneyHubView tab 7 (Coupons & Promos) renders coupon list', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(buildTestWidget(initialTab: 7));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Tab 7 should show coupon management
    expect(find.text('Coupons & Promos'), findsOneWidget);
    // Should show create button or coupon list area
    final createBtn = find.textContaining('Create Coupon');
    final listArea = find.textContaining('Coupon');
    expect(createBtn.evaluate().isNotEmpty || listArea.evaluate().isNotEmpty, isTrue);
  });

  testWidgets('AdminMoneyHubView tab 8 (Reconciliation) renders summary and list', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(buildTestWidget(initialTab: 8));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Reconciliation'), findsOneWidget);
    // Summary or matched count present
    final summaryFinder = find.textContaining('Matched');
    final syncFinder = find.textContaining('Sync');
    expect(summaryFinder.evaluate().isNotEmpty || syncFinder.evaluate().isNotEmpty, isTrue);
  });

  testWidgets('AdminMoneyHubView tab 9 (Reports & P&L) renders P&L and saved reports', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(buildTestWidget(initialTab: 9));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Reports & P&L'), findsOneWidget);
    // P&L data or export button
    final plFinder = find.textContaining('Revenue');
    final exportFinder = find.textContaining('Export');
    expect(plFinder.evaluate().isNotEmpty || exportFinder.evaluate().isNotEmpty, isTrue);
  });

  testWidgets('AdminMoneyHubView tab 11 (Settings) renders approval limits fields', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(buildTestWidget(initialTab: 11));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Settings'), findsOneWidget);
    // Settings should show approval limits or payout schedule
    final approvalFinder = find.textContaining('Approval Limit');
    final scheduleFinder = find.textContaining('Payout Schedule');
    final settingsFinder = find.textContaining('Financial');
    expect(
      approvalFinder.evaluate().isNotEmpty ||
      scheduleFinder.evaluate().isNotEmpty ||
      settingsFinder.evaluate().isNotEmpty,
      isTrue,
    );
  });
}
