import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_reviews_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_profile_view.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';

void main() {
  testWidgets('WorkerReviewsScreen renders overview score card and recent reviews list', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WorkerReviewsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Customer Ratings & Feedback'), findsOneWidget);
    expect(find.textContaining('total reviews'), findsOneWidget);
    expect(find.textContaining('Recent Customer Reviews'), findsOneWidget);
  });

  testWidgets('WorkerProfileView renders navigation entry for Ratings & Reviews', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: WorkerProfileView(onLogout: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ratings & Reviews'), findsOneWidget);
  });
}
