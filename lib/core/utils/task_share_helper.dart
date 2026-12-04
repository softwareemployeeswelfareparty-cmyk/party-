import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

class TaskShareHelper {
  static String buildDeepLink(String taskId) => 'tvktracker://task/$taskId';

  static String buildWhatsAppMessage({
    required String taskId,
    required String title,
    String? eventName,
    required DateTime deadline,
    required List<String> platforms,
    String? notes,
    List<String> assignedNames = const [],
  }) {
    final link = buildDeepLink(taskId);
    final formattedDate =
        '${deadline.day.toString().padLeft(2, '0')}/${deadline.month.toString().padLeft(2, '0')}/${deadline.year} '
        '${deadline.hour.toString().padLeft(2, '0')}:${deadline.minute.toString().padLeft(2, '0')}';

    final buffer = StringBuffer();
    buffer.writeln('📢 *புதிய களப்பணி அறிவிப்பு / New Task*');
    buffer.writeln('');
    buffer.writeln('📌 *பணி:* $title');
    if (eventName != null && eventName.trim().isNotEmpty) {
      buffer.writeln('🎯 *நிகழ்வு:* $eventName');
    }
    buffer.writeln('⏰ *காலக்கெடு:* $formattedDate');
    buffer.writeln('📱 *தளங்கள்:* ${platforms.map((e) => e.toUpperCase()).join(', ')}');
    if (notes != null && notes.trim().isNotEmpty) {
      buffer.writeln('📝 *குறிப்பு:* $notes');
    }
    if (assignedNames.isNotEmpty) {
      buffer.writeln('👥 *ஒதுக்கப்பட்டவர்கள் (${assignedNames.length}):* ${assignedNames.join(', ')}');
    }
    buffer.writeln('');
    buffer.writeln('🔗 பதிவேற்றிய பின் கீழே உள்ள இணைப்பில் லிங்க் சமர்ப்பிக்கவும்:');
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
