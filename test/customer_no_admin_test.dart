import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The customer apps carry no way into the admin console: no menu entry, no import of admin code.
void main() {
  test('customer code has no admin entry points', () {
    final offenders = <String>[];
    for (final dir in ['lib/features/customer_web', 'lib/features/customer', 'lib/features/profile', 'lib/features/booking', 'lib/features/home', 'lib/features/cart']) {
      for (final f in Directory(dir).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        final src = f.readAsStringSync();
        if (RegExp(r"admin_mode|AdminShell|features/admin/").hasMatch(src)) offenders.add(f.path);
      }
    }
    for (final entry in ['lib/main.dart', 'lib/customer_web_main.dart']) {
      if (File(entry).readAsStringSync().contains('features/admin/')) offenders.add(entry);
    }
    expect(offenders, isEmpty);
  });
}
