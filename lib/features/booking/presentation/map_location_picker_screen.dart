import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../home/data/location_service.dart';
import '../../home/data/location_state.dart';
import '../../../core/services/localization_service.dart';

class LocationPickResult {
  const LocationPickResult({
    required this.latitude,
    required this.longitude,
    this.city,
    this.state,
    this.pincode,
    this.streetArea,
    this.landmark,
    this.formattedAddress,
  });

  final double latitude;
  final double longitude;
  final String? city;
  final String? state;
  final String? pincode;
  final String? streetArea;
  final String? landmark;
  final String? formattedAddress;
}

class MapLocationPickerScreen extends StatefulWidget {
  const MapLocationPickerScreen({
    super.key,
    this.initialLatitude,
    this.initialLongitude,
    this.initialCity,
    this.initialPincode,
  });

  final double? initialLatitude;
  final double? initialLongitude;
  final String? initialCity;
  final String? initialPincode;

  @override
  State<MapLocationPickerScreen> createState() => _MapLocationPickerScreenState();
}

class _MapLocationPickerScreenState extends State<MapLocationPickerScreen> {
  final FixKaroLocationService _locationService = const FixKaroLocationService();

  GoogleMapController? _mapController;
  late double _latitude;
  late double _longitude;
  double _currentZoom = 16.0;
  bool _isDetecting = false;
  bool _isGeocoding = false;
  // The address lookup failed (offline or slow): offer Retry instead of silently showing only coordinates
  bool _geocodeFailed = false;
  String? _geocodedAddress;
  String? _detectedCity;
  String? _detectedState;
  String? _detectedPincode;
  String? _detectedRoad;
  String? _permissionError;

  /// False while the pin is only our starting guess.
  bool _pinChosen = false;

  @override
  void initState() {
    super.initState();
    _latitude = widget.initialLatitude ?? 26.2183; // Gwalior, the pilot city
    _longitude = widget.initialLongitude ?? 78.1828;
    _pinChosen = widget.initialLatitude != null && widget.initialLongitude != null;
    _detectedCity = widget.initialCity;
    _detectedPincode = widget.initialPincode;

    if (widget.initialLatitude == null) {
      _detectCurrentLocation();
    } else {
      _reverseGeocode(_latitude, _longitude);
    }
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _detectCurrentLocation() async {
    setState(() {
      _isDetecting = true;
      _permissionError = null;
    });

    final state = await _locationService.detectCurrentLocation();

    if (!mounted) return;

    setState(() {
      _isDetecting = false;
      if (state.status == FixKaroLocationStatus.permissionDenied) {
        _permissionError = tr('map_location_picker.permission_denied');
      } else if (state.status == FixKaroLocationStatus.unavailable || state.status == FixKaroLocationStatus.error) {
        _permissionError = state.message ?? tr('map_location_picker.detection_unavailable');
      } else if (state.latitude != null && state.longitude != null) {
        _pinChosen = true; // GPS found the spot, even if the camera does not move
        _latitude = state.latitude!;
        _longitude = state.longitude!;
        _detectedCity = state.cityName;
        _animateCameraTo(_latitude, _longitude);
        _reverseGeocode(_latitude, _longitude);
      }
    });
  }

  void _animateCameraTo(double lat, double lon) {
    _mapController?.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(
          target: LatLng(lat, lon),
          zoom: _currentZoom,
        ),
      ),
    );
  }

  Future<void> _reverseGeocode(double lat, double lon) async {
    setState(() {
      _isGeocoding = true;
      _geocodeFailed = false;
    });
    try {
      final uri = Uri.parse('https://nominatim.openstreetmap.org/reverse?lat=$lat&lon=$lon&format=json');
      final response = await http.get(uri, headers: {
        'User-Agent': 'FixKaroApp/1.0',
      }).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final address = data['address'] as Map<String, dynamic>?;
        if (address != null && mounted) {
          setState(() {
            _detectedCity = address['city'] ?? address['town'] ?? address['village'] ?? address['state_district'] ?? _detectedCity;
            _detectedState = address['state'] ?? _detectedState;
            _detectedPincode = address['postcode'] ?? _detectedPincode;
            _detectedRoad = address['road'] ?? address['suburb'] ?? address['neighbourhood'];
            _geocodedAddress = data['display_name'] as String?;
            _isGeocoding = false;
          });
          return;
        }
      }
    } catch (_) {
      // Safe fallback
    }

    if (mounted) {
      setState(() {
        _isGeocoding = false;
        _geocodeFailed = true;
        _geocodedAddress = tr('map_location_picker.selected_coordinates', {'lat': _latitude.toStringAsFixed(4), 'lng': _longitude.toStringAsFixed(4)});
      });
    }
  }

  void _onCoordinatesNudge(double deltaLat, double deltaLon) {
    setState(() {
      _pinChosen = true;
      _latitude = (_latitude + deltaLat).clamp(-90.0, 90.0);
      _longitude = (_longitude + deltaLon).clamp(-180.0, 180.0);
    });
    _animateCameraTo(_latitude, _longitude);
    _reverseGeocode(_latitude, _longitude);
  }

  void _confirmLocation() {
    final result = LocationPickResult(
      latitude: _latitude,
      longitude: _longitude,
      city: _detectedCity,
      state: _detectedState,
      pincode: _detectedPincode,
      streetArea: _detectedRoad,
      formattedAddress: _geocodedAddress,
    );
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('map_location_picker.set_service_location')),
        actions: [
          IconButton(
            onPressed: _isDetecting ? null : _detectCurrentLocation,
            icon: const Icon(Icons.my_location_rounded),
            tooltip: tr('map_location_picker.my_current_location'),
          ),
        ],
      ),
      body: Stack(
        children: [
          // Native Interactive Google Map
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: LatLng(_latitude, _longitude),
              zoom: _currentZoom,
            ),
            onMapCreated: (controller) {
              _mapController = controller;
            },
            onCameraMove: (position) {
              if (!_pinChosen && (position.target.latitude != _latitude || position.target.longitude != _longitude)) {
                setState(() => _pinChosen = true);
              }
              _latitude = position.target.latitude;
              _longitude = position.target.longitude;
              _currentZoom = position.zoom;
            },
            onCameraIdle: () {
              _reverseGeocode(_latitude, _longitude);
            },
            myLocationEnabled: true,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            compassEnabled: true,
            mapToolbarEnabled: false,
          ),

          // Center Pin Indicator positioned above map center
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: FixKaroTheme.softFawn,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2)),
                    ],
                  ),
                  child: Text(
                    _isGeocoding
                        ? tr('map_location_picker.locating')
                        : (_detectedCity ?? tr('map_location_picker.service_spot')),
                    style: const TextStyle(
                      color: FixKaroTheme.carbonBlack,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Icon(
                  Icons.location_pin,
                  size: 48,
                  color: FixKaroTheme.softFawn,
                ),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: Colors.black38,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 3,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 48), // offsets pin point to true map center
              ],
            ),
          ),

          // Pan/Zoom Guidance Badge
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.touch_app_outlined, color: Colors.white, size: 16),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        tr('map_location_picker.drag_map_to_position_pin'),
                        style: TextStyle(color: Colors.white, fontSize: 12),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Zoom & Fine Tuning Controls
          Positioned(
            right: 16,
            bottom: 220,
            child: Column(
              children: [
                _MapControlButton(
                  icon: Icons.add_rounded,
                  onTap: () {
                    _currentZoom = (_currentZoom + 1).clamp(3.0, 20.0);
                    _mapController?.animateCamera(CameraUpdate.zoomIn());
                  },
                ),
                const SizedBox(height: 6),
                _MapControlButton(
                  icon: Icons.remove_rounded,
                  onTap: () {
                    _currentZoom = (_currentZoom - 1).clamp(3.0, 20.0);
                    _mapController?.animateCamera(CameraUpdate.zoomOut());
                  },
                ),
                const SizedBox(height: 12),
                _MapControlButton(
                  icon: Icons.navigation_rounded,
                  onTap: () => _onCoordinatesNudge(0.0005, 0),
                  tooltip: tr('map_location_picker.nudge_north'),
                ),
              ],
            ),
          ),

          // Bottom Location Confirmation Card
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
              decoration: const BoxDecoration(
                color: FixKaroDesignSystem.cardSurface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                boxShadow: [
                  BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, -2)),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_permissionError != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.orange.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.info_outline_rounded, color: Colors.orange, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _permissionError!,
                                style: const TextStyle(color: Colors.brown, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const CircleAvatar(
                          backgroundColor: FixKaroDesignSystem.heroSurface,
                          child: Icon(Icons.location_on_rounded, color: FixKaroTheme.softFawn),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _detectedRoad ?? _detectedCity ?? tr('map_location_picker.selected_location'),
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _geocodedAddress ?? tr('map_location_picker.lat_lon', {'_latitude': _latitude.toStringAsFixed(5), '_longitude': _longitude.toStringAsFixed(5)}),
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: FixKaroTheme.mutedText,
                                    ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                tr('map_location_picker.lat_lon', {'_latitude': _latitude.toStringAsFixed(5), '_longitude': _longitude.toStringAsFixed(5)}),
                                style: const TextStyle(fontSize: 11, color: Colors.grey),
                              ),
                              if (_geocodeFailed && !_isGeocoding)
                                TextButton.icon(
                                  key: const Key('map_geocode_retry'),
                                  onPressed: () => _reverseGeocode(_latitude, _longitude),
                                  icon: const Icon(Icons.refresh_rounded, size: 16),
                                  label: Text(tr('map.address_lookup_failed_retry')),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        // Not while the address is still being looked up
                        onPressed: _isGeocoding || !_pinChosen ? null : _confirmLocation,
                        icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                        label: Text(tr('map_location_picker.confirm_service_location')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 3,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Tooltip(
          message: tooltip ?? '',
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(icon, size: 20, color: FixKaroTheme.carbonBlack),
          ),
        ),
      ),
    );
  }
}
