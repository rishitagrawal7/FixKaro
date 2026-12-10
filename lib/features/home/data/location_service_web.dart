import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../profile/data/notification_repository.dart';
import 'location_state.dart';
import '../../../core/services/localization_service.dart';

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
        message: tr('location_msg.set_via_gps', {'city': detectedCity}),
      );
    } on TimeoutException {
      final message = tr('location_msg.web_timeout');
      NotificationRepository.instance.emitEvent(
        LocationUnavailableEvent(reason: message),
      );
      return FixKaroLocationState(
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
          return FixKaroLocationState(
            status: FixKaroLocationStatus.permissionDenied,
            source: FixKaroLocationSource.gps,
            message: tr('location_msg.web_perm'),
          );
        }

        final message = tr('location_msg.web_cannot');
        NotificationRepository.instance.emitEvent(
          LocationUnavailableEvent(reason: message),
        );
        return FixKaroLocationState(
          status: FixKaroLocationStatus.error,
          source: FixKaroLocationSource.gps,
          message: message,
        );
      }

      final message = tr('location_msg.web_wrong');
      NotificationRepository.instance.emitEvent(
        LocationUnavailableEvent(reason: message),
      );
      return FixKaroLocationState(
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
      // Without a name, the customer chooses their own location
    }

    return '';
  }
}
