import 'dart:math' as math;
import '../../cart/data/cart_repository.dart';
import 'package:flutter/widgets.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/network/api_config.dart';
import '../../../core/services/storage_service.dart';

import '../../cart/domain/cart_item.dart';
import '../../home/data/home_repository.dart';
import '../../profile/data/notification_repository.dart';
import '../domain/booking_model.dart';
import '../domain/pricing_engine.dart';

class BookingRepository {
  BookingRepository._internal() {
  }

  static final BookingRepository instance = BookingRepository._internal();

  final ValueNotifier<List<BookingModel>> bookingsNotifier =
      ValueNotifier<List<BookingModel>>([]);

  final Map<String, BookingModel> _idempotentBookings = {};

  final ValueNotifier<List<UserAddress>> addressesNotifier =
      ValueNotifier<List<UserAddress>>([]);

  List<UserAddress> getAddresses() {
    return List.unmodifiable(addressesNotifier.value);
  }

  void clearAll() {
    bookingsNotifier.value = [];
    _idempotentBookings.clear();
    addressesNotifier.value = [];
  }

  void addAddress(UserAddress address) {
    final current = List<UserAddress>.from(addressesNotifier.value);
    if (address.isDefault || current.isEmpty) {
      for (var i = 0; i < current.length; i++) {
        current[i] = current[i].copyWith(isDefault: false);
      }
    }
    current.insert(
      0,
      address.copyWith(isDefault: address.isDefault || current.isEmpty),
    );
    addressesNotifier.value = current;
  }

  void updateAddress(UserAddress address) {
    final current = List<UserAddress>.from(addressesNotifier.value);
    final index = current.indexWhere((a) => a.id == address.id);
    if (index != -1) {
      if (address.isDefault) {
        for (var i = 0; i < current.length; i++) {
          current[i] = current[i].copyWith(isDefault: false);
        }
      }
      current[index] = address;
      addressesNotifier.value = current;
    }
  }

  void deleteAddress(String addressId) {
    final current = List<UserAddress>.from(addressesNotifier.value);
    current.removeWhere((a) => a.id == addressId);
    if (current.isNotEmpty && !current.any((a) => a.isDefault)) {
      current[0] = current[0].copyWith(isDefault: true);
    }
    addressesNotifier.value = current;
  }

  void setDefaultAddress(String addressId) {
    final current = List<UserAddress>.from(addressesNotifier.value);
    for (var i = 0; i < current.length; i++) {
      current[i] = current[i].copyWith(isDefault: current[i].id == addressId);
    }
    addressesNotifier.value = current;
  }


  ServiceDetail getServiceDetails(PopularService service) => ServiceDetail(
        service: service,
        includedItems: service.inclusions,
        excludedItems: service.exclusions,
        warranty: '30-day service warranty',
        highlights: const [],
      );

  List<String> getAvailableTimeSlots() {
    return const [
      '09:00 AM - 11:00 AM',
      '11:00 AM - 01:00 PM',
      '02:00 PM - 04:00 PM',
      '04:00 PM - 06:00 PM',
      '06:00 PM - 08:00 PM',
    ];
  }

  List<DateTime> getAvailableDates() {
    // Start from tomorrow — same-day booking requires no lead time validation
    // so we exclude today to prevent workers being dispatched with 0 notice.
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final start = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
    return List.generate(7, (index) => start.add(Duration(days: index)));
  }

  BookingModel createBooking({
    required PopularService service,
    required UserAddress address,
    required DateTime date,
    required String timeSlot,
    BookingRecipient recipient = const BookingRecipient(),
    SpecialInstructions instructions = const SpecialInstructions(),
    String paymentMethod = 'Pay on Completion',
    String paymentStatus = 'Pending',
    double discountAmount = 0.0,
    String? couponCode,
    String? idempotencyKey,
    AssignedProfessional? assignedProfessional,
  }) {
    if (idempotencyKey != null && _idempotentBookings.containsKey(idempotencyKey)) {
      return _idempotentBookings[idempotencyKey]!;
    }

    final basePrice = PricingEngine.parsePriceString(service.price);
    final breakdown = PricingEngine.calculate(
      basePrice: basePrice,
      discountAmount: discountAmount,
      couponCode: couponCode,
    );

    final now = DateTime.now();
    final yyyymmdd =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final randomSuffix = (now.millisecondsSinceEpoch % 1000000)
        .toString()
        .padLeft(6, '0');
    final bookingId = 'FK-$yyyymmdd-$randomSuffix';

    final newBooking = BookingModel(
      id: bookingId,
      service: service,
      address: address.copyWith(),
      date: date,
      timeSlot: timeSlot,
      basePrice: breakdown.basePrice,
      serviceFee: breakdown.serviceFee,
      discountAmount: breakdown.discountAmount,
      tax: breakdown.tax,
      totalPrice: breakdown.totalAmount,
      status: 'Confirmed',
      createdAt: now,
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus,
      couponCode: couponCode,
      recipient: recipient,
      instructions: instructions,
      assignedProfessional: assignedProfessional,
      startJobOtp: (() {
        try {
          final secureRandom = math.Random.secure();
          return (1000 + secureRandom.nextInt(9000)).toString();
        } catch (_) {
          final digits = bookingId.replaceAll(RegExp(r'\D'), '');
          return (digits.length >= 4 ? digits.substring(digits.length - 4) : digits).padLeft(4, '0').substring(0, 4);
        }
      })(),
      endJobOtp: (() {
        try {
          final secureRandom = math.Random.secure();
          return (1000 + secureRandom.nextInt(9000)).toString();
        } catch (_) {
          final digits = bookingId.replaceAll(RegExp(r'\D'), '');
          return (digits.length >= 4 ? digits.substring(0, 4) : digits).padRight(4, '7').substring(0, 4);
        }
      })(),
    );


    if (idempotencyKey != null) {
      _idempotentBookings[idempotencyKey] = newBooking;
    }

    final currentBookings = List<BookingModel>.from(bookingsNotifier.value);
    currentBookings.insert(0, newBooking);
    bookingsNotifier.value = currentBookings;

    NotificationRepository.instance.emitEvent(
      BookingCreatedEvent(newBooking.id, service.name),
    );

    return newBooking;
  }

  BookingModel createCartBooking({
    required List<CartItem> cartItems,
    required UserAddress address,
    required DateTime date,
    required String timeSlot,
    BookingRecipient recipient = const BookingRecipient(),
    SpecialInstructions instructions = const SpecialInstructions(),
    String paymentMethod = 'Pay on Completion',
    String paymentStatus = 'Pending',
    double discountAmount = 0.0,
    String? couponCode,
    String? idempotencyKey,
    AssignedProfessional? assignedProfessional,
  }) {
    if (idempotencyKey != null && _idempotentBookings.containsKey(idempotencyKey)) {
      return _idempotentBookings[idempotencyKey]!;
    }

    final rawSubtotal = cartItems.fold(0.0, (sum, item) => sum + item.itemTotal);
    final breakdown = PricingEngine.calculate(
      basePrice: rawSubtotal,
      discountAmount: discountAmount,
      couponCode: couponCode,
    );

    final now = DateTime.now();
    final yyyymmdd =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final randomSuffix = (now.millisecondsSinceEpoch % 1000000)
        .toString()
        .padLeft(6, '0');
    final bookingId = 'FK-$yyyymmdd-$randomSuffix';

    final firstService = cartItems.isNotEmpty
        ? cartItems.first.service
        : const PopularService(
            id: 'multi-service',
            name: 'Multi-Service Order',
            description: 'FixKaro Multi-Service Booking',
            price: 'Starting ₹299',
            rating: 4.8,
            duration: 'Flexible',
            categoryId: 'general',
          );

    final serviceDisplayName = cartItems.length > 1
        ? '${cartItems.first.service.name} + ${cartItems.length - 1} more'
        : (cartItems.isNotEmpty ? cartItems.first.service.name : firstService.name);

    final displayService = PopularService(
      id: firstService.id,
      name: serviceDisplayName,
      description: '${cartItems.length} service(s) booked',
      price: '₹${breakdown.totalAmount.toStringAsFixed(2)}',
      rating: firstService.rating,
      duration: firstService.duration,
      categoryId: firstService.categoryId,
    );

    final newBooking = BookingModel(
      id: bookingId,
      service: displayService,
      cartItems: List.unmodifiable(cartItems),
      address: address.copyWith(), // Immutable address snapshot
      date: date,
      timeSlot: timeSlot,
      basePrice: breakdown.basePrice,
      serviceFee: breakdown.serviceFee,
      discountAmount: breakdown.discountAmount,
      tax: breakdown.tax,
      totalPrice: breakdown.totalAmount,
      status: 'Confirmed',
      createdAt: now,
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus,
      couponCode: couponCode,
      recipient: recipient,
      instructions: instructions,
      startJobOtp: (() {
        try {
          final secureRandom = math.Random.secure();
          return (1000 + secureRandom.nextInt(9000)).toString();
        } catch (_) {
          final digits = bookingId.replaceAll(RegExp(r'\D'), '');
          return (digits.length >= 4 ? digits.substring(digits.length - 4) : digits).padLeft(4, '0').substring(0, 4);
        }
      })(),
      endJobOtp: (() {
        try {
          final secureRandom = math.Random.secure();
          return (1000 + secureRandom.nextInt(9000)).toString();
        } catch (_) {
          final digits = bookingId.replaceAll(RegExp(r'\D'), '');
          return (digits.length >= 4 ? digits.substring(0, 4) : digits).padRight(4, '7').substring(0, 4);
        }
      })(),
    );

    if (idempotencyKey != null) {
      _idempotentBookings[idempotencyKey] = newBooking;
    }

    final currentBookings = List<BookingModel>.from(bookingsNotifier.value);
    currentBookings.insert(0, newBooking);
    bookingsNotifier.value = currentBookings;

    NotificationRepository.instance.emitEvent(
      BookingCreatedEvent(newBooking.id, serviceDisplayName),
    );

    return newBooking;
  }

  bool updateBookingStatus(String bookingId, BookingStatus newStatus) {
    final currentBookings = List<BookingModel>.from(bookingsNotifier.value);
    final index = currentBookings.indexWhere((b) => b.id == bookingId);
    if (index != -1) {
      final existing = currentBookings[index];
      if (existing.statusEnum.canTransitionTo(newStatus)) {
        final oldStatus = existing.status;
        final updated = existing.copyWith(status: newStatus.displayName);
        currentBookings[index] = updated;
        bookingsNotifier.value = currentBookings;

        if (newStatus == BookingStatus.cancelled) {
          NotificationRepository.instance.emitEvent(
            BookingCancelledEvent(existing.id, existing.service.name),
          );
        } else if (newStatus == BookingStatus.onTheWay) {
          NotificationRepository.instance.emitEvent(
            WorkerEnRouteEvent(
              existing.id,
              existing.assignedProfessional?.name ?? 'Your service professional',
            ),
          );
        } else if (newStatus == BookingStatus.serviceStarted) {
          NotificationRepository.instance.emitEvent(
            JobStartedEvent(existing.id, existing.service.name),
          );
        } else if (newStatus == BookingStatus.serviceCompleted) {
          NotificationRepository.instance.emitEvent(
            JobCompletedEvent(
              existing.id,
              existing.service.name,
              existing.totalPrice.toStringAsFixed(0),
            ),
          );
        } else {
          NotificationRepository.instance.emitEvent(
            BookingStatusChangedEvent(
              existing.id,
              existing.service.name,
              oldStatus,
              newStatus.displayName,
            ),
          );
        }
        return true;
      }
    }
    return false;
  }

  bool assignWorkerToBooking(String bookingId, AssignedProfessional worker) {
    final currentBookings = List<BookingModel>.from(bookingsNotifier.value);
    final index = currentBookings.indexWhere((b) => b.id == bookingId);
    if (index != -1) {
      final existing = currentBookings[index];
      final updated = existing.copyWith(
        assignedProfessional: worker,
        status: BookingStatus.confirmed.displayName,
      );
      currentBookings[index] = updated;
      bookingsNotifier.value = currentBookings;
      NotificationRepository.instance.emitEvent(
        WorkerAcceptedEvent(existing.id, worker.name),
      );
      return true;
    }
    return false;
  }

  Future<bool> submitBookingReview(
    String bookingId,
    BookingReview review, {
    ApiClient? apiClient,
  }) async {
    final client = apiClient ?? ApiClient();
    try {
      await client.post(
        ApiConfig.bookingReview(bookingId),
        body: {
          'rating': review.rating,
          'tags': review.feedbackTags,
          'comment': ?review.comment,
          'photoUrls': review.photoUrls,
        },
      );

      final currentBookings = List<BookingModel>.from(bookingsNotifier.value);
      final index = currentBookings.indexWhere((b) => b.id == bookingId);
      if (index != -1) {
        currentBookings[index] = currentBookings[index].copyWith(review: review);
        bookingsNotifier.value = currentBookings;
      }
      return true;
    } catch (e) {
      debugPrint('[BookingRepository] submitBookingReview error: $e');
      rethrow;
    }
  }

  bool updatePaymentStatus(
    String bookingId, {
    required String paymentStatus,
    String? paymentMethod,
  }) {
    final currentBookings = List<BookingModel>.from(bookingsNotifier.value);
    final index = currentBookings.indexWhere((b) => b.id == bookingId);
    if (index != -1) {
      final existing = currentBookings[index];
      final updated = existing.copyWith(
        paymentStatus: paymentStatus,
        paymentMethod: paymentMethod ?? existing.paymentMethod,
      );
      currentBookings[index] = updated;
      bookingsNotifier.value = currentBookings;
      return true;
    }
    return false;
  }

  /// True when the last [cancelBookingWithBackend] got no answer, so the booking may be cancelled.
  bool cancelOutcomeUnknown = false;

  Future<bool> cancelBookingWithBackend(String bookingId, {String reason = 'Customer request'}) async {
    cancelOutcomeUnknown = false;
    final currentBookings = List<BookingModel>.from(bookingsNotifier.value);
    final index = currentBookings.indexWhere((b) => b.id == bookingId);
    if (index == -1) return false;

    final existing = currentBookings[index];
    if (!existing.statusEnum.canBeCancelled) return false;

    // Always call backend first; only update local state on success
    try {
      await cancelBookingOnBackend(bookingId, reason: reason);
    } catch (e) {
      debugPrint('BookingRepository: cancelBookingWithBackend backend call failed: $e');
      cancelOutcomeUnknown = e is ApiException && e.outcomeUnknown;
      return false;
    }

    final now = DateTime.now();
    final updated = existing.copyWith(
      status: BookingStatus.cancelled.displayName,
      cancellationReason: reason,
      cancelledAt: now,
      paymentStatus: existing.paymentStatus == 'Paid Online'
          ? 'Refund Processing'
          : existing.paymentStatus,
    );
    currentBookings[index] = updated;
    bookingsNotifier.value = currentBookings;

    NotificationRepository.instance.emitEvent(
      BookingCancelledEvent(existing.id, existing.service.name, reason: reason),
    );
    return true;
  }

  bool cancelBooking(String bookingId, {String reason = 'Customer request', bool refundFailed = false}) {
    final currentBookings = List<BookingModel>.from(bookingsNotifier.value);
    final index = currentBookings.indexWhere((b) => b.id == bookingId);
    if (index != -1) {
      final existing = currentBookings[index];
      if (existing.statusEnum.canBeCancelled) {
        final now = DateTime.now();
        final updated = existing.copyWith(
          status: BookingStatus.cancelled.displayName,
          cancellationReason: reason,
          cancelledAt: now,
          // A refused refund is not "processing"
          paymentStatus: existing.paymentStatus == 'Paid Online' && !refundFailed
              ? 'Refund Processing'
              : existing.paymentStatus,
        );
        currentBookings[index] = updated;
        bookingsNotifier.value = currentBookings;

        NotificationRepository.instance.emitEvent(
          BookingCancelledEvent(existing.id, existing.service.name, reason: reason),
        );
        return true;
      }
    }
    return false;
  }

  // --- Backend REST API Integration Methods ---

  Future<BookingQuote> fetchBookingQuoteFromApi({
    required List<Map<String, dynamic>> items,
    required String addressId,
    String? couponCode,
    bool isExpress = false,
    ApiClient? apiClient,
  }) async {
    final client = apiClient ?? ApiClient();
    final body = <String, dynamic>{
      'items': items,
      'addressId': addressId,
      'isExpress': isExpress,
    };
    if (couponCode != null && couponCode.isNotEmpty) {
      body['couponCode'] = couponCode;
    }
    final res = await client.post(
      ApiConfig.bookingQuote,
      body: body,
    );
    final data = (res is Map<String, dynamic> && res.containsKey('data')) ? res['data'] : res;
    return BookingQuote.fromJson(data as Map<String, dynamic>);
  }

  /// Formats [dateTime] as a UTC ISO-8601 string ending in `Z` so backend
  /// `z.string().datetime()` validation always accepts it regardless of local timezone.
  @visibleForTesting
  static String formatScheduledStartTime(DateTime dateTime) {
    return dateTime.toUtc().toIso8601String();
  }

  Future<Map<String, dynamic>> createBookingFromApi({
    required List<Map<String, dynamic>> items,
    required String addressId,
    required DateTime scheduledStartTime,
    String? couponCode,
    String? paymentMethod,
    bool isExpress = false,
    String? idempotencyKey,
    String? notes,
    ApiClient? apiClient,
  }) async {
    final client = apiClient ?? ApiClient();
    final body = <String, dynamic>{
      'items': items,
      'addressId': addressId,
      'scheduledStartTime': formatScheduledStartTime(scheduledStartTime),
      if (isExpress) 'isExpress': true,
    };
    if (couponCode != null && couponCode.isNotEmpty) {
      body['couponCode'] = couponCode;
    }
    if (notes != null && notes.isNotEmpty) body['notes'] = notes;
    if (paymentMethod != null && paymentMethod.isNotEmpty) {
      body['paymentMethod'] = paymentMethod;
    }
    // Send idempotency key as header so backend can deduplicate retried POSTs.
    final headers = idempotencyKey != null
        ? <String, String>{'X-Idempotency-Key': idempotencyKey}
        : null;
    // A key sent before is a retry: the server may answer with the booking it made the first time,
    // even if that booking was cancelled since (its stored answer still says CREATED)
    final isRetry = idempotencyKey != null && _wasKeySent(idempotencyKey);
    final cart = CartRepository.instance;
    var wasUnanswered = false; // this key was already sent once and got no answer
    if (idempotencyKey != null) {
      // An earlier booking got no answer and this is not a retry of it: it may exist, so ask first
      final earlier = cart.unansweredBookingKey;
      if (earlier != null && earlier != idempotencyKey) {
        cart.unansweredBookingKey = null; // asked once: the next Confirm goes through
        try {
          await syncBookingsFromBackend();
        } catch (_) {}
        throw ApiException(code: bookingMayExistCode, message: 'An earlier booking may have gone through', statusCode: 409);
      }
      wasUnanswered = earlier == idempotencyKey;
      cart.unansweredBookingKey = idempotencyKey;
      _rememberKeySent(idempotencyKey);
    }
    final Object? data;
    try {
      data = await client.post(
        ApiConfig.bookings,
        body: body,
        headers: headers,
      );
    } on ApiException catch (e) {
      // A refused first send booked nothing. A refused retry (offline, 429, paused, signed out) says
      // nothing about the earlier send, so that one stays unanswered
      if (!e.outcomeUnknown && e.statusCode != 401 && !wasUnanswered) cart.unansweredBookingKey = null;
      rethrow;
    }
    cart.unansweredBookingKey = null;
    final map = data as Map<String, dynamic>;
    await _refuseClosedReplay(map, isRetry: isRetry, client: client);
    // From a browser the server only holds the request: nothing is booked until the phone app confirms it
    if (map['status'] == 'PENDING_APP_CONFIRM') {
      throw ApiException(code: 'PENDING_APP_CONFIRM', message: '${map['message'] ?? 'Confirm in the FixKaro app'}', statusCode: 202);
    }
    try {
      final newBooking = BookingModel.fromJson(map);
      final currentBookings = List<BookingModel>.from(bookingsNotifier.value);
      currentBookings.removeWhere((b) => b.id == newBooking.id);
      currentBookings.insert(0, newBooking);
      bookingsNotifier.value = currentBookings;
      NotificationRepository.instance.emitEvent(
        BookingCreatedEvent(newBooking.id, newBooking.service.name),
      );
    } catch (_) {}
    return map;
  }

  /// Error code when an earlier, unanswered booking may already exist.
  static const bookingMayExistCode = 'BOOKING_MAY_EXIST';

  /// Error code when a retried checkout got back a booking that is already cancelled or failed.
  static const replayClosedCode = 'REPLAYED_BOOKING_CLOSED';

  /// The status that means the booking will never happen. PAYMENT_FAILED is not one: the server still
  /// accepts payment for it and can confirm it, so the app retries payment on the same booking instead of
  /// making a second one (which could be charged twice).
  static const closedStatuses = {'CANCELLED'};

  /// Before paying again for a booking kept from a failed payment: refuses it when it was cancelled since.
  /// If the status cannot be read (offline), carries on: the server refuses payment for a cancelled booking.
  Future<void> ensureNotCancelled(String bookingId, {ApiClient? apiClient}) async {
    Map<String, dynamic> current;
    try {
      current = await fetchBookingByIdFromApi(bookingId, apiClient: apiClient);
    } catch (_) {
      return;
    }
    final data = current['data'] is Map<String, dynamic> ? current['data'] as Map<String, dynamic> : current;
    if (closedStatuses.contains(data['status']?.toString())) {
      throw const ApiException(code: replayClosedCode, message: 'The unpaid booking was cancelled', statusCode: 409);
    }
  }

  static const _sentKeysStorage = 'booking_idempotency_keys_sent';

  bool _wasKeySent(String key) {
    try {
      return (FixKaroStorageService.instance.getString(_sentKeysStorage) ?? '').split(',').contains(key);
    } catch (_) {
      return false;
    }
  }

  void _rememberKeySent(String key) {
    try {
      final keys = (FixKaroStorageService.instance.getString(_sentKeysStorage) ?? '').split(',').where((k) => k.isNotEmpty).toList();
      if (keys.contains(key) || key.contains(',')) return;
      keys.add(key);
      final kept = keys.length > 50 ? keys.sublist(keys.length - 50) : keys;
      FixKaroStorageService.instance.setString(_sentKeysStorage, kept.join(','));
    } catch (_) {}
  }

  /// Never report success for a booking that is cancelled or failed. On a retry the server's answer may be
  /// an old stored one, so the booking's current status is read from the server first.
  Future<void> _refuseClosedReplay(Map<String, dynamic> map, {required bool isRetry, required ApiClient client}) async {
    final data = map['data'] is Map<String, dynamic> ? map['data'] as Map<String, dynamic> : map;
    final id = data['id']?.toString() ?? '';
    var status = data['status']?.toString();
    if (isRetry && id.isNotEmpty && !closedStatuses.contains(status)) {
      final current = await fetchBookingByIdFromApi(id, apiClient: client);
      final currentData = current['data'] is Map<String, dynamic> ? current['data'] as Map<String, dynamic> : current;
      status = currentData['status']?.toString() ?? status;
    }
    if (closedStatuses.contains(status)) {
      throw ApiException(
        code: replayClosedCode,
        message: 'The booking made by the earlier attempt is $status',
        statusCode: 409,
      );
    }
  }

  Future<Map<String, dynamic>> fetchBookingByIdFromApi(
    String bookingId, {
    ApiClient? apiClient,
  }) async {
    final client = apiClient ?? ApiClient();
    final data = await client.get(ApiConfig.bookingById(bookingId));
    return data as Map<String, dynamic>;
  }

  int _currentBookingsPage = 1;
  bool _hasMoreBookings = true;
  bool _isLoadingMoreBookings = false;

  int get currentBookingsPage => _currentBookingsPage;
  bool get hasMoreBookings => _hasMoreBookings;
  bool get isLoadingMoreBookings => _isLoadingMoreBookings;

  Future<List<dynamic>> fetchCustomerBookingsFromApi({
    ApiClient? apiClient,
    int page = 1,
    int limit = 20,
    String? status,
  }) async {
    final client = apiClient ?? ApiClient();
    final queryParams = <String, String>{
      'page': page.toString(),
      'limit': limit.toString(),
    };
    if (status != null && status.isNotEmpty) {
      queryParams['status'] = status;
    }
    final uri = Uri.parse(ApiConfig.bookings).replace(queryParameters: queryParams);
    final data = await client.get(uri.toString());
    if (data is List) return data;
    if (data is Map && data['data'] is List) return data['data'] as List<dynamic>;
    return [];
  }

  Future<List<BookingModel>> fetchNextBookingsPage() async {
    if (_isLoadingMoreBookings || !_hasMoreBookings) return bookingsNotifier.value;
    _isLoadingMoreBookings = true;
    try {
      final nextPage = _currentBookingsPage + 1;
      final list = await fetchCustomerBookingsFromApi(page: nextPage, limit: 20);
      final newBookings = <BookingModel>[];
      for (final item in list) {
        if (item is Map<String, dynamic>) {
          newBookings.add(BookingModel.fromJson(item));
        }
      }

      if (newBookings.isEmpty) {
        _hasMoreBookings = false;
      } else {
        _currentBookingsPage = nextPage;
        final existingIds = bookingsNotifier.value.map((b) => b.id).toSet();
        final filteredNew = newBookings.where((b) => !existingIds.contains(b.id)).toList();
        if (filteredNew.isEmpty) {
          _hasMoreBookings = false;
        } else {
          bookingsNotifier.value = [...bookingsNotifier.value, ...filteredNew];
        }
      }
      return bookingsNotifier.value;
    } catch (e) {
      debugPrint('BookingRepository: fetchNextBookingsPage failed: $e');
      return bookingsNotifier.value;
    } finally {
      _isLoadingMoreBookings = false;
    }
  }

  Future<List<BookingModel>> syncBookingsFromBackend({bool throwOnError = false}) async {
    _currentBookingsPage = 1;
    _hasMoreBookings = true;
    try {
      final list = await fetchCustomerBookingsFromApi(page: 1, limit: 20);
      final fetchedBookings = <BookingModel>[];
      for (final item in list) {
        if (item is Map<String, dynamic>) {
          fetchedBookings.add(BookingModel.fromJson(item));
        }
      }

      if (fetchedBookings.isNotEmpty) {
        final fetchedIds = fetchedBookings.map((b) => b.id).toSet();
        final localOnly = bookingsNotifier.value.where((b) => !fetchedIds.contains(b.id)).toList();
        bookingsNotifier.value = [...fetchedBookings, ...localOnly];
      }
      return bookingsNotifier.value;
    } catch (e) {
      debugPrint('BookingRepository: syncBookingsFromBackend failed: $e');
      // A screen whose refresh button was pressed must be able to say it failed
      if (throwOnError) rethrow;
      return bookingsNotifier.value;
    }
  }

  // Customer Payments Integration

  Future<Map<String, dynamic>?> createPaymentOrder(String bookingId) async {
    try {
      final res = await ApiClient().post(
        ApiConfig.createPaymentOrder,
        body: {'bookingId': bookingId},
      );
      // ApiClient already unwraps body['data'], so res IS the payment order data
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: createPaymentOrder failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> verifyPayment({
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
  }) async {
    try {
      final res = await ApiClient().post(
        ApiConfig.verifyPayment,
        body: {
          'razorpayOrderId': razorpayOrderId,
          'razorpayPaymentId': razorpayPaymentId,
          'razorpaySignature': razorpaySignature,
        },
      );
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: verifyPayment failed: $e');
    }
    return null;
  }

  Future<bool> recordCashPaymentOnBackend(String bookingId, double amount, {String? idempotencyKey}) async {
    try {
      await ApiClient().post(
        ApiConfig.cashCollectionRequest,
        headers: idempotencyKey == null ? null : {'X-Idempotency-Key': idempotencyKey},
        body: {
          'bookingId': bookingId,
          'amountPaise': (amount * 100).round(),
        },
      );
      return true;
    } catch (e) {
      debugPrint('BookingRepository: recordCashPaymentOnBackend failed: $e');
      // No answer is not a "no": the recorder tells the customer to check
      if (e is ApiException && e.outcomeUnknown) rethrow;
      return false;
    }
  }

  Future<Map<String, dynamic>?> processRefund(
    String bookingId, {
    int? amountPaise,
    String? reason,
  }) async {
    try {
      final Map<String, dynamic> body = {'bookingId': bookingId};
      if (amountPaise != null) body['amountPaise'] = amountPaise;
      if (reason != null) body['reason'] = reason;
      final res = await ApiClient().post(ApiConfig.processRefund, body: body);
      // ApiClient throws on error; success means res is the unwrapped data
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: processRefund failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchPaymentHistory() async {
    final res = await ApiClient().get(ApiConfig.paymentHistory);
    return res is List ? res.cast<Map<String, dynamic>>() : [];
  }

  Future<Map<String, dynamic>?> fetchPaymentReceipt(String paymentId) async {
    try {
      final res = await ApiClient().get(ApiConfig.paymentReceipt(paymentId));
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: fetchPaymentReceipt failed: $e');
    }
    return null;
  }

  // ------------------------------------------------------
  // CUSTOMER ADDRESS BACKEND INTEGRATION
  // ------------------------------------------------------

  /// With [throwOnError] a failed fetch throws, so the address screen can say "could not load" instead of
  /// "no addresses saved".
  Future<List<UserAddress>> fetchAddressesFromBackend({bool throwOnError = false}) async {
    try {
      // ApiClient._handleResponse already unwraps body['data'], so res IS the data payload.
      final res = await ApiClient().get(ApiConfig.customerAddresses);
      if (res is List) {
        final list = res
            .map((item) => UserAddress.fromJson(item as Map<String, dynamic>))
            .toList();
        addressesNotifier.value = list;
        return list;
      }
    } catch (e) {
      debugPrint('BookingRepository: fetchAddressesFromBackend failed: $e');
      if (throwOnError) rethrow;
    }
    return getAddresses();
  }

  /// Throws when the server did not save it: an address kept only on the phone cannot be booked (A-03).
  Future<UserAddress?> createAddressOnBackend(UserAddress address) async {
    final res = await ApiClient().post(
      ApiConfig.customerAddresses,
      body: address.toJson(),
    );
    // res is already the created address data map (unwrapped by ApiClient)
    final created = UserAddress.fromJson(res as Map<String, dynamic>);
    addAddress(created);
    return created;
  }

  /// Throws when the server did not save it, and leaves the phone's copy as it was (A-03).
  Future<UserAddress?> updateAddressOnBackend(UserAddress address) async {
    final res = await ApiClient().patch(
      ApiConfig.customerAddressById(address.id),
      body: address.toJson(),
    );
    final updated = UserAddress.fromJson(res as Map<String, dynamic>);
    updateAddress(updated);
    return updated;
  }

  Future<bool> deleteAddressOnBackend(String addressId) async {
    try {
      await ApiClient().delete(ApiConfig.customerAddressById(addressId));
      deleteAddress(addressId);
      return true;
    } catch (e) {
      debugPrint('BookingRepository: deleteAddressOnBackend failed: $e');
      return false;
    }
  }

  Future<bool> setDefaultAddressOnBackend(String addressId) async {
    try {
      await ApiClient().patch(ApiConfig.customerAddressDefault(addressId));
      setDefaultAddress(addressId);
      return true;
    } catch (e) {
      debugPrint('BookingRepository: setDefaultAddressOnBackend failed: $e');
      return false;
    }
  }

  // ------------------------------------------------------
  // TRACKING, ETA & LOCATION STATUS
  // ------------------------------------------------------

  /// Reloads one booking with its live job details (codes, arrival, ETA), and returns the raw
  /// tracking data. Null when the server could not be reached. [onError] hears why either read failed.
  Future<Map<String, dynamic>?> refreshLiveBooking(String bookingId, {void Function(Object error)? onError}) async {
    final tracking = await fetchBookingTracking(bookingId, onError: onError);
    if (tracking == null) return null;
    try {
      var booking = BookingModel.fromJson(await fetchBookingByIdFromApi(bookingId));
      final hasArrived = (tracking['workerArrival'] as Map?)?['hasArrived'] == true;
      if (hasArrived &&
          (booking.statusEnum == BookingStatus.onTheWay || booking.statusEnum == BookingStatus.professionalAssigned)) {
        booking = booking.copyWith(status: BookingStatus.arrived.displayName);
      }
      final eta = ((tracking['eta'] as Map?)?['estimatedMinutes'] as num?)?.toInt();
      final pro = booking.assignedProfessional;
      if (pro != null && eta != null) {
        booking = booking.copyWith(
          assignedProfessional: AssignedProfessional.fromJson({...pro.toJson(), 'etaMinutes': eta}),
        );
      }
      final list = List<BookingModel>.from(bookingsNotifier.value);
      final index = list.indexWhere((b) => b.id == booking.id);
      if (index >= 0) {
        // Entered on this phone only
        booking = booking.copyWith(recipient: list[index].recipient, instructions: list[index].instructions);
        list[index] = booking;
      } else {
        list.insert(0, booking);
      }
      bookingsNotifier.value = list;
    } catch (e) {
      debugPrint('BookingRepository: refreshLiveBooking failed: $e');
      onError?.call(e);
    }
    return tracking;
  }

  Future<Map<String, dynamic>?> fetchBookingTracking(String bookingId, {void Function(Object error)? onError}) async {
    try {
      final res = await ApiClient().get(ApiConfig.bookingTracking(bookingId));
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: fetchBookingTracking failed: $e');
      onError?.call(e);
    }
    return null;
  }

  Future<Map<String, dynamic>?> checkServiceEligibility({
    String? serviceId,
    String? categorySlug,
    String? pincode,
    String? city,
    double? latitude,
    double? longitude,
  }) async {
    try {
      final Map<String, dynamic> body = {};
      if (serviceId != null) body['serviceId'] = serviceId;
      if (categorySlug != null) body['categorySlug'] = categorySlug;
      if (pincode != null) body['pincode'] = pincode;
      if (city != null) body['city'] = city;
      if (latitude != null) body['latitude'] = latitude;
      if (longitude != null) body['longitude'] = longitude;

      final res = await ApiClient().post(
        ApiConfig.checkServiceEligibility,
        body: body,
      );
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: checkServiceEligibility failed: $e');
    }
    return null;
  }

  /// [checkServiceEligibility], except that nobody being online right now is not a refusal: the server
  /// still takes the booking for a served PIN and assigns someone later. Adds `noProOnline` then.
  Future<Map<String, dynamic>?> checkAreaBookable({
    String? serviceId,
    String? categorySlug,
    String? pincode,
    String? city,
    double? latitude,
    double? longitude,
  }) async {
    final result = await checkServiceEligibility(
        serviceId: serviceId,
        categorySlug: categorySlug,
        pincode: pincode,
        city: city,
        latitude: latitude,
        longitude: longitude);
    if (result == null || result['serviceAvailable'] != false || (pincode ?? '').isEmpty) return result;
    try {
      final area = await const HomeRepository().checkServiceArea(pincode!);
      if (area['isServiceable'] == true) return {...result, 'serviceAvailable': true, 'noProOnline': true};
    } catch (e) {
      debugPrint('BookingRepository: service area lookup failed: $e');
    }
    return result;
  }

  Future<Map<String, dynamic>?> rescheduleBookingOnBackend(
    String bookingId, {
    required String newScheduledDate,
    required String newScheduledSlot,
    String? reason,
  }) async {
    try {
      final Map<String, dynamic> body = {
        'newScheduledDate': newScheduledDate,
        'newScheduledSlot': newScheduledSlot,
      };
      if (reason != null) body['reason'] = reason;

      final res = await ApiClient().post(
        ApiConfig.rescheduleBooking(bookingId),
        body: body,
      );
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: rescheduleBookingOnBackend failed: $e');
    }
    return null;
  }

  Future<bool> updateWorkerLocationOnBackend({
    required double latitude,
    required double longitude,
    double? accuracy,
    String? bookingId,
  }) async {
    try {
      final Map<String, dynamic> body = {
        'latitude': latitude,
        'longitude': longitude,
      };
      if (accuracy != null) body['accuracy'] = accuracy;
      if (bookingId != null) body['bookingId'] = bookingId;

      await ApiClient().post(
        ApiConfig.workerLocation,
        body: body,
      );
      return true;
    } catch (e) {
      debugPrint('BookingRepository: updateWorkerLocationOnBackend failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> cancelBookingOnBackend(String bookingId, {String? reason}) async {
    try {
      final Map<String, dynamic> body = {};
      if (reason != null && reason.isNotEmpty) body['reason'] = reason;

      final res = await ApiClient().post(
        ApiConfig.cancelBooking(bookingId),
        body: body,
      );
      if (res is Map<String, dynamic>) {
        if (res['data'] is Map<String, dynamic>) {
          return res['data'] as Map<String, dynamic>;
        }
        return res;
      }
      return {'success': true};
    } catch (e) {
      // This 409 means the booking IS cancelled; only the refund is still being confirmed
      if (e is ApiException && e.code == 'REFUND_PENDING_RECONCILE') return {'status': 'CANCELLED', 'refundPending': true};
      // This 502 too: the server cancels first, then the gateway refused the refund
      if (e is ApiException && e.code == 'REFUND_FAILED_BOOKING_CANCELLED') return {'status': 'CANCELLED', 'refundFailed': true};
      debugPrint('BookingRepository: cancelBookingOnBackend failed: $e');
      // Never claim a cancellation the server did not make: the job would still go ahead (TG-23)
      rethrow;
    }
  }

  /// Why the last no-show report was refused, for the customer; null when it went through.
  String? lastNoShowError;

  /// What to tell the customer after a no-show report: the server tries one reassignment and says
  /// whether it found someone (`reassigned`).
  static String noShowMessageKey(Map<String, dynamic> res) => res['reassigned'] == true
      ? 'booking_tracking.no_show_recorded'
      : 'booking_tracking.no_show_not_reassigned';

  Future<Map<String, dynamic>?> reportWorkerNoShowOnBackend(String bookingId) async {
    lastNoShowError = null;
    try {
      final res = await ApiClient().post(ApiConfig.customerWorkerNoShow(bookingId));
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: reportWorkerNoShowOnBackend failed: $e');
      lastNoShowError = tr(switch (e is ApiException ? e.code : '') {
        'TOO_EARLY_FOR_NO_SHOW' => 'booking_tracking.no_show_too_early',
        'WORKER_HAS_ARRIVED' => 'booking_tracking.no_show_worker_arrived',
        _ => 'booking_tracking.no_show_failed',
      });
    }
    return null;
  }

  Future<Map<String, dynamic>?> markWorkerArrivalOnBackend(String bookingId) async {
    try {
      final res = await ApiClient().post(ApiConfig.workerJobArrive(bookingId));
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: markWorkerArrivalOnBackend failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> reportCustomerNoShowOnBackend(String bookingId) async {
    try {
      final res = await ApiClient().post(ApiConfig.workerJobNoShow(bookingId));
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: reportCustomerNoShowOnBackend failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> confirmServiceOnBackend(String bookingId) async {
    try {
      final res = await ApiClient().post(ApiConfig.confirmService(bookingId));
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: confirmServiceOnBackend failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> updateJobProgressOnBackend(
    String bookingId,
    String progress,
  ) async {
    try {
      final res = await ApiClient().patch(
        ApiConfig.updateJobProgress(bookingId),
        body: {'progress': progress},
      );
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: updateJobProgressOnBackend failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> createDisputeOnBackend(
    String bookingId, {
    required String category,
    required String subject,
    required String description,
    List<String> evidenceUrls = const [],
    void Function(Object error)? onError,
  }) async {
    try {
      final res = await ApiClient().post(
        ApiConfig.customerDispute(bookingId),
        body: {
          'category': category,
          'subject': subject,
          'description': description,
          'evidenceUrls': evidenceUrls,
        },
      );
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: createDisputeOnBackend failed: $e');
      onError?.call(e);
    }
    return null;
  }

  Future<List<Map<String, dynamic>>?> fetchDisputesOnBackend(String bookingId) async {
    try {
      final res = await ApiClient().get(ApiConfig.customerDisputes(bookingId));
      if (res is List) return res.cast<Map<String, dynamic>>();
    } catch (e) {
      debugPrint('BookingRepository: fetchDisputesOnBackend failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> addDisputeMessageOnBackend(
    String bookingId,
    String ticketId,
    String messageText,
  ) async {
    try {
      final res = await ApiClient().post(
        ApiConfig.addDisputeMessage(bookingId, ticketId),
        body: {'messageText': messageText},
      );
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: addDisputeMessageOnBackend failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>> submitReviewOnBackend(
    String bookingId, {
    required int rating,
    String? comment,
    List<String> tags = const [],
    List<String> photoUrls = const [],
  }) async {
    try {
      // ApiClient will throw ApiException on error, so if we get here, it succeeded
      await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/bookings/$bookingId/review',
        body: {
          'rating': rating,
          'comment': comment,
          'tags': tags,
          'photoUrls': photoUrls,
        },
      );
      return {'success': true};
    } catch (e) {
      debugPrint('BookingRepository: submitReviewOnBackend failed: $e');
      return {'success': false, 'error': {'message': e.toString()}};
    }
  }

  Future<Map<String, dynamic>?> fetchWorkerEarningsHistoryOnBackend({String? filter, int page = 1}) async {
    try {
      final queryParams = <String, String>{
        'page': page.toString(),
      };
      if (filter != null) queryParams['filter'] = filter;

      final uri = Uri.parse(ApiConfig.workerEarningsHistory).replace(
        queryParameters: queryParams,
      );
      final res = await ApiClient().get(uri.toString());
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: fetchWorkerEarningsHistoryOnBackend failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> requestWorkerPayoutOnBackend({
    required int amountPaise,
    String? payoutMethodId,
  }) async {
    try {
      final body = <String, dynamic>{
        'amountPaise': amountPaise,
      };
      if (payoutMethodId != null) body['payoutMethodId'] = payoutMethodId;

      final res = await ApiClient().post(
        ApiConfig.workerPayoutRequest,
        body: body,
      );
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: requestWorkerPayoutOnBackend failed: $e');
    }
    return null;
  }

  // Job & Booking Chat Methods
  /// With [throwOnError] a failed read throws, so the chat does not say "no messages yet".
  Future<List<Map<String, dynamic>>> fetchJobChatMessages(String jobId, {bool throwOnError = false}) async {
    try {
      final res = await ApiClient().get(ApiConfig.workerJobMessages(jobId));
      if (res is List) return res.cast<Map<String, dynamic>>();
    } catch (e) {
      debugPrint('BookingRepository: fetchJobChatMessages failed: $e');
      if (throwOnError) rethrow;
    }
    return [];
  }

  Future<bool> sendJobChatMessage(String jobId, String messageText, {String? attachmentUrl}) async {
    try {
      final Map<String, dynamic> body = {'messageText': messageText};
      if (attachmentUrl != null) body['attachmentUrl'] = attachmentUrl;
      await ApiClient().post(ApiConfig.workerJobMessages(jobId), body: body);
      return true;
    } catch (e) {
      debugPrint('BookingRepository: sendJobChatMessage failed: $e');
      return false;
    }
  }

  Future<bool> markJobChatMessagesRead(String jobId) async {
    try {
      await ApiClient().patch(ApiConfig.workerJobMessagesRead(jobId));
      return true;
    } catch (e) {
      debugPrint('BookingRepository: markJobChatMessagesRead failed: $e');
      return false;
    }
  }

  // Reschedule System
  Future<bool> rescheduleBooking(
    String bookingId, {
    required String newScheduledDate,
    required String newScheduledSlot,
    String? reason,
  }) async {
    try {
      final payload = <String, dynamic>{
        'newScheduledDate': newScheduledDate,
        'newScheduledSlot': newScheduledSlot,
      };
      if (reason != null && reason.isNotEmpty) {
        payload['reason'] = reason;
      }

      // Pre-check conflict locally
      final currentList = List<BookingModel>.from(bookingsNotifier.value);
      final idx = currentList.indexWhere((b) => b.id == bookingId);
      if (idx == -1) return false;
      final existingBooking = currentList[idx];

      if (existingBooking.statusEnum.isTerminal ||
          existingBooking.statusEnum == BookingStatus.serviceCompleted ||
          existingBooking.statusEnum == BookingStatus.onTheWay ||
          existingBooking.statusEnum == BookingStatus.arrived ||
          existingBooking.statusEnum == BookingStatus.serviceStarted) {
        return false;
      }

      final techId = existingBooking.assignedProfessional?.id;
      final parsedDate = DateTime.tryParse(newScheduledDate) ?? existingBooking.date;
      if (techId != null) {
        final conflict = currentList.any((b) =>
            b.id != bookingId &&
            !b.statusEnum.isTerminal &&
            b.statusEnum != BookingStatus.serviceCompleted &&
            b.assignedProfessional?.id == techId &&
            b.date.year == parsedDate.year &&
            b.date.month == parsedDate.month &&
            b.date.day == parsedDate.day &&
            b.timeSlot == newScheduledSlot);
        if (conflict) {
          debugPrint('BookingRepository: rescheduleBooking rejected due to conflict');
          return false;
        }
      }

      // Offline or 404 is not a reschedule: the server still has the old time, so a failure is a failure (TG-23)
      await ApiClient().post(
        ApiConfig.rescheduleBooking(bookingId),
        body: payload,
      );

      {
        final old = currentList[idx];
        currentList[idx] = old.copyWith(
          date: parsedDate,
          timeSlot: newScheduledSlot,
        );
        bookingsNotifier.value = currentList;

        NotificationRepository.instance.addNotification(
          title: 'Booking Rescheduled',
          body: 'Your booking has been rescheduled to $newScheduledDate ($newScheduledSlot).',
          type: 'booking_rescheduled',
          bookingId: bookingId,
        );
        return true;
      }
    } catch (e) {
      debugPrint('BookingRepository: rescheduleBooking failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchRescheduleHistory(String bookingId) async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/bookings/$bookingId/reschedule-history');
      if (res is List) return res.cast<Map<String, dynamic>>();
    } catch (e) {
      debugPrint('BookingRepository: fetchRescheduleHistory failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchBookingAvailableSlots(String bookingId) async {
    try {
      final res = await ApiClient().get(ApiConfig.bookingAvailableSlots(bookingId));
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: fetchBookingAvailableSlots failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>> checkBookingAvailability({
    required String date,
    required String slot,
    String? bookingId,
    String? technicianId,
  }) async {
    try {
      final res = await ApiClient().post(
        ApiConfig.bookingAvailabilityCheck,
        body: {
          'date': date,
          'slot': slot,
          'bookingId': ?bookingId,
          'technicianId': ?technicianId,
        },
      );
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: checkBookingAvailability backend call failed: $e');
    }

    // Local repository conflict detection fallback (for tests & offline mode)
    final allSlots = [
      '09:00 AM - 11:00 AM',
      '11:00 AM - 01:00 PM',
      '02:00 PM - 04:00 PM',
      '04:00 PM - 06:00 PM',
      '06:00 PM - 08:00 PM',
    ];

    final parsedDate = DateTime.tryParse(date);
    String? resolvedTechId = technicianId;
    if (resolvedTechId == null && bookingId != null) {
      final b = bookingsNotifier.value.where((x) => x.id == bookingId).firstOrNull;
      resolvedTechId = b?.assignedProfessional?.id;
    }

    if (resolvedTechId != null && parsedDate != null) {
      final conflicts = bookingsNotifier.value.where((b) {
        if (b.id == bookingId) return false; // Exclude current booking (Requirement 5)
        if (b.statusEnum.isTerminal || b.statusEnum == BookingStatus.serviceCompleted) return false; // Exclude cancelled/completed (Requirement 2 & F)
        if (b.assignedProfessional?.id != resolvedTechId) return false;
        final sameDate = b.date.year == parsedDate.year && b.date.month == parsedDate.month && b.date.day == parsedDate.day;
        return sameDate && b.timeSlot == slot;
      }).toList();

      if (conflicts.isNotEmpty) {
        final conflictRef = conflicts.first.id;
        final suggested = allSlots.where((s) => s != slot).toList();
        return {
          'isAvailable': false,
          'hasConflict': true,
          'conflictReason': 'Professional has an active overlapping booking ($conflictRef) during $slot.',
          'conflictingBookingReference': conflictRef,
          'suggestedSlots': suggested,
        };
      }
    }

    return {
      'isAvailable': true,
      'hasConflict': false,
      'suggestedSlots': allSlots,
    };
  }

  // ------------------------------------------------------
  // CUSTOMER DISPUTE / REPORT ISSUE BACKEND INTEGRATION
  // ------------------------------------------------------

  Future<Map<String, dynamic>?> createCustomerDispute({
    required String bookingId,
    required String category,
    required String subject,
    required String description,
    List<String> evidenceUrls = const [],
  }) async {
    try {
      final res = await ApiClient().post(
        ApiConfig.customerDispute(bookingId),
        body: {
          'category': category,
          'subject': subject,
          'description': description,
          'evidenceUrls': evidenceUrls,
        },
      );
      if (res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('BookingRepository: createCustomerDispute failed: $e');
      rethrow;
    }
    return null;
  }

  /// With [throwOnError] a failed fetch throws, so the screen does not offer "report an issue" for a booking
  /// that may already have one.
  Future<List<Map<String, dynamic>>> fetchCustomerDisputes(String bookingId, {bool throwOnError = false}) async {
    try {
      final res = await ApiClient().get(ApiConfig.customerDisputes(bookingId));
      if (res is List) return res.cast<Map<String, dynamic>>();
    } catch (e) {
      debugPrint('BookingRepository: fetchCustomerDisputes failed: $e');
      if (throwOnError) rethrow;
    }
    return [];
  }

  Future<bool> addCustomerDisputeMessage({
    required String bookingId,
    required String ticketId,
    required String messageText,
  }) async {
    try {
      await ApiClient().post(
        ApiConfig.addDisputeMessage(bookingId, ticketId),
        body: {'messageText': messageText},
      );
      return true;
    } catch (e) {
      debugPrint('BookingRepository: addCustomerDisputeMessage failed: $e');
      rethrow;
    }
  }

  // ============================================================================
  // 1. SERVICE MAINTENANCE CALENDAR
  // ============================================================================
  Future<Map<String, dynamic>> fetchMaintenanceCalendar() async => await ApiClient().get(ApiConfig.customerMaintenanceCalendar) as Map<String, dynamic>;

  Future<void> toggleMaintenanceReminder(String serviceId, bool enabled) async {
    try {
      await ApiClient().post(
        ApiConfig.customerMaintenanceReminder(serviceId),
        body: {'enabled': enabled},
      );
    } catch (e) {
      debugPrint('BookingRepository: toggleMaintenanceReminder failed: $e');
    }
  }

  // ============================================================================
  // 2. SERVICE PASSPORT
  // ============================================================================
  Future<Map<String, dynamic>> fetchServicePassport() async => await ApiClient().get(ApiConfig.customerServicePassport) as Map<String, dynamic>;

  // ============================================================================
  // 3. SAVED SERVICE BUNDLES
  // ============================================================================
  Future<List<dynamic>> fetchSavedBundles() async => await ApiClient().get(ApiConfig.customerSavedBundles) as List<dynamic>;

  Future<void> deleteSavedBundle(String bundleId) async {
    try {
      await ApiClient().delete(ApiConfig.customerDeleteSavedBundle(bundleId));
    } catch (e) {
      debugPrint('BookingRepository: deleteSavedBundle failed: $e');
    }
  }

  // ============================================================================
  // 4. CUSTOMER PREFERENCE PROFILE
  // ============================================================================
  Future<Map<String, dynamic>> fetchPreferenceProfile() async => await ApiClient().get(ApiConfig.customerPreferenceProfile) as Map<String, dynamic>;

  Future<void> updatePreferenceProfile(Map<String, dynamic> body) async {
    try {
      await ApiClient().patch(ApiConfig.customerPreferenceProfile, body: body);
    } catch (e) {
      debugPrint('BookingRepository: updatePreferenceProfile failed: $e');
    }
  }
}



class BookingQuote {
  final int subtotalPaise;
  final double subtotalRupees;
  final int taxPaise;
  final double taxRupees;
  final int discountPaise;
  final double discountRupees;
  final int expressFeePaise;
  final double expressFeeRupees;
  final bool isExpress;
  final bool isExpressSupported;
  final int totalPaise;
  final double totalRupees;
  final List<dynamic> items;
  final Map<String, dynamic>? address;

  const BookingQuote({
    required this.subtotalPaise,
    required this.subtotalRupees,
    required this.taxPaise,
    required this.taxRupees,
    required this.discountPaise,
    required this.discountRupees,
    this.expressFeePaise = 0,
    this.expressFeeRupees = 0.0,
    this.isExpress = false,
    this.isExpressSupported = false,
    required this.totalPaise,
    required this.totalRupees,
    required this.items,
    this.address,
  });

  /// The price to show, exactly as the server will charge it.
  PriceBreakdown toBreakdown({String? couponCode}) => PriceBreakdown(
        basePrice: subtotalRupees,
        serviceFee: 0,
        expressFee: expressFeeRupees,
        discountAmount: discountRupees,
        tax: taxRupees,
        totalAmount: totalRupees,
        appliedCouponCode: couponCode,
      );

  factory BookingQuote.fromJson(Map<String, dynamic> json) {
    // A quote with no total is not a price: fail rather than offer ₹0
    if (json['totalPaise'] is! num || json['subtotalPaise'] is! num) {
      throw const FormatException('quote: no total');
    }
    double rupees(String rupeeKey, String paiseKey) =>
        (json[rupeeKey] as num?)?.toDouble() ?? ((json[paiseKey] as num?) ?? 0) / 100;
    return BookingQuote(
      subtotalPaise: (json['subtotalPaise'] as num?)?.toInt() ?? 0,
      subtotalRupees: rupees('subtotalRupees', 'subtotalPaise'),
      taxPaise: (json['taxPaise'] as num?)?.toInt() ?? 0,
      taxRupees: rupees('taxRupees', 'taxPaise'),
      discountPaise: (json['discountPaise'] as num?)?.toInt() ?? 0,
      discountRupees: rupees('discountRupees', 'discountPaise'),
      expressFeePaise: (json['expressFeePaise'] as num?)?.toInt() ?? 0,
      expressFeeRupees: (json['expressFeePaiseRupees'] as num?)?.toDouble() ?? (json['expressFeeRupees'] as num?)?.toDouble() ?? 0.0,
      isExpress: json['isExpress'] == true,
      isExpressSupported: json['isExpressSupported'] == true || (json['address'] is Map && (json['address'] as Map)['isExpressSupported'] == true),
      totalPaise: (json['totalPaise'] as num?)?.toInt() ?? 0,
      totalRupees: rupees('totalRupees', 'totalPaise'),
      items: (json['items'] as List<dynamic>?) ?? [],
      address: json['address'] as Map<String, dynamic>?,
    );
  }
}
