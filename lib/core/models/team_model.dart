class TeamModel {
  final String id;
  final String partyId;
  final String leaderId;
  final String teamName;
  final String teamCode;
  final String? deputyId;
  final DateTime? deputyActiveFrom;
  final DateTime? deputyActiveUntil;
  final bool leaderboardVisibleToMembers;
  final DateTime createdAt;

  TeamModel({
    required this.id,
    required this.partyId,
    required this.leaderId,
    required this.teamName,
    required this.teamCode,
    this.deputyId,
    this.deputyActiveFrom,
    this.deputyActiveUntil,
    this.leaderboardVisibleToMembers = true,
    required this.createdAt,
  });

  bool isDeputyActive(String userId) {
    if (deputyId != userId) return false;
    final now = DateTime.now();
    if (deputyActiveFrom != null && now.isBefore(deputyActiveFrom!)) return false;
    if (deputyActiveUntil != null && now.isAfter(deputyActiveUntil!)) return false;
    return true;
  }

  factory TeamModel.fromJson(Map<String, dynamic> json) {
    return TeamModel(
      id: json['id'] as String,
      partyId: json['party_id'] as String,
      leaderId: json['leader_id'] as String,
      teamName: json['team_name'] as String? ?? 'Team',
      teamCode: json['team_code'] as String? ?? '',
      deputyId: json['deputy_id'] as String?,
      deputyActiveFrom: json['deputy_active_from'] != null ? DateTime.parse(json['deputy_active_from']) : null,
      deputyActiveUntil: json['deputy_active_until'] != null ? DateTime.parse(json['deputy_active_until']) : null,
      leaderboardVisibleToMembers: json['leaderboard_visible_to_members'] as bool? ?? true,
      createdAt: json['created_at'] != null ? DateTime.parse(json['created_at']) : DateTime.now(),
    );
  }
}

class TeamMemberModel {
  final String id;
  final String teamId;
  final String memberId;
  final String? groupId;
  final String status;
  final String fullName;
  final String handle;
  final String? photoUrl;
  final String partyPosition;
  final String ward;
  final int weeklyAssigned;
  final int weeklyCompleted;
  final int monthlyAssigned;
  final int monthlyCompleted;

  TeamMemberModel({
    required this.id,
    required this.teamId,
    required this.memberId,
    this.groupId,
    required this.status,
    required this.fullName,
    required this.handle,
    this.photoUrl,
    required this.partyPosition,
    required this.ward,
    this.weeklyAssigned = 0,
    this.weeklyCompleted = 0,
    this.monthlyAssigned = 0,
    this.monthlyCompleted = 0,
  });

  double get weeklyCompletionRate => 
      weeklyAssigned > 0 ? (weeklyCompleted / weeklyAssigned) * 100 : 0.0;
  
  double get monthlyCompletionRate => 
      monthlyAssigned > 0 ? (monthlyCompleted / monthlyAssigned) * 100 : 0.0;

  factory TeamMemberModel.fromJson(Map<String, dynamic> json) {
    final profileMap = json['profiles'] is Map
        ? Map<String, dynamic>.from(json['profiles'] as Map)
        : const <String, dynamic>{};

    return TeamMemberModel(
      id: json['id'] as String? ?? '',
      teamId: json['team_id'] as String? ?? '',
      memberId: json['member_id'] as String? ?? json['id'] as String? ?? '',
      groupId: json['group_id'] as String?,
      status: json['status'] as String? ?? json['member_status'] as String? ?? 'active',
      fullName: (json['full_name'] as String?) ?? (profileMap['full_name'] as String?) ?? '',
      handle: (json['handle'] as String?) ?? (profileMap['handle'] as String?) ?? '',
      photoUrl: (json['photo_url'] as String?) ?? (profileMap['photo_url'] as String?),
      partyPosition: (json['party_position'] as String?) ?? (profileMap['party_position'] as String?) ?? '',
      ward: (json['ward'] as String?) ?? (profileMap['ward'] as String?) ?? '',
      weeklyAssigned: (json['weekly_assigned'] as num?)?.toInt() ?? 0,
      weeklyCompleted: (json['weekly_completed'] as num?)?.toInt() ?? 0,
      monthlyAssigned: (json['monthly_assigned'] as num?)?.toInt() ?? 0,
      monthlyCompleted: (json['monthly_completed'] as num?)?.toInt() ?? 0,
    );
  }
}

class BadgeItem {
  final String code;
  final String nameEn;
  final String nameTa;
  final String icon;
  final DateTime? earnedAt;

  BadgeItem({
    required this.code,
    required this.nameEn,
    required this.nameTa,
    required this.icon,
    this.earnedAt,
  });

  factory BadgeItem.fromJson(Map<String, dynamic> json) {
    return BadgeItem(
      code: json['code'] as String? ?? '',
      nameEn: json['name_en'] as String? ?? '',
      nameTa: json['name_ta'] as String? ?? '',
      icon: json['icon'] as String? ?? 'verified',
      earnedAt: json['earned_at'] != null ? DateTime.parse(json['earned_at']) : null,
    );
  }
}
