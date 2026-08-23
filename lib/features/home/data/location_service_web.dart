import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../profile/data/notification_repository.dart';
import 'location_state.dart';

class WebFixKaroLocationService {
  const WebFixKaroLocationService();

  Future<FixKaroLocationState> detectCurrentLocation() async {
    NotificationRepository.instance.emitEvent(
      const LocationPermissionRequiredEvent(),
    );

    try {
      final geolocation = web.window.navigator.geolocation;
      final position = await _getCurrentPositionWithTimeout(geolocation);
      final latitude = position.coords.latitude;
      final longitude = position.coords.longitude;
      final detectedCity = await reverseGeocode(latitude, longitude);

      return FixKaroLocationState(
        label: detectedCity,
        status: FixKaroLocationStatus.ready,
        source: FixKaroLocationSource.gps,
        cityName: detectedCity,
        latitude: latitude,
        longitude: longitude,
        message: 'Location set to $detectedCity via GPS.',
      );
    } on TimeoutException {
      const message =
          'Location detection timed out. Please try again or choose a city manually.';
      NotificationRepository.instance.emitEvent(
        const LocationUnavailableEvent(reason: message),
      );
      return const FixKaroLocationState(
        status: FixKaroLocationStatus.timeout,
        source: FixKaroLocationSource.gps,
        message: message,
      );
    } catch (error) {
      if (error.isA<web.GeolocationPositionError>()) {
        final geolocationError = error as web.GeolocationPositionError;
        if (geolocationError.code == 1) {
          NotificationRepository.instance.emitEvent(
            const LocationPermissionDeniedEvent(),
          );
          return const FixKaroLocationState(
            status: FixKaroLocationStatus.permissionDenied,
            source: FixKaroLocationSource.gps,
            message:
                'Location permission is needed to use your current location.',
          );
        }

        const message = 'Unable to detect your location right now.';
        NotificationRepository.instance.emitEvent(
          const LocationUnavailableEvent(reason: message),
        );
        return const FixKaroLocationState(
          status: FixKaroLocationStatus.error,
          source: FixKaroLocationSource.gps,
          message: message,
        );
      }

      const message = 'Something went wrong while detecting your location.';
      NotificationRepository.instance.emitEvent(
        const LocationUnavailableEvent(reason: message),
      );
      return const FixKaroLocationState(
        status: FixKaroLocationStatus.error,
        source: FixKaroLocationSource.gps,
        message: message,
      );
    }
  }


  Future<web.GeolocationPosition> _getCurrentPositionWithTimeout(
    web.Geolocation geolocation,
  ) async {
    const timeout = Duration(seconds: 10);
    final completer = Completer<web.GeolocationPosition>();

    final successHandler = ((web.GeolocationPosition position) {
      if (!completer.isCompleted) {
        completer.complete(position);
      }
    }).toJS;

    final errorHandler = ((web.GeolocationPositionError error) {
      if (!completer.isCompleted) {
        completer.completeError(error);
      }
    }).toJS;

    final positionOptions = web.PositionOptions(
      timeout: timeout.inMilliseconds,
    );

    geolocation.getCurrentPosition(
      successHandler,
      errorHandler,
      positionOptions,
    );

    return completer.future.timeout(timeout);
  }

  Future<String> reverseGeocode(double latitude, double longitude) async {
    try {
      final url =
          'https://nominatim.openstreetmap.org/reverse?lat=$latitude&lon=$longitude&format=json';
      final response = await web.window.fetch(url.toJS).toDart;
      if (response.status == 200) {
        final jsonText = (await response.text().toDart).toDart;
        final match = RegExp(
          r'"(?:city|town|village|county|state_district|locality)":"([^"]+)"',
        ).firstMatch(jsonText);
        if (match != null && match.group(1) != null) {
          final name = match.group(1)!;
          if (name.isNotEmpty) {
            return name;
          }
        }
      }
    } catch (_) {
      // Safe fallback to coordinate matching
    }

    return estimateCityFromCoordinates(latitude, longitude);
  }

  String estimateCityFromCoordinates(double lat, double lon) {
    final cities = <String, Map<String, double>>{
      'Chennai': {'lat': 13.0827, 'lon': 80.2707},
      'Delhi': {'lat': 28.6139, 'lon': 77.2090},
      'Mumbai': {'lat': 19.0760, 'lon': 72.8777},
      'Bengaluru': {'lat': 12.9716, 'lon': 77.5946},
      'Hyderabad': {'lat': 17.3850, 'lon': 78.4867},
      'Pune': {'lat': 18.5204, 'lon': 73.8567},
      'Kolkata': {'lat': 22.5726, 'lon': 88.3639},
      'Ahmedabad': {'lat': 23.0225, 'lon': 72.5714},
      'Jaipur': {'lat': 26.9124, 'lon': 75.7873},
    };

    String closestCity = 'Delhi';
    double minDistanceSq = double.infinity;

    cities.forEach((city, coords) {
      final dLat = lat - coords['lat']!;
      final dLon = lon - coords['lon']!;
      final distSq = dLat * dLat + dLon * dLon;
      if (distSq < minDistanceSq) {
        minDistanceSq = distSq;
        closestCity = city;
      }
    });

    return closestCity;
  }
}
