class TaskAttachmentModel {
  final String id;
  final String taskId;
  final String? uploaderId;
  final String uploaderRole; // 'leader' or 'member'
  final String filePath;
  final String fileName;
  final String mediaType; // 'image' or 'video'
  final String mimeType;
  final int fileSizeBytes;
  final String sha256Hash;
  final DateTime createdAt;

  TaskAttachmentModel({
    required this.id,
    this.taskId = '',
    this.uploaderId,
    this.uploaderRole = 'leader',
    required this.filePath,
    required this.fileName,
    required this.mediaType,
    this.mimeType = 'image/jpeg',
    this.fileSizeBytes = 0,
    this.sha256Hash = '',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  bool get isVideo => mediaType == 'video';

  factory TaskAttachmentModel.fromJson(Map<String, dynamic> json) {
    return TaskAttachmentModel(
      id: json['id'] as String? ?? '',
      taskId: json['task_id'] as String? ?? '',
      uploaderId: json['uploader_id'] as String?,
      uploaderRole: json['uploader_role'] as String? ?? 'leader',
      filePath: json['file_path'] as String? ?? '',
      fileName: json['file_name'] as String? ?? '',
      mediaType: json['media_type'] as String? ?? 'image',
      mimeType: json['mime_type'] as String? ?? 'image/jpeg',
      fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt() ?? 0,
      sha256Hash: json['sha256_hash'] as String? ?? '',
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
    );
  }
}

class TaskModel {
  final String id;
  final String teamId;
  final String? creatorId;
  final int taskNumber;
  final String title;
  final String? eventName;
  final DateTime deadline;
  final List<String> platforms; // ['instagram', 'facebook', 'youtube', 'x', 'whatsapp']
  final String? notes;
  final String priority; // 'low', 'medium', 'high', 'urgent'
  final String? shareToken;
  final String? externalLink;
  final bool isTemplate;
  final String? templateName;
  final List<int> remindersConfig;
  final DateTime createdAt;
  final DateTime? assignedAt;
  final DateTime? deletedAt;

  // Dashboard calculated aggregates & member fields
  final int assignedCount;
  final int doneCount;
  final int pendingCount;
  final String? memberSubmissionStatus;
  final String assignmentStatus; // 'pending', 'in_progress', 'submitted', 'completed', 'rejected', 'reassignment_required'
  final String? progressNotes;
  final String? referenceUrl;
  final DateTime? completedAt;
  final String? leaderName;
  final String? leaderHandle;
  final List<TaskAttachmentModel> attachments;

  TaskModel({
    required this.id,
    required this.teamId,
    this.creatorId,
    required this.taskNumber,
    required this.title,
    this.eventName,
    required this.deadline,
    required this.platforms,
    this.notes,
    this.priority = 'medium',
    this.shareToken,
    this.externalLink,
    this.isTemplate = false,
    this.templateName,
    this.remindersConfig = const [24, 2],
    required this.createdAt,
    this.assignedAt,
    this.deletedAt,
    this.assignedCount = 0,
    this.doneCount = 0,
    this.pendingCount = 0,
    this.memberSubmissionStatus,
    this.assignmentStatus = 'pending',
    this.progressNotes,
    this.referenceUrl,
    this.completedAt,
    this.leaderName,
    this.leaderHandle,
    this.attachments = const [],
  });

  bool get isExpired => DateTime.now().isAfter(deadline);

  static int _parseCount(dynamic val) {
    if (val is int) return val;
    if (val is num) return val.toInt();
    if (val is List && val.isNotEmpty && val.first is Map) {
      return ((val.first as Map)['count'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  factory TaskModel.fromJson(Map<String, dynamic> json) {
    final attList = json['attachments'] is List
        ? (json['attachments'] as List)
            .whereType<Map>()
            .map((a) => TaskAttachmentModel.fromJson(Map<String, dynamic>.from(a)))
            .toList()
        : <TaskAttachmentModel>[];

    final assigned = _parseCount(json['assigned_count']);
    final done = _parseCount(json['done_count']);
    final explicitPending = json['pending_count'] != null ? _parseCount(json['pending_count']) : null;

    return TaskModel(
      id: json['id'] as String,
      teamId: json['team_id'] as String? ?? '',
      creatorId: json['creator_id'] as String?,
      taskNumber: (json['task_number'] as num?)?.toInt() ?? 1,
      title: json['title'] as String? ?? '',
      eventName: json['event_name'] as String?,
      deadline: json['deadline'] != null
          ? DateTime.parse(json['deadline'].toString())
          : DateTime.now().add(const Duration(days: 1)),
      platforms: json['platforms'] is List ? List<String>.from(json['platforms']) : ['whatsapp'],
      notes: json['notes'] as String?,
      priority: json['priority'] as String? ?? 'medium',
      shareToken: json['share_token'] as String?,
      externalLink: json['external_link'] as String?,
      isTemplate: json['is_template'] as bool? ?? false,
      templateName: json['template_name'] as String?,
      remindersConfig: json['reminders_config'] is List
          ? List<int>.from((json['reminders_config'] as List).map((e) => (e as num).toInt()))
          : [24, 2],
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'].toString())
          : DateTime.now(),
      assignedAt: json['assigned_at'] != null ? DateTime.tryParse(json['assigned_at'].toString()) : null,
      deletedAt: json['deleted_at'] != null ? DateTime.tryParse(json['deleted_at'].toString()) : null,
      assignedCount: assigned,
      doneCount: done,
      pendingCount: explicitPending ?? (assigned > done ? assigned - done : 0),
      memberSubmissionStatus: json['submission_status'] as String?,
      assignmentStatus: json['assignment_status'] as String? ?? json['submission_status'] as String? ?? 'pending',
      progressNotes: json['progress_notes'] as String?,
      referenceUrl: json['reference_url'] as String?,
      completedAt: json['completed_at'] != null ? DateTime.tryParse(json['completed_at'].toString()) : null,
      leaderName: json['leader_name'] as String?,
      leaderHandle: json['leader_handle'] as String?,
      attachments: attList,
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
      'priority': priority,
      'external_link': externalLink,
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
      reviewedAt: json['reviewed_at'] != null ? DateTime.parse(json['reviewed_at'].toString()) : null,
      pointsAwarded: (json['points_awarded'] as num?)?.toInt() ?? 0,
      isOnTime: json['is_on_time'] as bool? ?? true,
      submittedAt: json['submitted_at'] != null ? DateTime.parse(json['submitted_at'].toString()) : DateTime.now(),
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
