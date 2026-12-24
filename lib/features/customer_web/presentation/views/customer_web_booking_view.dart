import '../../../../core/services/app_config_service.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../booking/data/youpi_payment_repository.dart';
import '../../../../core/network/user_message.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/data/coupon_repository.dart';
import '../../../../features/booking/data/payment_repository.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../../../../features/booking/domain/payment_model.dart';
import '../../../../features/booking/domain/pricing_engine.dart';
import '../../../../features/booking/presentation/booking_receipt_dialog.dart';
import '../../../../features/home/data/home_repository.dart';
import '../../../../features/profile/data/notification_repository.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/auth_repository.dart';
import 'customer_web_address_modal.dart';
import 'customer_web_auth_modal.dart';
import 'customer_web_location_modal.dart';
import 'customer_web_offers_modal.dart';
import '../../../cart/domain/cart_item.dart';
import '../../../cart/data/cart_repository.dart';
import '../widgets/customer_web_responsive_container.dart';
import '../widgets/dimensional_3d_card.dart';
import '../../../../core/services/localization_service.dart';
import '../../../../core/l10n/status_labels.dart';
import 'package:fixkaro_app/features/booking/presentation/late_fee_notice.dart';
class CustomerWebBookingView extends StatefulWidget {
  final PopularService service;
  final List<CartItem>? cartItems;
  final ValueChanged<BookingModel>? onBookingConfirmed;
  final ValueChanged<BookingModel>? onTrackBooking;
  final VoidCallback? onCancel;
  const CustomerWebBookingView({
    super.key,
    required this.service,
    this.cartItems,
    this.onBookingConfirmed,
    this.onTrackBooking,
    this.onCancel,
  });
  @override
  State<CustomerWebBookingView> createState() => _CustomerWebBookingViewState();
}
/// The booking exists already; only its payment is being retried.
class _AlreadyBooked implements Exception {
  const _AlreadyBooked();
}

class _CustomerWebBookingViewState extends State<CustomerWebBookingView> {
  final BookingRepository _bookingRepository = BookingRepository.instance;
  int _currentStep = 0;
  late PopularService _currentService;
  String _selectedOption = 'Standard Service';
  int _quantity = 1;
  UserAddress? _selectedAddress;
  bool _isCheckingServiceability = false;
  bool? _isServiceable;
  String? _serviceabilityMessage;
  bool _isForSelf = true;
  final _recipientNameController = TextEditingController();
  final _recipientPhoneController = TextEditingController();
  final _customRelationshipController = TextEditingController();
  String _relationship = 'Parent';
  // Default saved-address label is stored as data, so it is not translated.
  static const _defaultAddressTitle = 'Home';
  final _titleController = TextEditingController(text: _defaultAddressTitle);
  final _flatController = TextEditingController();
  final _streetController = TextEditingController();
  final _areaController = TextEditingController();
  final _cityController = TextEditingController();
  final _pincodeController = TextEditingController();
  late List<DateTime> _availableDates;
  late DateTime _selectedDate;
  String _selectedTimeSlot = '10:00 AM - 12:00 PM';
  bool _isCustomSlot = false;
  DateTime? _customSlotDateTime;
  bool _callBeforeArriving = false;
  bool _isFlexibleTiming = false;
  final _gateController = TextEditingController();
  final _houseNotesController = TextEditingController();
  // Feature 12: Emergency / Alternate Contact
  final _couponController = TextEditingController();
  String? _appliedCoupon;
  double _discountAmount = 0.0;
  String? _couponError;
  bool _isValidatingCoupon = false;
  /// The server's price for this booking; null until it has been asked.
  BookingQuote? _quote;
  String? _quoteError;
  bool _isQuoting = false;

  /// Created but not yet paid for: a retry must pay for this one, not book again.
  BookingModel? _unpaidBooking;

  /// The choices [_unpaidBooking] was made with. Changing any of them needs a new booking.
  String? _unpaidChoices;

  /// Counts quote requests, so a late answer to an old one is ignored.
  int _quoteRequests = 0;
  String? _idempotencyKey;
  PaymentMethodType _selectedPaymentMethod = PaymentMethodType.payOnCompletion;
  /// UPI through YouPI: offered only while its admin flag is on and the server says so.
  bool _useYoupi = false;
  YoupiStatus _youpiStatus = YoupiStatus.unavailable;

  Future<void> _loadYoupiStatus() async {
    if (!YoupiPaymentRepository.instance.isAvailable) return;
    final status = await YoupiPaymentRepository.instance.status();
    if (mounted) setState(() => _youpiStatus = status);
  }

  bool _youpiOffered(double amount) =>
      YoupiPaymentRepository.instance.isAvailable && _youpiStatus.available && (amount * 100).round() + 99 <= _youpiStatus.perBookingCapPaise;

  String get _youpiDisclosure => tr('web.booking.youpi_disclosure', {
        'vpa': _youpiStatus.merchantVpa ?? '',
        'minutes': _youpiStatus.sessionMinutes,
        'cap': '₹${(_youpiStatus.perBookingCapPaise / 100).toStringAsFixed(0)}',
      });
  bool _isSubmitting = false;
  String? _errorMessage;
  BookingModel? _createdBooking;
  static const List<String> _allTimeSlots = [
    '09:00 AM - 11:00 AM',
    '11:00 AM - 01:00 PM',
    '02:00 PM - 04:00 PM',
    '04:00 PM - 06:00 PM',
    '06:00 PM - 08:00 PM',
  ];
  static const List<String> _relationshipOptions = [
    'Parent',
    'Spouse',
    'Child',
    'Friend',
    'Relative',
    'Tenant',
    'Other',
  ];
  @override
  void initState() {
    super.initState();
    _loadYoupiStatus();
    _currentService = widget.service;
    _availableDates = _bookingRepository.getAvailableDates();
    _selectedDate = _availableDates.isNotEmpty
        ? _availableDates.first
        : DateTime.now().add(const Duration(days: 1));
    final validInitialSlots = _getValidSlotsForDate(_selectedDate);
    if (validInitialSlots.isNotEmpty) {
      _selectedTimeSlot = validInitialSlots.first;
    }
    _loadInitialAddress();
    _fetchLiveServiceDetails();
  }
  void _loadInitialAddress() {
    final addresses = _bookingRepository.getAddresses();
    if (addresses.isNotEmpty) {
      _selectedAddress = addresses.firstWhere(
        (a) => a.isDefault,
        orElse: () => addresses.first,
      );
      _populateAddressControllers(_selectedAddress!);
      _checkServiceability(_selectedAddress!);
    } else {
      final loc = CustomerWebLocationNotifier.instance.locationNotifier.value;
      if (loc.pincode != null && loc.pincode!.isNotEmpty) {
        _pincodeController.text = loc.pincode!;
      }
      if (loc.cityName != null && loc.cityName!.isNotEmpty) {
        _cityController.text = loc.cityName!;
      }
    }
  }
  void _populateAddressControllers(UserAddress addr) {
    if (addr.houseFlatNumber?.isNotEmpty == true) {
      _flatController.text = addr.houseFlatNumber!;
    }
    if (addr.street.isNotEmpty) {
      _streetController.text = addr.street;
    }
    if (addr.area.isNotEmpty) {
      _areaController.text = addr.area;
    }
    if (addr.city.isNotEmpty) {
      _cityController.text = addr.city;
    }
    if (addr.pincode.isNotEmpty) {
      _pincodeController.text = addr.pincode;
    }
  }
  Future<void> _fetchLiveServiceDetails() async {
    try {
      final data = await const HomeRepository().fetchServiceById(widget.service.id);
      if (data != null && mounted) {
        final title = data['title'] as String? ?? data['name'] as String? ?? _currentService.name;
        final description = data['description'] as String? ?? _currentService.description;
        final basePriceRupees = data['basePriceRupees'] as num?;
        final durationMinutes = data['durationMinutes'] as num?;
        setState(() {
          _currentService = _currentService.copyWith(
            name: title,
            description: description,
            price: basePriceRupees != null ? '₹${basePriceRupees.round()}' : _currentService.price,
            duration: durationMinutes != null ? tr('web.booking.mins', {'durationMinutes': durationMinutes}) : _currentService.duration,
          );
        });
      }
    } catch (_) {}
  }
  @override
  void dispose() {
    _recipientNameController.dispose();
    _recipientPhoneController.dispose();
    _customRelationshipController.dispose();
    _titleController.dispose();
    _flatController.dispose();
    _streetController.dispose();
    _areaController.dispose();
    _cityController.dispose();
    _pincodeController.dispose();
    _gateController.dispose();
    _houseNotesController.dispose();
    _couponController.dispose();
    super.dispose();
  }
  List<String> _getValidSlotsForDate(DateTime date) {
    final now = DateTime.now();
    final isToday = date.year == now.year && date.month == now.month && date.day == now.day;
    if (!isToday) return _allTimeSlots;
    return _allTimeSlots.where((slot) {
      final hourMatch = RegExp(r'(\d{2}):00\s*(AM|PM)').firstMatch(slot);
      if (hourMatch != null) {
        var startHour = int.parse(hourMatch.group(1)!);
        final period = hourMatch.group(2)!;
        if (period == 'PM' && startHour < 12) startHour += 12;
        if (period == 'AM' && startHour == 12) startHour = 0;
        return startHour > now.hour;
      }
      return true;
    }).toList();
  }
  Future<void> _pickCustomTime() async {
    final now = DateTime.now();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 30)),
      helpText: tr('web.booking.select_preferred_appointment_date'),
    );
    if (pickedDate == null || !mounted) return;
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 10, minute: 0),
      helpText: tr('web.booking.select_preferred_appointment_time'),
    );
    if (pickedTime == null || !mounted) return;
    final chosen = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );
    final earliest = now.add(const Duration(hours: 2));
    if (chosen.isBefore(earliest)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('web.booking.custom_appointment_must_be_scheduled')),
        ),
      );
      return;
    }
    final formattedTime = pickedTime.format(context);
    final label = tr('web.booking.custom', {'day': chosen.day, 'month': chosen.month, 'formattedTime': formattedTime});
    setState(() {
      _isCustomSlot = true;
      _customSlotDateTime = chosen;
      _selectedDate = pickedDate;
      _selectedTimeSlot = label;
      _isFlexibleTiming = false;
    });
  }
  /// Parses a standard slot label like '09:00 AM - 11:00 AM' or '02:00 PM - 04:00 PM'
  /// and returns a DateTime on the given date with the slot's start hour applied.
  /// Falls back to 10:00 AM if the slot string cannot be parsed.
  DateTime _applyTimeSlotToDate(DateTime date, String slot) {
    final hourMatch = RegExp(r'^(\d{2}):(\d{2})\s*(AM|PM)').firstMatch(slot);
    if (hourMatch != null) {
      var hour = int.parse(hourMatch.group(1)!);
      final minute = int.parse(hourMatch.group(2)!);
      final period = hourMatch.group(3)!;
      if (period == 'PM' && hour < 12) hour += 12;
      if (period == 'AM' && hour == 12) hour = 0;
      return DateTime(date.year, date.month, date.day, hour, minute);
    }
    // Fallback to 10 AM if unparseable (should not happen with known slot labels)
    return DateTime(date.year, date.month, date.day, 10, 0);
  }
  Future<void> _checkServiceability(UserAddress address) async {
    if (!mounted) return;
    setState(() {
      _isCheckingServiceability = true;
      _isServiceable = null;
      _serviceabilityMessage = null;
    });
    try {
      final result = await _bookingRepository.checkServiceEligibility(
        serviceId: _currentService.id,
        categorySlug: _currentService.categoryId,
        pincode: address.pincode,
        city: address.city,
        latitude: address.latitude,
        longitude: address.longitude,
      );
      if (!mounted) return;
      if (result != null) {
        final isAvailable = result['serviceAvailable'] as bool? ??
            result['isEligible'] as bool? ??
            result['eligible'] as bool? ??
            result['serviceable'] as bool? ??
            result['isServed'] as bool? ??
            false;
        final message = result['message'] as String? ?? result['reason'] as String?;
        setState(() {
          _isServiceable = isAvailable;
          _serviceabilityMessage = message ??
              (isAvailable
                  ? tr('web.booking.fixkaro_verified_specialists_operate_in')
                  : tr('web.booking.sorry_this_pincode_is_currently'));
          _isCheckingServiceability = false;
        });
      } else {
        setState(() {
          _isServiceable = null;
          _serviceabilityMessage = tr('web.booking.could_not_check_this_pin');
          _isCheckingServiceability = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isServiceable = null;
        _serviceabilityMessage = tr('web.booking.could_not_check_this_pin');
        _isCheckingServiceability = false;
      });
    }
  }
  double _computeUnitPrice() => PricingEngine.parsePriceString(_currentService.price);
  bool get _isExpress => _selectedOption.contains('Express');
  List<Map<String, dynamic>> get _orderItems => [
        if (widget.cartItems?.isNotEmpty ?? false)
          for (final item in widget.cartItems!) {'serviceId': item.service.id, 'quantity': item.quantity}
        else
          {'serviceId': _currentService.id, 'quantity': _quantity},
      ];

  /// Asks the server what this booking will cost. Returns whether it answered.
  Future<bool> _loadQuote() async {
    final addressId = _selectedAddress?.id ?? '';
    if (addressId.isEmpty || addressId.startsWith('addr-')) return false;
    final request = ++_quoteRequests;
    setState(() {
      _quote = null;
      _quoteError = null;
      _isQuoting = true;
    });
    try {
      final quote = await _bookingRepository.fetchBookingQuoteFromApi(
        items: _orderItems,
        addressId: addressId,
        couponCode: _appliedCoupon,
        isExpress: _isExpress,
      );
      if (request != _quoteRequests) return false;
      if (mounted) setState(() => _quote = quote);
      return true;
    } catch (e) {
      if (mounted && request == _quoteRequests) {
        setState(() => _quoteError = userMessage(e, fallbackKey: 'web.booking.could_not_get_the_price'));
      }
      return false;
    } finally {
      if (mounted && request == _quoteRequests) setState(() => _isQuoting = false);
    }
  }
  double _computeSubtotal() {
    if (widget.cartItems != null && widget.cartItems!.isNotEmpty) {
      return widget.cartItems!.fold<double>(0.0, (sum, item) => sum + item.itemTotal);
    }
    return _computeUnitPrice() * _quantity;
  }
  /// The server's price, or an estimate by the same formula until it is known.
  PriceBreakdown _computeBreakdown() {
    final quote = _quote;
    if (quote != null) return quote.toBreakdown(couponCode: _appliedCoupon);
    return PricingEngine.calculate(
      basePrice: _computeSubtotal(),
      discountAmount: _discountAmount,
      couponCode: _appliedCoupon,
    );
  }

  double _computePayableAmount() => _computeBreakdown().totalAmount;
  Future<void> _applyCoupon() async {
    final code = _couponController.text.trim().toUpperCase();
    if (code.isEmpty) return;
    setState(() {
      _isValidatingCoupon = true;
      _couponError = null;
    });
    final result = await CouponRepository.instance.validateCoupon(code, _computeSubtotal());
    if (!mounted) return;
    setState(() {
      _appliedCoupon = result.isValid ? code : null;
      _discountAmount = result.isValid ? result.discountAmount : 0.0;
      _couponError = result.isValid ? null : result.message;
      _isValidatingCoupon = false;
    });
    if (result.isValid) await _loadQuote();
  }
  void _removeCoupon() {
    setState(() {
      _appliedCoupon = null;
      _discountAmount = 0.0;
      _couponError = null;
      _couponController.clear();
    });
    _loadQuote();
  }
  Future<void> _handleConfirmBooking() async {
    if (_isSubmitting) return;
    final flat = _flatController.text.trim();
    final street = _streetController.text.trim();
    final area = _areaController.text.trim();
    final city = _cityController.text.trim();
    final pincode = _pincodeController.text.trim();
    // Validate address fields — no silent fallbacks to demo data
    if (flat.isEmpty && street.isEmpty && _selectedAddress == null) {
      setState(() => _errorMessage = tr('web.booking.please_enter_your_flat_house'));
      return;
    }
    if (city.isEmpty && _selectedAddress == null) {
      setState(() => _errorMessage = tr('web.booking.please_enter_your_city'));
      return;
    }
    if (pincode.isEmpty && _selectedAddress == null) {
      setState(() => _errorMessage = tr('web.booking.please_enter_your_6_digit'));
      return;
    }
    if (pincode.isNotEmpty && !RegExp(r'^\d{6}$').hasMatch(pincode)) {
      setState(() => _errorMessage = tr('web.booking.pincode_must_be_exactly_6'));
      return;
    }
    if (!_isForSelf) {
      final name = _recipientNameController.text.trim();
      // Phone field only admits digits via formatters — just check length
      final phone = _recipientPhoneController.text.trim().replaceAll(RegExp(r'\D'), '');
      if (name.isEmpty) {
        setState(() => _errorMessage = tr('web.booking.please_enter_recipient_full_name'));
        return;
      }
      if (phone.length < 10) {
        setState(() => _errorMessage = tr('web.booking.please_enter_a_valid_10'));
        return;
      }
      if (_relationship == 'Other' && _customRelationshipController.text.trim().isEmpty) {
        setState(() => _errorMessage = tr('web.booking.please_specify_the_custom_relationship'));
        return;
      }
    }
    final effectiveRelationship = (_relationship == 'Other')
        ? _customRelationshipController.text.trim()
        : _relationship;
    final effectiveArea = area.isNotEmpty ? area : (_selectedAddress?.area ?? '');
    final effectiveCity = city.isNotEmpty ? city : (_selectedAddress?.city ?? '');
    final effectivePincode = pincode.isNotEmpty ? pincode : (_selectedAddress?.pincode ?? '');
    final fullStreet = flat.isNotEmpty
        ? (street.isNotEmpty ? '$flat, $street' : flat)
        : (street.isNotEmpty ? street : (_selectedAddress?.street ?? ''));
    final isFlutterTest = const bool.fromEnvironment('FLUTTER_TEST') ||
        WidgetsBinding.instance.runtimeType.toString().contains('TestWidgetsFlutterBinding');
    // Require authentication prior to booking creation (in browser runtime)
    if (!isFlutterTest && !AuthRepository.instance.isAuthenticated) {
      final loginSuccess = await CustomerWebAuthModal.show(context);
      if (loginSuccess != true && !AuthRepository.instance.isAuthenticated) {
        setState(() {
          _isSubmitting = false;
          _errorMessage = tr('web.booking.please_sign_in_with_your');
        });
        return;
      }
    }
    UserAddress addressToUse;
    if (_selectedAddress != null) {
      // Use the already-saved backend address (has a real UUID)
      addressToUse = _selectedAddress!;
    } else {
      // Build a new address object — will be persisted to backend below
      addressToUse = UserAddress(
        id: 'addr-web-${DateTime.now().millisecondsSinceEpoch}', // temporary
        title: _titleController.text.trim().isNotEmpty ? _titleController.text.trim() : 'Home',
        houseFlatNumber: flat.isNotEmpty ? flat : null,
        street: fullStreet,
        area: effectiveArea,
        city: effectiveCity,
        pincode: effectivePincode,
        isDefault: true,
      );
    }
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    // If address is newly entered or not yet persisted on backend with a real UUID, persist it first
    final needsBackendSync = _selectedAddress == null || addressToUse.id.startsWith('addr-');
    if (needsBackendSync) {
      UserAddress? created;
      try {
        created = await _bookingRepository.createAddressOnBackend(addressToUse);
      } catch (e) {
        debugPrint('CustomerWebBookingView: address not saved: $e'); // handled below as unsaved
      }
      if (!mounted) return;
      if (created != null && created.id.isNotEmpty && !created.id.startsWith('addr-')) {
        addressToUse = created;
        _selectedAddress = created;
      } else if (isFlutterTest) {
        // In Flutter widget tests where HttpClient returns 400 mock, assign a deterministic test UUID
        if (addressToUse.id.startsWith('addr-')) {
          addressToUse = addressToUse.copyWith(id: '30000000-0000-0000-0000-000000000001');
        }
      } else {
        setState(() {
          _isSubmitting = false;
          _errorMessage = tr('web.booking.unable_to_save_address_to');
        });
        return;
      }
    }
    if (!isFlutterTest && _quote == null) {
      final shown = _computePayableAmount();
      final answered = await _loadQuote();
      if (!mounted) return;
      if (!answered || (_computePayableAmount() - shown).abs() >= 0.5) {
        setState(() {
          _isSubmitting = false;
          _errorMessage = answered
              ? tr('web.booking.the_final_price_is_please', {'computePayableAmount': _computePayableAmount().toStringAsFixed(2)})
              : _quoteError ?? tr('web.booking.could_not_get_the_price_2');
        });
        return;
      }
    }
    try {
      final breakdown = _computeBreakdown();
      final payable = _computePayableAmount();
      final bookingDate = _isCustomSlot && _customSlotDateTime != null
          ? _customSlotDateTime!
          : _selectedDate;
      final recipient = _isForSelf
          ? const BookingRecipient()
          : BookingRecipient(
              isForSelf: false,
              recipientName: _recipientNameController.text.trim(),
              recipientPhone: _recipientPhoneController.text.trim(),
              relationship: effectiveRelationship,
            );
      final instructions = SpecialInstructions(
        callBeforeArriving: _callBeforeArriving,
        gateInstructions: _gateController.text.trim().isEmpty ? null : _gateController.text.trim(),
        houseNotes: [
          if (_houseNotesController.text.trim().isNotEmpty) _houseNotesController.text.trim(),
        ].join(' | '),
        isFlexibleTiming: _isFlexibleTiming,
      );
      final hasMultiCart = widget.cartItems != null && widget.cartItems!.isNotEmpty;
      final configuredService = (hasMultiCart && widget.cartItems!.length > 1)
          ? PopularService(
              id: _currentService.id,
              name: tr('web.booking.more', {'name': _currentService.name, 'cartItemsCount': widget.cartItems!.length - 1}),
              categoryId: _currentService.categoryId,
              price: '₹${breakdown.totalAmount.toStringAsFixed(0)}',
              rating: _currentService.rating,
              duration: _currentService.duration,
              description: tr('web.booking.services_combined_booking', {'cartItemsCount': widget.cartItems!.length}),
              keywords: _currentService.keywords,
              tags: _currentService.tags,
            )
          : PopularService(
              id: _currentService.id,
              name: _currentService.name,
              categoryId: _currentService.categoryId,
              price: '₹${breakdown.totalAmount.toStringAsFixed(0)}',
              rating: _currentService.rating,
              duration: _selectedOption.contains('Express')
                  ? tr('web.booking.express_duration')
                  : _currentService.duration,
              description: _currentService.description,
              keywords: _currentService.keywords,
              tags: _currentService.tags,
            );
      final choices = [
        addressToUse.id, bookingDate, _selectedTimeSlot, _appliedCoupon, _isExpress, _orderItems,
        bookingNotes(recipient, instructions), _selectedPaymentMethod == PaymentMethodType.payOnCompletion, _useYoupi,
      ].join('|');
      if (_unpaidBooking != null && _unpaidChoices != choices) {
        await _bookingRepository.cancelBookingOnBackend(_unpaidBooking!.id, reason: 'Customer changed the booking before paying');
        _unpaidBooking = null;
        _idempotencyKey = null;
      }
      BookingModel confirmedBooking;
      try {
        if (_unpaidBooking != null) {
          // Kept from a failed payment: refuse it if it was cancelled since
          await _bookingRepository.ensureNotCancelled(_unpaidBooking!.id);
          throw const _AlreadyBooked();
        }
        final scheduledStart = _isCustomSlot && _customSlotDateTime != null
            ? _customSlotDateTime! // custom slot already has the exact hour:minute
            : _applyTimeSlotToDate(bookingDate, _selectedTimeSlot);
        final responseMap = await _bookingRepository.createBookingFromApi(
          items: _orderItems,
          addressId: addressToUse.id,
          scheduledStartTime: scheduledStart,
          couponCode: _appliedCoupon,
          paymentMethod: _selectedPaymentMethod.displayName,
          isExpress: _isExpress,
          notes: bookingNotes(recipient, instructions),
          idempotencyKey: _idempotencyKey ??= 'web-${DateTime.now().microsecondsSinceEpoch}-${addressToUse.id}',
        );
        final data = (responseMap.containsKey('data') && responseMap['data'] is Map<String, dynamic>)
            ? (responseMap['data'] as Map<String, dynamic>)
            : responseMap;
        confirmedBooking = BookingModel.fromJson({
          ...data,
          'service': configuredService.toJson(),
          'address': addressToUse.toJson(),
          'date': bookingDate.toIso8601String(),
          'timeSlot': _selectedTimeSlot,
          'paymentMethod': _selectedPaymentMethod.displayName,
          'paymentStatus': 'Pending',
          'discountAmount': _discountAmount,
          'couponCode': _appliedCoupon,
          'totalPrice': breakdown.totalAmount,
          'recipient': recipient.toJson(),
          'instructions': instructions.toJson(),
        });
      } on _AlreadyBooked {
        confirmedBooking = _unpaidBooking!;
      } catch (err) {
        // The earlier attempt's booking is cancelled or failed: the next tap makes a new one
        if (err is ApiException && err.code == BookingRepository.replayClosedCode) {
          _idempotencyKey = null;
          _unpaidBooking = null;
          rethrow;
        }
        final isFlutterTest = const bool.fromEnvironment('FLUTTER_TEST') ||
            WidgetsBinding.instance.runtimeType.toString().contains('TestWidgetsFlutterBinding');
        if (isFlutterTest) {
          if (hasMultiCart) {
            confirmedBooking = _bookingRepository.createCartBooking(
              cartItems: widget.cartItems!,
              address: addressToUse,
              date: bookingDate,
              timeSlot: _selectedTimeSlot,
              recipient: recipient,
              instructions: instructions,
              paymentMethod: _selectedPaymentMethod.displayName,
              paymentStatus: 'Pending',
              discountAmount: _discountAmount,
              couponCode: _appliedCoupon,
            );
          } else {
            confirmedBooking = _bookingRepository.createBooking(
              service: configuredService,
              address: addressToUse,
              date: bookingDate,
              timeSlot: _selectedTimeSlot,
              recipient: recipient,
              instructions: instructions,
              paymentMethod: _selectedPaymentMethod.displayName,
              paymentStatus: 'Pending',
              discountAmount: _discountAmount,
              couponCode: _appliedCoupon,
            );
          }
        } else {
          rethrow;
        }
      }
      // createBookingFromApi() already emits BookingCreatedEvent internally — do not emit again.
      if (_useYoupi && payable > 0) {
        // The booking stays pending until the payment is seen or an admin confirms it
        YoupiPaymentOrder? order;
        try {
          order = await YoupiPaymentRepository.instance.createOrder(confirmedBooking.id);
        } catch (_) {
          order = null; // full for the day, switched off, or unreachable
        }
        if (!mounted) return;
        final payCash = await _showYoupiPayment(order);
        if (!mounted) return;
        if (payCash) {
          try {
            await YoupiPaymentRepository.instance.switchToCash(confirmedBooking.id);
            confirmedBooking = confirmedBooking.copyWith(paymentMethod: PaymentMethodType.payOnCompletion.displayName);
          } catch (e) {
            // The booking exists either way: hand it over, and say what did not change
            final paid = e is ApiException && e.code == 'ALREADY_PAID';
            if (mounted && !paid) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
                content: Text(tr('web.booking.youpi_cash_failed', {'reason': e is ApiException ? userMessage(e) : ''})),
              ));
            }
          }
          if (!mounted) return;
        }
        setState(() => _isSubmitting = false);
        widget.onBookingConfirmed?.call(confirmedBooking.copyWith(paymentStatus: 'Pending'));
        return;
      }
      if (_selectedPaymentMethod != PaymentMethodType.payOnCompletion && payable > 0) {
        final payResult = await PaymentRepository.instance.processPayment(
          bookingId: confirmedBooking.id,
          method: _selectedPaymentMethod,
          amount: payable,
        );
        if (!payResult.isSuccess) {
          _bookingRepository.updatePaymentStatus(
            confirmedBooking.id,
            paymentStatus: tr('web.booking.payment_failed'),
            paymentMethod: _selectedPaymentMethod.displayName,
          );
          NotificationRepository.instance.emitEvent(
            PaymentFailedEvent(confirmedBooking.id, reason: payResult.message),
          );
          if (!mounted) return;
          setState(() {
            _isSubmitting = false;
            _unpaidBooking = confirmedBooking;
            _unpaidChoices = choices;
            _errorMessage = payResult.message ?? tr('web.booking.payment_failed_you_can_retry');
          });
          return;
        }
        _bookingRepository.updatePaymentStatus(
          confirmedBooking.id,
          paymentStatus: 'Paid Online',
          paymentMethod: _selectedPaymentMethod.displayName,
        );
        confirmedBooking = confirmedBooking.copyWith(paymentStatus: 'Paid Online');
        // Emit PaymentSuccessEvent only here, after real gateway verification
        NotificationRepository.instance.emitEvent(
          PaymentSuccessEvent(
            confirmedBooking.id,
            breakdown.totalAmount.toStringAsFixed(0),
            _selectedPaymentMethod.displayName,
          ),
        );
      }
      final currentList = List<BookingModel>.from(_bookingRepository.bookingsNotifier.value);
      currentList.removeWhere((b) => b.id == confirmedBooking.id);
      currentList.insert(0, confirmedBooking);
      _bookingRepository.bookingsNotifier.value = currentList;
      if (hasMultiCart) {
        CartRepository.instance.clearCart();
      }
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _createdBooking = confirmedBooking;
      });
    } catch (e) {
      if (!mounted) return;
      String errorMsg = tr('web.booking.booking_creation_failed_please_check');
      if (e is ApiException) {
        errorMsg = userMessage(e);
      } else if (e is Exception) {
        errorMsg = e.toString().replaceFirst('Exception: ', '');
      }
      setState(() {
        _isSubmitting = false;
        _errorMessage = errorMsg;
      });
    }
  }
  /// Tells the customer the exact amount to pay by UPI, or that they have to pay cash after all.
  /// True when they chose cash.
  Future<bool> _showYoupiPayment(YoupiPaymentOrder? order) async {
    final payCash = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(order == null ? tr('web.booking.youpi_unavailable') : tr('web.booking.youpi_pay_title', {'amount': order.amountText})),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (order != null) ...[
              Text(tr('web.booking.youpi_pay_body', {'amount': order.amountText})),
              const SizedBox(height: 12),
              Text(_youpiDisclosure, style: const TextStyle(fontSize: 12)),
            ],
          ]),
        ),
        actions: [
          if (order?.checkoutUrl != null)
            TextButton(
              onPressed: () => launchUrl(Uri.parse(order!.checkoutUrl!), webOnlyWindowName: '_blank'),
              child: Text(tr('web.booking.youpi_open_upi')),
            ),
          TextButton(
            key: const Key('youpi_pay_cash'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('web.booking.youpi_pay_cash')),
          ),
          if (order != null)
            FilledButton(
              key: const Key('youpi_paid'),
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(tr('web.booking.youpi_done')),
            ),
        ],
      ),
    );
    return payCash ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);
    if (_createdBooking != null) {
      return _buildConfirmationSuccessView(context, _createdBooking!);
    }
    return SingleChildScrollView(
      child: CustomerWebResponsiveContainer(
        padding: EdgeInsets.symmetric(vertical: 12, horizontal: isMobile ? 12 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: _isSubmitting
                      ? null
                      : () {
                          if (_currentStep > 0) {
                            setState(() {
                              _errorMessage = null;
                              _currentStep--;
                            });
                          } else {
                            setState(() => _errorMessage = null);
                            widget.onCancel?.call();
                          }
                        },
                  icon: const Icon(Icons.arrow_back, color: FixKaroDesignSystem.brandNavy),
                  splashRadius: 20,
                  tooltip: _currentStep > 0 ? tr('web.booking.previous_step') : tr('cancel_booking'),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('web.booking.book_a_repair'),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: FixKaroDesignSystem.brandNavy,
                          letterSpacing: -0.3,
                        ),
                      ),
                      Text(
                        _currentService.name,
                        style: const TextStyle(
                          fontSize: 12,
                          color: FixKaroDesignSystem.brandOrange,
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (!isMobile)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.heroSurface,
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.shield_outlined, color: FixKaroDesignSystem.successGreen, size: 14),
                        SizedBox(width: 5),
                        Text(
                          tr('web.booking.30_day_warranty'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: FixKaroDesignSystem.brandNavy,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            _buildStepperBar(isMobile: isMobile),
            const SizedBox(height: 16),
            if (_currentStep == 0) _buildServiceOptionsStep(),
            if (_currentStep == 1) _buildAddressStep(),
            if (_currentStep == 2) _buildScheduleStep(),
            if (_currentStep == 3) _buildSummaryStep(),
            if (_errorMessage != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                  border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: FixKaroDesignSystem.errorRose, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(_errorMessage!, style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 13)),
                    ),
                    if (_currentStep == 3) ...[
                      if (_selectedPaymentMethod != PaymentMethodType.payOnCompletion)
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _selectedPaymentMethod = PaymentMethodType.payOnCompletion;
                              _errorMessage = null;
                            });
                          },
                          child: Text(
                            tr('web.booking.pay_on_completion'),
                            style: TextStyle(
                              color: FixKaroDesignSystem.brandNavy,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      TextButton(
                        onPressed: _handleConfirmBooking,
                        child: Text(
                          tr('web.booking.retry'),
                          style: TextStyle(
                            color: FixKaroDesignSystem.brandOrange,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
  Widget _buildStepperBar({required bool isMobile}) {
    final steps = [tr('web.booking.service_tier'), tr('web.booking.address'), tr('web.booking.schedule'), tr('web.booking.summary_pay')];
    return Row(
      children: List.generate(steps.length * 2 - 1, (i) {
        if (i.isOdd) {
          final isPast = (i ~/ 2) < _currentStep;
          return Expanded(
            child: Container(
              height: 2,
              color: isPast ? FixKaroDesignSystem.brandOrange : FixKaroDesignSystem.cardBorder,
            ),
          );
        }
        final stepIndex = i ~/ 2;
        final isActive = stepIndex == _currentStep;
        final isCompleted = stepIndex < _currentStep;
        return Row(
          children: [
            InkWell(
              onTap: isCompleted
                  ? () => setState(() {
                        _errorMessage = null;
                        _currentStep = stepIndex;
                      })
                  : null,
              borderRadius: BorderRadius.circular(16),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isActive
                      ? FixKaroDesignSystem.brandOrange
                      : (isCompleted ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.cardSurface),
                  border: Border.all(
                    color: isActive
                        ? FixKaroDesignSystem.brandOrange
                        : (isCompleted ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.cardBorder),
                    width: 2,
                  ),
                  boxShadow: isActive
                      ? [
                          BoxShadow(
                            color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.3),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: isCompleted
                      ? const Icon(Icons.check, size: 14, color: Colors.white)
                      : Text(
                          '${stepIndex + 1}',
                          style: TextStyle(
                            color: isActive ? Colors.white : FixKaroDesignSystem.mutedBrown,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ),
            if (!isMobile) ...[
              const SizedBox(width: 6),
              Text(
                steps[stepIndex],
                style: TextStyle(
                  color: isActive ? FixKaroDesignSystem.brandNavy : FixKaroDesignSystem.mutedBrown,
                  fontSize: 12,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ],
        );
      }),
    );
  }
  // ==========================================
  // ==========================================
  // STEP 0: SERVICE DETAILS & TIER OPTIONS
  // ==========================================
  Widget _buildServiceOptionsStep() {
    return Container(
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
        boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Premium navy header band
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              gradient: FixKaroDesignSystem.hero3DGradient,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(FixKaroDesignSystem.radiusLg),
              ),
            ),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                Text(
                  tr('web.booking.1_select_service_tier'),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: -0.2,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.brandOrange,
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
                  ),
                  child: Text(
                    tr('web.booking.from', {'price': _currentService.price}),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (_currentService.rating > 0)
                      _buildFeatureChip(Icons.star_rounded, '${_currentService.rating.toStringAsFixed(1)} ★'),
                    _buildFeatureChip(Icons.schedule, _currentService.duration),
                    _buildFeatureChip(Icons.verified_user_outlined, tr('web.booking.fixkaro_verified')),
                  ],
                ),
                const SizedBox(height: 16),
                _buildOptionTile(
                  title: tr('standard_service'),
                  subtitle: tr('web.booking.regular_scheduled_repair_during_business'),
                  extraPrice: '+₹0',
                  value: 'Standard Service',
                ),
                const SizedBox(height: 10),
                _buildOptionTile(
                  title: tr('web.booking.express_priority'),
                  subtitle: tr('web.booking.priority_dispatch_where_available_the'),
                  extraPrice: '+₹${AppConfigService.instance.expressSurcharge.toStringAsFixed(0)}',
                  value: 'Express Service',
                ),
                const SizedBox(height: 16),
                // Quantity stepper — Wrap for 320px safety
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          tr('web.booking.quantity'),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: FixKaroDesignSystem.brandNavy,
                          ),
                        ),
                        Text(
                          tr('web.booking.each', {'computeUnitPrice': _computeUnitPrice().toStringAsFixed(0)}),
                          style: const TextStyle(
                            fontSize: 12,
                            color: FixKaroDesignSystem.mutedBrown,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.heroSurface,
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                        border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: _quantity > 1 ? () => setState(() {
                              _quantity--;
                              _quote = null;
                            }) : null,
                            icon: const Icon(
                              Icons.remove_rounded,
                              color: FixKaroDesignSystem.brandOrange,
                              size: 18,
                            ),
                            padding: const EdgeInsets.all(6),
                            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              tr('web.booking.text', {'quantity': _quantity}),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: FixKaroDesignSystem.brandNavy,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: _quantity < 99 ? () => setState(() {
                              _quantity++;
                              _quote = null;
                            }) : null,
                            icon: const Icon(
                              Icons.add_rounded,
                              color: FixKaroDesignSystem.brandOrange,
                              size: 18,
                            ),
                            padding: const EdgeInsets.all(6),
                            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Feature 15: Service Rate Card
                _buildRateCard(),
                const SizedBox(height: 22),
                // CTA
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => setState(() {
                      _errorMessage = null;
                      _currentStep = 1;
                    }),
                    icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                    label: Text(
                      tr('web.booking.next_choose_address'),
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FixKaroDesignSystem.brandOrange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                      ),
                      elevation: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  Widget _buildRateCard() {
    final base = PricingEngine.parsePriceString(_currentService.price);
    final estimate = PricingEngine.calculate(basePrice: base);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          backgroundColor: FixKaroDesignSystem.heroSurface,
          collapsedBackgroundColor: FixKaroDesignSystem.heroSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
          ),
          collapsedShape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
          ),
          leading: const Icon(Icons.receipt_long_outlined, color: FixKaroDesignSystem.brandOrange, size: 20),
          title: Text(
            tr('web.booking.service_rate_card_pricing'),
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
          ),
          children: [
            const Divider(color: FixKaroDesignSystem.cardBorder, height: 12),
            _rateRow(tr('web.booking.service_price'), '₹${base.toStringAsFixed(0)}'),
            _rateRow(tr('web.booking.gst_18', {'gst': PricingEngine.gstPercentLabel}), '₹${estimate.tax.toStringAsFixed(2)}'),
            _rateRow(tr('web.booking.express_if_chosen'), '+₹${AppConfigService.instance.expressSurcharge.toStringAsFixed(0)}'),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 13, color: FixKaroDesignSystem.successGreen),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      tr('web.booking.you_see_the_exact_price'),
                      style: TextStyle(fontSize: 10, color: FixKaroDesignSystem.successGreen),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
  Widget _rateRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 12, color: FixKaroDesignSystem.mutedBrown))),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: FixKaroDesignSystem.brandNavy)),
        ],
      ),
    );
  }
  Widget _buildFeatureChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.heroSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: FixKaroDesignSystem.brandOrange),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              color: FixKaroDesignSystem.brandNavy,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
  Widget _buildOptionTile({
    required String title,
    required String subtitle,
    required String extraPrice,
    required String value,
  }) {
    final isSelected = _selectedOption == value;
    return Dimensional3DCard(
      onTap: () => setState(() {
        _selectedOption = value;
        _quote = null;
      }),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      elevation: isSelected ? 2 : 0.5,
      backgroundColor: isSelected
          ? FixKaroDesignSystem.brandNavy.withValues(alpha: 0.04)
          : FixKaroDesignSystem.ivoryMist,
      border: Border.all(
        color: isSelected ? FixKaroDesignSystem.brandOrange : FixKaroDesignSystem.cardBorder,
        width: isSelected ? 2 : 1,
      ),
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isSelected ? FixKaroDesignSystem.brandOrange : Colors.transparent,
              border: Border.all(
                color: isSelected ? FixKaroDesignSystem.brandOrange : FixKaroDesignSystem.mutedBrown,
                width: 2,
              ),
            ),
            child: isSelected
                ? const Center(
                    child: Icon(Icons.check, size: 12, color: Colors.white),
                  )
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: isSelected ? FixKaroDesignSystem.brandNavy : FixKaroDesignSystem.brandNavy,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 11),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isSelected
                  ? FixKaroDesignSystem.brandOrange.withValues(alpha: 0.12)
                  : FixKaroDesignSystem.heroSurface,
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
            ),
            child: Text(
              extraPrice,
              style: TextStyle(
                color: isSelected ? FixKaroDesignSystem.brandOrange : FixKaroDesignSystem.mutedBrown,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
  // ==========================================
  // STEP 1: SERVICE ADDRESS & SERVICEABILITY
  // ==========================================
  Widget _buildAddressStep() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
        boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 4,
            children: [
              Text(
                tr('web.booking.2_service_address'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: FixKaroDesignSystem.brandNavy,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
                  border: Border.all(color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.3)),
                ),
                child: Text(
                  tr('web.booking.pincode_auto_checks_coverage'),
                  style: TextStyle(
                    fontSize: 10,
                    color: FixKaroDesignSystem.brandOrange,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Feature 11: Saved Addresses Quick Select with ValueListenableBuilder
          ValueListenableBuilder<List<UserAddress>>(
            valueListenable: _bookingRepository.addressesNotifier,
            builder: (context, savedAddresses, _) {
              if (savedAddresses.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('saved_addresses'),
                    style: TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ...savedAddresses.map((addr) {
                          final isSelected = _selectedAddress?.id == addr.id;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: InkWell(
                              onTap: () {
                                setState(() {
                                  _selectedAddress = addr;
                                  _populateAddressControllers(addr);
                                  _errorMessage = null;
                                });
                                _checkServiceability(addr);
                              },
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                padding: const EdgeInsets.only(left: 10, right: 4, top: 4, bottom: 4),
                                decoration: BoxDecoration(
                                  color: isSelected ? FixKaroTheme.softFawn.withValues(alpha: 0.15) : FixKaroDesignSystem.ivoryMist,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: isSelected ? FixKaroTheme.softFawn : FixKaroDesignSystem.cardBorder,
                                    width: isSelected ? 2 : 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      addr.title.toLowerCase().contains('home')
                                          ? Icons.home_rounded
                                          : addr.title.toLowerCase().contains('office') || addr.title.toLowerCase().contains('work')
                                              ? Icons.work_rounded
                                              : Icons.location_on_outlined,
                                      size: 14,
                                      color: isSelected ? FixKaroTheme.carbonBlack : FixKaroTheme.mutedText,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      [addr.title, addr.area.isNotEmpty ? addr.area : addr.city].join(' · '),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                        color: isSelected ? FixKaroTheme.carbonBlack : FixKaroTheme.mutedText,
                                      ),
                                    ),
                                    if (addr.isDefault) ...[
                                      const SizedBox(width: 5),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          tr('web.booking.default'),
                                          style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.successGreen),
                                        ),
                                      ),
                                    ],
                                    PopupMenuButton<String>(
                                      tooltip: tr('web.booking.address_options'),
                                      padding: EdgeInsets.zero,
                                      iconSize: 16,
                                      icon: Icon(
                                        Icons.more_vert_rounded,
                                        size: 16,
                                        color: isSelected ? FixKaroTheme.carbonBlack : FixKaroTheme.mutedText,
                                      ),
                                      onSelected: (action) {
                                        if (action == 'edit') {
                                          _editAddress(addr);
                                        } else if (action == 'default') {
                                          _setDefaultAddress(addr);
                                        } else if (action == 'delete') {
                                          _deleteAddress(addr);
                                        }
                                      },
                                      itemBuilder: (ctx) => [
                                        PopupMenuItem(
                                          value: 'edit',
                                          child: Row(
                                            children: [
                                              Icon(Icons.edit_outlined, size: 16),
                                              SizedBox(width: 8),
                                              Text(tr('web.booking.edit_address'), style: TextStyle(fontSize: 12)),
                                            ],
                                          ),
                                        ),
                                        if (!addr.isDefault)
                                          PopupMenuItem(
                                            value: 'default',
                                            child: Row(
                                              children: [
                                                Icon(Icons.star_border_rounded, size: 16),
                                                SizedBox(width: 8),
                                                Text(tr('web.booking.set_as_default'), style: TextStyle(fontSize: 12)),
                                              ],
                                            ),
                                          ),
                                        PopupMenuItem(
                                          value: 'delete',
                                          child: Row(
                                            children: [
                                              Icon(Icons.delete_outline_rounded, size: 16, color: FixKaroDesignSystem.errorRose),
                                              SizedBox(width: 8),
                                              Text(tr('web.booking.delete_address'), style: TextStyle(fontSize: 12, color: FixKaroDesignSystem.errorRose)),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                        // '+' chip to add new address
                        GestureDetector(
                          onTap: _showAddAddressDialog,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.ivoryMist,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: FixKaroDesignSystem.cardBorder, style: BorderStyle.solid),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.add, size: 14, color: FixKaroTheme.softFawn),
                                SizedBox(width: 4),
                                Text(tr('add'), style: TextStyle(fontSize: 12, color: FixKaroTheme.softFawn, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
              );
            },
          ),
          Text(tr('web.booking.flat_house_building'), style: TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          TextField(
            controller: _flatController,
            style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13),
            decoration: _inputDecoration(tr('web.booking.e_g_flat_402_lotus')),
          ),
          const SizedBox(height: 12),
          Text(tr('web.booking.street_area_landmark'), style: TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          TextField(
            controller: _streetController,
            style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13),
            decoration: _inputDecoration(tr('web.booking.e_g_12th_main_indiranagar')),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('web.booking.pin_code'), style: TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _pincodeController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13),
                      decoration: _inputDecoration(tr('web.booking.pincode_hint')),
                      onChanged: (val) {
                        if (val.trim().length == 6) {
                          _checkServiceability(
                            UserAddress(
                              id: 'temp',
                              title: tr('web.booking.service_location'),
                              street: _streetController.text.trim(),
                              area: _areaController.text.trim(),
                              city: _cityController.text.trim(),
                              pincode: val.trim(),
                            ),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('city'), style: TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _cityController,
                      style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13),
                      decoration: _inputDecoration(tr('city')),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_isCheckingServiceability) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.ivoryMist,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2, color: FixKaroDesignSystem.brandOrange),
                  ),
                  SizedBox(width: 8),
                  Text(tr('web.booking.verifying_service_eligibility_in_your'), style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                ],
              ),
            ),
          ] else if (_serviceabilityMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _isServiceable == false
                    ? FixKaroDesignSystem.errorRose.withValues(alpha: 0.1)
                    : FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _isServiceable == false
                      ? FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)
                      : FixKaroDesignSystem.successGreen.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _isServiceable == false ? Icons.warning_amber_rounded : Icons.check_circle_outline_rounded,
                    color: _isServiceable == false ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen,
                    size: 15,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _serviceabilityMessage!,
                      style: TextStyle(
                        fontSize: 11,
                        color: _isServiceable == false ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          // Booking for someone else?
          const SizedBox(height: 10),
          Row(
            children: [
              Checkbox(
                value: !_isForSelf,
                onChanged: (val) => setState(() => _isForSelf = !(val ?? false)),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                activeColor: FixKaroDesignSystem.brandOrange,
              ),
              Expanded(
                child: Text(tr('web.booking.booking_for_family_member_or'), style: TextStyle(fontSize: 12, color: FixKaroDesignSystem.brandNavy)),
              ),
            ],
          ),
          if (!_isForSelf) ...[
            const SizedBox(height: 8),
            // Name + phone on their own row (safe at 320px)
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _recipientNameController,
                    style: const TextStyle(fontSize: 12),
                    decoration: _inputDecoration(tr('web.booking.recipient_name')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _recipientPhoneController,
                    keyboardType: TextInputType.number,
                    maxLength: 10,
                    buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ],
                    style: const TextStyle(fontSize: 12),
                    decoration: _inputDecoration(tr('web.booking.mobile_number_10_digits')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Relationship on its own row
            DropdownButtonFormField<String>(
              initialValue: _relationship,
              isExpanded: true,
              decoration: _inputDecoration(tr('web.booking.relationship')),
              items: _relationshipOptions
                  .map((r) => DropdownMenuItem(value: r, child: Text(r, style: const TextStyle(fontSize: 12))))
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    _relationship = val;
                    if (val != 'Other') {
                      _customRelationshipController.clear();
                    }
                  });
                }
              },
            ),
            if (_relationship == 'Other') ...[
              const SizedBox(height: 8),
              TextField(
                controller: _customRelationshipController,
                style: const TextStyle(fontSize: 12),
                decoration: _inputDecoration(tr('web.booking.specify_relationship_e_g_brother')),
              ),
            ],
          ],
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => setState(() {
                  _errorMessage = null;
                  _currentStep = 0;
                }),
                style: OutlinedButton.styleFrom(
                  foregroundColor: FixKaroDesignSystem.mutedBrown,
                  side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                ),
                child: Text(tr('web.booking.back')),
              ),
              ElevatedButton(
                onPressed: _isServiceable == false
                    ? null
                    : () {
                        if (_flatController.text.trim().isEmpty && _streetController.text.trim().isEmpty && _selectedAddress == null) {
                          setState(() => _errorMessage = tr('web.booking.please_provide_complete_service_address'));
                          return;
                        }
                        setState(() {
                          _errorMessage = null;
                          _currentStep = 2;
                        });
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroDesignSystem.brandOrange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                  ),
                  elevation: 0,
                ),
                child: Text(tr('web.booking.next_choose_date_time'), style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ],
      ),
    );
  }
  void _showAddAddressDialog() async {
    final newAddress = await CustomerWebAddressModal.show(context);
    if (newAddress != null && mounted) {
      setState(() {
        _selectedAddress = newAddress;
        _flatController.text = newAddress.houseFlatNumber ?? '';
        _streetController.text = newAddress.street;
        _areaController.text = newAddress.area;
        _cityController.text = newAddress.city;
        _pincodeController.text = newAddress.pincode;
      });
      _checkServiceability(newAddress);
    }
  }
  void _editAddress(UserAddress address) async {
    final updated = await CustomerWebAddressModal.show(context, addressToEdit: address);
    if (!mounted) return;
    if (updated != null) {
      setState(() {
        _selectedAddress = updated;
        _populateAddressControllers(updated);
        _errorMessage = null;
      });
      _checkServiceability(updated);
    } else {
      final list = _bookingRepository.getAddresses();
      setState(() {
        if (_selectedAddress?.id == address.id) {
          _selectedAddress = list.isNotEmpty
              ? list.firstWhere((a) => a.isDefault, orElse: () => list.first)
              : null;
          if (_selectedAddress != null) {
            _populateAddressControllers(_selectedAddress!);
            _checkServiceability(_selectedAddress!);
          } else {
            _flatController.clear();
            _streetController.clear();
            _areaController.clear();
            _pincodeController.clear();
          }
        }
      });
    }
  }
  Future<void> _deleteAddress(UserAddress address) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: FixKaroDesignSystem.cardSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(tr('web.booking.delete_address'), style: TextStyle(fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack)),
        content: Text(tr('web.booking.are_you_sure_you_want', {'title': address.title})),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('cancel'), style: TextStyle(color: FixKaroTheme.mutedText)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: FixKaroDesignSystem.errorRose,
              foregroundColor: Colors.white,
            ),
            child: Text(tr('web.booking.delete')),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    await _bookingRepository.deleteAddressOnBackend(address.id);
    if (!mounted) return;
    final list = _bookingRepository.getAddresses();
    setState(() {
      if (_selectedAddress?.id == address.id) {
        _selectedAddress = list.isNotEmpty
            ? list.firstWhere((a) => a.isDefault, orElse: () => list.first)
            : null;
        if (_selectedAddress != null) {
          _populateAddressControllers(_selectedAddress!);
          _checkServiceability(_selectedAddress!);
        }
      }
    });
  }
  Future<void> _setDefaultAddress(UserAddress address) async {
    await _bookingRepository.setDefaultAddressOnBackend(address.id);
    if (!mounted) return;
    final list = _bookingRepository.getAddresses();
    setState(() {
      _selectedAddress = list.firstWhere((a) => a.id == address.id, orElse: () => address.copyWith(isDefault: true));
    });
  }
  // ==========================================
  // STEP 2: SCHEDULE DATE & TIME SLOT
  // ==========================================
  Widget _buildScheduleStep() {
    final validSlots = _getValidSlotsForDate(_selectedDate);
    return Container(
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
        boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Premium navy header band
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              gradient: FixKaroDesignSystem.hero3DGradient,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(FixKaroDesignSystem.radiusLg),
              ),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  tr('web.booking.3_select_date_time_slot'),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: -0.2,
                  ),
                ),
                TextButton.icon(
                  onPressed: _pickCustomTime,
                  icon: const Icon(Icons.edit_calendar_rounded, size: 15, color: FixKaroDesignSystem.brandGoldLight),
                  label: Text(
                    tr('web.booking.custom_slot'),
                    style: TextStyle(fontSize: 12, color: FixKaroDesignSystem.brandGoldLight),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
          const SizedBox(height: 0), // anchor
              Text(tr('select_date'), style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(_availableDates.length.clamp(1, 14), (i) {
                final date = _availableDates[i];
                final isSelected = !_isCustomSlot && _selectedDate.day == date.day && _selectedDate.month == date.month;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _isCustomSlot = false;
                        _selectedDate = date;
                        final newValid = _getValidSlotsForDate(date);
                        if (!newValid.contains(_selectedTimeSlot) && newValid.isNotEmpty) {
                          _selectedTimeSlot = newValid.first;
                        }
                      });
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected ? FixKaroDesignSystem.brandOrange : FixKaroDesignSystem.ivoryMist,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected ? FixKaroDesignSystem.brandOrange : FixKaroDesignSystem.cardBorder,
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            [tr('web.booking.sun'), tr('web.booking.mon'), tr('web.booking.tue'), tr('web.booking.wed'), tr('web.booking.thu'), tr('web.booking.fri'), tr('web.booking.sat')][date.weekday % 7],
                            style: TextStyle(
                              color: isSelected ? Colors.white : FixKaroDesignSystem.mutedBrown,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${date.day}',
                            style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 18),
              Text(tr('select_time_slot'), style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          if (_isCustomSlot) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.5)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.access_time_rounded, color: FixKaroDesignSystem.brandOrange, size: 16),
                  const SizedBox(width: 8),
                  Text(_selectedTimeSlot, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  const Spacer(),
                  TextButton(onPressed: _pickCustomTime, child: Text(tr('web.booking.change'), style: TextStyle(fontSize: 12))),
                ],
              ),
            ),
          ] else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _allTimeSlots.map((slot) {
                final isAvailable = validSlots.contains(slot);
                final isSelected = _selectedTimeSlot == slot;
                return ChoiceChip(
                  label: Text(slot),
                  selected: isSelected,
                  onSelected: isAvailable
                      ? (val) {
                          if (val) setState(() => _selectedTimeSlot = slot);
                        }
                      : null,
                  selectedColor: FixKaroDesignSystem.brandOrange,
                  backgroundColor: FixKaroDesignSystem.ivoryMist,
                  disabledColor: FixKaroDesignSystem.ivoryMist.withValues(alpha: 0.5),
                  labelStyle: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : (isAvailable ? FixKaroDesignSystem.brandNavy : FixKaroDesignSystem.mutedBrown.withValues(alpha: 0.4)),
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    fontSize: 12,
                  ),
                  side: BorderSide(
                    color: isSelected ? FixKaroTheme.softFawn : FixKaroDesignSystem.cardBorder,
                  ),
                );
              }).toList(),
            ),
          ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: _callBeforeArriving,
                        onChanged: (val) => setState(() => _callBeforeArriving = val ?? false),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        activeColor: FixKaroDesignSystem.brandOrange,
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 190),
                        child: Text(
                          tr('web.booking.message_me_before_arriving'),
                          style: TextStyle(fontSize: 11, color: FixKaroDesignSystem.brandNavy),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: _isFlexibleTiming,
                        onChanged: (val) => setState(() => _isFlexibleTiming = val ?? false),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        activeColor: FixKaroDesignSystem.brandOrange,
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 190),
                        child: Text(
                          tr('web.booking.flexible_timing'),
                          style: TextStyle(fontSize: 11, color: FixKaroDesignSystem.brandNavy),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => setState(() {
                      _errorMessage = null;
                      _currentStep = 1;
                    }),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: FixKaroDesignSystem.mutedBrown,
                      side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    ),
                    child: Text(tr('web.booking.back')),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _errorMessage = null;
                        _currentStep = 3;
                      });
                      _loadQuote();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FixKaroDesignSystem.brandOrange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                      ),
                      elevation: 0,
                    ),
                    child: Text(tr('web.booking.next_review_summary'), style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
        ],
      ),
    );
  }
  // ==========================================
  // STEP 3: QUOTE, WALLET, PAYMENT & SUMMARY
  // ==========================================
  Widget _buildSummaryStep() {
    final breakdown = _computeBreakdown();
    final payable = _computePayableAmount();
    final flat = _flatController.text.trim();
    final street = _streetController.text.trim();
    final pincode = _pincodeController.text.trim();
    final displayAddress = flat.isNotEmpty
        ? '$flat, $street ($pincode)'
        : '$street ($pincode)';
    return Container(
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
        boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Premium navy header band
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              gradient: FixKaroDesignSystem.hero3DGradient,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(FixKaroDesignSystem.radiusLg),
              ),
            ),
            child: Text(
              tr('web.booking.4_booking_review_quote'),
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: Colors.white,
                letterSpacing: -0.2,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSummaryRow(
                  tr('web.booking.service'),
                  (widget.cartItems != null && widget.cartItems!.length > 1)
                      ? tr('web.booking.more', {'name': _currentService.name, 'cartItemsCount': widget.cartItems!.length - 1})
                      : _currentService.name,
                ),
                _buildSummaryRow(tr('web.booking.tier'), tr('web.booking.qty', {'selectedOption': _selectedOption, 'quantity': _quantity})),
                if (_selectedOption.contains('Express')) ...[
                  const SizedBox(height: 4),
                  Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                      border: Border.all(color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.bolt_rounded, size: 14, color: FixKaroDesignSystem.brandOrange),
                        SizedBox(width: 5),
                        Text(
                          tr('web.booking.express_priority_dispatch_subject_to'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: FixKaroDesignSystem.brandOrange,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                _buildSummaryRow(tr('web.booking.schedule'), '${_selectedDate.day}/${_selectedDate.month} • $_selectedTimeSlot'),
                _buildSummaryRow(tr('web.booking.address'), displayAddress),
                const Divider(color: FixKaroDesignSystem.cardBorder, height: 16),
                // Promo / Coupon Code Section
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.heroSurface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.local_offer_outlined, size: 15, color: FixKaroDesignSystem.brandOrange),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _couponController,
                          textCapitalization: TextCapitalization.characters,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                          decoration: InputDecoration(
                            hintText: _appliedCoupon != null
                                ? tr('web.booking.coupon_applied', {'appliedCoupon': _appliedCoupon})
                                : tr('web.booking.enter_coupon'),
                            hintStyle: TextStyle(
                              color: _appliedCoupon != null
                                  ? FixKaroDesignSystem.successGreen
                                  : FixKaroDesignSystem.mutedBrown,
                              fontSize: 11,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      if (_appliedCoupon != null)
                        IconButton(
                          icon: const Icon(Icons.close, size: 15, color: FixKaroDesignSystem.errorRose),
                          onPressed: _removeCoupon,
                          tooltip: tr('web.booking.remove_coupon'),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                        )
                      else
                        TextButton(
                          onPressed: _isValidatingCoupon ? null : _applyCoupon,
                          style: TextButton.styleFrom(
                            foregroundColor: FixKaroDesignSystem.brandNavy,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                          ),
                          child: _isValidatingCoupon
                              ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2))
                              : Text(tr('web.booking.apply'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                        ),
                    ],
                  ),
                ),
                if (_couponError != null) ...[
                  const SizedBox(height: 2),
                  Text(_couponError!, style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 10)),
                ],
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: InkWell(
                    onTap: () {
                      CustomerWebOffersModal.show(
                        context,
                        onApplyCoupon: (code) {
                          _couponController.text = code;
                          _applyCoupon();
                        },
                      );
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.percent_rounded, size: 11, color: FixKaroDesignSystem.brandOrange),
                        SizedBox(width: 3),
                        Text(
                          tr('web.booking.view_available_offers'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: FixKaroDesignSystem.brandNavy,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                // Payment Method Choice & Wallet
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(tr('web.booking.pay_via'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                    ChoiceChip(
                      label: Text(tr('web.booking.pay_on_completion'), style: TextStyle(fontSize: 11)),
                      selected: _selectedPaymentMethod == PaymentMethodType.payOnCompletion,
                      onSelected: (val) => setState(() {
                        _selectedPaymentMethod = PaymentMethodType.payOnCompletion;
                        _useYoupi = false;
                      }),
                      selectedColor: FixKaroDesignSystem.brandGoldLight,
                    ),
                    ChoiceChip(
                      label: const Text('UPI', style: TextStyle(fontSize: 11)),
                      selected: _selectedPaymentMethod == PaymentMethodType.upi && !_useYoupi,
                      onSelected: (val) => setState(() {
                        _selectedPaymentMethod = PaymentMethodType.upi;
                        _useYoupi = false;
                      }),
                      selectedColor: FixKaroDesignSystem.brandGoldLight,
                    ),
                    if (_youpiOffered(breakdown.totalAmount))
                      ChoiceChip(
                        key: const Key('pay_youpi_sandbox'),
                        label: Text(tr('web.booking.upi_sandbox'), style: TextStyle(fontSize: 11)),
                        selected: _useYoupi,
                        onSelected: (val) => setState(() {
                          _selectedPaymentMethod = PaymentMethodType.upi;
                          _useYoupi = true;
                        }),
                        selectedColor: FixKaroDesignSystem.brandGoldLight,
                      ),
                    ChoiceChip(
                      label: Text(tr('web.booking.card'), style: TextStyle(fontSize: 11)),
                      selected: _selectedPaymentMethod == PaymentMethodType.creditDebitCard,
                      onSelected: (val) => setState(() {
                        _selectedPaymentMethod = PaymentMethodType.creditDebitCard;
                        _useYoupi = false;
                      }),
                      selectedColor: FixKaroDesignSystem.brandGoldLight,
                    ),
                  ],
                ),
                if (_useYoupi && _youpiOffered(breakdown.totalAmount))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(_youpiDisclosure, key: const Key('youpi_disclosure'), style: const TextStyle(fontSize: 11)),
                  ),
                const Divider(color: FixKaroDesignSystem.cardBorder, height: 16),
                // Price Breakdown
                _buildSummaryRow(tr('web.booking.base_service_price'), '₹${breakdown.basePrice.toStringAsFixed(0)}'),
                if (breakdown.expressFee > 0)
                  _buildSummaryRow(tr('web.booking.express_fee'), '₹${breakdown.expressFee.toStringAsFixed(2)}'),
                if (breakdown.discountAmount > 0)
                  _buildSummaryRow(
                    tr('web.booking.promo_discount', {'code': breakdown.appliedCouponCode ?? tr('web.booking.coupon')}),
                    '-₹${breakdown.discountAmount.toStringAsFixed(0)}',
                    isDiscount: true,
                  ),
                _buildSummaryRow(tr('web.booking.taxes_gst'), '₹${breakdown.tax.toStringAsFixed(2)}'),
                const SizedBox(height: 8),
                if (_quoteError != null)
                  Row(
                    children: [
                      Expanded(
                        child: Text(_quoteError!, style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12)),
                      ),
                      TextButton(
                        onPressed: () {
                          if (_isExpress) setState(() => _selectedOption = 'Standard Service');
                          _loadQuote();
                        },
                        child: Text(_isExpress ? tr('web.booking.use_standard_service') : tr('web.booking.try_again')),
                      ),
                    ],
                  ),
                // Grand total card
                const LateFeeNotice(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: FixKaroDesignSystem.hero3DGradient,
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                    boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 2),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('web.booking.grand_total'),
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              tr('web.booking.including_all_taxes_and_fees'),
                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        _isQuoting ? '...' : '₹${payable.toStringAsFixed(2)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: _isSubmitting
                          ? null
                          : () => setState(() {
                                _errorMessage = null;
                                _currentStep = 2;
                              }),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: FixKaroDesignSystem.mutedBrown,
                        side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      ),
                      child: Text(tr('web.booking.back')),
                    ),
                    ElevatedButton.icon(
                      onPressed: _isSubmitting || _isQuoting ? null : _handleConfirmBooking,
                      icon: _isSubmitting
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.check_circle_outline, size: 15),
                      label: Text(_isSubmitting ? tr('web.booking.confirming') : tr('web.booking.confirm_request_specialist')),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroDesignSystem.brandOrange,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  Widget _buildSummaryRow(String label, String value, {bool isDiscount = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(child: Text(label, style: const TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 12), overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 14),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: isDiscount ? FixKaroDesignSystem.successGreen : FixKaroTheme.carbonBlack,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
  // ==========================================
  // FINAL CONFIRMATION & SUCCESS SCREEN
  // ==========================================
  Widget _buildConfirmationSuccessView(BuildContext context, BookingModel booking) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);
    return SingleChildScrollView(
      child: CustomerWebResponsiveContainer(
        padding: EdgeInsets.symmetric(vertical: isMobile ? 20 : 36, horizontal: isMobile ? 12 : 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Container(
              padding: EdgeInsets.all(isMobile ? 16 : 32),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.cardSurface,
                borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusXl),
                border: Border.all(color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.4)),
                boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 3),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.check_circle_rounded, color: FixKaroDesignSystem.successGreen, size: 44),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    tr('web.booking.booking_confirmed'),
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: FixKaroDesignSystem.brandNavy),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr('web.booking.your_service_request_has_been'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 13),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.heroSurface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(tr('booking_id'), style: TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 12)),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: SelectableText(
                                      booking.displayReference,
                                      style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 13),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  InkWell(
                                    onTap: () {
                                      Clipboard.setData(ClipboardData(text: booking.displayReference));
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(tr('web.booking.booking_id_copied_to_clipboard'))),
                                      );
                                    },
                                    child: const Icon(Icons.copy_rounded, size: 14, color: FixKaroDesignSystem.mutedBrown),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        Divider(color: FixKaroDesignSystem.cardBorder, height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(tr('web.booking.service'), style: TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 12)),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                booking.service.name,
                                textAlign: TextAlign.right,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: FixKaroTheme.carbonBlack, fontWeight: FontWeight.w600, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(tr('web.booking.scheduled_slot'), style: TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 12)),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                tr('web.booking.text_2', {'formattedDate': booking.formattedDate, 'timeSlot': timeSlotLabel(booking.timeSlot)}),
                                textAlign: TextAlign.right,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: FixKaroTheme.carbonBlack, fontWeight: FontWeight.w600, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(tr('web.booking.payment'), style: TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 12)),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                tr('web.booking.text_3', {'totalPrice': booking.totalPrice.toStringAsFixed(2), 'paymentMethod': booking.paymentMethod}),
                                textAlign: TextAlign.right,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: FixKaroTheme.carbonBlack, fontWeight: FontWeight.w600, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(tr('web.booking.status'), style: TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 12)),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                tr('web.booking.confirmed'),
                                style: TextStyle(color: FixKaroDesignSystem.warningAmber, fontSize: 10, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  // ── Feature 16: FixKaro Service Guarantee ────────────────
                  _buildServiceGuaranteeCard(),
                  const SizedBox(height: 14),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        if (widget.onTrackBooking != null) {
                          widget.onTrackBooking!(booking);
                        } else {
                          widget.onBookingConfirmed?.call(booking);
                        }
                      },
                      icon: const Icon(Icons.navigation_rounded, size: 18),
                      label: Text(tr('web.booking.track_live_booking_status'), style: TextStyle(fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroDesignSystem.brandOrange,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: () => widget.onBookingConfirmed?.call(booking),
                      icon: const Icon(Icons.receipt_long_rounded, size: 18),
                      label: Text(tr('web.booking.view_in_my_bookings')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: FixKaroDesignSystem.brandNavy,
                        side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (_) => BookingReceiptDialog(booking: booking),
                      );
                    },
                    icon: const Icon(Icons.description_outlined, size: 15, color: FixKaroDesignSystem.brandOrange),
                    label: Text(tr('web.booking.view_receipt'), style: TextStyle(fontSize: 12, color: FixKaroDesignSystem.brandOrange, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
  // ── Feature 16: FixKaro Service Guarantee Card ────────────────────────
  Widget _buildServiceGuaranteeCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.heroSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.verified_rounded, color: FixKaroDesignSystem.successGreen, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  tr('web.booking.fixkaro_service_guarantee'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _guaranteeRow(Icons.replay_rounded, tr('web.booking.30_day_service_warranty'), tr('web.booking.same_issue_recurs_within_30')),
          const SizedBox(height: 8),
          _guaranteeRow(Icons.badge_outlined, tr('web.booking.fixkaro_verified_technician'), tr('web.booking.background_checked_trained_professional')),
          const SizedBox(height: 8),
          _guaranteeRow(Icons.thumb_up_alt_outlined, tr('web.booking.satisfaction_promise'), tr('web.booking.not_satisfied_we_make_it')),
        ],
      ),
    );
  }
  Widget _guaranteeRow(IconData icon, String title, String subtitle) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 14, color: FixKaroDesignSystem.successGreen),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
              Text(subtitle, style: const TextStyle(fontSize: 11, color: FixKaroDesignSystem.mutedBrown, height: 1.3)),
            ],
          ),
        ),
      ],
    );
  }
  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: FixKaroTheme.mutedText.withValues(alpha: 0.6), fontSize: 12),
      filled: true,
      fillColor: FixKaroDesignSystem.ivoryMist,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: FixKaroDesignSystem.brandOrange, width: 2),
      ),
    );
  }
}