import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/task_model.dart';
import '../../../core/utils/link_validator.dart';
import '../../providers/task_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/party_glass_card.dart';

class TaskSubmitScreen extends StatefulWidget {
  final TaskModel task;

  const TaskSubmitScreen({super.key, required this.task});

  @override
  State<TaskSubmitScreen> createState() => _TaskSubmitScreenState();
}

class _TaskSubmitScreenState extends State<TaskSubmitScreen> {
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, String?> _errorMessages = {};
  bool _whatsappShared = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    for (final p in widget.task.platforms) {
      if (p.toLowerCase() != 'whatsapp') {
        _controllers[p] = TextEditingController();
      }
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _submitPlatform(String platform) async {
    final taskProv = Provider.of<TaskProvider>(context, listen: false);
    setState(() {
      _errorMessages[platform] = null;
      _isSubmitting = true;
    });

    final link = _controllers[platform]?.text.trim();
    final res = await taskProv.submitTaskPlatform(
      taskId: widget.task.id,
      platform: platform,
      postLink: link,
      isWhatsappShared: _whatsappShared,
    );

    setState(() {
      _isSubmitting = false;
    });

    if (res.isValid) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${platform.toUpperCase()} பதிவு வெற்றிகரமாக சமர்ப்பிக்கப்பட்டது!')),
        );
      }
    } else {
      setState(() {
        _errorMessages[platform] = res.errorMessageTa ?? res.errorMessageEn;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(loc.text('submit_task')),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Task Info Card
              PartyGlassCard(
                margin: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'பணி #${widget.task.taskNumber}: ${widget.task.title}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    if (widget.task.eventName != null) ...[
                      const SizedBox(height: 4),
                      Text('நிகழ்வு: ${widget.task.eventName}', style: TextStyle(color: Colors.grey.shade700)),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      'காலக்கெடு: ${widget.task.deadline.day}/${widget.task.deadline.month} ${widget.task.deadline.hour}:${widget.task.deadline.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(fontSize: 13, color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                    if (widget.task.notes != null) ...[
                      const Divider(height: 16),
                      Text(
                        'வழிகாட்டுதல்கள்: ${widget.task.notes!}',
                        style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),

              Text(
                'சமூக ஊடக பதிவுகள் சமர்ப்பிப்பு',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text(
                'சுருக்கப்பட்ட இணைப்புகள் (bit.ly போன்றவை) அனுமதிக்கப்படாது. நேரடி பதிவு இணைப்பை மட்டுமே உள்ளிடவும்.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 16),

              // Platforms Inputs
              ...widget.task.platforms.map((platform) {
                final isWhatsapp = (platform.toLowerCase() == 'whatsapp');

                return PartyGlassCard(
                  margin: const EdgeInsets.only(bottom: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(_getPlatformIcon(platform), color: _getPlatformColor(platform)),
                          const SizedBox(width: 8),
                          Text(
                            platform.toUpperCase(),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      if (isWhatsapp) ...[
                        CheckboxListTile(
                          value: _whatsappShared,
                          onChanged: (val) => setState(() => _whatsappShared = val ?? false),
                          title: Text(loc.text('whatsapp_shared_tick'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                          subtitle: const Text('நம்பகத்தன்மை அடிப்படையில் அமைந்தது'),
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: ElevatedButton(
                            onPressed: _whatsappShared ? () => _submitPlatform('whatsapp') : null,
                            child: const Text('உறுதி செய்'),
                          ),
                        ),
                      ] else ...[
                        TextFormField(
                          controller: _controllers[platform],
                          decoration: InputDecoration(
                            hintText: _getPlatformHint(platform),
                            prefixIcon: const Icon(Icons.link_rounded),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            errorText: _errorMessages[platform],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: ElevatedButton(
                            onPressed: _isSubmitting ? null : () => _submitPlatform(platform),
                            child: Text(loc.text('save')),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  IconData _getPlatformIcon(String p) {
    switch (p.toLowerCase()) {
      case 'instagram': return Icons.camera_alt;
      case 'facebook': return Icons.facebook;
      case 'youtube': return Icons.play_circle_fill;
      case 'x': return Icons.alternate_email;
      default: return Icons.chat;
    }
  }

  Color _getPlatformColor(String p) {
    switch (p.toLowerCase()) {
      case 'instagram': return Colors.purple;
      case 'facebook': return Colors.blue.shade800;
      case 'youtube': return Colors.red;
      case 'x': return Colors.black87;
      default: return Colors.green;
    }
  }

  String _getPlatformHint(String p) {
    switch (p.toLowerCase()) {
      case 'instagram': return 'https://www.instagram.com/p/...';
      case 'facebook': return 'https://www.facebook.com/...';
      case 'youtube': return 'https://youtu.be/... அல்லது youtube.com/watch?v=...';
      case 'x': return 'https://x.com/.../status/...';
      default: return 'இணைப்பை உள்ளிடவும்';
    }
  }
}
