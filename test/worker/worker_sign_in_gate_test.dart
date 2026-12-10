import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_login_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_main_navigation.dart';
import 'package:fixkaro_app/worker_main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A worker who has not signed in sees sign-in, never an empty dashboard.
void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
  });

  testWidgets('opens on sign-in without a session', (tester) async {
    WorkerRepository.instance.isLoggedInNotifier.value = false;
    await tester.pumpWidget(const WorkerApp());
    await tester.pump();
    expect(find.byType(WorkerLoginScreen), findsOneWidget);
    expect(find.byType(WorkerMainNavigation), findsNothing);
  });
}
