import '../services/localization_service.dart';

/// The one wording of the customer cancellation rule, used by every screen that states it.
/// It says only what the server enforces; amounts come from the server (late-fee API, booking).
String cancellationRules() =>
    ['cancel_rule.free', 'cancel_rule.on_the_way', 'cancel_rule.arrived'].map((key) => tr(key)).join(' ');
