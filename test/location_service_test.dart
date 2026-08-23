import 'package:flutter_test/flutter_test.dart';

import 'package:fixkaro_app/features/home/data/location_service.dart';
import 'package:fixkaro_app/features/home/data/location_state.dart';

void main() {
  test('returns an unavailable state on non-web platforms', () async {
    final service = const FixKaroLocationService();

    final state = await service.detectCurrentLocation();

    expect(state.status, FixKaroLocationStatus.unavailable);
    expect(state.message, contains('currently available on web browsers'));
  });

  test('FixKaroLocationState uses detected cityName for displayName', () {
    const state = FixKaroLocationState(
      label: 'Chennai',
      cityName: 'Chennai',
      status: FixKaroLocationStatus.ready,
      latitude: 13.0827,
      longitude: 80.2707,
    );

    expect(state.displayName, 'Chennai');
    expect(state.cityName, 'Chennai');
  });
}
