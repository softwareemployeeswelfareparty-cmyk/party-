import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/task_model.dart';
import '../../../core/services/storage_service.dart';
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
  final TextEditingController _progressNotesController = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  late String _assignmentStatus;
  bool _whatsappShared = false;
  bool _isSubmitting = false;
  bool _isUploadingMedia = false;

  @override
  void initState() {
    super.initState();
    _assignmentStatus = widget.task.assignmentStatus;
    _progressNotesController.text = widget.task.progressNotes ?? '';
    for (final p in widget.task.platforms) {
      if (p.toLowerCase() != 'whatsapp') {
        _controllers[p] = TextEditingController();
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<TaskProvider>(context, listen: false).fetchTaskAttachments(widget.task.id);
    });
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _progressNotesController.dispose();
    super.dispose();
  }

  Future<void> _openExternalUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openAttachment(String filePath) async {
    final signed = await StorageService.instance.getSignedUrl(filePath);
    if (signed == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('கோப்பைத் திறக்க முடியவில்லை.')),
        );
      }
      return;
    }
    await _openExternalUrl(signed);
  }

  Future<void> _uploadProofMedia(String mediaType) async {
    final XFile? picked = mediaType == 'image'
        ? await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85)
        : await _picker.pickVideo(source: ImageSource.gallery);
    if (picked == null || !mounted) return;

    setState(() => _isUploadingMedia = true);
    final res = await StorageService.instance.uploadTaskAttachment(
      taskId: widget.task.id,
      file: File(picked.path),
      mediaType: mediaType,
      uploaderRole: 'member',
    );
    if (!mounted) return;
    setState(() => _isUploadingMedia = false);

    if (res.success) {
      await Provider.of<TaskProvider>(context, listen: false).fetchTaskAttachments(widget.task.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.wasDuplicate
                  ? 'கோப்பு ஏற்கனவே பதிவேற்றப்பட்டுள்ளது.'
                  : 'சான்று கோப்பு பதிவேற்றப்பட்டது!',
            ),
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.errorMessage ?? 'பதிவேற்றத்தில் பிழை')),
      );
    }
  }

  Future<void> _saveProgress() async {
    final taskProv = Provider.of<TaskProvider>(context, listen: false);
    setState(() => _isSubmitting = true);
    final ok = await taskProv.updateMemberTaskProgress(
      taskId: widget.task.id,
      status: _assignmentStatus,
      notes: _progressNotesController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'பணி முன்னேற்றம் புதுப்பிக்கப்பட்டது!'
              : (taskProv.errorMessage ?? 'புதுப்பிக்க முடியவில்லை'),
        ),
      ),
    );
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
    final taskProv = Provider.of<TaskProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;
    final attachments = taskProv.currentTaskAttachments.isNotEmpty
        ? taskProv.currentTaskAttachments
        : widget.task.attachments;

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
              // Task Info Card (with Leader details, Priority, External Link & Attachments)
              PartyGlassCard(
                margin: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'பணி #${widget.task.taskNumber}: ${widget.task.title}',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: partyTheme.primaryColor.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            widget.task.priority.toUpperCase(),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: partyTheme.primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (widget.task.leaderName != null || widget.task.leaderHandle != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        'தலைவர்: ${widget.task.leaderName ?? ''} ${widget.task.leaderHandle != null ? '(@${widget.task.leaderHandle})' : ''}',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.indigo.shade700),
                      ),
                    ],
                    if (widget.task.eventName != null) ...[
                      const SizedBox(height: 4),
                      Text('நிகழ்வு: ${widget.task.eventName}', style: TextStyle(color: Colors.grey.shade700)),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      'காலக்கெடு: ${widget.task.deadline.day}/${widget.task.deadline.month} ${widget.task.deadline.hour}:${widget.task.deadline.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(fontSize: 13, color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                    if (widget.task.externalLink != null && widget.task.externalLink!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: () => _openExternalUrl(widget.task.externalLink!),
                        child: Row(
                          children: [
                            const Icon(Icons.open_in_new_rounded, size: 16, color: Colors.blue),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                widget.task.externalLink!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.blue, decoration: TextDecoration.underline),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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
              const SizedBox(height: 16),

              // Progress Status & Notes Update Card (Phase 4 & 6 - One-Tap Status Update)
              PartyGlassCard(
                margin: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'பணி நிலை (Task Status Update)',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'தலைவர் WhatsApp-ல் அனுப்பிய வீடியோ/பணியை முடித்தவுடன் இங்கே "Completed" என அப்டேட் செய்யவும்.',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final entry in const {
                          'pending': 'Pending',
                          'in_progress': 'In Progress',
                          'submitted': 'Submitted',
                          'completed': 'Completed',
                        }.entries)
                          ChoiceChip(
                            label: Text(entry.value),
                            selected: _assignmentStatus == entry.key,
                            onSelected: (_) => setState(() => _assignmentStatus = entry.key),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _progressNotesController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'பணி குறிப்பு (விருப்பத்தேர்வு / Optional Notes)',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green.shade700,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: _isSubmitting
                            ? null
                            : () {
                                setState(() => _assignmentStatus = 'completed');
                                _saveProgress();
                              },
                        icon: const Icon(Icons.check_circle_outline_rounded, color: Colors.white),
                        label: const Text(
                          'முடிக்கப்பட்டது (Mark as Completed)',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _isUploadingMedia ? null : () => _uploadProofMedia('image'),
                              icon: const Icon(Icons.add_a_photo_outlined, size: 16),
                              label: const Text('படம் (Opt)'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _isUploadingMedia ? null : () => _uploadProofMedia('video'),
                              icon: const Icon(Icons.video_call_outlined, size: 16),
                              label: const Text('வீடியோ (Opt)'),
                            ),
                          ],
                        ),
                        OutlinedButton(
                          onPressed: _isSubmitting ? null : _saveProgress,
                          child: const Text('நிலை சேமி'),
                        ),
                      ],
                    ),
                    if (attachments.isNotEmpty) ...[
                      const Divider(height: 16),
                      const Text('இணைக்கப்பட்ட கோப்புகள்:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: attachments.map((att) {
                          final isVid = att.mediaType == 'video';
                          return ActionChip(
                            avatar: Icon(isVid ? Icons.videocam : Icons.image, size: 16),
                            label: Text('${att.uploaderRole == 'leader' ? 'Leader' : 'Proof'}: ${att.fileName.isNotEmpty ? att.fileName : att.mediaType}'),
                            onPressed: () => _openAttachment(att.filePath),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),

              Text(
                'சமூக ஊடக பதிவுகள் (விருப்பத்தேர்வு / Optional)',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text(
                'பகிர்ந்த பதிவின் இணைப்பு இருந்தால் மட்டும் உள்ளிடலாம் (சுருக்கப்பட்ட bit.ly இணைப்புகள் அனுமதிக்கப்படாது).',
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
