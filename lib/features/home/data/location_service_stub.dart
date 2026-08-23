import 'location_state.dart';

Future<FixKaroLocationState> detectCurrentLocationImpl() async {
  return const FixKaroLocationState(
    status: FixKaroLocationStatus.unavailable,
    message:
        'Location detection is available on web browsers with permission access.',
  );
}
