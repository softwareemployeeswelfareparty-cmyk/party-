import 'package:flutter/material.dart';
import '../../../core/models/task_model.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/supabase_service.dart';
import '../leader/task_review_screen.dart';
import '../member/task_submit_screen.dart';

class DeepLinkTaskResolverScreen extends StatefulWidget {
  final String token;

  const DeepLinkTaskResolverScreen({super.key, required this.token});

  @override
  State<DeepLinkTaskResolverScreen> createState() => _DeepLinkTaskResolverScreenState();
}

class _DeepLinkTaskResolverScreenState extends State<DeepLinkTaskResolverScreen> {
  bool _isLoading = true;
  bool _authorized = false;
  String _reason = '';

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  Future<void> _resolve() async {
    NotificationService.instance.pendingTaskToken = null;
    try {
      final res = await SupabaseService.instance.resolveTaskByShareToken(widget.token);
      if (!mounted) return;

      if (res['authorized'] == true && res['task'] is Map) {
        final taskJson = Map<String, dynamic>.from(res['task'] as Map);
        if (res['attachments'] != null) {
          taskJson['attachments'] = res['attachments'];
        }
        final task = TaskModel.fromJson(taskJson);
        final isLeader = res['is_leader'] == true;

        if (isLeader) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => TaskReviewScreen(
                taskId: task.id,
                taskTitle: task.title,
                shareToken: task.shareToken,
              ),
            ),
          );
        } else {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => TaskSubmitScreen(task: task)),
          );
        }
        return;
      }

      setState(() {
        _isLoading = false;
        _authorized = false;
        _reason = (res['reason'] ?? 'access_denied').toString();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _authorized = false;
        _reason = 'access_denied';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('பணி இணைப்பு சரிபார்ப்பு')),
      body: Center(
        child: _isLoading
            ? const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 14),
                  Text('பணி அனுமதி சரிபார்க்கப்படுகிறது...'),
                ],
              )
            : _authorized
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_person_rounded, size: 68, color: Colors.red),
                        const SizedBox(height: 16),
                        Text(
                          _reason == 'not_found'
                              ? 'பணி கிடைக்கவில்லை (Task Not Found)'
                              : 'அணுகல் மறுக்கப்பட்டது (Access Denied)',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.red),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'இந்தப் பணியைப் பார்க்க உங்களுக்கு அனுமதி இல்லை அல்லது உங்கள் கணக்கு இந்த அணியில் இல்லை.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 14, color: Colors.grey),
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('திரும்பு (Back)'),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }
}
