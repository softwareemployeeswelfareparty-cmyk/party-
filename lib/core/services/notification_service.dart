import 'dart:async';
import 'package:flutter/material.dart';
import 'supabase_service.dart';

class NotificationService {
  static NotificationService? _instance;
  static NotificationService get instance => _instance ??= NotificationService._();

  NotificationService._();

  final _deepLinkStreamController = StreamController<String>.broadcast();
  Stream<String> get deepLinkStream => _deepLinkStreamController.stream;

  Future<void> initialize() async {
    // Channel definitions for Android 8.0+
    // 1. tasks: "New Task Assignments"
    // 2. reminders: "Task Deadline Reminders"
    // 3. announcements: "Team Announcements & Alerts"
    // 4. events: "Party Events & Rallies"
  }

  void handleIncomingDeepLink(String uri) {
    _deepLinkStreamController.add(uri);
  }

  /// Parses task ID from deep link (e.g., tvktracker://task/1234 or https://partytask.tn/task/1234)
  static String? extractTaskIdFromDeepLink(String url) {
    try {
      final uri = Uri.parse(url);
      if (uri.pathSegments.contains('task')) {
        final idx = uri.pathSegments.indexOf('task');
        if (idx + 1 < uri.pathSegments.length) {
          return uri.pathSegments[idx + 1];
        }
      }
      if (uri.host == 'task') {
        return uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
      }
    } catch (_) {}
    return null;
  }

  void dispose() {
    _deepLinkStreamController.close();
  }
}
