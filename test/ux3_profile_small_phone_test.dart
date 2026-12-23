import 'dart:io';

import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/presentation/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Profile on a small phone (360x640) with the system font enlarged: nothing may overflow,
/// including the edit sheet while the keyboard is open.
void main() {
  // The test font draws every letter as a wide square; measure with the real one
  setUpAll(() async {
    final fonts = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    final loader = FontLoader('Roboto');
    for (final file in Directory(fonts).listSync().whereType<File>()) {
      if (RegExp(r'roboto-(regular|medium|bold)\.ttf$').hasMatch(file.path.toLowerCase())) {
        loader.addFont(file.readAsBytes().then(ByteData.sublistView));
      }
    }
    await loader.load();
  });

  Future<void> pumpProfile(WidgetTester tester, double scale, {double keyboard = 0}) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ProfileRepository.instance.isLoggedInNotifier.value = true;
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          viewInsets: EdgeInsets.only(bottom: keyboard),
        ),
        child: child!,
      ),
      home: const ProfileScreen(),
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('profile fits 360x640 at ${scale}x text', (tester) async {
      await pumpProfile(tester, scale);
      expect(tester.takeException(), isNull);
      // Scroll the whole page so every row is laid out and checked
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('edit profile sheet fits 360x640 with the keyboard open at ${scale}x text', (tester) async {
      await pumpProfile(tester, scale, keyboard: 300);
      final edit = find.byKey(const Key('profile_edit_button'));
      expect(edit, findsOneWidget);
      await tester.tap(edit);
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
