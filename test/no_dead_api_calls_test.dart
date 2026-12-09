import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every API path the customer and worker apps call has a route on the backend, so a removed
/// feature cannot leave a button that only ever fails.
void main() {
  test('no app calls an API the backend does not have', () {
    final server = <String>{};
    final route = RegExp(r'''(?:fastify|app)\.(?:get|post|put|patch|delete)(?:<[^>]*>)?\(\s*['`]([^'`]+)['`]''');
    for (final file in Directory('backend/src').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.ts')) continue;
      for (final m in route.allMatches(file.readAsStringSync())) {
        server.add(m.group(1)!.replaceAll(RegExp(r':\w+'), '*').replaceAll(RegExp(r'/$'), ''));
      }
    }
    expect(server.length, greaterThan(100));

    bool known(String path) {
      final a = path.split('/');
      return server.any((s) {
        final b = s.split('/');
        if (b.last == '*' && a.length >= b.length - 1) {
          for (var i = 0; i < b.length - 1; i++) {
            if (a[i] != b[i] && a[i] != '*' && b[i] != '*') return false;
          }
          return a.length >= b.length;
        }
        if (a.length != b.length) return false;
        for (var i = 0; i < a.length; i++) {
          if (a[i] != b[i] && a[i] != '*' && b[i] != '*') return false;
        }
        return true;
      });
    }

    final called = RegExp(r'''['"](?:\$baseUrl|\$\{[^}]*baseUrl[^}]*\})?(/api/v1/[^'"]+)['"]''');
    final missing = <String>{};
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final path = file.path.replaceAll(r'\', '/');
      if (!path.endsWith('.dart') || path.contains('/admin/')) continue;
      for (final m in called.allMatches(file.readAsStringSync())) {
        final api = m.group(1)!
            .replaceAll(RegExp(r'\$\{[^}]*\}|\$\w+'), '*')
            .split('?')
            .first
            .replaceAll(RegExp(r'/$'), '');
        if (!known(api)) missing.add('$api ($path)');
      }
    }
    expect(missing, isEmpty);
  });
}
