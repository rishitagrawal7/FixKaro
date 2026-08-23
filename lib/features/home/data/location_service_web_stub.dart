import 'location_state.dart';

class WebFixKaroLocationService {
  const WebFixKaroLocationService();

  Future<FixKaroLocationState> detectCurrentLocation() async {
    return const FixKaroLocationState(
      status: FixKaroLocationStatus.unavailable,
      message: 'Location detection is currently available on web browsers.',
    );
  }
}
