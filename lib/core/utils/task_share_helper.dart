import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

class TaskShareHelper {
  /// Builds an opaque secure deep link using shareToken (never predictable UUID alone if token exists)
  static String buildDeepLink(String taskId, {String? shareToken}) {
    final token = (shareToken != null && shareToken.trim().isNotEmpty) ? shareToken.trim() : taskId;
    return 'tvktracker://task/$token';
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
    final link = buildDeepLink(taskId, shareToken: shareToken);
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
    buffer.writeln('📱 *தளங்கள்:* ${platforms.map((e) => e.toUpperCase()).join(', ')}');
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
