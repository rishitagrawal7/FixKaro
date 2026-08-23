enum FixKaroLocationStatus {
  idle,
  loading,
  ready,
  permissionDenied,
  unavailable,
  timeout,
  error,
}

enum FixKaroLocationSource {
  unknown,
  gps,
  manualCity,
  pinCode,
  savedAddress,
}

class FixKaroLocationState {
  const FixKaroLocationState({
    this.label = 'Select your location',
    this.status = FixKaroLocationStatus.idle,
    this.source = FixKaroLocationSource.unknown,
    this.message,
    this.cityName,
    this.stateName,
    this.localityName,
    this.pincode,
    this.latitude,
    this.longitude,
  });

  final String label;
  final FixKaroLocationStatus status;
  final FixKaroLocationSource source;
  final String? message;
  final String? cityName;
  final String? stateName;
  final String? localityName;
  final String? pincode;
  final double? latitude;
  final double? longitude;

  String get displayName {
    if (localityName != null &&
        localityName!.isNotEmpty &&
        cityName != null &&
        cityName!.isNotEmpty &&
        localityName != cityName) {
      return '$localityName, $cityName';
    }
    return cityName ?? label;
  }

  FixKaroLocationState copyWith({
    String? label,
    FixKaroLocationStatus? status,
    FixKaroLocationSource? source,
    String? message,
    String? cityName,
    String? stateName,
    String? localityName,
    String? pincode,
    double? latitude,
    double? longitude,
  }) {
    return FixKaroLocationState(
      label: label ?? this.label,
      status: status ?? this.status,
      source: source ?? this.source,
      message: message ?? this.message,
      cityName: cityName ?? this.cityName,
      stateName: stateName ?? this.stateName,
      localityName: localityName ?? this.localityName,
      pincode: pincode ?? this.pincode,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
    );
  }
}

