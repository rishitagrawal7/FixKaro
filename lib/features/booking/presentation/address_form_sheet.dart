import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/user_message.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../home/data/location_service.dart';
import '../../home/data/pin_code_service.dart';
import '../../profile/data/notification_repository.dart';
import '../../profile/data/profile_repository.dart';
import '../data/booking_repository.dart';
import '../domain/booking_model.dart';
import 'map_location_picker_screen.dart';
import '../../../core/services/localization_service.dart';

class AddressFormSheet extends StatefulWidget {
  const AddressFormSheet({
    super.key,
    this.addressToEdit,
    this.onAddressSaved,
  });

  final UserAddress? addressToEdit;
  final ValueChanged<UserAddress>? onAddressSaved;

  static Future<UserAddress?> show(
    BuildContext context, {
    UserAddress? addressToEdit,
  }) {
    return showModalBottomSheet<UserAddress>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(FixKaroDesignSystem.radiusXl),
        ),
      ),
      builder: (context) => AddressFormSheet(addressToEdit: addressToEdit),
    );
  }

  @override
  State<AddressFormSheet> createState() => _AddressFormSheetState();
}

class _AddressFormSheetState extends State<AddressFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _pinCodeService = const PinCodeLookupService();
  final _locationService = const FixKaroLocationService();

  late String _selectedLabel;
  late TextEditingController _customLabelController;
  late TextEditingController _houseController;
  late TextEditingController _buildingController;
  late TextEditingController _streetController;
  late TextEditingController _areaController;
  late TextEditingController _cityController;
  late TextEditingController _stateController;
  late TextEditingController _pincodeController;
  late TextEditingController _landmarkController;
  late TextEditingController _contactController;

  double? _latitude;
  double? _longitude;

  bool _isDefault = false;
  bool _isSaving = false;
  String? _saveError;
  bool _isLoadingPin = false;
  bool _isDetectingLocation = false;

  PinCodeResult _pinResult = const PinCodeResult();
  String? _selectedLocality;
  String? _pinError;
  String? _gpsMessage;

  // Stale request protection counter
  int _lookupRequestId = 0;

  // In-memory lookup cache to prevent redundant API calls
  static final Map<String, PinCodeResult> _pinCache = {};

  final List<String> _labelOptions = const ['Home', 'Work', 'Other'];

  @override
  void initState() {
    super.initState();
    final addr = widget.addressToEdit;

    _latitude = addr?.latitude;
    _longitude = addr?.longitude;

    if (addr != null && _labelOptions.contains(addr.title)) {
      _selectedLabel = addr.title;
      _customLabelController = TextEditingController();
    } else if (addr != null) {
      _selectedLabel = 'Other';
      _customLabelController = TextEditingController(text: addr.title);
    } else {
      _selectedLabel = 'Home';
      _customLabelController = TextEditingController();
    }

    _houseController = TextEditingController(text: addr?.houseFlatNumber ?? '');
    _buildingController = TextEditingController(text: addr?.buildingSociety ?? '');
    _streetController = TextEditingController(text: addr?.street ?? '');
    _areaController = TextEditingController(text: addr?.area ?? '');
    _cityController = TextEditingController(text: addr?.city ?? '');
    _stateController = TextEditingController(text: addr?.state ?? '');
    _pincodeController = TextEditingController(text: addr?.pincode ?? '');
    _landmarkController = TextEditingController(text: addr?.landmark ?? '');
    final defaultPhone = (addr?.contactNumber != null && addr!.contactNumber!.isNotEmpty)
        ? addr.contactNumber!
        : ProfileRepository.instance.currentProfile.phone;
    String initialDigits = defaultPhone.replaceAll(RegExp(r'\D'), '');
    if (initialDigits.startsWith('91') && initialDigits.length > 10) {
      initialDigits = initialDigits.substring(2);
    } else if (initialDigits.startsWith('0') && initialDigits.length > 10) {
      initialDigits = initialDigits.substring(1);
    }
    if (initialDigits.length > 10) {
      initialDigits = initialDigits.substring(initialDigits.length - 10);
    }
    _contactController = TextEditingController(text: initialDigits);
    _isDefault = addr?.isDefault ?? false;

    // Trigger initial lookup if editing an existing address with 6-digit PIN
    if (addr != null && addr.pincode.trim().length == 6) {
      _onPincodeChanged(addr.pincode, isInitial: true);
    }
  }

  @override
  void dispose() {
    _customLabelController.dispose();
    _houseController.dispose();
    _buildingController.dispose();
    _streetController.dispose();
    _areaController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _pincodeController.dispose();
    _landmarkController.dispose();
    _contactController.dispose();
    super.dispose();
  }

  Future<void> _onPincodeChanged(String value, {bool isInitial = false}) async {
    final currentRequestId = ++_lookupRequestId;
    final cleanPin = value.trim();

    if (cleanPin.length != 6 || !PinCodeLookupService.isValidPinCode(cleanPin)) {
      setState(() {
        _pinResult = const PinCodeResult();
        _selectedLocality = null;
        _pinError = cleanPin.length == 6 ? tr('address_form.pin_six_digits') : null;
        _isLoadingPin = false;
      });
      return;
    }

    // Check cache first
    if (_pinCache.containsKey(cleanPin)) {
      final cachedResult = _pinCache[cleanPin]!;
      _applyPinResult(cachedResult, isInitial: isInitial);
      return;
    }

    setState(() {
      _isLoadingPin = true;
      _pinError = null;
      _pinResult = const PinCodeResult(status: PinCodeStatus.loading);
    });

    final result = await _pinCodeService.lookupPinCode(cleanPin);

    // Stale response protection check
    if (!mounted || currentRequestId != _lookupRequestId) {
      return;
    }

    if (result.status == PinCodeStatus.success) {
      _pinCache[cleanPin] = result;
    }

    _applyPinResult(result, isInitial: isInitial);
  }

  void _applyPinResult(PinCodeResult result, {bool isInitial = false}) {
    setState(() {
      _isLoadingPin = false;
      _pinResult = result;

      if (result.status == PinCodeStatus.success) {
        _pinError = null;
        // Auto-fill City & State if available and not user-customized
        if (result.city != null && result.city!.isNotEmpty) {
          _cityController.text = result.city!;
        }
        if (result.state != null && result.state!.isNotEmpty) {
          _stateController.text = result.state!;
        }
        if (result.localities.isNotEmpty) {
          _selectedLocality = result.localities.first.name;
          if (_areaController.text.isEmpty || !isInitial) {
            _areaController.text = result.localities.first.name;
          }
        }
      } else if (result.status == PinCodeStatus.notFound) {
        _pinError = result.errorMessage ?? tr('address_form.pin_not_found');
      } else if (result.status == PinCodeStatus.networkError) {
        _pinError = result.errorMessage ?? tr('pin_lookup.no_connection');
      } else if (result.status == PinCodeStatus.invalidFormat) {
        _pinError = tr('pin_lookup.invalid_format');
      }

      if (result.status != PinCodeStatus.success && _pinError != null) {
        NotificationRepository.instance.emitEvent(
          PinLookupFailedEvent(result.pincode ?? _pincodeController.text, reason: _pinError),
        );
      }
    });
  }

  Future<void> _pickLocationOnMap() async {
    final result = await Navigator.of(context).push<LocationPickResult>(
      MaterialPageRoute(
        builder: (_) => MapLocationPickerScreen(
          initialLatitude: _latitude,
          initialLongitude: _longitude,
          initialCity: _cityController.text.trim().isNotEmpty ? _cityController.text.trim() : null,
          initialPincode: _pincodeController.text.trim().isNotEmpty ? _pincodeController.text.trim() : null,
        ),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _latitude = result.latitude;
        _longitude = result.longitude;
        if (result.city != null && result.city!.isNotEmpty) {
          _cityController.text = result.city!;
        }
        if (result.state != null && result.state!.isNotEmpty) {
          _stateController.text = result.state!;
        }
        if (result.pincode != null && result.pincode!.isNotEmpty) {
          _pincodeController.text = result.pincode!;
          _onPincodeChanged(result.pincode!);
        }
        if (result.streetArea != null && result.streetArea!.isNotEmpty && _streetController.text.isEmpty) {
          _streetController.text = result.streetArea!;
        }
        _gpsMessage = tr('address_form.map_pin_set', {'lat': result.latitude.toStringAsFixed(4), 'lng': result.longitude.toStringAsFixed(4)});
      });
    }
  }

  Future<void> _useCurrentLocationGPS() async {
    setState(() {
      _isDetectingLocation = true;
      _gpsMessage = tr('address_form.detecting_gps_long');
    });

    final detected = await _locationService.detectCurrentLocation();

    if (!mounted) return;

    setState(() {
      _isDetectingLocation = false;
      if (detected.latitude != null && detected.longitude != null) {
        _latitude = detected.latitude;
        _longitude = detected.longitude;
      }
    });

    if (detected.cityName != null && detected.cityName!.isNotEmpty) {
      setState(() {
        _cityController.text = detected.cityName!;
        _gpsMessage = tr('address_form.location_detected', {'city': detected.cityName, 'lat': detected.latitude?.toStringAsFixed(4), 'lng': detected.longitude?.toStringAsFixed(4)});
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('address_form.city_updated_to_via_gps', {'cityName': detected.cityName})),
          duration: const Duration(seconds: 2),
        ),
      );
    } else {
      setState(() {
        _gpsMessage = detected.latitude != null && detected.longitude != null
            ? tr('address_form.gps_saved_type_city')
            : detected.message ?? tr('address_form.location_unavailable');
      });
    }
  }

  Future<void> _saveAddress() async {
    if (_isSaving) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    final title = _selectedLabel == 'Other'
        ? _customLabelController.text.trim()
        : _selectedLabel;

    final newAddress = UserAddress(
      // For new addresses, use empty string — backend assigns the real ID.
      // For edits, keep the existing backend-assigned ID.
      id: widget.addressToEdit?.id ?? '',
      title: title.isEmpty ? 'Home' : title,
      houseFlatNumber: _houseController.text.trim().isEmpty
          ? null
          : _houseController.text.trim(),
      buildingSociety: _buildingController.text.trim().isEmpty
          ? null
          : _buildingController.text.trim(),
      street: _streetController.text.trim(),
      area: _areaController.text.trim(),
      locality: _selectedLocality ?? _areaController.text.trim(),
      city: _cityController.text.trim(),
      state: _stateController.text.trim(),
      pincode: _pincodeController.text.trim(),
      landmark: _landmarkController.text.trim().isEmpty
          ? null
          : _landmarkController.text.trim(),
      contactNumber: _contactController.text.trim().isNotEmpty
          ? _contactController.text.trim()
          : ProfileRepository.instance.currentProfile.phone,
      latitude: _latitude,
      longitude: _longitude,
      isDefault: _isDefault,
    );

    setState(() {
      _isSaving = true;
      _saveError = null;
    });

    try {
      UserAddress? savedAddress;
      if (widget.addressToEdit != null) {
        savedAddress = await BookingRepository.instance.updateAddressOnBackend(newAddress);
        NotificationRepository.instance.emitEvent(
          AddressUpdateSuccessfulEvent(newAddress.title),
        );
      } else {
        savedAddress = await BookingRepository.instance.createAddressOnBackend(newAddress);
        NotificationRepository.instance.emitEvent(
          AddressSavedEvent(newAddress.title),
        );
      }

      final returnAddress = savedAddress ?? newAddress;
      if (widget.onAddressSaved != null) {
        widget.onAddressSaved!(returnAddress);
      }

      if (mounted) {
        Navigator.of(context).pop(returnAddress);
      }
    } catch (e) {
      // Inside the sheet: a snackbar would sit behind it and never be seen
      if (mounted) {
        setState(() {
          _isSaving = false;
          _saveError = userMessage(e, fallbackKey: 'address_form.failed_to_save_address_please');
        });
      }
      NotificationRepository.instance.emitEvent(
        AddressUpdateFailedEvent(newAddress.title, reason: e.toString()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.addressToEdit != null;
    final viewInsetsBottom = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      padding: EdgeInsets.only(
        left: FixKaroDesignSystem.spacingLg,
        right: FixKaroDesignSystem.spacingLg,
        top: FixKaroDesignSystem.spacingLg,
        bottom: viewInsetsBottom + FixKaroDesignSystem.spacingLg,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      isEditing ? tr('address_form.edit_address') : tr('address_form.add_new_address'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  tr('address_form.enter_6_digit_pin_code'),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),

                // Location Buttons (GPS and Map Pin)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _isDetectingLocation ? null : _useCurrentLocationGPS,
                      icon: _isDetectingLocation
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location_rounded, size: 18),
                      label: Text(_isDetectingLocation
                          ? tr('address_form.detecting_gps')
                          : tr('address_form.use_current_gps')),
                    ),
                    OutlinedButton.icon(
                      onPressed: _pickLocationOnMap,
                      icon: const Icon(Icons.map_outlined, size: 18, color: FixKaroTheme.softFawn),
                      label: Text(tr('address_form.pick_on_map')),
                    ),
                  ],
                ),
                // Next to the map pin: in most colonies this is how a house is found
                const SizedBox(height: FixKaroDesignSystem.spacingMd),
                Text(tr('address_form.landmark_optional'), style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 6),
                TextFormField(
                  key: const Key('address_landmark'),
                  controller: _landmarkController,
                  decoration: InputDecoration(
                    hintText: tr('address_form.e_g_near_central_park'),
                    helperText: tr('address_form.landmark_help'),
                    helperMaxLines: 3,
                  ),
                ),
                if (_gpsMessage != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _gpsMessage!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: FixKaroTheme.mutedText,
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                ],
                const SizedBox(height: FixKaroDesignSystem.spacingMd),

                // Address Category / Label Selection Chips
                Text(tr('address_form.address_type'), style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 8),
                Row(
                  children: _labelOptions.map((opt) {
                    final isSelected = _selectedLabel == opt;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(opt),
                        selected: isSelected,
                        selectedColor: FixKaroDesignSystem.heroSurface,
                        onSelected: (sel) {
                          if (sel) setState(() => _selectedLabel = opt);
                        },
                      ),
                    );
                  }).toList(),
                ),
                if (_selectedLabel == 'Other') ...[
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _customLabelController,
                    decoration: InputDecoration(
                      hintText: tr('address_form.e_g_parents_home_villa'),
                    ),
                    validator: (val) {
                      if (_selectedLabel == 'Other' && (val == null || val.trim().isEmpty)) {
                        return tr('address_form.label_required');
                      }
                      return null;
                    },
                  ),
                ],
                const SizedBox(height: FixKaroDesignSystem.spacingMd),

                // Pincode Input Field with Live Auto-Lookup & Feedback
                Text(tr('address_form.pin_code'), style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _pincodeController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  onChanged: (val) => _onPincodeChanged(val),
                  decoration: InputDecoration(
                    hintText: tr('address_form.e_g_474001'),
                    prefixIcon: const Icon(Icons.pin_drop_rounded, color: FixKaroTheme.softFawn),
                    suffixIcon: _isLoadingPin
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : _pinResult.status == PinCodeStatus.success
                            ? const Icon(Icons.check_circle_rounded, color: FixKaroDesignSystem.successGreen)
                            : null,
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return tr('address_form.pin_required');
                    }
                    if (val.trim().length != 6 || !PinCodeLookupService.isValidPinCode(val.trim())) {
                      return tr('address_form.pin_invalid');
                    }
                    return null;
                  },
                ),

                // PIN Success Status / Locality Picker / Error State
                if (_pinResult.status == PinCodeStatus.success) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                      border: Border.all(color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.check_circle_outline_rounded, size: 16, color: FixKaroDesignSystem.successGreen),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                tr('address_form.resolved', {'city': _pinResult.city, 'state': _pinResult.state}),
                                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                      color: FixKaroDesignSystem.successGreen,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        if (_pinResult.localities.length > 1) ...[
                          const SizedBox(height: 8),
                          Text(tr('address_form.select_locality_post_office'), style: Theme.of(context).textTheme.labelMedium),
                          const SizedBox(height: 4),
                          DropdownButtonFormField<String>(
                            initialValue: _selectedLocality,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            items: _pinResult.localities.map((loc) {
                              return DropdownMenuItem<String>(
                                value: loc.name,
                                child: Text(loc.name, overflow: TextOverflow.ellipsis),
                              );
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  _selectedLocality = val;
                                  _areaController.text = val;
                                });
                              }
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ] else if (_pinError != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, size: 16, color: FixKaroDesignSystem.warningAmber),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _pinError!,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: FixKaroDesignSystem.warningAmber),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _onPincodeChanged(_pincodeController.text),
                        child: Text(tr('address_form.retry')),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: FixKaroDesignSystem.spacingMd),

                // City & State Fields (Auto-filled via PIN, but editable)
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('address_form.city'), style: Theme.of(context).textTheme.labelLarge),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _cityController,
                            decoration: InputDecoration(hintText: tr('address_form.e_g_chennai')),
                            validator: (val) => (val == null || val.trim().isEmpty) ? tr('address_form.city_required') : null,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('address_form.state'), style: Theme.of(context).textTheme.labelLarge),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _stateController,
                            decoration: InputDecoration(hintText: tr('address_form.e_g_tamil_nadu')),
                            validator: (val) => (val == null || val.trim().isEmpty) ? tr('address_form.state_required') : null,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingMd),

                // House/Flat/Block & Building/Society
                Text(tr('address_form.house_flat_block_no'), style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _houseController,
                  decoration: InputDecoration(hintText: tr('address_form.e_g_flat_402_block')),
                  validator: (val) => (val == null || val.trim().isEmpty) ? tr('address_form.house_required') : null,
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingMd),

                Text(tr('address_form.building_society_name_optional'), style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _buildingController,
                  decoration: InputDecoration(hintText: tr('address_form.e_g_sunshine_apartments')),
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingMd),

                // Street & Area/Locality
                Text(tr('address_form.street_road_name'), style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _streetController,
                  decoration: InputDecoration(hintText: tr('address_form.e_g_nelson_mandela_marg')),
                  validator: (val) => (val == null || val.trim().isEmpty) ? tr('address_form.street_required') : null,
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingMd),

                Text(tr('address_form.area_locality'), style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _areaController,
                  decoration: InputDecoration(hintText: tr('address_form.e_g_vasant_kunj')),
                  validator: (val) => (val == null || val.trim().isEmpty) ? tr('address_form.area_required') : null,
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingMd),

                Text(tr('address_form.contact_number'), style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _contactController,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  decoration: InputDecoration(hintText: tr('address_form.e_g_9876543210')),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return tr('address_form.contact_required');
                    }
                    if (val.trim().replaceAll(RegExp(r'\D'), '').length != 10) {
                      return tr('address_form.contact_invalid');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingMd),

                // Default Address Switch
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('address_form.set_as_default_address')),
                  subtitle: Text(tr('address_form.use_this_address_as_primary')),
                  value: _isDefault,
                  activeThumbColor: FixKaroTheme.softFawn,
                  onChanged: (val) => setState(() => _isDefault = val),
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingLg),

                if (_saveError != null) ...[
                  Text(_saveError!,
                      key: const Key('address_save_error'),
                      style: const TextStyle(color: FixKaroDesignSystem.errorRose)),
                  const SizedBox(height: FixKaroDesignSystem.spacingSm),
                ],

                // Save Action Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isSaving ? null : _saveAddress,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: FixKaroTheme.carbonBlack),
                          )
                        : const Icon(Icons.check_rounded),
                    label: Text(_isSaving
                        ? tr('address_form.saving_address')
                        : (isEditing ? tr('address_form.update_address') : tr('address_form.save_address'))),
                  ),
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingMd),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
