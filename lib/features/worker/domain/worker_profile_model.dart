class WorkerProfile {
  final String id;
  final String workerCode;
  final String name;
  final String phone;
  final String email;
  final String avatarUrl;
  final DateTime? dateOfBirth;
  final String gender;
  final String address;
  final String pincode;
  final double rating;
  final int totalJobsCompleted;
  final List<String> selectedServices;
  final bool isOnline;
  final String currentCity;
  final double todayEarnings;
  final double weekEarnings;
  final double cashInHand;

  /// False until the server has sent a cash figure: the 0 in [cashInHand] is then only a placeholder.
  final bool cashInHandLoaded;
  bool get hasCashInHand => cashInHandLoaded || cashInHand > 0;
  final double cashLimit;
  final int pendingJobCount;
  final int unreadNotifCount;
  final double monthEarnings;
  final DateTime? lastCacheUpdatedAt;
  final bool isRegistrationComplete;

  /// From the server: 'VERIFIED' once KYC is approved.
  final String verificationStatus;

  /// Active service areas; -1 until the server has said.
  final int serviceAreaCount;

  const WorkerProfile({
    this.id = '',
    this.workerCode = '',
    this.name = '',
    this.phone = '',
    this.email = '',
    this.avatarUrl = '',
    this.dateOfBirth,
    this.gender = '',
    this.address = '',
    this.pincode = '',
    this.rating = 0,
    this.totalJobsCompleted = 0,
    this.selectedServices = const [],
    this.isOnline = false,
    this.currentCity = '',
    this.todayEarnings = 0,
    this.weekEarnings = 0,
    this.cashInHand = 0,
    this.cashInHandLoaded = false,
    this.cashLimit = 5000,
    this.pendingJobCount = 0,
    this.unreadNotifCount = 0,
    this.monthEarnings = 0,
    this.lastCacheUpdatedAt,
    this.isRegistrationComplete = false,
    this.verificationStatus = '',
    this.serviceAreaCount = -1,
  });

  /// Backward-compatible alias used by existing task/workflow code.
  List<String> get skills => selectedServices;

  int get profileCompletionPercent {
    const totalFields = 10;
    var filled = 0;
    if (name.trim().isNotEmpty) filled++;
    if (phone.trim().isNotEmpty) filled++;
    if (email.trim().isNotEmpty) filled++;
    if (avatarUrl.trim().isNotEmpty) filled++;
    if (dateOfBirth != null) filled++;
    if (gender.trim().isNotEmpty) filled++;
    if (address.trim().isNotEmpty) filled++;
    if (currentCity.trim().isNotEmpty) filled++;
    if (pincode.trim().isNotEmpty) filled++;
    if (selectedServices.isNotEmpty) filled++;
    return ((filled / totalFields) * 100).round().clamp(0, 100);
  }

  bool get isProfileComplete => profileCompletionPercent >= 100;

  WorkerProfile copyWith({
    String? id,
    String? workerCode,
    String? name,
    String? phone,
    String? email,
    String? avatarUrl,
    DateTime? dateOfBirth,
    String? gender,
    String? address,
    String? pincode,
    double? rating,
    int? totalJobsCompleted,
    List<String>? selectedServices,
    bool? isOnline,
    String? currentCity,
    double? todayEarnings,
    double? weekEarnings,
    double? cashInHand,
    bool? cashInHandLoaded,
    double? cashLimit,
    int? pendingJobCount,
    int? unreadNotifCount,
    double? monthEarnings,
    DateTime? lastCacheUpdatedAt,
    bool? isRegistrationComplete,
    String? verificationStatus,
    int? serviceAreaCount,
  }) {
    return WorkerProfile(
      id: id ?? this.id,
      workerCode: workerCode ?? this.workerCode,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      gender: gender ?? this.gender,
      address: address ?? this.address,
      pincode: pincode ?? this.pincode,
      rating: rating ?? this.rating,
      totalJobsCompleted: totalJobsCompleted ?? this.totalJobsCompleted,
      selectedServices: selectedServices ?? this.selectedServices,
      isOnline: isOnline ?? this.isOnline,
      currentCity: currentCity ?? this.currentCity,
      todayEarnings: todayEarnings ?? this.todayEarnings,
      weekEarnings: weekEarnings ?? this.weekEarnings,
      cashInHand: cashInHand ?? this.cashInHand,
      cashInHandLoaded: cashInHandLoaded ?? this.cashInHandLoaded,
      cashLimit: cashLimit ?? this.cashLimit,
      pendingJobCount: pendingJobCount ?? this.pendingJobCount,
      unreadNotifCount: unreadNotifCount ?? this.unreadNotifCount,
      monthEarnings: monthEarnings ?? this.monthEarnings,
      lastCacheUpdatedAt: lastCacheUpdatedAt ?? this.lastCacheUpdatedAt,
      isRegistrationComplete:
          isRegistrationComplete ?? this.isRegistrationComplete,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      serviceAreaCount: serviceAreaCount ?? this.serviceAreaCount,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'workerCode': workerCode,
        'name': name,
        'phone': phone,
        'email': email,
        'avatarUrl': avatarUrl,
        'dateOfBirth': dateOfBirth?.toIso8601String(),
        'gender': gender,
        'address': address,
        'pincode': pincode,
        'rating': rating,
        'totalJobsCompleted': totalJobsCompleted,
        'selectedServices': selectedServices,
        'isOnline': isOnline,
        'currentCity': currentCity,
        'todayEarnings': todayEarnings,
        'weekEarnings': weekEarnings,
        'cashInHand': cashInHand,
        'cashInHandLoaded': cashInHandLoaded,
        'cashLimit': cashLimit,
        'pendingJobCount': pendingJobCount,
        'unreadNotifCount': unreadNotifCount,
        'monthEarnings': monthEarnings,
        'lastCacheUpdatedAt': lastCacheUpdatedAt?.toIso8601String(),
        'isRegistrationComplete': isRegistrationComplete,
        'verificationStatus': verificationStatus,
        'serviceAreaCount': serviceAreaCount,
      };

  factory WorkerProfile.fromBackendJson(Map<String, dynamic> json) {
    final cashPaise = (json['cashInHandPaise'] as num?)?.toDouble() ??
        (json['cash_in_hand_paise'] as num?)?.toDouble() ??
        0;
    final limitPaise = (json['cashLimitPaise'] as num?)?.toDouble() ??
        (json['cash_limit_paise'] as num?)?.toDouble() ??
        500000;
    return WorkerProfile(
      id: json['userId'] as String? ?? json['id'] as String? ?? '',
      name: json['fullName'] as String? ?? json['name'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      email: json['email'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String? ?? '',
      dateOfBirth: json['dateOfBirth'] != null
          ? DateTime.tryParse(json['dateOfBirth'].toString())
          : null,
      gender: json['gender'] as String? ?? '',
      address: json['address'] as String? ?? '',
      currentCity: json['city'] as String? ?? '',
      pincode: json['pincode'] as String? ?? '',
      rating: (json['ratingAvg'] as num?)?.toDouble() ?? 0,
      totalJobsCompleted: (json['totalJobs'] as num?)?.toInt() ?? 0,
      selectedServices: (json['selectedServices'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      isOnline: json['isOnline'] as bool? ?? false,
      todayEarnings: (json['todayEarnings'] as num?)?.toDouble() ?? 0,
      weekEarnings: (json['weekEarnings'] as num?)?.toDouble() ?? 0,
      cashInHand: cashPaise / 100.0,
      cashInHandLoaded: json['cashInHandPaise'] != null || json['cash_in_hand_paise'] != null,
      cashLimit: limitPaise / 100.0,
      pendingJobCount: (json['pendingJobCount'] as num?)?.toInt() ??
          (json['pending_job_count'] as num?)?.toInt() ??
          0,
      unreadNotifCount: (json['unreadNotifCount'] as num?)?.toInt() ??
          (json['unread_notif_count'] as num?)?.toInt() ??
          0,
      monthEarnings: (json['monthEarnings'] as num?)?.toDouble() ??
          (json['month_earnings'] as num?)?.toDouble() ??
          0,
      lastCacheUpdatedAt: json['lastCacheUpdatedAt'] != null
          ? DateTime.tryParse(json['lastCacheUpdatedAt'].toString())
          : DateTime.now(),
      isRegistrationComplete: true,
      verificationStatus: json['verificationStatus'] as String? ?? '',
      serviceAreaCount: (json['serviceAreaCount'] as num?)?.toInt() ?? -1,
    );
  }

  factory WorkerProfile.fromJson(Map<String, dynamic> json) {
    return WorkerProfile(
      id: json['id'] as String? ?? '',
      workerCode: json['workerCode'] as String? ?? '',
      name: json['name'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      email: json['email'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String? ?? '',
      dateOfBirth: json['dateOfBirth'] != null
          ? DateTime.tryParse(json['dateOfBirth'] as String)
          : null,
      gender: json['gender'] as String? ?? '',
      address: json['address'] as String? ?? '',
      pincode: json['pincode'] as String? ?? '',
      rating: (json['rating'] as num?)?.toDouble() ?? 0,
      totalJobsCompleted: json['totalJobsCompleted'] as int? ?? 0,
      selectedServices: (json['selectedServices'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          (json['skills'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      isOnline: json['isOnline'] as bool? ?? false,
      currentCity: json['currentCity'] as String? ?? '',
      todayEarnings: (json['todayEarnings'] as num?)?.toDouble() ?? 0,
      weekEarnings: (json['weekEarnings'] as num?)?.toDouble() ?? 0,
      cashInHand: (json['cashInHand'] as num?)?.toDouble() ?? 0,
      cashInHandLoaded: json['cashInHandLoaded'] as bool? ?? false,
      cashLimit: (json['cashLimit'] as num?)?.toDouble() ?? 5000,
      pendingJobCount: (json['pendingJobCount'] as num?)?.toInt() ?? 0,
      unreadNotifCount: (json['unreadNotifCount'] as num?)?.toInt() ?? 0,
      monthEarnings: (json['monthEarnings'] as num?)?.toDouble() ?? 0,
      lastCacheUpdatedAt: json['lastCacheUpdatedAt'] != null
          ? DateTime.tryParse(json['lastCacheUpdatedAt'].toString())
          : null,
      isRegistrationComplete:
          json['isRegistrationComplete'] as bool? ?? false,
      verificationStatus: json['verificationStatus'] as String? ?? '',
      serviceAreaCount: (json['serviceAreaCount'] as num?)?.toInt() ?? -1,
    );
  }
}
