import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

class TaskShareHelper {
  /// Converts a task title into a clean URL-safe slug for share links
  static String buildTaskSlug(String? title, {int? taskNumber}) {
    final cleaned = (title ?? '')
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s-]'), ' ')
        .trim()
        .replaceAll(RegExp(r'[\s-]+'), '-');
    if (cleaned.isNotEmpty) {
      return cleaned.length > 40 ? cleaned.substring(0, 40).replaceAll(RegExp(r'-$'), '') : cleaned;
    }
    return taskNumber != null ? 'task-$taskNumber' : 'task';
  }

  /// Builds a clickable HTTPS deep link with task name slug + opaque shareToken
  static String buildDeepLink(
    String taskId, {
    String? shareToken,
    String? title,
    int? taskNumber,
  }) {
    final token = (shareToken != null && shareToken.trim().isNotEmpty) ? shareToken.trim() : taskId;
    final slug = buildTaskSlug(title, taskNumber: taskNumber);
    return 'https://partytask.tn/task/$slug?t=${Uri.encodeQueryComponent(token)}';
  }

  static String buildWhatsAppMessage({
    required String taskId,
    int? taskNumber,
    String? shareToken,
    required String title,
    String? eventName,
    required DateTime deadline,
    required List<String> platforms,
    String? notes,
    String? externalLink,
    String priority = 'medium',
    List<String> assignedNames = const [],
  }) {
    final link = buildDeepLink(
      taskId,
      shareToken: shareToken,
      title: title,
      taskNumber: taskNumber,
    );
    final formattedDate =
        '${deadline.day.toString().padLeft(2, '0')}/${deadline.month.toString().padLeft(2, '0')}/${deadline.year} '
        '${deadline.hour.toString().padLeft(2, '0')}:${deadline.minute.toString().padLeft(2, '0')}';

    final buffer = StringBuffer();
    buffer.writeln('📢 *${taskNumber != null ? 'Task #$taskNumber • ' : ''}களப்பணி / New Task*');
    buffer.writeln('');
    buffer.writeln('📌 *பணி:* $title');
    buffer.writeln('⚡ *முன்னுரிமை:* ${priority.toUpperCase()}');
    if (eventName != null && eventName.trim().isNotEmpty) {
      buffer.writeln('🎯 *நிகழ்வு:* $eventName');
    }
    buffer.writeln('⏰ *காலக்கெடு:* $formattedDate');
    buffer.writeln(
      '📱 *கட்டாய தளங்கள் (Mandatory):* ${platforms.isEmpty ? 'விருப்பத்தேர்வு (Optional)' : platforms.map((e) => e.toUpperCase()).join(', ')}',
    );
    if (externalLink != null && externalLink.trim().isNotEmpty) {
      buffer.writeln('🌐 *குறிப்பு இணைப்பு:* $externalLink');
    }
    if (notes != null && notes.trim().isNotEmpty) {
      buffer.writeln('📝 *குறிப்பு:* $notes');
    }
    if (assignedNames.isNotEmpty) {
      buffer.writeln('👥 *ஒதுக்கப்பட்டவர்கள் (${assignedNames.length}):* ${assignedNames.join(', ')}');
    }
    buffer.writeln('');
    buffer.writeln('🔗 பாதுகாப்பான பணி இணைப்பு (உள்நுழைவு அவசியம்):');
    buffer.writeln(link);
    return buffer.toString();
  }

  static Future<void> openWhatsAppShare(BuildContext context, String message) async {
    final encoded = Uri.encodeComponent(message);
    final waUri = Uri.parse('https://wa.me/?text=$encoded');
    try {
      final launched = await launchUrl(waUri, mode: LaunchMode.externalApplication);
      if (!launched && context.mounted) {
        await copyMessage(context, message);
      }
    } catch (_) {
      if (context.mounted) {
        await copyMessage(context, message);
      }
    }
  }

  static Future<void> copyMessage(BuildContext context, String message) async {
    await Clipboard.setData(ClipboardData(text: message));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('பணி செய்தி & இணைப்பு நகலெடுக்கப்பட்டது (Copied)! WhatsApp-ல் Paste செய்யலாம்.')),
      );
    }
  }
}
