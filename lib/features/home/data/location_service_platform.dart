import 'package:flutter/foundation.dart';

import '../../profile/data/notification_repository.dart';
import 'location_state.dart';
import 'location_service_web_stub.dart'
    if (dart.library.js_interop) 'location_service_web.dart';

class FixKaroLocationServicePlatform {
  const FixKaroLocationServicePlatform();

  Future<FixKaroLocationState> detectCurrentLocation() async {
    if (!kIsWeb) {
      const message = 'Location detection is currently available on web browsers.';
      NotificationRepository.instance.emitEvent(
        const LocationUnavailableEvent(reason: message),
      );
      return const FixKaroLocationState(
        status: FixKaroLocationStatus.unavailable,
        source: FixKaroLocationSource.gps,
        message: message,
      );
    }

    return const WebFixKaroLocationService().detectCurrentLocation();
  }
}

