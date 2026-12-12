import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_cash_collection_view.dart';

class _CashRepo implements AdminRepository {
  final settles = <Map<String, dynamic>>[];
  bool failNext = false;

  @override
  Future<Map<String, dynamic>?> fetchCashCollectionSummary() async => {
        'totalCollectedPaise': 614774,
        'totalSettledPaise': 0,
        'totalCashInHandPaise': 614774,
        'atRiskWorkersCount': 1,
      };

  @override
  Future<List<Map<String, dynamic>>> fetchCashCollectionWorkers({String? search}) async => [
        {
          'workerId': '0bd42d28-ac71-4fc5-95a3-ef379da46b4e',
          'workerName': 'Ramesh Sharma',
          'phone': '+919999000002',
          'totalCollectedPaise': 614774,
          'cashInHandPaise': 614774,
          'collectionsCount': 7,
          'isAboveRiskLimit': true,
        }
      ];

  @override
  Future<Map<String, dynamic>?> settleCashCollection(Map<String, dynamic> body) async {
    settles.add(body);
    if (failNext) {
      failNext = false;
      throw Exception('network');
    }
    return {'id': 's1'};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  // The Money Hub cash tab showed hardcoded buckets and a squeezed worker row at 360px, and
  // the real view asked for the amount in paise and swallowed failures.
  testWidgets('cash view at phone width: live totals, rupee amount, one key per settlement', (tester) async {
    await tester.binding.setSurfaceSize(const Size(288, 900)); // 360px minus the admin rail
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repo = _CashRepo();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminCashCollectionView(repository: repo))));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('₹6147.74'), findsWidgets);
    expect(tester.getSize(find.text('Ramesh Sharma')).height, lessThan(60));

    await tester.tap(find.byKey(const Key('settle_0bd42d28-ac71-4fc5-95a3-ef379da46b4e')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '6147.74'), findsOneWidget); // prefilled in rupees

    // No reason: refused on screen, nothing sent
    await tester.tap(find.text('Confirm Settle'));
    await tester.pumpAndSettle();
    expect(find.text('An audit reason is required.'), findsOneWidget);
    expect(repo.settles, isEmpty);

    // More than in hand: refused
    await tester.enterText(find.byKey(const Key('settle_amount')), '7000');
    await tester.enterText(find.byKey(const Key('settle_reason')), 'Deposited at office');
    await tester.tap(find.text('Confirm Settle'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter an amount between'), findsOneWidget);
    expect(repo.settles, isEmpty);

    // A failure is shown, and the retry reuses the same idempotency key
    await tester.enterText(find.byKey(const Key('settle_amount')), '706.82');
    repo.failNext = true;
    await tester.tap(find.text('Confirm Settle'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Settlement failed'), findsOneWidget);
    await tester.tap(find.text('Confirm Settle'));
    await tester.pumpAndSettle();

    expect(repo.settles, hasLength(2));
    expect(repo.settles.last['amountPaise'], 70682);
    expect(repo.settles.last['idempotencyKey'], repo.settles.first['idempotencyKey']);
    expect(find.text('Confirm Settle'), findsNothing);
  });
}
