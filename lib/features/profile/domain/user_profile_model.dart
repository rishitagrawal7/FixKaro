class UserProfile {
  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    this.avatarUrl,
    this.notificationsEnabled = true,
    this.emailUpdatesEnabled = true,
    this.preferredLanguage = 'English',
    this.preferredLocation = 'Delhi',
    required this.memberSince,
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final String? avatarUrl;
  final bool notificationsEnabled;
  final bool emailUpdatesEnabled;
  final String preferredLanguage;
  final String preferredLocation;
  final DateTime memberSince;

  String get initials {
    if (name.trim().isEmpty) return 'U';
    final parts = name.trim().split(' ');
    if (parts.length >= 2 && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }

  UserProfile copyWith({
    String? id,
    String? name,
    String? email,
    String? phone,
    String? avatarUrl,
    bool? notificationsEnabled,
    bool? emailUpdatesEnabled,
    String? preferredLanguage,
    String? preferredLocation,
    DateTime? memberSince,
  }) {
    return UserProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      emailUpdatesEnabled: emailUpdatesEnabled ?? this.emailUpdatesEnabled,
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      preferredLocation: preferredLocation ?? this.preferredLocation,
      memberSince: memberSince ?? this.memberSince,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'phone': phone,
      'avatarUrl': avatarUrl,
      'notificationsEnabled': notificationsEnabled,
      'emailUpdatesEnabled': emailUpdatesEnabled,
      'preferredLanguage': preferredLanguage,
      'preferredLocation': preferredLocation,
      'memberSince': memberSince.toIso8601String(),
    };
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String? ?? 'usr-101',
      name: json['name'] as String? ?? 'Rishi Kumar',
      email: json['email'] as String? ?? 'rishi.kumar@fixkaro.com',
      phone: json['phone'] as String? ?? '+91 98765 43210',
      avatarUrl: json['avatarUrl'] as String?,
      notificationsEnabled: json['notificationsEnabled'] as bool? ?? true,
      emailUpdatesEnabled: json['emailUpdatesEnabled'] as bool? ?? true,
      preferredLanguage: json['preferredLanguage'] as String? ?? 'English',
      preferredLocation: json['preferredLocation'] as String? ?? 'Delhi',
      memberSince: json['memberSince'] != null
          ? DateTime.parse(json['memberSince'] as String)
          : DateTime(2025, 1, 15),
    );
  }
}
