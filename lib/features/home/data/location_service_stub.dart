import 'location_state.dart';
import '../../../core/services/localization_service.dart';

Future<FixKaroLocationState> detectCurrentLocationImpl() async {
  return FixKaroLocationState(
    status: FixKaroLocationStatus.unavailable,
    message: tr('location_msg.stub'),
  );
}
