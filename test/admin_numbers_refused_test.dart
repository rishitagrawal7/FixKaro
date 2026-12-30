import 'package:fixkaro_app/features/admin/presentation/admin_fraud_case_management_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_incident_response_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_localization_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_platform_settings_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_referral_growth_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_api_partner_portal_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_approval_engine_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_b17_ops_views.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_cost_planning_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_coupons_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_enterprise_b2b_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_gift_cards_vouchers_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_money_hub_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_multi_city_branch_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_operational_cost_planning_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_platform_rules_studio_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_pricing_unit_economics_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_procurement_cost_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_recovery_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_service_recovery_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_service_waitlist_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_services_catalog_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_subscription_management_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_support_safety_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_worker_asset_equipment_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_worker_incentives_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_worker_recruitment_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_worker_training_view.dart';
import 'package:fixkaro_app/features/admin/data/admin_money_hub_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'admin_entered_values_test.dart' show FakeApi, Answer, ok, refuse, screen, press, type;

/// A number box that is blank or mistyped is refused. It used to be swapped for a made-up default.
class Form {
  const Form(this.name, this.view, {this.answers = const {}, required this.open, this.fill = const {}, required this.box,
      required this.bad, required this.good, required this.confirm, required this.message, required this.sends, this.reopens = false});

  final String name, box, bad, good, confirm, message;
  final Widget Function() view;
  final Map<String, Answer> answers;
  /// Texts to press, in order, to reach the form.
  final List<Object> open;
  final Map<String, String> fill;
  final Map<String, Object> sends;
  /// The dialog closes before the check, so it is opened again for the good value.
  final bool reopens;
}

Finder _finder(Object o) => o is Finder ? o : find.text(o as String);

final forms = <Form>[
  Form('API rate limit', () => const AdminApiPartnerPortalView(),
      answers: {'GET ': ok(<String, Object>{})},
      open: ['New Application'], fill: {'Client / App Name': 'App', 'Owner Email / Organization': 'a@b.in'},
      box: 'Rate Limit (Requests / min)', bad: '', good: '50', confirm: 'Provision Key',
      message: 'Rate Limit: enter a whole number', sends: {'rateLimitRpm': 50}),
  Form('operating budget', () => const AdminCostPlanningView(),
      open: [find.byTooltip('Create Operating Budget')],
      box: 'Allocated Amount (Rs) *', bad: '1,00,000', good: '90000', confirm: 'Create',
      message: 'Allocated Amount: enter a number', sends: {'allocatedRupees': 90000}),
  Form('B2B credit limit', () => const AdminEnterpriseB2bView(),
      open: ['Add Organization'],
      fill: {'Company / Org Name': 'Acme', 'GSTIN / Reg Number': 'G1', 'Primary Contact Email': 'a@b.in'},
      box: 'Credit Limit (\u20b9)', bad: '5 lakh', good: '500000', confirm: 'Create Org',
      message: 'Credit Limit: enter a number', sends: {'creditLimitRupees': 500000}),
  Form('gift card balance', () => const AdminGiftCardsVouchersView(),
      open: ['Issue Gift Card'],
      box: 'Initial Balance (\u20b9)', bad: '5OO', good: '750', confirm: 'Issue Gift Card',
      message: 'Initial Balance: enter a number', sends: {'initialBalance': 750}),
  Form('gift card validity', () => const AdminGiftCardsVouchersView(),
      open: ['Issue Gift Card'],
      box: 'Validity Period (Days)', bad: '', good: '30', confirm: 'Issue Gift Card',
      message: 'Validity Period: enter a whole number', sends: {'validDays': 30}),
  for (final (box, label, key) in [
    ('Worker Capacity Target', 'Worker Capacity Target', 'capacityTarget'),
    ('Booking Capacity Target', 'Booking Capacity Target', 'bookingCapacityTarget'),
  ])
    Form('branch $label', () => const AdminMultiCityBranchView(),
        open: [find.byTooltip('Launch New Branch')], fill: {'City *': 'Noida', 'Branch Name *': 'Sector 18'},
        box: box, bad: 'many', good: '40', confirm: 'Create',
        message: '$label: enter a whole number', sends: {key: 40}),
  Form('branch budget', () => const AdminOperationalCostPlanningView(),
      open: [find.byTooltip('Allocate Budget')],
      box: 'Allocated Amount (\u20b9)', bad: '1.5L', good: '150000', confirm: 'Allocate Budget',
      message: 'Allocated Amount: enter a number', sends: {'allocatedRupees': 150000}),
  Form('rule priority', () => const AdminPlatformRulesStudioView(),
      open: ['Define New Rule'], fill: {'Rule Name': 'Night'},
      box: 'Execution Priority Order (1-100)', bad: 'first', good: '1', confirm: 'Create Rule',
      message: 'Priority: enter a whole number', sends: {'priority': 1}),
  Form('price simulation', () => const AdminPricingUnitEconomicsView(),
      answers: {'GET /pricing/unit-economics': ok(<String, Object>{}), 'GET /pricing': ok(<String, Object>{})},
      open: ['Global Simulator'],
      box: 'Base Service Price (\u20b9) *', bad: '', good: '800', confirm: 'Calculate Simulation',
      message: 'Base Service Price: enter a whole number', sends: {'basePriceRupees': 800}),
  for (final (box, label, key) in [('Quantity', 'Quantity', 'quantity'), ('Est. Cost (\u20b9)', 'Est. Cost', 'estimatedCostRupees')])
    Form('purchase $label', () => const AdminProcurementCostView(),
        open: ['New Purchase Request'], fill: {'Item / Part Name': 'Gas'},
        box: box, bad: '1o', good: '12', confirm: 'Submit Request',
        message: '$label: enter a number', sends: {key: 12}),
  Form('recovery playbook credit', () => const AdminRecoveryView(),
      open: ['Playbooks', 'Add Playbook'], fill: {'Playbook Title *': 'Late'},
      box: 'Max Authorized Credit (Rs)', bad: '', good: '150', confirm: 'Save Playbook',
      message: 'Max Authorized Credit: enter a number', sends: {'maxCreditRupees': 150}),
  Form('recovery action credit', () => const AdminRecoveryView(),
      answers: {'GET /recovery/queue': ok([{'id': 'c1', 'customerName': 'Priya', 'severity': 'HIGH', 'status': 'OPEN'}])},
      open: [find.textContaining('Priya'), 'Execute Recovery Action'],
      box: 'Credit / Compensation (Rs)', bad: '2OO', good: '200', confirm: 'Execute',
      message: 'Credit: enter a number', sends: {'creditRupees': 200}),
  Form('service credit', () => const AdminServiceRecoveryView(),
      answers: {'GET /recovery/queue': ok([{'id': 'c1', 'customerName': 'Priya'}])},
      open: ['Execute Recovery', 'Apology Communication', find.text('Service Credit Grant').last],
      box: 'Credit Amount (\u20b9)', bad: '2OO', good: '200', confirm: 'Execute Action', reopens: false,
      message: 'Credit Amount: enter a number', sends: {'creditRupees': 200}),
  Form('waitlist priority', () => const AdminServiceWaitlistView(),
      open: ['New Entry'], fill: {'Customer ID': 'c1', 'Service ID': 's1'},
      box: 'Priority Score', bad: 'high', good: '3', confirm: 'Create',
      message: 'Priority Score: enter a whole number', sends: {'priorityScore': 3}),
  Form('membership price', () => const AdminSubscriptionManagementView(),
      open: ['New Membership Plan'], fill: {'Plan Name': 'Gold'},
      box: 'Price (\u20b9)', bad: '1,499', good: '1499', confirm: 'Create Plan',
      message: 'Price: enter a number', sends: {'priceRupees': 1499}),
  Form('asset value', () => const AdminWorkerAssetEquipmentView(),
      open: ['Register Asset'],
      fill: {'Asset Name (e.g., Heavy Duty Drill Kit)': 'Drill', 'Asset Type (TOOLKIT / UNIFORM / SAFETY_GEAR)': 'TOOLKIT'},
      box: 'Estimated Value (\u20b9)', bad: '', good: '900', confirm: 'Register Asset',
      message: 'Estimated Value: enter a number', sends: {'estimatedValueRupees': 900}),
  for (final (box, label, key) in [
    ('Target Jobs Count', 'Target Jobs Count', 'targetJobs'),
    ('Reward Amount (\u20b9)', 'Reward Amount', 'rewardRupees'),
  ])
    Form('incentive $label', () => const AdminWorkerIncentivesView(),
        open: [find.byTooltip('Create Program')], fill: {'Program Name': 'Star'},
        box: box, bad: 'ten', good: '10', confirm: 'Create Program',
        message: label == 'Reward Amount' ? '$label: enter a number' : '$label: enter a whole number', sends: {key: 10}),
  Form('candidate experience', () => const AdminWorkerRecruitmentView(),
      open: ['Add Candidate'], fill: {'Full Name': 'Ravi', 'Phone': '9999999999'},
      box: 'Experience (Years)', bad: '2 yrs', good: '2', confirm: 'Add Candidate',
      message: 'Experience: enter a number', sends: {'experienceYears': 2}),
  Form('course duration', () => const AdminWorkerTrainingView(),
      open: ['New Course'], fill: {'Course Name': 'AC'},
      box: 'Duration (Hours)', bad: '', good: '6', confirm: 'Create Course',
      message: 'Duration (Hours): enter a number', sends: {'durationHours': 6}),
  Form('approval amount', () => const AdminApprovalEngineView(), reopens: true,
      open: ['New Request'], fill: {'Justification / Business Reason': 'Big refund'},
      box: 'Amount (\u20b9)', bad: '1,500', good: '2500', confirm: 'Submit Request',
      message: 'Amount: enter a whole number', sends: {'amountRupees': 2500}),
  for (final (box, label, key) in [('Min Payout (Rs)', 'Min Payout', 'minPayout'), ('Bank Change Cooling (Days)', 'Bank Change Cooling', 'bankChangeCoolingDays')])
    Form('payout schedule $label', () => AdminEarningsWithdrawalsView(repository: AdminRepository.instance),
        answers: {'GET /payout-schedule': ok(<String, Object>{})},
        open: ['Payout Schedule'], fill: {'Reason (required)': 'Festival'},
        box: box, bad: '', good: '5', confirm: 'Save Payout Schedule',
        message: '$label: enter a whole number', sends: {key: 5}),
  for (final (box, label, key) in [
    ('Refund Approval Limit (Rs) \u2014 Requires Maker-Checker above this amount', 'Refund Approval Limit', 'refundApprovalLimitPaise'),
    ('Payout Batch Auto-Approval Limit (Rs)', 'Payout Batch Limit', 'payoutBatchApprovalLimitPaise'),
    ('Worker Cash-In-Hand Limit (Rs) \u2014 Triggers Soft Block', 'Cash-In-Hand Limit', 'cashInHandLimitPaise'),
  ])
    Form('money hub $label', () => AdminMoneyHubView(initialTab: 11, repository: AdminMoneyHubRepository()),
        answers: {'GET ': ok(<String, Object>{'refundApprovalLimitPaise': 200000, 'payoutBatchApprovalLimitPaise': 5000000, 'cashInHandLimitPaise': 500000})}, // as the server sends
        open: const [], box: box, bad: '', good: '1234.5', confirm: 'Save Financial Controls',
        message: '$label: enter a number', sends: {key: 123450}),
  Form('commission rule rate', () => AdminMoneyHubView(initialTab: 6, repository: AdminMoneyHubRepository()), reopens: true,
      answers: {'GET ': ok(<String, Object>{})},
      open: ['New Rule'], fill: {'Mandatory Reason': 'New rate'},
      box: 'Commission Rate (%)', bad: '12%', good: '12', confirm: 'Create',
      message: 'Commission Rate: enter a number', sends: {'ratePercent': 12}),
  Form('dispute compensation', () => const AdminSupportSafetyView(), reopens: true,
      answers: {'GET /support-safety/disputes': ok([{'id': 'd1', 'status': 'OPEN'}])},
      open: ['Disputes & Claims', find.byTooltip('Resolve Dispute')], fill: {'Resolution Summary': 'Done'},
      box: 'Compensation (Rs)', bad: '5o', good: '50', confirm: 'Confirm Resolution',
      message: 'Compensation: enter a number', sends: {'compensationPaise': 5000}),
  Form('coupon minimum order', () => const AdminCouponsView(),
      open: [find.textContaining('Create Coupon')],
      fill: {'Coupon Code (e.g. FESTIVE200)': 'DIWALI', 'Value in Paise (e.g. 15000 = \u20b9150)': '5000', 'Audit Reason (Required)': 'Festival'},
      box: 'Min Order in Paise (e.g. 49900 = \u20b9499)', bad: '10O', good: '100', confirm: 'Create Coupon',
      message: 'Min Order: enter a whole number', sends: {'minOrderPaise': 100}),
  Form('coupon redemption limit', () => const AdminCouponsView(),
      open: [find.textContaining('Create Coupon')],
      fill: {'Coupon Code (e.g. FESTIVE200)': 'DIWALI', 'Value in Paise (e.g. 15000 = \u20b9150)': '5000', 'Audit Reason (Required)': 'Festival'},
      box: 'Total Redemption Limit (optional)', bad: '1,000', good: '1000', confirm: 'Create Coupon',
      message: 'Total Redemption Limit: enter a whole number', sends: {'totalLimit': 1000}),
  Form('coupon discount cap', () => const AdminCouponsView(),
      open: [find.textContaining('Create Coupon'), 'Flat (Paise/\u20b9)', find.text('Percentage (%)').last],
      fill: {'Coupon Code (e.g. FESTIVE200)': 'DIWALI', 'Percentage (e.g. 10 = 10%)': '10', 'Audit Reason (Required)': 'Festival'},
      box: 'Max Discount Cap in Paise (e.g. 10000 = \u20b9100)', bad: '10O', good: '10000', confirm: 'Create Coupon',
      message: 'Max Discount Cap: enter a whole number', sends: {'maxDiscountPaise': 10000}),
  Form('catalog edit commission', () => const AdminServicesCatalogView(), reopens: true,
      answers: {'GET /admin/services': ok([{'id': 's1', 'title': 'Tap fix', 'basePricePaise': 29900, 'durationMinutes': 30, 'isActive': true}])},
      open: [find.byTooltip('Edit Service Details'), 'Pricing'],
      box: 'Commission %', bad: '', good: '12', confirm: 'Save Changes',
      message: 'Commission (%): enter a number', sends: {'commissionPercent': 12}),
];

void main() {
  test('each create call goes to the route that exists, with the method it takes', () async {
    final repo = AdminRepository.instance;
    for (final (call, route) in <(Future<Object?> Function(), String)>[
      (() => repo.createContractVersion('c1', termsSummary: 'T'), 'PATCH /api/v1/admin/contracts/c1/version'),
      (() => repo.createPlatformRule(ruleName: 'N'), 'POST /api/v1/admin/rules'),
      (() => repo.createPrivacyRequest(customerId: 'cu'), 'POST /api/v1/admin/privacy/requests'),
      (() => repo.createFraudCase(entityId: 'w'), 'POST /api/v1/admin/fraud/cases'),
      (() => repo.createIncidentRecord(title: 'O'), 'POST /api/v1/admin/incidents/response-center'),
      (() => repo.submitIncidentPostmortem('i1', rootCause: 'D'), 'POST /api/v1/admin/incidents/response-center/i1/postmortem'),
    ]) {
      final api = FakeApi();
      await api.run(call);
      expect(api.writes.single.$1, route);
    }
  });

  test('a translation is sent one language at a time, as language and value', () async {
    final api = FakeApi();
    await api.run(() => AdminRepository.instance.addOrUpdateTranslationKey(key: 'home.title', defaultText: 'Home', translations: {'hi': 'Ghar'}));
    expect(api.writes.map((w) => w.$2), [
      {'key': 'home.title', 'language': 'en', 'value': 'Home'},
      {'key': 'home.title', 'language': 'hi', 'value': 'Ghar'},
    ]);
  });

  for (final ok_ in [true, false]) {
    testWidgets('Register Incident says registered only when it was ($ok_)', (tester) async {
      final api = FakeApi({if (!ok_) 'POST /response-center': refuse(403, 'FORBIDDEN', 'No')});
      await api.run(() async {
        await screen(tester, const AdminIncidentResponseView());
        await press(tester, find.byTooltip('Register Incident').evaluate().isEmpty ? find.text('Register Incident') : find.byTooltip('Register Incident'));
        await type(tester, 'Incident Title *', 'Outage');
        await press(tester, find.widgetWithText(ElevatedButton, 'Register Incident').last);
      });
      expect(api.writes.single.$1, 'POST /api/v1/admin/incidents/response-center');
      expect(api.writes.single.$2, {'title': 'Outage', 'severity': 'SEV2'});
      expect(find.text('Incident registered'), ok_ ? findsOneWidget : findsNothing);
      expect(find.text('Incident not registered'), ok_ ? findsNothing : findsOneWidget);
    });
  }

  testWidgets('a locale that has no route says it was not saved', (tester) async {
    final api = FakeApi({'POST /localization/locales': refuse(404, 'NOT_FOUND', 'Route not found')});
    await api.run(() async {
      await screen(tester, const AdminLocalizationView());
      await press(tester, find.text('Locales & Languages'));
      await press(tester, find.text('Add Locale'));
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)).at(0), 'ta');
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)).at(1), 'Tamil');
      await press(tester, find.text('Save Locale'));
    });
    expect(find.text('Locale not saved'), findsOneWidget);
  });

  testWidgets('a refused platform rule says it was not created', (tester) async {
    final api = FakeApi({'POST /admin/rules': refuse(403, 'FORBIDDEN', 'No')});
    await api.run(() async {
      await screen(tester, const AdminPlatformRulesStudioView());
      await press(tester, find.text('Define New Rule'));
      await type(tester, 'Rule Name', 'Night');
      await press(tester, find.text('Create Rule'));
    });
    expect(find.text('Platform rule not created'), findsOneWidget);
  });

  testWidgets('referral rewards keep their paise in the box and when saved', (tester) async {
    final api = FakeApi({'GET /referrals/program-config': ok({'referrerRewardPaise': 25050, 'refereeRewardPaise': 10000, 'minQualifyingAmountPaise': 49999})});
    await api.run(() async {
      await screen(tester, const AdminReferralGrowthView());
      await press(tester, find.text('Program Controls'));
      expect(find.text('250.50'), findsOneWidget);
      await press(tester, find.text('Save Program Settings'));
    });
    final sent = api.writes.single.$2 as Map;
    expect([sent['referrerRewardPaise'], sent['refereeRewardPaise'], sent['minQualifyingAmountPaise']], [25050, 10000, 49999]);
  });

  testWidgets('a referral save the server refuses is shown, not swallowed', (tester) async {
    final api = FakeApi({'PUT /referrals/program-config': (403, {'success': false, 'error': {'code': 'FORBIDDEN', 'message': 'No'}})});
    await api.run(() async {
      await screen(tester, const AdminReferralGrowthView());
      await press(tester, find.text('Program Controls'));
      await press(tester, find.text('Save Program Settings'));
    });
    expect(find.text('Referral settings were not saved. Please try again.'), findsOneWidget);
  });

  test('the fraud and rule lists are read where the server serves them', () async {
    final api = FakeApi();
    await api.run(() async {
      await AdminRepository.instance.fetchFraudCases();
      await AdminRepository.instance.fetchPlatformRules();
    });
    expect([for (final u in api.reads) u.path], ['/api/v1/admin/fraud/cases', '/api/v1/admin/rules']);
  });

  testWidgets('a fraud case is listed and its update sends what was entered', (tester) async {
    final api = FakeApi({
      'GET /fraud/cases': ok([
        {'caseId': 'fc_1', 'status': 'OPEN', 'riskSeverity': 'HIGH', 'entityName': 'Ravi'},
      ]),
    });
    await api.run(() async {
      await screen(tester, const AdminFraudCaseManagementView());
      expect(find.text('fc_1'), findsOneWidget);
      await AdminRepository.instance.updateFraudCase('fc_1', status: 'DISMISSED', assignedInvestigator: 'Asha', internalNotes: 'Checked');
    });
    expect(api.writes.single.$1, 'PATCH /api/v1/admin/fraud/cases/fc_1');
    expect(api.writes.single.$2, {'status': 'DISMISSED', 'assignedInvestigator': 'Asha', 'internalNotes': 'Checked'});
  });

  testWidgets('the payout threshold keeps its paise', (tester) async {
    final api = FakeApi({'GET /admin/settings': ok({'finance': {'minPayoutThresholdPaise': 50075}})});
    await api.run(() async {
      await screen(tester, const AdminPlatformSettingsView());
      await press(tester, find.byTooltip('Edit Parameters').at(1));
      expect(find.text('500.75'), findsOneWidget);
      await press(tester, find.text('Apply Financial Rules'));
    });
    expect(((api.writes.single.$2 as Map)['finance'] as Map)['minPayoutThresholdPaise'], 50075);
  });

  test('a create call with no prepared body sends what was entered, not {}', () async {
    final repo = AdminRepository.instance;
    final calls = <(Future<Object?> Function(), Map<String, Object>)>[
      (() => repo.createContract(title: 'AMC'), {'title': 'AMC'}),
      (() => repo.createContractVersion('c1', termsSummary: 'New terms'), {'termsSummary': 'New terms'}),
      (() => repo.createFraudCase(entityId: 'w1', riskSeverity: 'HIGH'), {'entityId': 'w1', 'riskSeverity': 'HIGH'}),
      (() => repo.createIncidentRecord(title: 'Outage', severity: 'P1'), {'title': 'Outage', 'severity': 'P1'}),
      (() => repo.publishIncidentCommunication('i1', message: 'Fixed'), {'message': 'Fixed'}),
      (() => repo.submitIncidentPostmortem('i1', rootCause: 'Disk'), {'rootCause': 'Disk'}),
      (() => repo.addOrUpdateLocale(code: 'hi', isActive: false), {'code': 'hi', 'isActive': false}),
      (() => repo.createPlatformRule(ruleName: 'Night', priority: 2), {'ruleName': 'Night', 'priority': 2}),
      (() => repo.createPrivacyRequest(customerId: 'cu1', requestType: 'ERASURE'), {'customerId': 'cu1', 'requestType': 'ERASURE'}),
    ];
    for (final (call, body) in calls) {
      final api = FakeApi();
      await api.run(call);
      expect(api.writes.single.$2, body);
    }
  });

  for (final f in forms) {
    testWidgets('${f.name}: "${f.bad}" is refused, a number is sent as typed', (tester) async {
      // Some of these screens overflow their header at any width; that is not what is tested here
      final report = FlutterError.onError!;
      FlutterError.onError = (d) => d.exceptionAsString().contains('overflowed') ? null : report(d);
      addTearDown(() => FlutterError.onError = report);
      final api = FakeApi(f.answers);
      await api.run(() async {
        await screen(tester, f.view());
        // Wide enough for the partner portal header, whose button is otherwise clipped away in test fonts
        tester.view.physicalSize = const Size(4200, 1400);
        await tester.pumpAndSettle();
        Future<void> fill(String value) async {
          for (final step in f.open) {
            await press(tester, _finder(step));
          }
          for (final e in f.fill.entries) {
            await type(tester, e.key, e.value);
          }
          await type(tester, f.box, value);
        }

        await fill(f.bad);
        await press(tester, find.text(f.confirm).last);
        expect(api.writes, isEmpty);
        expect(find.text(f.message), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        if (f.reopens) {
          await fill(f.good);
        } else {
          await type(tester, f.box, f.good);
        }
        await press(tester, find.text(f.confirm).last);
      });
      FlutterError.onError = report;
      final sent = api.writes.single.$2 as Map;
      for (final e in f.sends.entries) {
        expect(sent, containsPair(e.key, e.value));
      }
    });
  }

  testWidgets('a blank optional compensation is sent as none', (tester) async {
    final api = FakeApi({'GET /support-safety/disputes': ok([{'id': 'd1', 'status': 'OPEN'}])});
    await api.run(() async {
      await screen(tester, const AdminSupportSafetyView());
      await press(tester, find.text('Disputes & Claims'));
      await press(tester, find.byTooltip('Resolve Dispute'));
      await type(tester, 'Compensation (Rs)', '');
      await press(tester, find.text('Confirm Resolution'));
    });
    expect(api.writes.single.$2, containsPair('compensationPaise', 0));
  });

  testWidgets('a new service with a mistyped commission is not saved as 15%', (tester) async {
    final api = FakeApi({'GET /admin/categories': ok([{'id': 'cat1', 'name': 'Plumbing'}])});
    await api.run(() async {
      await screen(tester, const AdminServicesCatalogView());
      await press(tester, find.text('New Service'));
      await type(tester, 'Service Title *', 'Tap fix');
      await type(tester, 'Base Price (Rs) *', '299');
      await type(tester, 'Commission %', '1o');
      await press(tester, find.textContaining('Create').last);
    });
    expect(api.writes, isEmpty);
    expect(find.text('Commission must be a number, 0 or more.'), findsOneWidget);
  });
}
