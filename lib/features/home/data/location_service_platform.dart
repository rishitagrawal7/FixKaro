import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../../profile/data/notification_repository.dart';
import 'location_state.dart';
import 'location_service_web_stub.dart'
    if (dart.library.js_interop) 'location_service_web.dart';

class FixKaroLocationServicePlatform {
  const FixKaroLocationServicePlatform();

  Future<FixKaroLocationState> detectCurrentLocation() async {
    if (kIsWeb) {
      return const WebFixKaroLocationService().detectCurrentLocation();
    }

    try {
      // 1. Check if device location services (GPS hardware) are enabled
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        const message =
            'Location services (GPS) are disabled on your device. Please enable GPS in device settings.';
        NotificationRepository.instance.emitEvent(
          const LocationUnavailableEvent(reason: message),
        );
        return const FixKaroLocationState(
          status: FixKaroLocationStatus.unavailable,
          source: FixKaroLocationSource.gps,
          message: message,
        );
      }

      // 2. Check and request location permissions
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          const message =
              'Location permission was denied. Please grant permission to detect your address.';
          NotificationRepository.instance.emitEvent(
            const LocationPermissionDeniedEvent(),
          );
          return const FixKaroLocationState(
            status: FixKaroLocationStatus.permissionDenied,
            source: FixKaroLocationSource.gps,
            message: message,
          );
        }
      }

      if (permission == LocationPermission.deniedForever) {
        const message =
            'Location permission is permanently denied in app settings. Please enable location permissions in Settings.';
        NotificationRepository.instance.emitEvent(
          const LocationPermissionDeniedEvent(),
        );
        return const FixKaroLocationState(
          status: FixKaroLocationStatus.permissionDenied,
          source: FixKaroLocationSource.gps,
          message: message,
        );
      }

      // 3. Obtain real device GPS position
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );

      final lat = position.latitude;
      final lng = position.longitude;

      return FixKaroLocationState(
        status: FixKaroLocationStatus.ready,
        source: FixKaroLocationSource.gps,
        label: 'Current GPS Location',
        latitude: lat,
        longitude: lng,
      );
    } on TimeoutException {
      const message =
          'GPS location detection timed out. Please try again or position the pin manually.';
      return const FixKaroLocationState(
        status: FixKaroLocationStatus.timeout,
        source: FixKaroLocationSource.gps,
        message: message,
      );
    } catch (e) {
      // Several infrastructure exceptions indicate that GPS location detection
      // is simply not available in the current environment (test harnesses,
      // desktop platforms, or builds without the geolocator plugin registered).
      // These are NOT application-level errors and should surface as "unavailable".
      //
      // Known patterns:
      //   - MissingPluginException: native channel not registered
      //   - "No implementation found": same as above
      //   - "Binding has not yet been initialized": Flutter binding not set up
      //     (e.g. plain `dart test` without TestWidgetsFlutterBinding)
      final eStr = e.toString();
      final isEnvironmentUnavailable = eStr.contains('MissingPluginException') ||
          eStr.contains('No implementation found') ||
          eStr.contains('Binding has not yet been initialized') ||
          eStr.contains('ServicesBinding') ||
          eStr.contains('currently available on web browsers');

      if (isEnvironmentUnavailable) {
        const unavailableMsg =
            'Location detection is currently available on web browsers only in this build.';
        return const FixKaroLocationState(
          status: FixKaroLocationStatus.unavailable,
          source: FixKaroLocationSource.gps,
          message: unavailableMsg,
        );
      }

      final errMsg = 'Error detecting location: $e';
      return FixKaroLocationState(
        status: FixKaroLocationStatus.error,
        source: FixKaroLocationSource.gps,
        message: errMsg,
      );
    }
  }
}
