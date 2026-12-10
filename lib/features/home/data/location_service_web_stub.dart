import 'location_state.dart';
import '../../../core/services/localization_service.dart';

class WebFixKaroLocationService {
  const WebFixKaroLocationService();

  Future<FixKaroLocationState> detectCurrentLocation() async {
    return FixKaroLocationState(
      status: FixKaroLocationStatus.unavailable,
      message: tr('location_msg.web_stub'),
    );
  }
}
