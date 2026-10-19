import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_demand_heatmap_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_peak_pay_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_referrals_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_insurance_claims_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_benefits_hub_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_training_academy_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_career_ranks_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_community_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Worker 8 New Partner Features - Repository & Unit Tests', () {
    test('1. Demand Heatmap returns opportunity hotspots and earning ranges', () async {
      final repo = WorkerRepository.instance;
      final data = await repo.fetchDemandHeatmap();

      expect(data['hotspots'], isA<List>());
      final hotspots = data['hotspots'] as List;
      expect(hotspots.isNotEmpty, isTrue);

      final firstHotspot = hotspots.first as Map<String, dynamic>;
      expect(firstHotspot.containsKey('zoneName'), isTrue);
      expect(firstHotspot.containsKey('demandLevel'), isTrue);
      expect(firstHotspot.containsKey('demandMultiplier'), isTrue);
      expect(firstHotspot.containsKey('expectedHourlyEarningsRupees'), isTrue);
    });

    test('2. Peak Pay / Surge returns zones, multipliers and job surge bonuses', () async {
      final repo = WorkerRepository.instance;
      final zonesData = await repo.fetchPeakPayZones();

      expect(zonesData['rules'], isA<List>());
      final rules = zonesData['rules'] as List;
      expect(rules.isNotEmpty, isTrue);

      final jobSurge = await repo.fetchJobPeakPay('job-test-123');
      expect(jobSurge.containsKey('hasPeakPay'), isTrue);
      expect(jobSurge.containsKey('surgeBonusRupees'), isTrue);
      expect(jobSurge.containsKey('multiplier'), isTrue);
      expect(jobSurge.containsKey('surgeReason'), isTrue);
    });

    test('3. Worker Referrals returns code, link, qualification progress, and claims rewards', () async {
      final repo = WorkerRepository.instance;
      final refData = await repo.fetchEnhancedReferrals();

      expect(refData['code'], isNotNull);
      expect(refData['referralLink'], contains('fixkaro.in/join-partner'));
      expect(refData['totalInvited'], isNotNull);

      final claimRes = await repo.claimReferralReward();
      expect(claimRes['success'], isTrue);
    });

    test('4. Insurance & Claims Center returns active policy and creates verified claims', () async {
      final repo = WorkerRepository.instance;
      final policyData = await repo.fetchInsurancePolicy();

      expect(policyData['policy'], isA<Map<String, dynamic>>());
      final policy = policyData['policy'] as Map<String, dynamic>;
      expect(policy['policyNumber'], isNotNull);
      expect(policy['coverageBreakdown'], isA<List>());

      final claimRes = await repo.createInsuranceClaim(
        claimType: 'ON_DUTY_ACCIDENT',
        incidentDate: '2026-10-09',
        description: 'Minor tool mishap on site while servicing compressor',
        hospitalOrVendorName: 'Metro Hardware & Electricals',
        requestedAmountRupees: 5000,
      );

      expect(claimRes, isTrue);

      final claimsList = await repo.fetchInsuranceClaims();
      expect(claimsList, isA<List>());
      expect(claimsList.isNotEmpty, isTrue);
    });

    test('5. Benefits Hub returns multi-category welfare benefits and partner discounts', () async {
      final repo = WorkerRepository.instance;
      final benefits = await repo.fetchBenefitsHub();

      expect(benefits, isA<List<Map<String, dynamic>>>());
      expect(benefits.isNotEmpty, isTrue);

      final categories = benefits.map((e) => e['category']).toSet();
      expect(categories.contains('HEALTHCARE'), isTrue);
      expect(categories.contains('EQUIPMENT'), isTrue);
      expect(categories.contains('INSURANCE'), isTrue);
    });

    test('6. Training Academy returns courses, course details and verifies quizzes', () async {
      final repo = WorkerRepository.instance;
      final courses = await repo.fetchAcademyCourses();

      expect(courses, isA<List<Map<String, dynamic>>>());
      expect(courses.isNotEmpty, isTrue);

      final courseId = courses.first['id'] as String;
      final quizResult = await repo.submitAcademyQuiz(courseId, [0, 1]);
      expect(quizResult.containsKey('passed'), isTrue);
      expect(quizResult.containsKey('scorePercent'), isTrue);
    });

    test('7. Career Ranks returns rank progression, tiers, requirements and tier perks', () async {
      final repo = WorkerRepository.instance;
      final ranksData = await repo.fetchCareerRanks();

      expect(ranksData['currentRank'], isNotNull);
      expect(ranksData['nextRequirements'], isA<List>());
      expect(ranksData['rankPerks'], isA<List>());
    });

    test('8. Worker Community returns announcements, reacts safely without customer PII', () async {
      final repo = WorkerRepository.instance;
      final posts = await repo.fetchCommunityFeed();

      expect(posts, isA<List<Map<String, dynamic>>>());
      expect(posts.isNotEmpty, isTrue);

      // Verify no PII
      for (final post in posts) {
        final content = post['content'].toString();
        expect(content.contains('@customer'), isFalse);
        expect(content.contains('customer_phone'), isFalse);
      }

      final postId = posts.first['id'] as String;
      final reactRes = await repo.reactCommunityPost(postId, 'LIKE');
      expect(reactRes, isTrue);

      final readRes = await repo.markCommunityPostRead(postId);
      expect(readRes, isTrue);
    });
  });

  group('Worker 8 New Partner Features - UI Widget Rendering Tests', () {
    testWidgets('Renders WorkerDemandHeatmapScreen correctly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerDemandHeatmapScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Demand Heatmap & Hotspots'), findsOneWidget);
    });

    testWidgets('Renders WorkerPeakPayScreen correctly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerPeakPayScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Peak Pay & Surge Zones'), findsOneWidget);
    });

    testWidgets('Renders WorkerReferralsScreen with link & progress correctly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerReferralsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Partner Referral Program'), findsOneWidget);
    });

    testWidgets('Renders WorkerInsuranceClaimsScreen correctly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerInsuranceClaimsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Insurance & Claims Center'), findsOneWidget);
    });

    testWidgets('Renders WorkerBenefitsHubScreen correctly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerBenefitsHubScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Partner Benefits Hub'), findsOneWidget);
      expect(find.text('All Perks'), findsOneWidget);
    });

    testWidgets('Renders WorkerTrainingAcademyScreen correctly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerTrainingAcademyScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('FixKaro Training Academy'), findsOneWidget);
    });

    testWidgets('Renders WorkerCareerRanksScreen correctly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerCareerRanksScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Career Ranks & Badges'), findsOneWidget);
    });

    testWidgets('Renders WorkerCommunityScreen correctly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerCommunityScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Partner Community & Hub'), findsOneWidget);
    });
  });
}
