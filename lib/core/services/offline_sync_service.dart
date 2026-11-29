import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/app_constants.dart';
import 'supabase_service.dart';

class OfflineSyncService {
  static OfflineSyncService? _instance;
  static OfflineSyncService get instance => _instance ??= OfflineSyncService._();

  OfflineSyncService._();

  bool _isSyncing = false;

  void initialize() {
    Connectivity().onConnectivityChanged.listen((results) {
      if (!results.contains(ConnectivityResult.none)) {
        syncPendingQueue();
      }
    });
  }

  /// Add pending submission to local queue
  Future<void> queueSubmission(Map<String, dynamic> submissionData) async {
    final prefs = await SharedPreferences.getInstance();
    final queue = prefs.getStringList(AppConstants.prefOfflineQueue) ?? [];
    queue.add(jsonEncode(submissionData));
    await prefs.setStringList(AppConstants.prefOfflineQueue, queue);
  }

  /// Sync all pending items when network is restored
  Future<void> syncPendingQueue() async {
    if (_isSyncing) return;
    _isSyncing = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      final queue = prefs.getStringList(AppConstants.prefOfflineQueue) ?? [];
      if (queue.isEmpty) {
        _isSyncing = false;
        return;
      }

      final remaining = <String>[];
      final supabase = SupabaseService.instance.client;

      for (final itemStr in queue) {
        try {
          final data = jsonDecode(itemStr) as Map<String, dynamic>;
          final type = data['type'] as String? ?? 'submission';

          if (type == 'submission') {
            await supabase.from('task_submissions').upsert({
              'task_id': data['task_id'],
              'member_id': data['member_id'],
              'platform': data['platform'],
              'post_link': data['post_link'],
              'is_whatsapp_shared': data['is_whatsapp_shared'] ?? false,
              'status': 'pending',
              'submitted_at': data['submitted_at'] ?? DateTime.now().toIso8601String(),
            });
          }
        } catch (_) {
          // If still fails, retain in queue for next cycle
          remaining.add(itemStr);
        }
      }

      await prefs.setStringList(AppConstants.prefOfflineQueue, remaining);
    } finally {
      _isSyncing = false;
    }
  }
}
