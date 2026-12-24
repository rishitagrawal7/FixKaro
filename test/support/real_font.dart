import 'dart:io';

import 'package:flutter/services.dart';

/// Tests draw text in a font where every letter is a wide square, which makes rows look too long.
/// Loads Roboto from the Flutter SDK so widths are real.
Future<void> loadRealFont() async {
  final fonts = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final file in Directory(fonts).listSync().whereType<File>()) {
    if (RegExp(r'roboto-(regular|medium|bold)\.ttf$').hasMatch(file.path.toLowerCase())) {
      loader.addFont(file.readAsBytes().then(ByteData.sublistView));
    }
  }
  await loader.load();
}

/// Devanagari under the first name in the app theme's fallback list, as a phone would supply it.
Future<void> loadDevanagariFont(File font) async {
  final loader = FontLoader('Noto Sans Devanagari')..addFont(font.readAsBytes().then(ByteData.sublistView));
  await loader.load();
}
