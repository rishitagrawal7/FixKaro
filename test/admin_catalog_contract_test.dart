import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/data/admin_base_repository.dart';

class _CatalogFixtureParser extends AdminBaseRepository {}

void main() {
  late Map<String, dynamic> fixture;

  setUpAll(() {
    fixture = jsonDecode(
      File('test/fixtures/admin_catalog_categories_response.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>;
  });

  test('parses the captured category list returned by ApiClient', () {
    final parser = _CatalogFixtureParser();
    final categories = parser.unwrapList(fixture['data']);

    expect(fixture['success'], isTrue);
    expect(categories, isNotEmpty);
    expect(categories.first['id'], isA<String>());
    expect(categories.first['name'], isA<String>());
    expect(categories.first['slug'], isA<String>());
    expect(categories.first['sortOrder'], isA<int>());
    expect(categories.first['description'], anyOf(isNull, isA<String>()));
  });
}
