import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class PinCodeLocality {
  const PinCodeLocality({
    required this.name,
    required this.district,
    required this.state,
    required this.pincode,
    this.branchType,
  });

  final String name;
  final String district;
  final String state;
  final String pincode;
  final String? branchType;

  factory PinCodeLocality.fromJson(Map<String, dynamic> json) {
    return PinCodeLocality(
      name: json['Name'] as String? ?? '',
      district: json['District'] as String? ?? json['Block'] as String? ?? '',
      state: json['State'] as String? ?? '',
      pincode: json['Pincode'] as String? ?? '',
      branchType: json['BranchType'] as String?,
    );
  }
}

enum PinCodeStatus {
  idle,
  loading,
  success,
  invalidFormat,
  notFound,
  networkError,
}

class PinCodeResult {
  const PinCodeResult({
    this.status = PinCodeStatus.idle,
    this.pincode,
    this.city,
    this.state,
    this.localities = const [],
    this.selectedLocality,
    this.errorMessage,
  });

  final PinCodeStatus status;
  final String? pincode;
  final String? city;
  final String? state;
  final List<PinCodeLocality> localities;
  final String? selectedLocality;
  final String? errorMessage;

  PinCodeResult copyWith({
    PinCodeStatus? status,
    String? pincode,
    String? city,
    String? state,
    List<PinCodeLocality>? localities,
    String? selectedLocality,
    String? errorMessage,
  }) {
    return PinCodeResult(
      status: status ?? this.status,
      pincode: pincode ?? this.pincode,
      city: city ?? this.city,
      state: state ?? this.state,
      localities: localities ?? this.localities,
      selectedLocality: selectedLocality ?? this.selectedLocality,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

class PinCodeLookupService {
  const PinCodeLookupService({http.Client? httpClient})
      : _client = httpClient;

  final http.Client? _client;

  static bool isValidPinCode(String input) {
    final cleaned = input.trim();
    return RegExp(r'^\d{6}$').hasMatch(cleaned);
  }

  Future<PinCodeResult> lookupPinCode(String pincodeInput) async {
    final cleanPin = pincodeInput.trim();

    if (!isValidPinCode(cleanPin)) {
      return const PinCodeResult(
        status: PinCodeStatus.invalidFormat,
        errorMessage: 'PIN code must be exactly 6 numeric digits.',
      );
    }

    final client = _client ?? http.Client();
    final url = Uri.parse('https://api.postalpincode.in/pincode/$cleanPin');

    try {
      final response = await client.get(url).timeout(
            const Duration(seconds: 10),
          );

      if (response.statusCode == 200) {
        final List<dynamic> bodyList = jsonDecode(response.body) as List<dynamic>;
        if (bodyList.isNotEmpty) {
          final Map<String, dynamic> firstElement =
              bodyList.first as Map<String, dynamic>;
          final String statusStr = firstElement['Status'] as String? ?? '';
          final rawPostOffices = firstElement['PostOffice'];

          if (statusStr.toLowerCase() == 'success' && rawPostOffices is List && rawPostOffices.isNotEmpty) {
            final localities = rawPostOffices
                .map((po) => PinCodeLocality.fromJson(po as Map<String, dynamic>))
                .toList();

            final firstLocality = localities.first;
            final resolvedCity = _normalizeCityName(
              firstLocality.district,
              firstLocality.state,
              firstLocality.name,
            );

            return PinCodeResult(
              status: PinCodeStatus.success,
              pincode: cleanPin,
              city: resolvedCity,
              state: firstLocality.state,
              localities: localities,
              selectedLocality: localities.length == 1 ? localities.first.name : null,
            );
          } else {
            return PinCodeResult(
              status: PinCodeStatus.notFound,
              pincode: cleanPin,
              errorMessage:
                  'No valid postal record found for PIN code $cleanPin. Please verify your PIN code.',
            );
          }
        }
      }

      return PinCodeResult(
        status: PinCodeStatus.networkError,
        pincode: cleanPin,
        errorMessage: 'Postal server error (${response.statusCode}). Please try again later.',
      );
    } catch (e) {
      debugPrint('PinCodeLookupService error: $e');
      return PinCodeResult(
        status: PinCodeStatus.networkError,
        pincode: cleanPin,
        errorMessage:
            'Unable to connect to postal database. Please check your network connection.',
      );
    } finally {
      if (_client == null) {
        client.close();
      }
    }
  }

  static String _normalizeCityName(String district, String state, String postOfficeName) {
    var city = district.trim();
    if (city.isEmpty) {
      city = postOfficeName.trim();
    }

    if (city.contains('Delhi') || city.contains('New Delhi')) {
      return 'Delhi';
    }
    if (city.contains('Mumbai') || city == 'Bombay') {
      return 'Mumbai';
    }
    if (city.contains('Bengaluru') || city.contains('Bangalore')) {
      return 'Bengaluru';
    }
    if (city.contains('Chennai') || city == 'Madras') {
      return 'Chennai';
    }
    if (city.contains('Hyderabad')) {
      return 'Hyderabad';
    }
    if (city.contains('Kolkata') || city == 'Calcutta') {
      return 'Kolkata';
    }
    if (city.contains('Gurgaon') || city.contains('Gurugram')) {
      return 'Gurugram';
    }

    return city;
  }
}
