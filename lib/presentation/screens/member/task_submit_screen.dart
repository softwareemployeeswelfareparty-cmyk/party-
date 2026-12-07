import 'package:flutter/material.dart';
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
  static const List<String> _allSupportedPlatforms = ['instagram', 'facebook', 'x', 'whatsapp'];
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, String?> _errorMessages = {};
  final Set<String> _extraPlatforms = {};
  final Set<String> _submittedPlatforms = {};
  final TextEditingController _progressNotesController = TextEditingController();
  final TextEditingController _referenceUrlController = TextEditingController();
  late String _assignmentStatus;
  bool _whatsappShared = false;
  bool _isSubmitting = false;

  List<String> get _mandatoryPlatforms =>
      widget.task.platforms.map((e) => e.toLowerCase()).where((e) => e.isNotEmpty).toSet().toList();

  @override
  void initState() {
    super.initState();
    final rawStatus = widget.task.assignmentStatus;
    _assignmentStatus = rawStatus == 'submitted' ? 'completed' : rawStatus;
    _progressNotesController.text = widget.task.progressNotes ?? '';
    _referenceUrlController.text = widget.task.referenceUrl ?? '';
    for (final p in _mandatoryPlatforms) {
      if (p != 'whatsapp') {
        _controllers[p] = TextEditingController();
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final taskProv = Provider.of<TaskProvider>(context, listen: false);
      await Future.wait([
        taskProv.fetchTaskAttachments(widget.task.id),
        taskProv.fetchTaskSubmissions(widget.task.id),
      ]);
      if (!mounted) return;
      setState(() {
        for (final sub in taskProv.currentSubmissions) {
          final p = sub.platform.toLowerCase();
          _submittedPlatforms.add(p);
          if (!_mandatoryPlatforms.contains(p)) {
            _extraPlatforms.add(p);
          }
          if (p == 'whatsapp') {
            _whatsappShared = sub.isWhatsappShared || _whatsappShared;
          } else {
            _controllers.putIfAbsent(p, () => TextEditingController());
            if ((sub.postLink ?? '').isNotEmpty && _controllers[p]!.text.isEmpty) {
              _controllers[p]!.text = sub.postLink!;
            }
          }
        }
      });
    });
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _progressNotesController.dispose();
    _referenceUrlController.dispose();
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

  Future<void> _saveProgress({bool markCompleted = false}) async {
    final taskProv = Provider.of<TaskProvider>(context, listen: false);
    final targetStatus = markCompleted ? 'completed' : _assignmentStatus;

    if (targetStatus == 'completed' && _mandatoryPlatforms.isNotEmpty) {
      setState(() => _isSubmitting = true);
      final missing = <String>[];
      for (final p in _mandatoryPlatforms) {
        if (_submittedPlatforms.contains(p)) continue;

        if (p == 'whatsapp') {
          if (_whatsappShared) {
            final res = await taskProv.submitTaskPlatform(
              taskId: widget.task.id,
              platform: p,
              isWhatsappShared: true,
            );
            if (res.isValid) {
              _submittedPlatforms.add(p);
              continue;
            }
          }
          missing.add(p);
        } else {
          final link = _controllers[p]?.text.trim() ?? '';
          if (link.isNotEmpty) {
            final res = await taskProv.submitTaskPlatform(
              taskId: widget.task.id,
              platform: p,
              postLink: link,
              isWhatsappShared: false,
            );
            if (res.isValid) {
              _submittedPlatforms.add(p);
              _errorMessages[p] = null;
              continue;
            } else {
              _errorMessages[p] = res.errorMessageTa ?? res.errorMessageEn;
            }
          }
          missing.add(p);
        }
      }

      if (missing.isNotEmpty) {
        if (!mounted) return;
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'கட்டாய தளங்களின் லிங்கை முதலில் சமர்ப்பிக்கவும்: ${missing.map((e) => e.toUpperCase()).join(', ')}',
            ),
            backgroundColor: Colors.red.shade700,
          ),
        );
        return;
      }
    }

    setState(() {
      _assignmentStatus = targetStatus;
      _isSubmitting = true;
    });
    final ok = await taskProv.updateMemberTaskProgress(
      taskId: widget.task.id,
      status: targetStatus,
      notes: _progressNotesController.text.trim(),
      referenceUrl: _referenceUrlController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'பணி நிலை புதுப்பிக்கப்பட்டது!'
              : (taskProv.errorMessage ?? 'புதுப்பிக்க முடியவில்லை'),
        ),
      ),
    );
  }

  Future<void> _submitPlatform(String platform) async {
    final p = platform.toLowerCase();
    final taskProv = Provider.of<TaskProvider>(context, listen: false);
    setState(() {
      _errorMessages[p] = null;
      _isSubmitting = true;
    });

    final link = _controllers[p]?.text.trim();
    final res = await taskProv.submitTaskPlatform(
      taskId: widget.task.id,
      platform: p,
      postLink: link,
      isWhatsappShared: _whatsappShared,
    );

    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
    });

    if (res.isValid) {
      setState(() {
        _submittedPlatforms.add(p);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${p.toUpperCase()} பதிவு வெற்றிகரமாக சமர்ப்பிக்கப்பட்டது!')),
      );
    } else {
      setState(() {
        _errorMessages[p] = res.errorMessageTa ?? res.errorMessageEn;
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
                          'pending': 'Not Started',
                          'in_progress': 'In Progress',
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
                        labelText: 'புதுப்பிப்பு செய்தி (Update Message)',
                        hintText: 'பணி குறிப்பு / முன்னேற்றத் தகவல்',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _referenceUrlController,
                      keyboardType: TextInputType.url,
                      decoration: InputDecoration(
                        labelText: 'குறிப்பு இணைப்பு (Reference URL - Optional)',
                        hintText: 'https://...',
                        prefixIcon: const Icon(Icons.link_rounded),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green.shade700,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            onPressed: _isSubmitting ? null : () => _saveProgress(markCompleted: true),
                            icon: const Icon(Icons.check_circle_outline_rounded, color: Colors.white),
                            label: const Text(
                              'முடிக்கப்பட்டது (Completed)',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: _isSubmitting ? null : _saveProgress,
                          child: const Text('சேமி'),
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

              const Text(
                'சமூக ஊடக பதிவுகள் (Platforms)',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                _mandatoryPlatforms.isNotEmpty
                    ? '🔒 "கட்டாயம்" எனக் குறிக்கப்பட்ட தளங்களின் இணைப்பைச் சமர்ப்பித்தால் மட்டுமே பணி "Completed" ஆகும். கூடுதல் தளங்களையும் சேர்க்கலாம்.'
                    : 'பகிர்ந்த பதிவின் இணைப்பு இருந்தால் உள்ளிடலாம் (சுருக்கப்பட்ட bit.ly இணைப்புகள் அனுமதிக்கப்படாது).',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 16),

              // Mandatory + Added Extra Platforms Inputs
              ...[
                ..._mandatoryPlatforms,
                ..._extraPlatforms.where((e) => !_mandatoryPlatforms.contains(e)),
              ].map((platform) {
                final isWhatsapp = (platform == 'whatsapp');
                final isMandatory = _mandatoryPlatforms.contains(platform);
                final isSubmitted = _submittedPlatforms.contains(platform);

                return PartyGlassCard(
                  margin: const EdgeInsets.only(bottom: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(_getPlatformIcon(platform), color: _getPlatformColor(platform)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              platform.toUpperCase(),
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: isSubmitted
                                  ? Colors.green.shade50
                                  : isMandatory
                                      ? Colors.red.shade50
                                      : Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSubmitted
                                    ? Colors.green.shade300
                                    : isMandatory
                                        ? Colors.red.shade300
                                        : Colors.blue.shade200,
                              ),
                            ),
                            child: Text(
                              isSubmitted
                                  ? 'சமர்ப்பிக்கப்பட்டது ✓'
                                  : isMandatory
                                      ? '🔒 கட்டாயம் (Required)'
                                      : 'கூடுதல் (Optional)',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isSubmitted
                                    ? Colors.green.shade800
                                    : isMandatory
                                        ? Colors.red.shade800
                                        : Colors.blue.shade800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      if (isWhatsapp) ...[
                        Material(
                          color: Colors.transparent,
                          child: CheckboxListTile(
                            value: _whatsappShared,
                            onChanged: (val) => setState(() => _whatsappShared = val ?? false),
                            title: Text(loc.text('whatsapp_shared_tick'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                            subtitle: const Text('நம்பகத்தன்மை அடிப்படையில் அமைந்தது'),
                            controlAffinity: ListTileControlAffinity.leading,
                            contentPadding: EdgeInsets.zero,
                          ),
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
              // Extra Optional Platforms Picker
              Builder(
                builder: (context) {
                  final shown = {..._mandatoryPlatforms, ..._extraPlatforms};
                  final remaining = _allSupportedPlatforms.where((p) => !shown.contains(p)).toList();
                  if (remaining.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      const Text(
                        'கூடுதல் தளம் சேர்க்க (Add Extra Platform - Optional)',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: remaining.map((p) {
                          return ActionChip(
                            avatar: Icon(_getPlatformIcon(p), size: 16, color: _getPlatformColor(p)),
                            label: Text('+ ${p.toUpperCase()}'),
                            onPressed: () {
                              setState(() {
                                _extraPlatforms.add(p);
                                if (p != 'whatsapp') {
                                  _controllers.putIfAbsent(p, () => TextEditingController());
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                    ],
                  );
                },
              ),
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
