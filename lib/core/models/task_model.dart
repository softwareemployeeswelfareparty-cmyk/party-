class TaskModel {
  final String id;
  final String teamId;
  final String creatorId;
  final int taskNumber;
  final String title;
  final String? eventName;
  final DateTime deadline;
  final List<String> platforms; // ['instagram', 'facebook', 'youtube', 'x', 'whatsapp']
  final String? notes;
  final bool isTemplate;
  final String? templateName;
  final List<int> remindersConfig;
  final DateTime createdAt;
  final DateTime? deletedAt;
  
  // Dashboard calculated aggregates
  final int assignedCount;
  final int doneCount;
  final int pendingCount;
  final String? memberSubmissionStatus;

  TaskModel({
    required this.id,
    required this.teamId,
    required this.creatorId,
    required this.taskNumber,
    required this.title,
    this.eventName,
    required this.deadline,
    required this.platforms,
    this.notes,
    this.isTemplate = false,
    this.templateName,
    this.remindersConfig = const [24, 2],
    required this.createdAt,
    this.deletedAt,
    this.assignedCount = 0,
    this.doneCount = 0,
    this.pendingCount = 0,
    this.memberSubmissionStatus,
  });

  bool get isExpired => DateTime.now().isAfter(deadline);

  factory TaskModel.fromJson(Map<String, dynamic> json) {
    return TaskModel(
      id: json['id'] as String,
      teamId: json['team_id'] as String? ?? '',
      creatorId: json['creator_id'] as String? ?? '',
      taskNumber: json['task_number'] as int? ?? 1,
      title: json['title'] as String? ?? '',
      eventName: json['event_name'] as String?,
      deadline: json['deadline'] != null ? DateTime.parse(json['deadline']) : DateTime.now().add(const Duration(days: 1)),
      platforms: json['platforms'] is List ? List<String>.from(json['platforms']) : ['whatsapp'],
      notes: json['notes'] as String?,
      isTemplate: json['is_template'] as bool? ?? false,
      templateName: json['template_name'] as String?,
      remindersConfig: json['reminders_config'] is List ? List<int>.from(json['reminders_config']) : [24, 2],
      createdAt: json['created_at'] != null ? DateTime.parse(json['created_at']) : DateTime.now(),
      deletedAt: json['deleted_at'] != null ? DateTime.parse(json['deleted_at']) : null,
      assignedCount: json['assigned_count'] as int? ?? 0,
      doneCount: json['done_count'] as int? ?? 0,
      pendingCount: json['pending_count'] as int? ?? 0,
      memberSubmissionStatus: json['submission_status'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'team_id': teamId,
      'creator_id': creatorId,
      'title': title,
      'event_name': eventName,
      'deadline': deadline.toIso8601String(),
      'platforms': platforms,
      'notes': notes,
      'is_template': isTemplate,
      'template_name': templateName,
      'reminders_config': remindersConfig,
    };
  }
}

class TaskSubmissionModel {
  final String id;
  final String taskId;
  final String memberId;
  final String platform;
  final String? postLink;
  final bool isWhatsappShared;
  final String status; // 'pending', 'approved', 'rejected', 'pending_reapproval'
  final String? rejectionReason;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final int pointsAwarded;
  final bool isOnTime;
  final DateTime submittedAt;

  // Joined fields
  final String? memberName;
  final String? memberHandle;

  TaskSubmissionModel({
    required this.id,
    required this.taskId,
    required this.memberId,
    required this.platform,
    this.postLink,
    this.isWhatsappShared = false,
    required this.status,
    this.rejectionReason,
    this.reviewedBy,
    this.reviewedAt,
    this.pointsAwarded = 0,
    this.isOnTime = true,
    required this.submittedAt,
    this.memberName,
    this.memberHandle,
  });

  factory TaskSubmissionModel.fromJson(Map<String, dynamic> json) {
    return TaskSubmissionModel(
      id: json['id'] as String,
      taskId: json['task_id'] as String,
      memberId: json['member_id'] as String,
      platform: json['platform'] as String,
      postLink: json['post_link'] as String?,
      isWhatsappShared: json['is_whatsapp_shared'] as bool? ?? false,
      status: json['status'] as String? ?? 'pending',
      rejectionReason: json['rejection_reason'] as String?,
      reviewedBy: json['reviewed_by'] as String?,
      reviewedAt: json['reviewed_at'] != null ? DateTime.parse(json['reviewed_at']) : null,
      pointsAwarded: json['points_awarded'] as int? ?? 0,
      isOnTime: json['is_on_time'] as bool? ?? true,
      submittedAt: json['submitted_at'] != null ? DateTime.parse(json['submitted_at']) : DateTime.now(),
      memberName: json['member_name'] as String?,
      memberHandle: json['member_handle'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'task_id': taskId,
      'member_id': memberId,
      'platform': platform,
      'post_link': postLink,
      'is_whatsapp_shared': isWhatsappShared,
      'status': status,
      'rejection_reason': rejectionReason,
    };
  }
}
