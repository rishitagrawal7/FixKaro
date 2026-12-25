import 'package:flutter/material.dart';
import '../../../../core/network/user_message.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/services/storage_service.dart';
import '../../../home/data/home_repository.dart';
import '../../../home/data/location_service.dart';
import '../../../home/data/location_state.dart';
import '../../../home/data/pin_code_service.dart';
import '../../../../core/services/localization_service.dart';

class CustomerWebLocationNotifier {
  CustomerWebLocationNotifier._();
  static final CustomerWebLocationNotifier instance = CustomerWebLocationNotifier._();

  final ValueNotifier<FixKaroLocationState> locationNotifier =
      ValueNotifier<FixKaroLocationState>(
    const FixKaroLocationState(),
  );

  /// The state of the chosen location, only when [city] is that location's city.
  String? stateFor(String city) {
    final chosen = locationNotifier.value;
    return chosen.cityName?.toLowerCase() == city.trim().toLowerCase() ? chosen.stateName : null;
  }

  void setLocation(FixKaroLocationState state) {
    locationNotifier.value = state;
    if (state.stateName != null) {
      FixKaroStorageService.instance.setString('customer_web_state', state.stateName!);
    } else {
      FixKaroStorageService.instance.remove('customer_web_state'); // never keep the last city's state
    }
    if (state.cityName != null) {
      FixKaroStorageService.instance.setString('customer_web_city', state.cityName!);
    }
    if (state.pincode != null) {
      FixKaroStorageService.instance.setString('customer_web_pincode', state.pincode!);
    }
    if (state.localityName != null) {
      FixKaroStorageService.instance.setString('customer_web_locality', state.localityName!);
    }
  }

  void restore() {
    final city = FixKaroStorageService.instance.getString('customer_web_city');
    final pin = FixKaroStorageService.instance.getString('customer_web_pincode');
    final locality = FixKaroStorageService.instance.getString('customer_web_locality');
    if (city != null || pin != null) {
      locationNotifier.value = FixKaroLocationState(
        cityName: city,
        stateName: FixKaroStorageService.instance.getString('customer_web_state'),
        pincode: pin,
        localityName: locality,
        status: FixKaroLocationStatus.ready,
        source: FixKaroLocationSource.manualCity,
      );
    }
  }
}

class CustomerWebLocationModal extends StatefulWidget {
  final ValueChanged<FixKaroLocationState>? onLocationSelected;

  const CustomerWebLocationModal({super.key, this.onLocationSelected});

  static Future<FixKaroLocationState?> show(
    BuildContext context, {
    ValueChanged<FixKaroLocationState>? onLocationSelected,
  }) {
    return showDialog<FixKaroLocationState>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 660),
          child: CustomerWebLocationModal(onLocationSelected: onLocationSelected),
        ),
      ),
    );
  }

  @override
  State<CustomerWebLocationModal> createState() => _CustomerWebLocationModalState();
}

class _CustomerWebLocationModalState extends State<CustomerWebLocationModal> {
  final TextEditingController _pincodeController = TextEditingController();
  final PinCodeLookupService _pinCodeService = const PinCodeLookupService();
  final FixKaroLocationService _locationService = const FixKaroLocationService();

  bool _isDetecting = false;
  bool _isLookingUp = false;
  String? _lookupMessage;
  bool? _isServiceable;
  PinCodeResult? _pinResult;
  Map<String, dynamic>? _area;

  @override
  void initState() {
    super.initState();
    final current = CustomerWebLocationNotifier.instance.locationNotifier.value;
    if (current.pincode != null) {
      _pincodeController.text = current.pincode!;
    }
  }

  @override
  void dispose() {
    _pincodeController.dispose();
    super.dispose();
  }

  Future<void> _detectLocation() async {
    setState(() {
      _isDetecting = true;
      _lookupMessage = null;
      _isServiceable = null;
    });

    try {
      final detected = await _locationService.detectCurrentLocation();
      if (!mounted) return;

      if (detected.pincode == null) throw StateError(tr('web.location.no_pin_code_for_this'));
      final newState = FixKaroLocationState(
        cityName: detected.cityName,
        localityName: detected.localityName,
        pincode: detected.pincode,
        latitude: detected.latitude,
        longitude: detected.longitude,
        status: FixKaroLocationStatus.ready,
        source: FixKaroLocationSource.gps,
      );

      CustomerWebLocationNotifier.instance.setLocation(newState);
      widget.onLocationSelected?.call(newState);
      Navigator.of(context).pop(newState);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isDetecting = false;
        _lookupMessage = tr('web.location.could_not_detect_gps_location');
        _isServiceable = false;
      });
    }
  }

  Future<void> _checkPincode() async {
    final pin = _pincodeController.text.trim();
    if (pin.length != 6) {
      setState(() {
        _lookupMessage = tr('web.location.please_enter_a_valid_6');
        _isServiceable = false;
      });
      return;
    }

    setState(() {
      _isLookingUp = true;
      _lookupMessage = null;
    });

    Map<String, dynamic>? area;
    String? problem;
    try {
      area = await const HomeRepository().checkServiceArea(pin);
    } on ApiException catch (e) {
      problem = e.statusCode == 404 ? null : userMessage(e);
    } catch (_) {
      problem = tr('web.location.could_not_check_this_pin');
    }
    if (!mounted) return;
    final serves = area?['isServiceable'] == true;
    // Only names the locality; whether we serve it is for our own server to say
    final res = serves ? await _pinCodeService.lookupPinCode(pin) : null;
    if (!mounted) return;
    setState(() {
      _isLookingUp = false;
      _area = area;
      _pinResult = res;
      _isServiceable = serves;
      _lookupMessage = serves
          ? tr('web.location.good_news', {'place': area!['cityName'] ?? pin})
          : problem ?? tr('web.location.we_do_not_serve_this');
    });
  }

  void _confirmPincode() {
    final pin = _pincodeController.text.trim();
    final city = _area?['cityName'] as String? ?? _pinResult?.city;
    final locality = _pinResult?.selectedLocality ?? (_pinResult?.localities.isNotEmpty == true ? _pinResult!.localities.first.name : null);

    final state = FixKaroLocationState(
      cityName: city,
      stateName: _pinResult?.state,
      pincode: pin,
      localityName: locality,
      status: FixKaroLocationStatus.ready,
      source: FixKaroLocationSource.pinCode,
    );

    CustomerWebLocationNotifier.instance.setLocation(state);
    widget.onLocationSelected?.call(state);
    Navigator.of(context).pop(state);
  }

  @override
  Widget build(BuildContext context) {
    final activeLocation = CustomerWebLocationNotifier.instance.locationNotifier.value;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.location_on_rounded, color: FixKaroDesignSystem.brandNavy, size: 24),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        tr('web.location.select_service_location'),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: FixKaroDesignSystem.brandNavy,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => Navigator.of(context).pop(),
                splashRadius: 18,
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Current active location pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: FixKaroDesignSystem.cardBorder),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: FixKaroDesignSystem.successGreen, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('web.location.current_active_location'),
                        style: TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                      ),
                      Text(
                        tr('web.location.name_with_pincode', {'name': activeLocation.displayName, 'pincode': activeLocation.pincode ?? "110070"}),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: FixKaroDesignSystem.brandNavy,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Detect GPS Button
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isDetecting ? null : _detectLocation,
              icon: _isDetecting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: FixKaroDesignSystem.brandNavy),
                    )
                  : const Icon(Icons.my_location_rounded, size: 18, color: FixKaroDesignSystem.brandNavy),
              label: Text(
                _isDetecting ? tr('web.location.detecting_via_gps_browser') : tr('web.location.use_my_current_location'),
                style: TextStyle(fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          const SizedBox(height: 18),

          // PIN Code Lookup
          Text(
            tr('web.location.check_serviceability_by_pin_code'),
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _pincodeController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: tr('web.location.enter_6_digit_pin_e'),
                    hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                    ),
                    focusedBorder: const OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(10)),
                      borderSide: BorderSide(color: FixKaroDesignSystem.brandNavy, width: 2),
                    ),
                  ),
                  onSubmitted: (_) => _checkPincode(),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _isLookingUp ? null : _checkPincode,
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroDesignSystem.brandNavy,
                  foregroundColor: Colors.white,
                  elevation: 2,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: _isLookingUp
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(tr('web.location.check'), style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),

          if (_lookupMessage != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _isServiceable == true
                    ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.1)
                    : FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _isServiceable == true
                      ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.3)
                      : FixKaroDesignSystem.errorRose.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _isServiceable == true ? Icons.check_circle_outline : Icons.info_outline,
                    size: 16,
                    color: _isServiceable == true ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _lookupMessage!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _isServiceable == true ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
                      ),
                    ),
                  ),
                  if (_isServiceable == true)
                    TextButton(
                      onPressed: _confirmPincode,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        foregroundColor: FixKaroDesignSystem.brandOrange,
                      ),
                      child: Text(tr('web.location.apply'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),

        ],
      ),
    );
  }
}
