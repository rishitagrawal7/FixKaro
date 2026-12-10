import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/services/app_config_service.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_content_manager_view.dart';

void main() {
  group('Batch 1: App Config Service & Editor Tests', () {
    test('AppConfigService initial offline fallback and feature toggles evaluate correctly', () {
      final service = AppConfigService.instance;
      service.configNotifier.value = Map<String, dynamic>.from(AppConfigService.defaultCustomerConfig);

      expect(service.isFeatureEnabled('expressDelivery'), isTrue);
      expect(service.supportContacts['phone'], '');
      expect(service.homeSections.length, greaterThanOrEqualTo(2));
      expect(service.faqs.length, greaterThanOrEqualTo(2));
      expect(service.staticPages.containsKey('about'), isTrue);
      expect(service.uiStrings.containsKey('tagline'), isTrue);
      expect(service.isForceUpdateRequiredNotifier.value, isFalse);
    });

    testWidgets('AdminContentManagerView renders app switcher and tabs', (tester) async {
      tester.view.physicalSize = const Size(1800, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminContentManagerView(
              initialDraft: Map<String, dynamic>.from(AppConfigService.defaultCustomerConfig),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AdminContentManagerView), findsOneWidget);
      expect(find.text('Customer App'), findsOneWidget);
      expect(find.text('Add Banner'), findsWidgets);
    });
  });
}
