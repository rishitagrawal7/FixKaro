import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../home/data/location_service.dart';
import '../../../home/data/location_state.dart';
import '../../../home/data/pin_code_service.dart';

class CustomerWebLocationNotifier {
  CustomerWebLocationNotifier._();
  static final CustomerWebLocationNotifier instance = CustomerWebLocationNotifier._();

  final ValueNotifier<FixKaroLocationState> locationNotifier =
      ValueNotifier<FixKaroLocationState>(
    const FixKaroLocationState(
      cityName: 'Delhi NCR',
      pincode: '110070',
      localityName: 'Vasant Kunj',
      status: FixKaroLocationStatus.ready,
      source: FixKaroLocationSource.manualCity,
    ),
  );

  void setLocation(FixKaroLocationState state) {
    locationNotifier.value = state;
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
        cityName: city ?? 'Delhi NCR',
        pincode: pin ?? '110070',
        localityName: locality ?? 'Delhi',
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
        backgroundColor: FixKaroDesignSystem.cardSurface,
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

  static const List<Map<String, String>> _popularCities = [
    {'name': 'Delhi NCR', 'pincode': '110070', 'locality': 'Vasant Kunj'},
    {'name': 'Bengaluru', 'pincode': '560001', 'locality': 'MG Road'},
    {'name': 'Mumbai', 'pincode': '400001', 'locality': 'Fort'},
    {'name': 'Hyderabad', 'pincode': '500001', 'locality': 'Abids'},
    {'name': 'Pune', 'pincode': '411001', 'locality': 'Shivajinagar'},
  ];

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

      final newState = FixKaroLocationState(
        cityName: detected.cityName ?? 'Delhi NCR',
        localityName: detected.localityName ?? 'Connaught Place',
        pincode: detected.pincode ?? '110001',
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
        _lookupMessage = 'Could not detect GPS location automatically. Please enter your PIN code.';
        _isServiceable = false;
      });
    }
  }

  Future<void> _checkPincode() async {
    final pin = _pincodeController.text.trim();
    if (pin.length != 6) {
      setState(() {
        _lookupMessage = 'Please enter a valid 6-digit postal PIN code.';
        _isServiceable = false;
      });
      return;
    }

    setState(() {
      _isLookingUp = true;
      _lookupMessage = null;
    });

    final res = await _pinCodeService.lookupPinCode(pin);
    if (!mounted) return;

    if (res.status == PinCodeStatus.success) {
      final city = res.city ?? 'Delhi NCR';
      final locality = res.selectedLocality ?? (res.localities.isNotEmpty ? res.localities.first.name : city);
      setState(() {
        _isLookingUp = false;
        _pinResult = res;
        _isServiceable = true;
        _lookupMessage = 'Serviceable: 30-min technician dispatch available in $locality, $city.';
      });
    } else {
      setState(() {
        _isLookingUp = false;
        _pinResult = res;
        _isServiceable = false;
        _lookupMessage = res.errorMessage ?? 'PIN code not currently serviceable. Expanding soon!';
      });
    }
  }

  void _applySelectedCity(Map<String, String> city) {
    final state = FixKaroLocationState(
      cityName: city['name'],
      pincode: city['pincode'],
      localityName: city['locality'],
      status: FixKaroLocationStatus.ready,
      source: FixKaroLocationSource.manualCity,
    );
    CustomerWebLocationNotifier.instance.setLocation(state);
    widget.onLocationSelected?.call(state);
    Navigator.of(context).pop(state);
  }

  void _confirmPincode() {
    final pin = _pincodeController.text.trim();
    final city = _pinResult?.city ?? 'Delhi NCR';
    final locality = _pinResult?.selectedLocality ?? (_pinResult?.localities.isNotEmpty == true ? _pinResult!.localities.first.name : 'Central');

    final state = FixKaroLocationState(
      cityName: city,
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
              const Expanded(
                child: Row(
                  children: [
                    Icon(Icons.location_on_rounded, color: FixKaroTheme.softFawn, size: 24),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Select Service Location',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: FixKaroTheme.carbonBlack,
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
              color: FixKaroDesignSystem.heroSurface,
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
                      const Text(
                        'Current Active Location',
                        style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${activeLocation.displayName} (${activeLocation.pincode ?? "110070"})',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: FixKaroTheme.carbonBlack,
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
                      child: CircularProgressIndicator(strokeWidth: 2, color: FixKaroTheme.carbonBlack),
                    )
                  : const Icon(Icons.my_location_rounded, size: 18, color: FixKaroTheme.carbonBlack),
              label: Text(
                _isDetecting ? 'Detecting via GPS / Browser...' : 'Use My Current Location',
                style: const TextStyle(fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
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
          const Text(
            'Check Serviceability by PIN Code',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _pincodeController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: 'Enter 6-digit PIN (e.g. 110070)',
                    hintStyle: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: FixKaroTheme.softFawn, width: 1.5),
                    ),
                  ),
                  onSubmitted: (_) => _checkPincode(),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _isLookingUp ? null : _checkPincode,
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroTheme.softFawn,
                  foregroundColor: FixKaroTheme.carbonBlack,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: _isLookingUp
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: FixKaroTheme.carbonBlack),
                      )
                    : const Text('Check', style: TextStyle(fontWeight: FontWeight.bold)),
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
                        foregroundColor: FixKaroTheme.carbonBlack,
                      ),
                      child: const Text('Apply', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),

          // Popular Cities Quick-Select
          const Text(
            'Popular Service Cities',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _popularCities.map((c) {
              final isCurrent = activeLocation.cityName?.toLowerCase() == c['name']!.toLowerCase();
              return InkWell(
                onTap: () => _applySelectedCity(c),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: isCurrent ? FixKaroTheme.softFawn : FixKaroDesignSystem.cardSurface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isCurrent ? FixKaroTheme.softFawn : FixKaroDesignSystem.cardBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.location_city_rounded,
                        size: 14,
                        color: isCurrent ? FixKaroTheme.carbonBlack : FixKaroTheme.mutedText,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        c['name']!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.w500,
                          color: isCurrent ? FixKaroTheme.carbonBlack : FixKaroTheme.carbonBlack,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
