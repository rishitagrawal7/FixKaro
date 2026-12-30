// Cheap phone, patchy 3G: what runs in the background, what is built and what is left on disk.
import 'dart:async';
import 'dart:io';

import 'package:fixkaro_app/core/utils/visible_poller.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/widgets/admin_report_table.dart';
import 'package:fixkaro_app/features/booking/presentation/active_booking_tracking_screen.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_dashboard_view.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_tasks_view.dart';
import 'package:fixkaro_app/features/worker/services/worker_photo_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import 'support/fake_backend.dart';

void main() {
  group('VisiblePoller', () {
    Future<void> lifecycle(WidgetTester tester, List<AppLifecycleState> states) async {
      for (final s in states) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump();
    }

    testWidgets('nothing runs in the background; one poll at once on return', (tester) async {
      var polls = 0;
      final poller = VisiblePoller(interval: () => const Duration(seconds: 10), onPoll: () async => polls++)..start();
      await tester.pump(const Duration(seconds: 10));
      expect(polls, 1);

      await lifecycle(tester, [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
      await tester.pump(const Duration(minutes: 10));
      expect(polls, 1);

      await lifecycle(tester, [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);
      expect(polls, 2);
      poller.stop();
    });

    testWidgets('a slow network never stacks requests', (tester) async {
      var polls = 0;
      final slow = Completer<void>();
      final poller = VisiblePoller(
        interval: () => const Duration(seconds: 2),
        onPoll: () {
          polls++;
          return slow.future;
        },
      )..start();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 30));
      await lifecycle(tester, [AppLifecycleState.inactive, AppLifecycleState.hidden]);
      await lifecycle(tester, [AppLifecycleState.inactive, AppLifecycleState.resumed]);
      expect(polls, 1);
      poller.stop();
      slow.complete();
    });

    testWidgets('a screen under a full page is skipped, under a dialog is not', (tester) async {
      var polls = 0;
      await tester.pumpWidget(MaterialApp(home: _Polling(onPoll: () async => polls++)));
      final context = tester.element(find.byType(_Polling));
      unawaited(showDialog<void>(context: context, builder: (_) => const Text('dialog')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 10));
      expect(polls, 1);

      Navigator.of(context).pop();
      unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const Scaffold())));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 30));
      expect(polls, 1);

      // Back: the missed poll runs at once, not one interval later
      Navigator.of(context).pop();
      await tester.pumpAndSettle();
      expect(polls, 2);
    });
  });

  testWidgets('a 500-row admin table builds one page of rows', (tester) async {
    var built = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: AdminReportTable(
            columns: const [DataColumn(label: Text('Row'))],
            rows: [
              for (var i = 0; i < 500; i++)
                DataRow(cells: [DataCell(Builder(builder: (_) {
                  built++;
                  return Text('row $i');
                }))]),
            ],
          ),
        ),
      ),
    ));
    expect(built, AdminReportTable.pageSize);
    await tester.ensureVisible(find.byKey(const Key('admin_pager_next')));
    await tester.tap(find.byKey(const Key('admin_pager_next')));
    await tester.pump();
    expect(find.text('row 50'), findsOneWidget);
    expect(find.text('row 0'), findsNothing);
  });

  testWidgets('worker dashboard: a countdown tick rebuilds the offer card, not the dashboard', (tester) async {
    final repo = WorkerRepository.instance;
    final before = repo.tasksNotifier.value;
    addTearDown(() => repo.tasksNotifier.value = before);
    repo.tasksNotifier.value = [_task(0, expiresAt: DateTime.now().add(const Duration(minutes: 5)))];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: WorkerDashboardView(onNavigateToTab: (_) {}))));
    await tester.pump(const Duration(seconds: 1));

    final rebuilt = await _rebuilds(tester, () async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
    });

    expect(rebuilt['WorkerDashboardView'] ?? 0, 0);
    expect(rebuilt['_UrgentTaskCard'], 5);
  });

  testWidgets('booking tracking: polls that bring nothing new rebuild nothing', (tester) async {
    final server = FakeBackend();
    // A live job: the server sends the start code on every read
    final booking = server.addBooking(assigned: true, status: 'ASSIGNED');
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: ActiveBookingTrackingScreen(bookingId: booking.id)));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(seconds: 1)); // first read and first poll
      }
      final polled = server.calls.length;
      final repo = BookingRepository.instance;
      expect(repo.bookingsNotifier.value.map((b) => b.id), contains(booking.id));
      var notified = 0;
      void count() => notified++;
      repo.bookingsNotifier.addListener(count);

      final rebuilt = await _rebuilds(tester, () async {
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
      });

      expect(server.calls.length, greaterThan(polled)); // it did keep asking
      expect(notified, 0);
      // Scaffold is inside the screen's booking builder
      expect(rebuilt['Scaffold'] ?? 0, 0);

      // and news still gets through
      booking.status = 'ON_THE_WAY';
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(notified, 1);
      repo.bookingsNotifier.removeListener(count);
      await tester.pumpWidget(const SizedBox());
    }, server.client);
  });

  testWidgets('500 jobs: only the rows on screen are built', (tester) async {
    final repo = WorkerRepository.instance;
    final before = repo.tasksNotifier.value;
    addTearDown(() => repo.tasksNotifier.value = before);
    repo.tasksNotifier.value = [for (var i = 0; i < 500; i++) _task(i)];
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: WorkerTasksView())));
    await tester.pump();

    final built = find.textContaining('FK-PERF-', skipOffstage: false).evaluate().length;
    expect(built, greaterThan(0));
    expect(built, lessThan(20));
  });

  test('the compressed temporary copy is deleted after it is read', () async {
    final dir = await Directory.systemTemp.createTemp('fk_perf');
    final original = File('${dir.path}/id.jpg')..writeAsBytesSync(List.filled(900 * 1024, 1));
    final qualities = <int>[];
    WorkerPhotoService.compressOverride = (file, quality) async {
      qualities.add(quality);
      return (await file.readAsBytes()).sublist(0, 100);
    };
    addTearDown(() async {
      WorkerPhotoService.compressOverride = null;
      await dir.delete(recursive: true);
    });

    final bytes = await WorkerPhotoService.bytesForUpload(XFile(original.path), kind: 'kyc');

    expect(bytes.length, 100);
    expect(qualities, [80]); // documents start sharper than other photos (75)
    expect(dir.listSync().map((f) => f.uri.pathSegments.last), ['id.jpg']);
  });
}

/// How often each widget type was rebuilt while [action] ran.
Future<Map<String, int>> _rebuilds(WidgetTester tester, Future<void> Function() action) async {
  final counts = <String, int>{};
  debugOnRebuildDirtyWidget = (element, builtOnce) {
    counts.update('${element.widget.runtimeType}', (n) => n + 1, ifAbsent: () => 1);
  };
  try {
    await action();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return counts;
}

WorkerTask _task(int i, {DateTime? expiresAt}) => WorkerTask(
      id: 'perf-$i',
      taskNumber: 'FK-PERF-$i',
      title: 'Tap Repair',
      category: 'Plumbing',
      status: WorkerTaskStatus.pending,
      clientName: 'Test',
      clientPhone: '',
      address: 'Lashkar',
      city: 'Gwalior',
      pincode: '474001',
      scheduledDate: expiresAt == null ? DateTime.now().add(const Duration(days: 1)) : DateTime.now(),
      timeSlot: '10:00 AM',
      estimatedEarnings: 199,
      description: 'Fix tap',
      acceptanceExpiresAt: expiresAt,
    );

class _Polling extends StatefulWidget {
  const _Polling({required this.onPoll});
  final Future<void> Function() onPoll;

  @override
  State<_Polling> createState() => _PollingState();
}

class _PollingState extends State<_Polling> {
  late final VisiblePoller _poller = VisiblePoller(
    interval: () => const Duration(seconds: 10),
    isVisible: () => mounted && TickerMode.valuesOf(context).enabled,
    onPoll: widget.onPoll,
  );

  @override
  void initState() {
    super.initState();
    _poller.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) _poller.wake();
  }

  @override
  void dispose() {
    _poller.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const Scaffold();
}
