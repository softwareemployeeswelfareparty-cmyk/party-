import 'package:flutter/material.dart';
import '../../core/models/task_model.dart';
import '../../core/services/offline_sync_service.dart';
import '../../core/services/supabase_service.dart';
import '../../core/utils/link_validator.dart';

class TaskProvider extends ChangeNotifier {
  final SupabaseService _supabase = SupabaseService.instance;

  List<TaskModel> _tasks = [];
  List<TaskModel> _templates = [];
  List<TaskSubmissionModel> _currentSubmissions = [];
  bool _isLoading = false;
  String? _errorMessage;

  List<TaskModel> get tasks => _tasks;
  List<TaskModel> get templates => _templates;
  List<TaskSubmissionModel> get currentSubmissions => _currentSubmissions;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  /// Fetch tasks for current user (leader/deputy sees all in team; member sees assigned)
  Future<void> fetchTasks({required String teamId, required bool isLeader}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final user = _supabase.currentUser;
      if (user == null) return;

      if (isLeader) {
        // Leader fetches team tasks
        final res = await _supabase.client
            .from('tasks')
            .select('''
              *,
              assigned_count:task_assignments(count),
              done_count:task_submissions(count)
            ''')
            .eq('team_id', teamId)
            .isFilter('deleted_at', null)
            .eq('is_template', false)
            .order('created_at', ascending: false);

        _tasks = (res as List).map((json) => TaskModel.fromJson(json)).toList();
      } else {
        // Member fetches assigned tasks via member home RPC
        final res = await _supabase.client.rpc('get_member_home_data');
        if (res is Map && res['pending_tasks'] != null) {
          final pTasks = res['pending_tasks'] as List;
          _tasks = pTasks.map((t) => TaskModel.fromJson(t)).toList();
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

  /// Create a new task and assign to selected members
  Future<String?> createTask({
    required String teamId,
    required String title,
    String? eventName,
    required DateTime deadline,
    required List<String> platforms,
    String? notes,
    required List<String> assignedMemberIds,
    bool saveAsTemplate = false,
    String? templateName,
    List<int> remindersConfig = const [24, 2],
  }) async {
    final user = _supabase.currentUser;
    if (user == null) return null;

    _isLoading = true;
    notifyListeners();

    try {
      // 1. Insert task
      final taskRes = await _supabase.client.from('tasks').insert({
        'team_id': teamId,
        'creator_id': user.id,
        'title': title.trim(),
        'event_name': eventName?.trim(),
        'deadline': deadline.toIso8601String(),
        'platforms': platforms,
        'notes': notes?.trim(),
        'is_template': false,
        'reminders_config': remindersConfig,
      }).select().single();

      final taskId = taskRes['id'] as String;

      // 2. Insert assignments
      if (assignedMemberIds.isNotEmpty) {
        final assignments = assignedMemberIds.map((memId) => {
          'task_id': taskId,
          'member_id': memId,
        }).toList();
        await _supabase.client.from('task_assignments').insert(assignments);
      }

      // 3. Save as template if requested
      if (saveAsTemplate) {
        await _supabase.client.from('tasks').insert({
          'team_id': teamId,
          'creator_id': user.id,
          'title': title.trim(),
          'event_name': eventName?.trim(),
          'deadline': deadline.toIso8601String(),
          'platforms': platforms,
          'notes': notes?.trim(),
          'is_template': true,
          'template_name': templateName ?? title.trim(),
          'reminders_config': remindersConfig,
        });
      }

      _isLoading = false;
      notifyListeners();
      return taskId;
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

      _templates = (res as List).map((j) => TaskModel.fromJson(j)).toList();
      notifyListeners();
    } catch (_) {}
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

    // WhatsApp Status validation
    if (platform.toLowerCase() == 'whatsapp') {
      if (!isWhatsappShared) {
        return const LinkValidationResult(
          isValid: false,
          errorMessageEn: 'Please check the box confirming you shared on WhatsApp Status',
          errorMessageTa: 'வாட்ஸ்அப் ஸ்டேட்டஸில் பகிர்ந்ததை உறுதிசெய்யவும்',
        );
      }
    } else {
      // Social platform link validation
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
      // Upsert submission
      await _supabase.client.from('task_submissions').upsert({
        'task_id': taskId,
        'member_id': user.id,
        'platform': platform.toLowerCase(),
        'post_link': postLink?.trim(),
        'is_whatsapp_shared': isWhatsappShared,
        'status': 'pending',
        'submitted_at': DateTime.now().toIso8601String(),
      }, onConflict: 'task_id,member_id,platform');

      return LinkValidationResult.success;
    } catch (e) {
      // Queue locally if offline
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
          pointsAwarded: j['points_awarded'] ?? 0,
          isOnTime: j['is_on_time'] ?? true,
          submittedAt: DateTime.parse(j['submitted_at']),
          memberName: profile?['full_name'],
          memberHandle: profile?['handle'],
        );
      }).toList();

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
      _currentSubmissions[idx] = TaskSubmissionModel(
        id: _currentSubmissions[idx].id,
        taskId: _currentSubmissions[idx].taskId,
        memberId: _currentSubmissions[idx].memberId,
        platform: _currentSubmissions[idx].platform,
        postLink: _currentSubmissions[idx].postLink,
        isWhatsappShared: _currentSubmissions[idx].isWhatsappShared,
        status: 'approved',
        submittedAt: _currentSubmissions[idx].submittedAt,
        memberName: _currentSubmissions[idx].memberName,
        memberHandle: _currentSubmissions[idx].memberHandle,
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
      _currentSubmissions[idx] = TaskSubmissionModel(
        id: _currentSubmissions[idx].id,
        taskId: _currentSubmissions[idx].taskId,
        memberId: _currentSubmissions[idx].memberId,
        platform: _currentSubmissions[idx].platform,
        postLink: _currentSubmissions[idx].postLink,
        isWhatsappShared: _currentSubmissions[idx].isWhatsappShared,
        status: 'rejected',
        rejectionReason: reason.trim(),
        submittedAt: _currentSubmissions[idx].submittedAt,
        memberName: _currentSubmissions[idx].memberName,
        memberHandle: _currentSubmissions[idx].memberHandle,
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
}
