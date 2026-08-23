import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/presentation/map_location_picker_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/address_form_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Map Location & Pin Selection Tests', () {
    testWidgets('MapLocationPickerScreen renders visual map area and confirm button', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: MapLocationPickerScreen(
            initialLatitude: 28.6139,
            initialLongitude: 77.2090,
            initialCity: 'New Delhi',
            initialPincode: '110001',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Set Service Location'), findsOneWidget);
      expect(find.text('Confirm Service Location'), findsOneWidget);
      expect(find.byIcon(Icons.location_pin), findsOneWidget);
      expect(find.byIcon(Icons.my_location_rounded), findsOneWidget);
      expect(find.text('Drag map to position pin on your doorstep'), findsOneWidget);
    });

    testWidgets('AddressFormSheet renders Pick on Map button and opens map picker', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AddressFormSheet(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pick on Map'), findsOneWidget);
      expect(find.text('Use Current GPS'), findsOneWidget);

      await tester.tap(find.text('Pick on Map'));
      await tester.pumpAndSettle();

      expect(find.text('Set Service Location'), findsOneWidget);
      expect(find.text('Confirm Service Location'), findsOneWidget);
    });
  });
}
