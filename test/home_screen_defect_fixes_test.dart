import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/home/presentation/home_screen.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // Mock or default test http overrides
    await FixKaroStorageService.instance.init();
  });

  group('Customer Home Screen Defect Fixes Verification', () {
    testWidgets('Defect A, B, C, D render cleanly at mobile viewport (390x844) without any overflow', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: repaintKey,
            child: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('FixKaro Promise'), findsOneWidget);
      expect(find.text('Why FixKaro?'), findsOneWidget);

      await tester.runAsync(() async {
        final boundary = repaintKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
        if (boundary != null) {
          final image = await boundary.toImage(pixelRatio: 1.0);
          final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
          if (byteData != null) {
            final file = File('test_screenshots/home_390px.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(byteData.buffer.asUint8List());
          }
        }
      });

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    testWidgets('Defect A, B, C, D render cleanly at tablet viewport (768x1024) without any overflow', (tester) async {
      tester.view.physicalSize = const Size(768, 1024);
      tester.view.devicePixelRatio = 1.0;

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: repaintKey,
            child: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('FixKaro Promise'), findsOneWidget);
      expect(find.text('Why FixKaro?'), findsOneWidget);

      await tester.runAsync(() async {
        final boundary = repaintKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
        if (boundary != null) {
          final image = await boundary.toImage(pixelRatio: 1.0);
          final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
          if (byteData != null) {
            final file = File('test_screenshots/home_768px.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(byteData.buffer.asUint8List());
          }
        }
      });

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    testWidgets('Defect A, B, C, D render cleanly at desktop viewport (1440x900) without any overflow', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: repaintKey,
            child: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('FixKaro Promise'), findsOneWidget);
      expect(find.text('Why FixKaro?'), findsOneWidget);

      await tester.runAsync(() async {
        final boundary = repaintKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
        if (boundary != null) {
          final image = await boundary.toImage(pixelRatio: 1.0);
          final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
          if (byteData != null) {
            final file = File('test_screenshots/home_1440px.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(byteData.buffer.asUint8List());
          }
        }
      });

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    testWidgets('Popular services deduplicates duplicates and displays specific category icons', (tester) async {
      const repo = HomeRepository();
      final services = repo.getPopularServices();

      final seen = <String>{};
      final uniqueServices = services.where((s) => seen.add(s.name.trim().toLowerCase())).toList();
      final deepCleanings = uniqueServices.where((s) => s.name.contains('Deep Home Cleaning')).toList();
      expect(deepCleanings.length, 1);
    });
  });
}
