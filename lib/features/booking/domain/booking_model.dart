import '../../../core/services/localization_service.dart';
import '../../cart/domain/cart_item.dart';
import '../../home/data/home_repository.dart';

enum BookingStatus {
  pending,
  confirmed,
  searchingForProfessional,
  professionalAssigned,
  professionalAccepted,
  onTheWay,
  arrived,
  serviceStarted,
  serviceCompleted,
  cancelled,
  reassigning,
  noProfessionalAvailable,
  failed,
}

extension BookingStatusX on BookingStatus {
  String get displayName {
    switch (this) {
      case BookingStatus.pending:
        return 'Pending Confirmation';
      case BookingStatus.confirmed:
        return 'Confirmed';
      case BookingStatus.searchingForProfessional:
        return 'Searching for Professional';
      case BookingStatus.professionalAssigned:
        return 'Professional Assigned';
      case BookingStatus.professionalAccepted:
        return 'Professional Accepted';
      case BookingStatus.onTheWay:
        return 'On the Way';
      case BookingStatus.arrived:
        return 'Arrived at Doorstep';
      case BookingStatus.serviceStarted:
        return 'Service in Progress';
      case BookingStatus.serviceCompleted:
        return 'Completed';
      case BookingStatus.cancelled:
        return 'Cancelled';
      case BookingStatus.reassigning:
        return 'Reassigning Professional';
      case BookingStatus.noProfessionalAvailable:
        return 'No Professional Available';
      case BookingStatus.failed:
        return 'Booking Failed';
    }
  }

  /// Translated name for showing on screen. `displayName` stays English: it is stored and compared.
  String get label => tr('booking_status_$name');

  bool get isTerminal {
    return this == BookingStatus.serviceCompleted ||
        this == BookingStatus.cancelled ||
        this == BookingStatus.failed ||
        this == BookingStatus.noProfessionalAvailable;
  }

  bool get canBeCancelled => canTransitionTo(BookingStatus.cancelled);

  /// Matches the server: a visit can be moved only before the specialist sets off.
  bool get canBeRescheduled =>
      canBeCancelled && this != BookingStatus.onTheWay && this != BookingStatus.arrived;

  bool canTransitionTo(BookingStatus target) {
    if (isTerminal) return false;
    if (this == target) return true;

    switch (this) {
      case BookingStatus.pending:
        return target == BookingStatus.confirmed ||
            target == BookingStatus.cancelled ||
            target == BookingStatus.failed;
      case BookingStatus.confirmed:
        return target == BookingStatus.searchingForProfessional ||
            target == BookingStatus.professionalAssigned ||
            target == BookingStatus.cancelled;
      case BookingStatus.searchingForProfessional:
        return target == BookingStatus.professionalAssigned ||
            target == BookingStatus.noProfessionalAvailable ||
            target == BookingStatus.cancelled;
      case BookingStatus.professionalAssigned:
        return target == BookingStatus.professionalAccepted ||
            target == BookingStatus.reassigning ||
            target == BookingStatus.cancelled;
      case BookingStatus.professionalAccepted:
        return target == BookingStatus.onTheWay ||
            target == BookingStatus.reassigning ||
            target == BookingStatus.cancelled;
      case BookingStatus.onTheWay:
        return target == BookingStatus.arrived ||
            target == BookingStatus.reassigning ||
            target == BookingStatus.cancelled;
      case BookingStatus.arrived:
        return target == BookingStatus.serviceStarted ||
            target == BookingStatus.cancelled;
      case BookingStatus.serviceStarted:
        return target == BookingStatus.serviceCompleted ||
            target == BookingStatus.failed;
      case BookingStatus.reassigning:
        return target == BookingStatus.searchingForProfessional ||
            target == BookingStatus.professionalAssigned ||
            target == BookingStatus.noProfessionalAvailable ||
            target == BookingStatus.cancelled;
      case BookingStatus.serviceCompleted:
      case BookingStatus.cancelled:
      case BookingStatus.noProfessionalAvailable:
      case BookingStatus.failed:
        return false;
    }
  }

  static BookingStatus fromString(String raw) {
    final clean = raw.trim().toLowerCase().replaceAll(' ', '');
    for (final val in BookingStatus.values) {
      if (val.name.toLowerCase() == clean ||
          val.displayName.toLowerCase().replaceAll(' ', '') == clean) {
        return val;
      }
    }
    if (clean == 'confirmed') return BookingStatus.confirmed;
    // Only a finished job can be disputed (server: COMPLETED -> DISPUTED), so it is not upcoming (B-15)
    if (clean == 'completed' || clean == 'disputed') return BookingStatus.serviceCompleted;
    if (clean == 'cancelled') return BookingStatus.cancelled;
    if (clean == 'in-progress' || clean == 'in progress' || clean == 'work_in_progress' || clean == 'workinprogress') {
      return BookingStatus.serviceStarted;
    }
    if (clean == 'created' || clean == 'pending_payment' || clean == 'pending') {
      return BookingStatus.pending;
    }
    if (clean == 'assigning_worker' || clean == 'searchingforprofessional') {
      return BookingStatus.searchingForProfessional;
    }
    if (clean == 'assigned') {
      return BookingStatus.professionalAssigned;
    }
    if (clean == 'worker_en_route' || clean == 'ontheway') {
      return BookingStatus.onTheWay;
    }
    if (clean == 'payment_failed') {
      return BookingStatus.failed;
    }
    return BookingStatus.confirmed;
  }
}

class UserAddress {
  const UserAddress({
    required this.id,
    required this.title,
    this.houseFlatNumber,
    this.buildingSociety,
    required this.street,
    required this.area,
    this.locality,
    required this.city,
    this.state,
    required this.pincode,
    this.landmark,
    this.contactNumber,
    this.latitude,
    this.longitude,
    this.isDefault = false,
  });

  final String id;
  final String title;
  final String? houseFlatNumber;
  final String? buildingSociety;
  final String street;
  final String area;
  final String? locality;
  final String city;
  final String? state;
  final String pincode;
  final String? landmark;
  final String? contactNumber;
  final double? latitude;
  final double? longitude;
  final bool isDefault;

  static String? formatLandmark(String? input) {
    if (input == null) return null;
    var clean = input.trim();
    if (clean.isEmpty) return null;

    final RegExp nearPrefixRegex = RegExp(r'^(near\s+)+', caseSensitive: false);
    if (nearPrefixRegex.hasMatch(clean)) {
      clean = clean.replaceFirst(nearPrefixRegex, '').trim();
    }
    return clean.isEmpty ? null : 'Near $clean';
  }

  String? get formattedLandmark => formatLandmark(landmark);

  String get fullAddress {
    final landmarkStr = formattedLandmark;

    final parts = [
      if (houseFlatNumber != null && houseFlatNumber!.isNotEmpty) houseFlatNumber,
      if (buildingSociety != null && buildingSociety!.isNotEmpty) buildingSociety,
      street,
      if (area != street) area,
      if (locality != null && locality!.isNotEmpty && locality != area) locality,
      ?landmarkStr,
      if (state != null && state!.isNotEmpty) '$city, $state - $pincode' else '$city - $pincode',
    ].where((p) => p != null && p.isNotEmpty).toList();
    return parts.join(', ');
  }

  UserAddress copyWith({
    String? id,
    String? title,
    String? houseFlatNumber,
    String? buildingSociety,
    String? street,
    String? area,
    String? locality,
    String? city,
    String? state,
    String? pincode,
    String? landmark,
    String? contactNumber,
    double? latitude,
    double? longitude,
    bool? isDefault,
  }) {
    return UserAddress(
      id: id ?? this.id,
      title: title ?? this.title,
      houseFlatNumber: houseFlatNumber ?? this.houseFlatNumber,
      buildingSociety: buildingSociety ?? this.buildingSociety,
      street: street ?? this.street,
      area: area ?? this.area,
      locality: locality ?? this.locality,
      city: city ?? this.city,
      state: state ?? this.state,
      pincode: pincode ?? this.pincode,
      landmark: landmark ?? this.landmark,
      contactNumber: contactNumber ?? this.contactNumber,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      isDefault: isDefault ?? this.isDefault,
    );
  }

  Map<String, dynamic> toJson() {
    final hFlat = (houseFlatNumber != null && houseFlatNumber!.isNotEmpty)
        ? houseFlatNumber!
        : (buildingSociety != null && buildingSociety!.isNotEmpty ? buildingSociety! : street);
    // The server keeps everything between the house number and the city in one line
    final sArea = {
      for (final part in [if (hFlat != buildingSociety) buildingSociety, if (hFlat != street) street, area])
        if (part != null && part.isNotEmpty) part,
    }.join(', ');

    return {
      'id': id,
      'title': title,
      'label': title.toUpperCase().contains('WORK')
          ? 'WORK'
          : (title.toUpperCase().contains('OTHER') ? 'OTHER' : 'HOME'),
      'houseFlat': hFlat,
      'houseFlatNumber': houseFlatNumber,
      'buildingSociety': buildingSociety,
      'street': street,
      // Required by the server (address.controller.ts:28): with no street typed, the flat line is all there is
      'streetArea': sArea.isNotEmpty ? sArea : hFlat,
      'area': area,
      'locality': locality,
      'city': city,
      // The server refuses a null state (it only fills in a missing one)
      if (state != null && state!.isNotEmpty) 'state': state,
      'pincode': pincode,
      'landmark': landmark,
      'contactNumber': contactNumber,
      'latitude': latitude,
      'longitude': longitude,
      'isDefault': isDefault,
    };
  }

  factory UserAddress.fromJson(Map<String, dynamic> json) {
    final rawLabel = json['label'] as String? ?? json['title'] as String? ?? 'Home';
    final house = json['houseFlat'] as String? ?? json['houseFlatNumber'] as String? ?? '';
    final streetArea = json['streetArea'] as String? ?? '';
    final streetVal = json['street'] as String? ?? (streetArea.isNotEmpty ? streetArea : '');
    final areaVal = json['area'] as String? ?? streetArea;

    return UserAddress(
      id: json['id'] as String? ?? '',
      title: rawLabel,
      houseFlatNumber: house.isNotEmpty ? house : null,
      buildingSociety: json['buildingSociety'] as String?,
      street: streetVal,
      area: areaVal,
      locality: json['locality'] as String?,
      city: json['city'] as String? ?? '',
      state: json['state'] as String?,
      pincode: json['pincode'] as String? ?? '',
      landmark: json['landmark'] as String?,
      contactNumber: json['contactNumber'] as String? ?? json['phone'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      isDefault: json['isDefault'] as bool? ?? false,
    );
  }
}

class BookingRecipient {
  const BookingRecipient({
    this.isForSelf = true,
    this.recipientName,
    this.recipientPhone,
    this.relationship = 'Myself',
  });

  final bool isForSelf;
  final String? recipientName;
  final String? recipientPhone;
  final String relationship;

  String get displaySummary {
    if (isForSelf || recipientName == null || recipientName!.trim().isEmpty) {
      return 'Myself';
    }
    final phoneStr = recipientPhone != null && recipientPhone!.isNotEmpty
        ? ' (${recipientPhone!})'
        : '';
    return '$recipientName [$relationship]$phoneStr';
  }

  Map<String, dynamic> toJson() => {
        'isForSelf': isForSelf,
        'recipientName': recipientName,
        'recipientPhone': recipientPhone,
        'relationship': relationship,
      };

  factory BookingRecipient.fromJson(Map<String, dynamic> json) {
    return BookingRecipient(
      isForSelf: json['isForSelf'] as bool? ?? true,
      recipientName: json['recipientName'] as String?,
      recipientPhone: json['recipientPhone'] as String?,
      relationship: json['relationship'] as String? ?? 'Myself',
    );
  }
}

class SpecialInstructions {
  const SpecialInstructions({
    this.callBeforeArriving = false,
    this.gateInstructions,
    this.houseNotes,
    this.isFlexibleTiming = false,
  });

  final bool callBeforeArriving;
  final String? gateInstructions;
  final String? houseNotes;
  final bool isFlexibleTiming;

  Map<String, dynamic> toJson() => {
        'callBeforeArriving': callBeforeArriving,
        'gateInstructions': gateInstructions,
        'houseNotes': houseNotes,
        'isFlexibleTiming': isFlexibleTiming,
      };

  factory SpecialInstructions.fromJson(Map<String, dynamic> json) {
    return SpecialInstructions(
      callBeforeArriving: json['callBeforeArriving'] as bool? ?? false,
      gateInstructions: json['gateInstructions'] as String?,
      houseNotes: json['houseNotes'] as String?,
      isFlexibleTiming: json['isFlexibleTiming'] as bool? ?? false,
    );
  }
}

/// What the professional should know, as one note.
/// The server counts UTF-16 units, so a Hindi note is cut by length, not by visible characters.
String cutNotes(String notes) => notes.length > 1000 ? notes.substring(0, 1000) : notes;

String bookingNotes(BookingRecipient recipient, SpecialInstructions instructions, {String? landmark}) {
  final notes = [
      // The professional's job page shows these notes but not the address's landmark
      if (landmark?.trim().isNotEmpty ?? false) 'Landmark: ${landmark!.trim()}',
      if (!recipient.isForSelf) // Never their phone number: the professional reaches people through in-app chat
      'For: ${recipient.recipientName} [${recipient.relationship}]',
      if (instructions.callBeforeArriving) 'Please message before arriving',
      if (instructions.isFlexibleTiming) 'Timing is flexible',
      if (instructions.gateInstructions?.isNotEmpty ?? false) 'Gate: ${instructions.gateInstructions}',
      if (instructions.houseNotes?.isNotEmpty ?? false) instructions.houseNotes!,
    ].join('\n');
  // The server refuses a booking whose notes are longer (booking.controller.ts:73)
  return cutNotes(notes);
}

class AssignedProfessional {
  const AssignedProfessional({
    required this.id,
    required this.name,
    required this.phone,
    this.avatarUrl,
    required this.rating,
    required this.completedJobs,
    this.isVerified = false,
    this.vehicleNumber = '',
    this.category = 'Service Professional',
    this.etaMinutes = 0,
  });

  final String id;
  final String name;
  final String phone;
  final String? avatarUrl;
  final double rating;
  final int completedJobs;
  final bool isVerified;
  final String vehicleNumber;
  final String category;
  final int etaMinutes;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'avatarUrl': avatarUrl,
        'rating': rating,
        'completedJobs': completedJobs,
        'isVerified': isVerified,
        'vehicleNumber': vehicleNumber,
        'category': category,
        'etaMinutes': etaMinutes,
      };

  factory AssignedProfessional.fromJson(Map<String, dynamic> json) {
    return AssignedProfessional(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String?,
      rating: (json['rating'] as num?)?.toDouble() ?? 0,
      completedJobs: (json['completedJobs'] as num?)?.toInt() ?? 0,
      isVerified: json['isVerified'] as bool? ?? false,
      vehicleNumber: json['vehicleNumber'] as String? ?? '',
      category: json['category'] as String? ?? 'Service Professional',
      etaMinutes: (json['etaMinutes'] as num?)?.toInt() ?? 0,
    );
  }
}

class BookingReview {
  const BookingReview({
    required this.rating,
    this.feedbackTags = const [],
    this.comment,
    this.photoUrls = const [],
    required this.createdAt,
  });

  final double rating;
  final List<String> feedbackTags;
  final String? comment;
  final List<String> photoUrls;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'rating': rating,
        'feedbackTags': feedbackTags,
        'comment': comment,
        'photoUrls': photoUrls,
        'createdAt': createdAt.toIso8601String(),
      };

  factory BookingReview.fromJson(Map<String, dynamic> json) {
    return BookingReview(
      rating: (json['rating'] as num?)?.toDouble() ?? 5.0,
      feedbackTags: (json['feedbackTags'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      comment: json['comment'] as String?,
      photoUrls: (json['photoUrls'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : DateTime.now(),
    );
  }
}

class BookingSlot {
  const BookingSlot({
    required this.date,
    required this.timeSlot,
  });

  final DateTime date;
  final String timeSlot;

  String get formattedDate {
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final dayName = days[date.weekday - 1];
    final monthName = months[date.month - 1];
    return '$dayName, ${date.day} $monthName';
  }
}

class ServiceDetail {
  const ServiceDetail({
    required this.service,
    required this.includedItems,
    required this.excludedItems,
    required this.warranty,
    required this.highlights,
  });

  final PopularService service;
  final List<String> includedItems;
  final List<String> excludedItems;
  final String warranty;
  final List<String> highlights;
}

class BookingModel {
  const BookingModel({
    required this.id,
    required this.service,
    required this.address,
    required this.date,
    required this.timeSlot,
    required this.basePrice,
    required this.serviceFee,
    this.discountAmount = 0.0,
    required this.tax,
    required this.totalPrice,
    required this.status,
    required this.createdAt,
    this.paymentMethod = 'Pay on Completion',
    this.paymentStatus = 'Pending',
    this.couponCode,
    this.cancellationReason,
    this.cancelledAt,
    this.recipient = const BookingRecipient(),
    this.instructions = const SpecialInstructions(),
    this.assignedProfessional,
    this.review,
    this.cartItems = const [],
    this.startJobOtp,
    this.endJobOtp,
    this.refundStatus,
    this.refundAmountPaise,
    this.bookingReference,
    this.expressFee = 0,
    this.lateFee = 0,
    this.amountDue,
    this.cancellationFee = 0,
    this.beforePhotos = const [],
    this.afterPhotos = const [],
  });

  final String id;
  final PopularService service;
  final List<CartItem> cartItems;
  final UserAddress address;
  final DateTime date;
  final String timeSlot;
  final double basePrice;
  final double serviceFee;
  final double discountAmount;
  final double tax;
  final double totalPrice;
  final String status;
  final DateTime createdAt;
  final String paymentMethod;
  final String paymentStatus;
  final String? couponCode;
  final String? cancellationReason;
  final DateTime? cancelledAt;
  final BookingRecipient recipient;
  final SpecialInstructions instructions;
  final AssignedProfessional? assignedProfessional;
  final BookingReview? review;
  final String? startJobOtp;
  final String? endJobOtp;
  final String? refundStatus;
  final int? refundAmountPaise;
  final String? bookingReference;
  final double expressFee;
  /// Late-cancellation fee from an earlier booking, collected with this one.
  final double lateFee;

  /// What is still to be paid, when the server has said.
  final double? amountDue;

  /// Charged for cancelling once the professional is on the way.
  final double cancellationFee;

  final List<String> beforePhotos;
  final List<String> afterPhotos;

  /// Approved after booking, so not part of the original price.
  double get extraWork {
    final extra = totalPrice - (basePrice + serviceFee + expressFee + lateFee + tax - discountAmount);
    return extra >= 0.5 ? double.parse(extra.toStringAsFixed(2)) : 0;
  }

  /// What cancelling now would cost, in words.
  String get cancellationNotice => cancellationNoticeFor();

  static double _paidAmount(BookingModel b) => switch (b.paymentStatus) {
        'Paid Online' => b.totalPrice,
        'Partially Paid' => b.totalPrice - (b.amountDue ?? 0),
        _ => 0.0,
      };

  /// Whether the fee depends on a server switch: on the way, and nothing paid to deduct it from.
  bool get cancelFeeNeedsServer => statusEnum == BookingStatus.onTheWay && cancellationFee > 0 && _paidAmount(this) <= 0;

  /// [cashFeeCharged] is the server's late-fee switch for pay after service; null when unknown.
  String cancellationNoticeFor({bool? cashFeeCharged}) {
    final paid = _paidAmount(this);
    final isPaid = paid > 0;
    if (cancelFeeNeedsServer) {
      return switch (cashFeeCharged) {
        true => tr('cancel_notice_cash_fee', {'fee': cancellationFee.toStringAsFixed(2)}),
        false => tr('cancel_notice_free'),
        null => tr('cancel_notice_unknown'),
      };
    }
    if (statusEnum != BookingStatus.onTheWay || cancellationFee <= 0 || !isPaid) {
      return isPaid
          ? tr('cancel_notice_free_refund', {'amount': paid.toStringAsFixed(2)})
          : tr('cancel_notice_free');
    }
    final fee = cancellationFee > paid ? paid : cancellationFee;
    return tr('cancel_notice_fee', {'fee': fee.toStringAsFixed(2), 'refund': (paid - fee).toStringAsFixed(2)});
  }

  /// Paid in full, online or in cash: no "Payment due" card. The server sends 'Paid in Cash' after the
  /// professional confirms cash (PJ-12); the other two are older labels kept for safety.
  bool get isPaymentSettled => const {'Paid Online', 'Paid in Cash', 'Settled in Cash', 'Paid via Cash'}.contains(paymentStatus);

  /// Money may still arrive, so a finished job is worth watching. A refunded or part-paid one is not polled for ever.
  bool get isAwaitingPayment => !isPaymentSettled && !const {'Refunded', 'Refund Processing', 'Partially Paid'}.contains(paymentStatus);

  /// The payment status in the reader's language. [paymentStatus] stays the server's value for logic.
  String get paymentStatusLabel => switch (paymentStatus) {
        'Paid Online' => tr('payment_status_paid_online'),
        'Paid in Cash' => tr('payment_status_paid_cash'),
        'Partially Paid' => tr('payment_status_partially_paid'),
        'Payment Failed' => tr('payment_status_failed'),
        'Refunded' => tr('payment_status_refunded'),
        'Refund Processing' => tr('payment_status_refund_processing'),
        'Pending' => tr('payment_status_pending'),
        _ => paymentStatus,
      };

  /// How the customer pays, in the reader's language.
  String get paymentMethodLabel => paymentMethod.startsWith('Pay on Completion')
      ? tr('payment_method_on_completion')
      : paymentMethod == 'Online'
          ? tr('payment_method_online')
          : paymentMethod;

  /// The booking number to show people.
  String get displayReference => bookingReference ?? id;

  /// Authoritative server-provided 4-digit start-service OTP.
  /// Never computed deterministically from UUID or booking reference digits.
  String get effectiveStartOtp {
    return startJobOtp ?? '';
  }

  /// Authoritative server-provided 4-digit end-service OTP (completion PIN).
  /// Never computed deterministically from UUID or booking reference digits.
  String get effectiveEndOtp {
    return endJobOtp ?? '';
  }

  BookingStatus get statusEnum => BookingStatusX.fromString(status);

  String get formattedDate {
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final dayName = days[date.weekday - 1];
    final monthName = months[date.month - 1];
    return '$dayName, ${date.day} $monthName';
  }

  BookingModel copyWith({
    String? id,
    PopularService? service,
    UserAddress? address,
    DateTime? date,
    String? timeSlot,
    double? basePrice,
    double? serviceFee,
    double? discountAmount,
    double? tax,
    double? totalPrice,
    String? status,
    DateTime? createdAt,
    String? paymentMethod,
    String? paymentStatus,
    String? couponCode,
    String? cancellationReason,
    DateTime? cancelledAt,
    BookingRecipient? recipient,
    SpecialInstructions? instructions,
    AssignedProfessional? assignedProfessional,
    BookingReview? review,
    List<CartItem>? cartItems,
    String? startJobOtp,
    String? endJobOtp,
    String? refundStatus,
    int? refundAmountPaise,
    String? bookingReference,
    double? expressFee,
    double? amountDue,
    double? cancellationFee,
  }) {
    return BookingModel(
      id: id ?? this.id,
      service: service ?? this.service,
      cartItems: cartItems ?? this.cartItems,
      address: address ?? this.address,
      date: date ?? this.date,
      timeSlot: timeSlot ?? this.timeSlot,
      basePrice: basePrice ?? this.basePrice,
      serviceFee: serviceFee ?? this.serviceFee,
      discountAmount: discountAmount ?? this.discountAmount,
      tax: tax ?? this.tax,
      totalPrice: totalPrice ?? this.totalPrice,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      couponCode: couponCode ?? this.couponCode,
      cancellationReason: cancellationReason ?? this.cancellationReason,
      cancelledAt: cancelledAt ?? this.cancelledAt,
      recipient: recipient ?? this.recipient,
      instructions: instructions ?? this.instructions,
      assignedProfessional: assignedProfessional ?? this.assignedProfessional,
      review: review ?? this.review,
      startJobOtp: startJobOtp ?? this.startJobOtp,
      endJobOtp: endJobOtp ?? this.endJobOtp,
      refundStatus: refundStatus ?? this.refundStatus,
      refundAmountPaise: refundAmountPaise ?? this.refundAmountPaise,
      bookingReference: bookingReference ?? this.bookingReference,
      expressFee: expressFee ?? this.expressFee,
      lateFee: lateFee,
      amountDue: amountDue ?? this.amountDue,
      cancellationFee: cancellationFee ?? this.cancellationFee,
      beforePhotos: beforePhotos,
      afterPhotos: afterPhotos,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'service': service.toJson(),
      'address': address.toJson(),
      'date': date.toIso8601String(),
      'timeSlot': timeSlot,
      'basePrice': basePrice,
      'serviceFee': serviceFee,
      'discountAmount': discountAmount,
      'tax': tax,
      'totalPrice': totalPrice,
      'status': status,
      'createdAt': createdAt.toIso8601String(),
      'paymentMethod': paymentMethod,
      'paymentStatus': paymentStatus,
      'couponCode': couponCode,
      'cancellationReason': cancellationReason,
      'cancelledAt': cancelledAt?.toIso8601String(),
      'recipient': recipient.toJson(),
      'instructions': instructions.toJson(),
      'assignedProfessional': assignedProfessional?.toJson(),
      'review': review?.toJson(),
      'cartItems': cartItems.map((e) => e.toJson()).toList(),
      'startJobOtp': startJobOtp,
      'endJobOtp': endJobOtp,
      'refundStatus': refundStatus,
      'refundAmountPaise': refundAmountPaise,
      'bookingReference': bookingReference,
      'expressFee': expressFee,
      'lateFee': lateFee,
      'amountDue': amountDue,
      'cancellationFee': cancellationFee,
    };
  }

  static List<String> _urls(Object? photos, String key) =>
      photos is Map && photos[key] is List ? [for (final url in photos[key] as List) url.toString()] : const [];

  /// '10:00 AM - 12:00 PM', in the phone's own time zone.
  static String formatTimeSlot(DateTime? start, DateTime? end) {
    String clock(DateTime t) {
      final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
      return '${hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
    }

    if (start == null) return '';
    return end == null ? clock(start) : '${clock(start)} - ${clock(end)}';
  }

  factory BookingModel.fromJson(Map<String, dynamic> json) {
    double? rupees(String key) {
      final paise = json[key] as num?;
      return paise == null ? null : paise / 100;
    }

    final items = [
      if (json['items'] is List)
        for (final item in json['items'] as List)
          if (item is Map) Map<String, dynamic>.from(item),
    ];

    final PopularService resolvedService;
    if (json['service'] is Map<String, dynamic>) {
      resolvedService = PopularService.fromJson(json['service'] as Map<String, dynamic>);
    } else {
      final first = items.isEmpty ? const <String, dynamic>{} : items.first;
      final title = (first['title'] ?? first['serviceName'] ?? first['name'] ?? 'FixKaro Service').toString();
      final unitPaise = first['unitPricePaise'] ?? first['pricePaise'];
      final minutes = first['durationMinutes'];
      resolvedService = PopularService(
        id: first['serviceId'] as String? ?? '',
        name: items.length > 1 ? '$title + ${items.length - 1} more' : title,
        description: '',
        price: unitPaise is num ? '₹${(unitPaise / 100).toStringAsFixed(0)}' : '',
        rating: 0,
        duration: minutes == null ? '' : '$minutes min',
        categoryId: first['categoryId'] as String? ?? '',
      );
    }

    DateTime? parseDate(Object? raw) => raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
    final start = parseDate(json['scheduledStartTime']);
    final end = parseDate(json['scheduledEndTime']);
    final resolvedDate = parseDate(json['date']) ?? start ?? DateTime.now();

    final resolvedTotal = rupees('totalPaise') ?? rupees('totalAmountPaise') ?? (json['totalPrice'] as num?)?.toDouble() ?? 0.0;
    final resolvedBase = rupees('subtotalPaise') ?? rupees('baseAmountPaise') ?? (json['basePrice'] as num?)?.toDouble() ?? resolvedTotal;
    final resolvedTax = rupees('taxPaise') ?? (json['tax'] as num?)?.toDouble() ?? 0.0;
    final resolvedDiscount = rupees('discountPaise') ?? (json['discountAmount'] as num?)?.toDouble() ?? 0.0;
    final resolvedServiceFee = (json['serviceFee'] as num?)?.toDouble() ?? 0.0;

    return BookingModel(
      id: json['id'] as String? ?? '',
      service: resolvedService,
      address: UserAddress.fromJson(
        json['address'] is Map ? Map<String, dynamic>.from(json['address'] as Map) : const {},
      ),
      date: resolvedDate,
      timeSlot: json['timeSlot'] as String? ?? formatTimeSlot(start, end),
      basePrice: resolvedBase,
      serviceFee: resolvedServiceFee,
      discountAmount: resolvedDiscount,
      tax: resolvedTax,
      totalPrice: resolvedTotal,
      status: json['status'] as String? ?? 'Confirmed',
      createdAt: json['createdAt'] != null ? (DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()) : DateTime.now(),
      paymentMethod: json['paymentMethod'] as String? ?? 'Pay on Completion',
      paymentStatus: json['paymentStatus'] as String? ?? 'Pending',
      couponCode: json['couponCode'] as String?,
      cancellationReason: json['cancellationReason'] as String?,
      cancelledAt: json['cancelledAt'] != null ? DateTime.tryParse(json['cancelledAt'] as String) : null,
      recipient: json['recipient'] != null
          ? BookingRecipient.fromJson(json['recipient'] as Map<String, dynamic>)
          : const BookingRecipient(),
      instructions: json['instructions'] != null
          ? SpecialInstructions.fromJson(json['instructions'] as Map<String, dynamic>)
          : const SpecialInstructions(),
      assignedProfessional: json['assignedProfessional'] != null
          ? AssignedProfessional.fromJson(json['assignedProfessional'] as Map<String, dynamic>)
          : null,
      bookingReference: json['bookingReference'] as String?,
      expressFee: rupees('expressFeePaise') ?? (json['expressFee'] as num?)?.toDouble() ?? 0,
      lateFee: rupees('carriedFeePaise') ?? (json['lateFee'] as num?)?.toDouble() ?? 0,
      amountDue: rupees('amountDuePaise') ?? (json['amountDue'] as num?)?.toDouble(),
      beforePhotos: _urls(json['photos'], 'before'),
      afterPhotos: _urls(json['photos'], 'after'),
      cancellationFee: rupees('cancellationFeePaise') ?? (json['cancellationFee'] as num?)?.toDouble() ?? 0,
      review: json['review'] != null
          ? BookingReview.fromJson(json['review'] as Map<String, dynamic>)
          : null,
      cartItems: (json['cartItems'] as List<dynamic>?)
              ?.map((e) => CartItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      startJobOtp: json['startJobOtp'] as String? ?? json['startOtp'] as String?,
      endJobOtp: json['completionPin'] as String? ?? json['endJobOtp'] as String? ?? json['endOtp'] as String?,
      refundStatus: json['refundStatus'] as String? ?? (json['refund'] is Map ? (json['refund']['status'] as String?) : null),
      refundAmountPaise: (json['refundAmountPaise'] as num?)?.toInt() ?? (json['refund'] is Map ? ((json['refund']['amountPaise'] ?? json['refund']['amount']) as num?)?.toInt() : null),
    );
  }
}
