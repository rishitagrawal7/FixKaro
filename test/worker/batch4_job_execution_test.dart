import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/widgets/worker_masked_call_widget.dart';

void main() {
  WorkerTask buildTask({required WorkerTaskStatus status}) => WorkerTask(
        id: 'job-d1',
        taskNumber: 'FXK-D1',
        title: 'Plumbing Fix',
        category: 'Plumbing',
        description: 'Pipe leak repair',
        clientName: 'Suresh Verma',
        clientPhone: '+919876543210',
        address: 'Palasia',
        city: 'Indore',
        pincode: '452001',
        scheduledDate: DateTime.now(),
        timeSlot: '11:00 AM',
        estimatedEarnings: 450,
        status: status,
        cancellationFeePaise: 9900,
      );

  group('Batch 4 job execution gaps', () {
    testWidgets('WorkerMaskedCallWidget hides phone until active/onTheWay', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkerMaskedCallWidget(
              task: buildTask(status: WorkerTaskStatus.accepted),
              onCallPressed: () {},
            ),
          ),
        ),
      );
      expect(find.text('******3210'), findsOneWidget);
      expect(find.text('+919876543210'), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkerMaskedCallWidget(
              task: buildTask(status: WorkerTaskStatus.inProgress),
              onCallPressed: () {},
            ),
          ),
        ),
      );
      expect(find.text('+919876543210'), findsOneWidget);
    });

    testWidgets('QrImageView renders UPI payment QR code', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QrImageView(
              data: 'upi://pay?pa=fixkaro@upi&pn=FixKaro&am=450.00&cu=INR',
              size: 180,
            ),
          ),
        ),
      );
      expect(find.byType(QrImageView), findsOneWidget);
    });
  });
}
