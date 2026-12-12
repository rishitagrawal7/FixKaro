import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/data/admin_bookings_center_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_center_view.dart';

class _Repo extends AdminBookingsCenterRepository {
  @override
  Future<List<Map<String, dynamic>>> fetchBookings({
    String? status,
    String? area,
    String? search,
    String? workerId,
    String? couponCode,
    String? paymentMode,
    String? source,
    String? slaState,
    bool hideTest = true,
    int page = 1,
    int limit = 20,
  }) async =>
      [
        {
          'id': 'bk_1',
          'bookingReference': 'FXK-2026-839355',
          'status': 'CONFIRMED',
          'totalRupees': '706.82',
          'customer': {'fullName': 'Priya Verma'},
          'sla': {'slaStatus': 'ON_TRACK'},
        }
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchPresets() async => [];

  final searches = <String?>[];
  @override
  Future<List<Map<String, dynamic>>> fetchEligibleWorkers(String bookingId, {String? search}) async {
    searches.add(search);
    return search == null
        ? [{'id': 'w_top', 'fullName': 'Top Ranked', 'reasonLabel': 'Online'}]
        : [{'id': 'w_rekha', 'fullName': 'Rekha Rare', 'reasonLabel': 'Offline'}];
  }
}

void main() {
  // At 360px the row's action buttons used to squeeze the booking reference
  // into one character per line, hiding Reassign far below the card.
  testWidgets('booking card at phone width keeps the reference on one line', (tester) async {
    await tester.binding.setSurfaceSize(const Size(288, 780)); // 360px minus the admin side rail
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminBookingsCenterView(repository: _Repo()))));
    await tester.pumpAndSettle();

    final ref = find.text('FXK-2026-839355');
    expect(ref, findsOneWidget);
    expect(tester.getSize(ref).height, lessThan(60)); // at most two lines (was one letter per line)
    expect(tester.takeException(), isNull);

    final reassign = find.byKey(const Key('reassign_bk_1'));
    expect(reassign, findsOneWidget);
    await tester.ensureVisible(reassign);
    // Was squashed to a 7px-tall tap target beside the reference
    expect(tester.getSize(reassign).height, greaterThanOrEqualTo(32));
  });

  // The dialog used to filter only the 50 workers it had loaded, so a capable worker ranked
  // lower could never be picked. Enter now asks the server.
  testWidgets('reassign search asks the server and offers the worker it finds', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repo = _Repo();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminBookingsCenterView(repository: repo))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reassign_bk_1')));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Search eligible KYC-approved workers'), 'rekha');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(repo.searches, [null, 'rekha']);

    await tester.tap(find.text('Select worker (no default)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rekha Rare'), findsWidgets);
    expect(find.textContaining('Top Ranked'), findsNothing);
  });
}
