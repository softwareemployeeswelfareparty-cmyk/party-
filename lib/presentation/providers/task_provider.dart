import 'dart:io';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/models/task_model.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/services/supabase_service.dart';
import '../../core/utils/link_validator.dart';

class TaskProvider extends ChangeNotifier {
  final SupabaseService _supabase = SupabaseService.instance;

  List<TaskModel> _tasks = [];
  List<TaskModel> _templates = [];
  List<TaskSubmissionModel> _currentSubmissions = [];
  List<Map<String, dynamic>> _currentTaskProgress = [];
  List<TaskAttachmentModel> _currentTaskAttachments = [];
  String? _activeReviewTaskId;
  RealtimeChannel? _taskRealtimeChannel;
  bool _isLoading = false;
  String? _errorMessage;

  void setActiveReviewTaskId(String? taskId) {
    _activeReviewTaskId = taskId;
  }

  List<TaskModel> get tasks => _tasks;
  List<TaskModel> get templates => _templates;
  List<TaskSubmissionModel> get currentSubmissions => _currentSubmissions;
  List<Map<String, dynamic>> get currentTaskProgress => _currentTaskProgress;
  List<TaskAttachmentModel> get currentTaskAttachments => _currentTaskAttachments;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  /// Fetch tasks for current user (leader/deputy sees all in team; member sees assigned across 5 states)
  Future<void> fetchTasks({required String teamId, required bool isLeader}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final user = _supabase.currentUser;
      if (user == null) {
        _isLoading = false;
        notifyListeners();
        return;
      }

      if (isLeader) {
        final res = await _supabase.client
            .from('tasks')
            .select('''
              *,
              task_assignments(status, is_completed)
            ''')
            .eq('team_id', teamId)
            .isFilter('deleted_at', null)
            .eq('is_template', false)
            .order('created_at', ascending: false);

        _tasks = (res as List).map((raw) {
          final map = Map<String, dynamic>.from(raw as Map);
          final assignments = map['task_assignments'] is List
              ? (map['task_assignments'] as List).whereType<Map>().toList()
              : <Map>[];
          map['assigned_count'] = assignments.length;
          map['done_count'] = assignments.where((a) {
            final st = a['status']?.toString();
            return a['is_completed'] == true || st == 'completed' || st == 'submitted';
          }).length;
          return TaskModel.fromJson(map);
        }).toList();
      } else {
        // Phase 4: Try grouped member tasks RPC (supports Pending/InProgress/Submitted/Completed + Attachments + Leader info)
        bool loadedGrouped = false;
        try {
          final groupedRes = await _supabase.client.rpc('get_member_tasks_grouped');
          if (groupedRes is Map && groupedRes['tasks'] != null) {
            final tList = groupedRes['tasks'] as List;
            _tasks = tList
                .map((t) => TaskModel.fromJson(Map<String, dynamic>.from(t as Map)))
                .toList();
            loadedGrouped = true;
          }
        } catch (_) {}

        if (!loadedGrouped) {
          final res = await _supabase.client.rpc('get_member_home_data');
          if (res is Map && res['pending_tasks'] != null) {
            final pTasks = res['pending_tasks'] as List;
            _tasks = pTasks
                .map((t) => TaskModel.fromJson(Map<String, dynamic>.from(t as Map)))
                .toList();
          }
        }
      }
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _isLoading = false;
      _errorMessage = 'பணிகளை ஏற்றுவதில் பிழை: $e';
      notifyListeners();
    }
  }

  /// Create a new task with optional Priority, External Link, and Media Attachments (Phase 3 & 7)
  Future<TaskModel?> createTask({
    required String teamId,
    required String title,
    String? eventName,
    required DateTime deadline,
    required List<String> platforms,
    String? notes,
    String priority = 'medium',
    String? externalLink,
    required List<String> assignedMemberIds,
    List<Map<String, dynamic>> pendingFiles = const [], // [{'file': File, 'mediaType': 'image'|'video'}]
    bool saveAsTemplate = false,
    String? templateName,
    List<int> remindersConfig = const [24, 2],
  }) async {
    final user = _supabase.currentUser;
    if (user == null) return null;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Primary: Atomic SECURITY DEFINER RPC (handles team verification, assignments & notifications cleanly)
      try {
        final rpcRes = await SupabaseService.withRetry(
          () => _supabase.client.rpc('create_leader_task', params: {
            'p_team_id': teamId.isNotEmpty ? teamId : null,
            'p_title': title.trim(),
            'p_event_name': eventName?.trim(),
            'p_deadline': deadline.toIso8601String(),
            'p_platforms': platforms,
            'p_notes': notes?.trim(),
            'p_priority': priority,
            'p_external_link': externalLink?.trim().isNotEmpty == true ? externalLink!.trim() : null,
            'p_assigned_member_ids': assignedMemberIds,
            'p_save_as_template': saveAsTemplate,
            'p_template_name': templateName,
            'p_reminders_config': remindersConfig,
          }),
        );

        if (rpcRes is Map) {
          final createdTask = TaskModel.fromJson(Map<String, dynamic>.from(rpcRes));
          _isLoading = false;
          notifyListeners();
          return createdTask;
        }
      } catch (rpcErr) {
        // Only fall back to direct table insert if the RPC function isn't deployed yet
        final msg = rpcErr.toString().toLowerCase();
        if (!msg.contains('create_leader_task') && !msg.contains('404') && !msg.contains('pgrst202')) {
          rethrow;
        }
      }

      final taskRes = await _supabase.client.from('tasks').insert({
        'team_id': teamId,
        'creator_id': user.id,
        'title': title.trim(),
        'event_name': eventName?.trim(),
        'deadline': deadline.toIso8601String(),
        'platforms': platforms,
        'notes': notes?.trim(),
        'priority': priority,
        'external_link': externalLink?.trim().isNotEmpty == true ? externalLink!.trim() : null,
        'is_template': false,
        'reminders_config': remindersConfig,
      }).select().single();

      final createdTask = TaskModel.fromJson(Map<String, dynamic>.from(taskRes));
      final taskId = createdTask.id;

      // 2. Insert assignments
      if (assignedMemberIds.isNotEmpty) {
        final assignments = assignedMemberIds.map((memId) => {
          'task_id': taskId,
          'member_id': memId,
          'status': 'pending',
        }).toList();
        await _supabase.client.from('task_assignments').insert(assignments);

        // Create in-app notifications for assigned members
        final shareTok = createdTask.shareToken ?? taskId;
        final notifs = assignedMemberIds.map((memId) => {
          'user_id': memId,
          'team_id': teamId,
          'type': 'task_assigned',
          'title': 'புதிய பணி: ${title.trim()}',
          'body': 'காலக்கெடு: ${deadline.day}/${deadline.month} ${deadline.hour.toString().padLeft(2, '0')}:${deadline.minute.toString().padLeft(2, '0')}',
          'deep_link': 'tvktracker://task/$shareTok',
        }).toList();
        try {
          await _supabase.client.from('notifications').insert(notifs);
        } catch (_) {}
      }

      // 3. Upload Image/Video Attachments securely (Phase 7)
      for (final item in pendingFiles) {
        final file = item['file'] as File?;
        final mediaType = item['mediaType'] as String? ?? 'image';
        if (file != null) {
          await StorageService.instance.uploadTaskAttachment(
            taskId: taskId,
            file: file,
            mediaType: mediaType,
            uploaderRole: 'leader',
          );
        }
      }

      // 4. Save as template if requested
      if (saveAsTemplate) {
        await _supabase.client.from('tasks').insert({
          'team_id': teamId,
          'creator_id': user.id,
          'title': title.trim(),
          'event_name': eventName?.trim(),
          'deadline': deadline.toIso8601String(),
          'platforms': platforms,
          'notes': notes?.trim(),
          'priority': priority,
          'external_link': externalLink?.trim().isNotEmpty == true ? externalLink!.trim() : null,
          'is_template': true,
          'template_name': templateName ?? title.trim(),
          'reminders_config': remindersConfig,
        });
      }

      _isLoading = false;
      notifyListeners();
      return createdTask;
    } catch (e) {
      _isLoading = false;
      _errorMessage = 'பணி உருவாக்குவதில் பிழை: $e';
      notifyListeners();
      return null;
    }
  }

  /// Fetch task templates
  Future<void> fetchTemplates(String teamId) async {
    try {
      final res = await _supabase.client
          .from('tasks')
          .select()
          .eq('team_id', teamId)
          .eq('is_template', true)
          .isFilter('deleted_at', null)
          .order('created_at', ascending: false);

      _templates = (res as List)
          .map((j) => TaskModel.fromJson(Map<String, dynamic>.from(j as Map)))
          .toList();
      notifyListeners();
    } catch (_) {}
  }

  /// Member updates task progress status + notes + optional reference URL (Phase 4 & 6)
  Future<bool> updateMemberTaskProgress({
    required String taskId,
    required String status, // 'pending', 'in_progress', 'submitted', 'completed'
    String? notes,
    String? referenceUrl,
  }) async {
    _errorMessage = null;
    try {
      await _supabase.client.rpc('update_member_task_progress', params: {
        'p_task_id': taskId,
        'p_status': status,
        'p_notes': notes,
        if (referenceUrl != null && referenceUrl.trim().isNotEmpty) 'p_reference_url': referenceUrl.trim(),
      });
      await fetchTasks(teamId: '', isLeader: false);
      return true;
    } catch (e) {
      // Backward-compatible fallback if p_reference_url migration hasn't been applied yet
      try {
        await _supabase.client.rpc('update_member_task_progress', params: {
          'p_task_id': taskId,
          'p_status': status,
          'p_notes': notes,
        });
        await fetchTasks(teamId: '', isLeader: false);
        return true;
      } catch (e2) {
        _errorMessage = e2 is PostgrestException ? e2.message : e2.toString();
        notifyListeners();
        return false;
      }
    }
  }

  /// Fetch task attachments for authorized viewer
  Future<void> fetchTaskAttachments(String taskId) async {
    try {
      final res = await _supabase.client
          .from('task_attachments')
          .select()
          .eq('task_id', taskId)
          .order('created_at', ascending: false);
      _currentTaskAttachments = (res as List)
          .map((e) => TaskAttachmentModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      notifyListeners();
    } catch (_) {}
  }

  /// Fetch per-member assignment progress & reassignment flags for Leader (Phase 6 & 10C)
  Future<void> fetchLeaderTaskProgress(String taskId) async {
    try {
      final res = await _supabase.client.rpc('get_leader_task_progress', params: {
        'p_task_id': taskId,
      });
      if (res is Map && res['assignments'] != null) {
        _currentTaskProgress = (res['assignments'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        notifyListeners();
      }
    } catch (_) {}
  }

  /// Reassign an unfinished task (e.g. from a deleted member) to an active member (Phase 10C)
  Future<bool> reassignTaskAssignment({
    required String taskId,
    required String assignmentId,
    required String newMemberId,
  }) async {
    _errorMessage = null;
    try {
      await _supabase.client.rpc('reassign_task_assignment', params: {
        'p_assignment_id': assignmentId,
        'p_new_member_id': newMemberId,
      });
      await fetchLeaderTaskProgress(taskId);
      return true;
    } catch (e) {
      _errorMessage = e is PostgrestException ? e.message : e.toString();
      notifyListeners();
      return false;
    }
  }

  /// Submit a social media post link for a platform
  Future<LinkValidationResult> submitTaskPlatform({
    required String taskId,
    required String platform,
    String? postLink,
    bool isWhatsappShared = false,
  }) async {
    final user = _supabase.currentUser;
    if (user == null) {
      return const LinkValidationResult(
        isValid: false,
        errorMessageEn: 'Not authenticated',
        errorMessageTa: 'உள்நுழையவில்லை',
      );
    }

    if (platform.toLowerCase() == 'whatsapp') {
      if (!isWhatsappShared) {
        return const LinkValidationResult(
          isValid: false,
          errorMessageEn: 'Please check the box confirming you shared on WhatsApp Status',
          errorMessageTa: 'வாட்ஸ்அப் ஸ்டேட்டஸில் பகிர்ந்ததை உறுதிசெய்யவும்',
        );
      }
    } else {
      if (postLink == null || postLink.trim().isEmpty) {
        return const LinkValidationResult(
          isValid: false,
          errorMessageEn: 'Please enter post URL',
          errorMessageTa: 'பதிவு இணைப்பை உள்ளிடவும்',
        );
      }

      final validation = LinkValidator.validateLink(postLink, platform);
      if (!validation.isValid) {
        return validation;
      }
    }

    try {
      await _supabase.client.from('task_submissions').upsert({
        'task_id': taskId,
        'member_id': user.id,
        'platform': platform.toLowerCase(),
        'post_link': postLink?.trim(),
        'is_whatsapp_shared': isWhatsappShared,
        'status': 'pending',
        'submitted_at': DateTime.now().toIso8601String(),
      }, onConflict: 'task_id,member_id,platform');

      // Also update assignment status to 'submitted' & notify Leader
      try {
        await updateMemberTaskProgress(taskId: taskId, status: 'submitted');
      } catch (_) {}

      return LinkValidationResult.success;
    } catch (e) {
      await OfflineSyncService.instance.queueSubmission({
        'type': 'submission',
        'task_id': taskId,
        'member_id': user.id,
        'platform': platform.toLowerCase(),
        'post_link': postLink?.trim(),
        'is_whatsapp_shared': isWhatsappShared,
        'submitted_at': DateTime.now().toIso8601String(),
      });

      return const LinkValidationResult(
        isValid: true,
        errorMessageTa: 'இணையம் இல்லை. பணி உள்ளூரில் சேமிக்கப்பட்டது; இணையம் வந்தவுடன் பதிவேற்றப்படும்.',
        errorMessageEn: 'Offline. Submission queued locally and will sync when connected.',
      );
    }
  }

  /// Fetch submissions for a specific task (Leader view)
  Future<void> fetchTaskSubmissions(String taskId) async {
    _isLoading = true;
    notifyListeners();

    try {
      final res = await _supabase.client
          .from('task_submissions')
          .select('''
            *,
            profiles:member_id(full_name, handle)
          ''')
          .eq('task_id', taskId)
          .order('submitted_at', ascending: false);

      _currentSubmissions = (res as List).map((j) {
        final profile = j['profiles'] as Map<String, dynamic>?;
        return TaskSubmissionModel(
          id: j['id'],
          taskId: j['task_id'],
          memberId: j['member_id'],
          platform: j['platform'],
          postLink: j['post_link'],
          isWhatsappShared: j['is_whatsapp_shared'] ?? false,
          status: j['status'] ?? 'pending',
          rejectionReason: j['rejection_reason'],
          reviewedBy: j['reviewed_by'],
          reviewedAt: j['reviewed_at'] != null ? DateTime.parse(j['reviewed_at']) : null,
          pointsAwarded: (j['points_awarded'] as num?)?.toInt() ?? 0,
          isOnTime: j['is_on_time'] ?? true,
          submittedAt: DateTime.parse(j['submitted_at']),
          memberName: profile?['full_name'],
          memberHandle: profile?['handle'],
        );
      }).toList();

      await fetchTaskAttachments(taskId);
      await fetchLeaderTaskProgress(taskId);

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Approve individual submission
  Future<void> approveSubmission(String submissionId) async {
    final user = _supabase.currentUser;
    if (user == null) return;

    await _supabase.client.from('task_submissions').update({
      'status': 'approved',
      'reviewed_by': user.id,
      'reviewed_at': DateTime.now().toIso8601String(),
    }).eq('id', submissionId);

    final idx = _currentSubmissions.indexWhere((s) => s.id == submissionId);
    if (idx != -1) {
      final sub = _currentSubmissions[idx];
      await _supabase.client
          .from('task_assignments')
          .update({'status': 'completed', 'is_completed': true, 'updated_at': DateTime.now().toIso8601String()})
          .eq('task_id', sub.taskId)
          .eq('member_id', sub.memberId);

      _currentSubmissions[idx] = TaskSubmissionModel(
        id: sub.id,
        taskId: sub.taskId,
        memberId: sub.memberId,
        platform: sub.platform,
        postLink: sub.postLink,
        isWhatsappShared: sub.isWhatsappShared,
        status: 'approved',
        submittedAt: sub.submittedAt,
        memberName: sub.memberName,
        memberHandle: sub.memberHandle,
        reviewedBy: user.id,
        reviewedAt: DateTime.now(),
      );
      notifyListeners();
    }
  }

  /// Reject submission with mandatory reason
  Future<void> rejectSubmission(String submissionId, String reason) async {
    final user = _supabase.currentUser;
    if (user == null) return;

    await _supabase.client.from('task_submissions').update({
      'status': 'rejected',
      'rejection_reason': reason.trim(),
      'reviewed_by': user.id,
      'reviewed_at': DateTime.now().toIso8601String(),
    }).eq('id', submissionId);

    final idx = _currentSubmissions.indexWhere((s) => s.id == submissionId);
    if (idx != -1) {
      final sub = _currentSubmissions[idx];
      await _supabase.client
          .from('task_assignments')
          .update({'status': 'rejected', 'is_completed': false, 'updated_at': DateTime.now().toIso8601String()})
          .eq('task_id', sub.taskId)
          .eq('member_id', sub.memberId);

      _currentSubmissions[idx] = TaskSubmissionModel(
        id: sub.id,
        taskId: sub.taskId,
        memberId: sub.memberId,
        platform: sub.platform,
        postLink: sub.postLink,
        isWhatsappShared: sub.isWhatsappShared,
        status: 'rejected',
        rejectionReason: reason.trim(),
        submittedAt: sub.submittedAt,
        memberName: sub.memberName,
        memberHandle: sub.memberHandle,
        reviewedBy: user.id,
        reviewedAt: DateTime.now(),
      );
      notifyListeners();
    }
  }

  /// Bulk approve pending submissions
  Future<int> bulkApproveSubmissions(List<String> submissionIds) async {
    try {
      final res = await _supabase.client.rpc(
        'bulk_approve_submissions',
        params: {'p_submission_ids': submissionIds},
      );
      return res as int? ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Soft delete task with 30-day restore
  Future<void> deleteTask(String taskId) async {
    await _supabase.client.from('tasks').update({
      'deleted_at': DateTime.now().toIso8601String(),
    }).eq('id', taskId);
    _tasks.removeWhere((t) => t.id == taskId);
    notifyListeners();
  }

  /// Subscribe to Realtime task & submission progress updates (Phase 6)
  void subscribeRealtime({required bool isLeader, String? teamId}) {
    final user = _supabase.currentUser;
    if (user == null) return;

    unsubscribeRealtime();
    final channel = _supabase.client.channel('task_realtime_${user.id}');

    Future<void> refresh() async {
      if (isLeader && teamId != null) {
        await fetchTasks(teamId: teamId, isLeader: true);
        if (_activeReviewTaskId != null) {
          await fetchLeaderTaskProgress(_activeReviewTaskId!);
          await fetchTaskSubmissions(_activeReviewTaskId!);
        }
      } else if (!isLeader) {
        await fetchTasks(teamId: '', isLeader: false);
      }
    }

    channel
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'tasks', callback: (_) => refresh())
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'task_assignments', callback: (_) => refresh())
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'task_submissions', callback: (_) => refresh())
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'task_attachments', callback: (_) => refresh())
        .subscribe();

    _taskRealtimeChannel = channel;
  }

  void unsubscribeRealtime() {
    if (_taskRealtimeChannel != null) {
      _supabase.client.removeChannel(_taskRealtimeChannel!);
      _taskRealtimeChannel = null;
    }
  }

  @override
  void dispose() {
    unsubscribeRealtime();
    super.dispose();
  }
}
