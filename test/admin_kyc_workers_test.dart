import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_kyc_review_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_workers_view.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AdminKycReviewView renders documents queue with action buttons', (tester) async {
    final sampleDocs = [
      {
        'id': 'kyc-doc-101',
        'workerId': 'wrk-1234-uuid',
        'documentType': 'AADHAAR_CARD',
        'documentNumber': '••••••••1234',
        'verificationStatus': 'PENDING',
        'createdAt': DateTime.now().toIso8601String(),
      },
      {
        'id': 'kyc-doc-102',
        'workerId': 'wrk-5678-uuid',
        'documentType': 'PAN_CARD',
        'documentNumber': '••••••••5678',
        'verificationStatus': 'VERIFIED',
        'createdAt': DateTime.now().toIso8601String(),
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: AdminKycReviewView(initialDocs: sampleDocs),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AADHAAR CARD'), findsOneWidget);
    expect(find.text('PAN CARD'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);
    expect(find.text('Document: ••••••••1234'), findsOneWidget);
  });

  testWidgets('AdminWorkersView renders technician directory and status filters', (tester) async {
    final sampleWorkers = [
      {
        'id': 'wrk-01',
        'fullName': 'Ramesh Sharma',
        'verificationStatus': 'VERIFIED',
        'isOnline': true,
        'ratingAvg': 4.9,
        'totalJobs': 84,
      },
      {
        'id': 'wrk-02',
        'fullName': 'Vikram Singh',
        'verificationStatus': 'SUSPENDED',
        'isOnline': false,
        'ratingAvg': 4.2,
        'totalJobs': 23,
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: AdminWorkersView(initialWorkers: sampleWorkers),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ramesh Sharma'), findsOneWidget);
    expect(find.text('Vikram Singh'), findsOneWidget);
    expect(find.text('ONLINE'), findsOneWidget);
    expect(find.text('OFFLINE'), findsOneWidget);
    expect(find.text('Suspend'), findsOneWidget);
    expect(find.text('Reactivate'), findsOneWidget);
  });

  // At 360px the buttons left the text one letter wide, with Approve off the screen
  testWidgets('KYC card is readable on a phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(288, 900)); // 360px minus the admin rail
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: AdminKycReviewView(initialDocs: [
          {'id': 'd1', 'workerId': '01e868ca-a40c-428c-9a19-2b0e92e56005', 'documentType': 'VOTER_ID', 'documentNumber': '6135', 'verificationStatus': 'PENDING'},
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.text('Document: 6135')).height, lessThan(60));
    final approve = find.widgetWithText(ElevatedButton, 'Approve');
    expect(tester.getRect(approve).right, lessThanOrEqualTo(288));
  });
}
