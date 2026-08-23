import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:fixkaro_app/features/home/data/home_repository.dart';
import 'package:fixkaro_app/features/home/data/pin_code_service.dart';

void main() {
  group('PinCodeLookupService Tests', () {
    test('Validates PIN code format correctly', () {
      expect(PinCodeLookupService.isValidPinCode('600001'), isTrue);
      expect(PinCodeLookupService.isValidPinCode('110001'), isTrue);
      expect(PinCodeLookupService.isValidPinCode('400001'), isTrue);
      expect(PinCodeLookupService.isValidPinCode('60000'), isFalse); // 5 digits
      expect(PinCodeLookupService.isValidPinCode('6000011'), isFalse); // 7 digits
      expect(PinCodeLookupService.isValidPinCode('ABCDEF'), isFalse); // non-numeric
      expect(PinCodeLookupService.isValidPinCode('600 01'), isFalse);
    });

    test('Successfully resolves Chennai for PIN 600001', () async {
      final mockClient = MockClient((request) async {
        if (request.url.toString() == 'https://api.postalpincode.in/pincode/600001') {
          return http.Response('''
[
  {
    "Message": "Number of Post office(s) found: 2",
    "Status": "Success",
    "PostOffice": [
      {
        "Name": "Chennai G.P.O.",
        "District": "Chennai",
        "State": "Tamil Nadu",
        "Pincode": "600001"
      },
      {
        "Name": "Park Town",
        "District": "Chennai",
        "State": "Tamil Nadu",
        "Pincode": "600001"
      }
    ]
  }
]
''', 200);
        }
        return http.Response('Not Found', 404);
      });

      final service = PinCodeLookupService(httpClient: mockClient);
      final result = await service.lookupPinCode('600001');

      expect(result.status, PinCodeStatus.success);
      expect(result.city, 'Chennai');
      expect(result.state, 'Tamil Nadu');
      expect(result.localities.length, 2);
      expect(result.localities.first.name, 'Chennai G.P.O.');
    });

    test('Handles invalid 6-digit non-existent PIN code', () async {
      final mockClient = MockClient((request) async {
        return http.Response('''
[
  {
    "Message": "No records found",
    "Status": "Error",
    "PostOffice": null
  }
]
''', 200);
      });

      final service = PinCodeLookupService(httpClient: mockClient);
      final result = await service.lookupPinCode('999999');

      expect(result.status, PinCodeStatus.notFound);
      expect(result.errorMessage, contains('No valid postal record found'));
    });

    test('Handles network error during lookup', () async {
      final mockClient = MockClient((request) async {
        throw http.ClientException('Connection failed');
      });

      final service = PinCodeLookupService(httpClient: mockClient);
      final result = await service.lookupPinCode('600001');

      expect(result.status, PinCodeStatus.networkError);
      expect(result.errorMessage, contains('Unable to connect'));
    });
  });

  group('Service Search & Alias Keyword Matching Tests', () {
    const repository = HomeRepository();
    final services = repository.getPopularServices();

    List<PopularService> filterServices(String queryStr) {
      final query = queryStr.trim().toLowerCase();
      return services.where((s) {
        return query.isEmpty ||
            s.name.toLowerCase().contains(query) ||
            s.description.toLowerCase().contains(query) ||
            s.keywords.any((kw) =>
                kw.toLowerCase().contains(query) ||
                query.contains(kw.toLowerCase())) ||
            s.tags.any((t) => t.toLowerCase().contains(query));
      }).toList();
    }

    test('Search for plumber / plumbing / tap / pipe finds plumbing service', () {
      expect(filterServices('plumber').any((s) => s.id == 'tap-pipe'), isTrue);
      expect(filterServices('plumbing').any((s) => s.id == 'tap-pipe'), isTrue);
      expect(filterServices('pipe').any((s) => s.id == 'tap-pipe'), isTrue);
      expect(filterServices('tap').any((s) => s.id == 'tap-pipe'), isTrue);
    });

    test('Search for electrician / electrical / wiring finds electrical service', () {
      expect(filterServices('electrician').any((s) => s.id == 'fan-wiring'), isTrue);
      expect(filterServices('electrical').any((s) => s.id == 'fan-wiring'), isTrue);
      expect(filterServices('wiring').any((s) => s.id == 'fan-wiring'), isTrue);
    });

    test('Search for AC / air conditioner / cooling finds AC service', () {
      expect(filterServices('AC').any((s) => s.id == 'ac-service'), isTrue);
      expect(filterServices('air conditioner').any((s) => s.id == 'ac-service'), isTrue);
      expect(filterServices('cooling').any((s) => s.id == 'ac-service'), isTrue);
    });

    test('Search for carpenter / wood / furniture finds carpentry service', () {
      expect(filterServices('carpenter').any((s) => s.id == 'carpentry-fix'), isTrue);
      expect(filterServices('furniture').any((s) => s.id == 'carpentry-fix'), isTrue);
    });

    test('Search for non-existent keyword returns empty list', () {
      expect(filterServices('xyznonexistentquery').isEmpty, isTrue);
    });
  });
}
