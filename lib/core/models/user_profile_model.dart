class UserProfile {
  final String id;
  final String partyId;
  final String? partyCode;
  final String role; // 'leader' or 'member'
  final String handle;
  final String fullName;
  final String? photoUrl;
  final String district;
  final String constituency;
  final String ward;
  final String partyPosition;
  final String? phone;
  final String? address;
  final Map<String, dynamic> socialLinks;
  final bool consentLeaderView;
  final bool showPublicProfile;
  final bool isVerified;
  final String preferredLanguage;
  final bool reduceAnimations;
  final bool largeTextEnabled;
  final String? quietHoursStart;
  final String? quietHoursEnd;
  final bool notificationsEnabled;
  final String status;
  final String accountStatus; // 'active', 'deleting', 'suspended'
  final DateTime? deletedAt;
  final DateTime createdAt;

  UserProfile({
    required this.id,
    required this.partyId,
    this.partyCode,
    required this.role,
    required this.handle,
    required this.fullName,
    this.photoUrl,
    required this.district,
    required this.constituency,
    required this.ward,
    required this.partyPosition,
    this.phone,
    this.address,
    this.socialLinks = const {},
    this.consentLeaderView = true,
    required this.showPublicProfile,
    this.isVerified = false,
    this.preferredLanguage = 'ta',
    this.reduceAnimations = false,
    this.largeTextEnabled = false,
    this.quietHoursStart,
    this.quietHoursEnd,
    this.notificationsEnabled = true,
    this.status = 'active',
    this.accountStatus = 'active',
    this.deletedAt,
    required this.createdAt,
  });

  bool get isLeader => role == 'leader';
  bool get isAccountActive => accountStatus == 'active' && deletedAt == null && status != 'removed';

  UserProfile copyWith({
    String? handle,
    String? role,
    String? fullName,
    String? accountStatus,
    bool? showPublicProfile,
  }) {
    return UserProfile(
      id: id,
      partyId: partyId,
      partyCode: partyCode,
      role: role ?? this.role,
      handle: handle ?? this.handle,
      fullName: fullName ?? this.fullName,
      photoUrl: photoUrl,
      district: district,
      constituency: constituency,
      ward: ward,
      partyPosition: partyPosition,
      phone: phone,
      address: address,
      socialLinks: socialLinks,
      consentLeaderView: consentLeaderView,
      showPublicProfile: showPublicProfile ?? this.showPublicProfile,
      isVerified: isVerified,
      preferredLanguage: preferredLanguage,
      reduceAnimations: reduceAnimations,
      largeTextEnabled: largeTextEnabled,
      quietHoursStart: quietHoursStart,
      quietHoursEnd: quietHoursEnd,
      notificationsEnabled: notificationsEnabled,
      status: status,
      accountStatus: accountStatus ?? this.accountStatus,
      deletedAt: deletedAt,
      createdAt: createdAt,
    );
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    String? resolvedPartyCode = json['party_code'] as String?;
    if (resolvedPartyCode == null && json['parties'] is Map) {
      resolvedPartyCode = (json['parties'] as Map)['code'] as String?;
    }
    return UserProfile(
      id: json['id'] as String,
      partyId: json['party_id'] as String,
      partyCode: resolvedPartyCode,
      role: json['role'] as String? ?? 'member',
      handle: json['handle'] as String? ?? '',
      fullName: json['full_name'] as String? ?? '',
      photoUrl: json['photo_url'] as String?,
      district: json['district'] as String? ?? '',
      constituency: json['constituency'] as String? ?? '',
      ward: json['ward'] as String? ?? '',
      partyPosition: json['party_position'] as String? ?? '',
      phone: json['phone'] as String?,
      address: json['address'] as String?,
      socialLinks: json['social_links'] is Map ? Map<String, dynamic>.from(json['social_links']) : {},
      consentLeaderView: json['consent_leader_view'] as bool? ?? true,
      showPublicProfile: json['show_public_profile'] as bool? ?? false,
      isVerified: json['is_verified'] as bool? ?? false,
      preferredLanguage: json['preferred_language'] as String? ?? 'ta',
      reduceAnimations: json['reduce_animations'] as bool? ?? false,
      largeTextEnabled: json['large_text_enabled'] as bool? ?? false,
      quietHoursStart: json['quiet_hours_start'] as String?,
      quietHoursEnd: json['quiet_hours_end'] as String?,
      notificationsEnabled: json['notifications_enabled'] as bool? ?? true,
      status: json['status'] as String? ?? 'active',
      accountStatus: json['account_status'] as String? ?? 'active',
      deletedAt: json['deleted_at'] != null ? DateTime.parse(json['deleted_at']) : null,
      createdAt: json['created_at'] != null ? DateTime.parse(json['created_at']) : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'party_id': partyId,
      'role': role,
      'handle': handle,
      'full_name': fullName,
      'photo_url': photoUrl,
      'district': district,
      'constituency': constituency,
      'ward': ward,
      'party_position': partyPosition,
      'phone': phone,
      'address': address,
      'social_links': socialLinks,
      'consent_leader_view': consentLeaderView,
      'show_public_profile': showPublicProfile,
      'is_verified': isVerified,
      'preferred_language': preferredLanguage,
      'reduce_animations': reduceAnimations,
      'large_text_enabled': largeTextEnabled,
      'quiet_hours_start': quietHoursStart,
      'quiet_hours_end': quietHoursEnd,
      'notifications_enabled': notificationsEnabled,
      'status': status,
    };
  }
}
