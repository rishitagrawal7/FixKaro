import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../../profile/data/notification_repository.dart';
import 'location_state.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/widgets/legal_consent.dart';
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
        final message = tr('location_msg.gps_off');
        NotificationRepository.instance.emitEvent(
          LocationUnavailableEvent(reason: message),
        );
        return FixKaroLocationState(
          status: FixKaroLocationStatus.unavailable,
          source: FixKaroLocationSource.gps,
          message: message,
        );
      }

      // 2. Check and request location permissions
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        // PV-04: a short reason first; "Not now" counts as denied, without the system prompt
        if (await explainPermission(PermissionReason.customerLocation)) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.denied) {
          final message = tr('location_msg.perm_denied');
          NotificationRepository.instance.emitEvent(
            const LocationPermissionDeniedEvent(),
          );
          return FixKaroLocationState(
            status: FixKaroLocationStatus.permissionDenied,
            source: FixKaroLocationSource.gps,
            message: message,
          );
        }
      }

      if (permission == LocationPermission.deniedForever) {
        final message = tr('location_msg.perm_forever');
        NotificationRepository.instance.emitEvent(
          const LocationPermissionDeniedEvent(),
        );
        return FixKaroLocationState(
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
        label: tr('location_msg.current_gps'),
        latitude: lat,
        longitude: lng,
      );
    } on TimeoutException {
      final message = tr('location_msg.gps_timeout');
      return FixKaroLocationState(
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
        final unavailableMsg = tr('location_msg.web_only');
        return FixKaroLocationState(
          status: FixKaroLocationStatus.unavailable,
          source: FixKaroLocationSource.gps,
          message: unavailableMsg,
        );
      }

      final errMsg = tr('location_msg.detect_error');
      return FixKaroLocationState(
        status: FixKaroLocationStatus.error,
        source: FixKaroLocationSource.gps,
        message: errMsg,
      );
    }
  }
}
