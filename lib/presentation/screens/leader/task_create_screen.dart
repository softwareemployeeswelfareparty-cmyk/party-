import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/utils/task_share_helper.dart';
import '../../providers/auth_provider.dart';
import '../../providers/task_provider.dart';
import '../../providers/team_provider.dart';
import '../../providers/theme_provider.dart';
import 'my_team_screen.dart';

class TaskCreateScreen extends StatefulWidget {
  const TaskCreateScreen({super.key});

  @override
  State<TaskCreateScreen> createState() => _TaskCreateScreenState();
}

class _TaskCreateScreenState extends State<TaskCreateScreen> {
  final _titleController = TextEditingController();
  final _eventController = TextEditingController();
  final _notesController = TextEditingController();
  final _externalLinkController = TextEditingController();
  final _templateNameController = TextEditingController();

  DateTime _deadline = DateTime.now().add(const Duration(days: 1, hours: 2));
  String _priority = 'medium';
  final Set<String> _selectedPlatforms = {'instagram', 'facebook', 'x', 'whatsapp'};
  final Set<String> _selectedMemberIds = {};
  final List<Map<String, dynamic>> _pendingFiles = [];
  final ImagePicker _picker = ImagePicker();
  bool _userEditedSelection = false;
  bool _saveAsTemplate = false;
  List<int> _remindersConfig = [24, 2]; // 24 hours & 2 hours before deadline

  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    final teamProv = Provider.of<TeamProvider>(context, listen: false);
    if (teamProv.members.isNotEmpty) {
      _selectedMemberIds.addAll(teamProv.members.map((m) => m.memberId));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reloadTeamMembers();
    });
  }

  Future<void> _reloadTeamMembers() async {
    final tProv = Provider.of<TeamProvider>(context, listen: false);
    final taskProv = Provider.of<TaskProvider>(context, listen: false);
    final teamId = await tProv.ensureAndLoadLeaderTeam();
    if (teamId != null) {
      await taskProv.fetchTemplates(teamId);
    }
    if (mounted && !_userEditedSelection && tProv.members.isNotEmpty) {
      setState(() {
        _selectedMemberIds.addAll(tProv.members.map((m) => m.memberId));
      });
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _eventController.dispose();
    _notesController.dispose();
    _externalLinkController.dispose();
    _templateNameController.dispose();
    super.dispose();
  }

  Future<void> _pickAttachment(String mediaType) async {
    try {
      XFile? picked;
      if (mediaType == 'image') {
        picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
      } else {
        picked = await _picker.pickVideo(source: ImageSource.gallery);
      }
      if (picked != null && mounted) {
        setState(() {
          _pendingFiles.add({
            'file': File(picked!.path),
            'mediaType': mediaType,
            'name': picked.name,
          });
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('கோப்பு தேர்வில் பிழை: $e')),
        );
      }
    }
  }

  void _pickDeadline() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _deadline,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (pickedDate != null && mounted) {
      final pickedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(_deadline),
      );

      if (pickedTime != null && mounted) {
        setState(() {
          _deadline = DateTime(
            pickedDate.year,
            pickedDate.month,
            pickedDate.day,
            pickedTime.hour,
            pickedTime.minute,
          );
        });
      }
    }
  }

  void _submitTask() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedPlatforms.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('குறைந்தது ஒரு சமூக ஊடக தளத்தையாவது தேர்வு செய்க')),
      );
      return;
    }
    if (_selectedMemberIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('பணியை ஒதுக்க குறைந்தது ஒரு உறுப்பினரையாவது தேர்வு செய்க')),
      );
      return;
    }

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final teamProv = Provider.of<TeamProvider>(context, listen: false);
    final taskProv = Provider.of<TaskProvider>(context, listen: false);
    final teamId = teamProv.team?.id ?? await teamProv.ensureAndLoadLeaderTeam() ?? auth.userProfile?.id ?? '';

    final createdTask = await taskProv.createTask(
      teamId: teamId,
      title: _titleController.text.trim(),
      eventName: _eventController.text.trim().isNotEmpty ? _eventController.text.trim() : null,
      deadline: _deadline,
      platforms: _selectedPlatforms.toList(),
      notes: _notesController.text.trim().isNotEmpty ? _notesController.text.trim() : null,
      priority: _priority,
      externalLink: _externalLinkController.text.trim().isNotEmpty ? _externalLinkController.text.trim() : null,
      assignedMemberIds: _selectedMemberIds.toList(),
      pendingFiles: _pendingFiles,
      saveAsTemplate: _saveAsTemplate,
      templateName: _templateNameController.text.trim().isNotEmpty ? _templateNameController.text.trim() : null,
      remindersConfig: _remindersConfig,
    );

    if (createdTask != null && mounted) {
      await taskProv.fetchTasks(teamId: teamId, isLeader: true);
      if (!mounted) return;

      final selectedNames = teamProv.members
          .where((m) => _selectedMemberIds.contains(m.memberId))
          .map((m) => '${m.fullName} (@${m.handle})')
          .toList();

      final shareMsg = TaskShareHelper.buildWhatsAppMessage(
        taskId: createdTask.id,
        shareToken: createdTask.shareToken,
        title: _titleController.text.trim(),
        eventName: _eventController.text.trim(),
        deadline: _deadline,
        platforms: _selectedPlatforms.toList(),
        notes: _notesController.text.trim(),
        externalLink: createdTask.externalLink,
        priority: createdTask.priority,
        assignedNames: selectedNames,
      );

      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green),
              SizedBox(width: 8),
              Expanded(child: Text('பணி உருவாக்கப்பட்டது!', style: TextStyle(fontSize: 17))),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${selectedNames.length} உறுப்பினர்களுக்கு பணி ஒதுக்கப்பட்டது.',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'இப்போது இந்தப் பணியையும் இணைப்பையும் WhatsApp-ல் பகிரலாம். உறுப்பினர்கள் பதிவிட்ட பின் செயலியில் தங்கள் லிங்கை அப்டேட் செய்வார்கள்.',
                style: TextStyle(fontSize: 13, color: Colors.black87),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => TaskShareHelper.copyMessage(ctx, shareMsg),
              child: const Text('நகலெடு (Copy)'),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).pop();
              },
              child: const Text('மூடு'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade700),
              onPressed: () async {
                await TaskShareHelper.openWhatsAppShare(ctx, shareMsg);
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (mounted) Navigator.of(context).pop();
              },
              icon: const Icon(Icons.share, color: Colors.white, size: 18),
              label: const Text('WhatsApp பகிர்', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(taskProv.errorMessage ?? 'பணி உருவாக்க முடியவில்லை. மீண்டும் முயற்சிக்கவும்.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final teamProv = Provider.of<TeamProvider>(context);
    final taskProv = Provider.of<TaskProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(loc.text('create_task')),
        actions: [
          IconButton(
            icon: const Icon(Icons.bookmark_border),
            tooltip: loc.text('use_template'),
            onPressed: () => _showTemplatesDialog(taskProv),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Task Title
                Text(loc.text('task_title'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _titleController,
                  decoration: InputDecoration(
                    hintText: 'எ.கா: மாநாட்டு பிரச்சார வீடியோ பதிவு',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'தலைப்பு தேவை' : null,
                ),
                const SizedBox(height: 16),

                // Event Name (Optional)
                const Text('நிகழ்வு பெயர் (விருப்பத்தேர்வு)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _eventController,
                  decoration: InputDecoration(
                    hintText: 'எ.கா: பொதுக்கூட்டம் 2026',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 16),

                // Deadline Picker
                Text(loc.text('deadline'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 6),
                InkWell(
                  onTap: _pickDeadline,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade400),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${_deadline.day}/${_deadline.month}/${_deadline.year}  ${_deadline.hour.toString().padLeft(2, '0')}:${_deadline.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const Icon(Icons.calendar_today_rounded),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Platforms Selection
                Text(loc.text('select_platforms'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildPlatformChip('Instagram', 'instagram', Icons.camera_alt),
                    _buildPlatformChip('Facebook', 'facebook', Icons.facebook),
                    _buildPlatformChip('YouTube', 'youtube', Icons.play_circle_fill),
                    _buildPlatformChip('X (Twitter)', 'x', Icons.alternate_email),
                    _buildPlatformChip('WhatsApp Status', 'whatsapp', Icons.chat),
                  ],
                ),
                const SizedBox(height: 20),

                // Notes / Guidelines
                Text(loc.text('task_notes'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _notesController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'பணியாளர்கள் பின்பற்ற வேண்டிய வழிகாட்டுதல்கள்',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 16),

                // Priority Selection (Phase 3)
                const Text('முன்னுரிமை (Priority)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final entry in const {
                      'low': 'குறைவு (Low)',
                      'medium': 'நடுத்தரம் (Medium)',
                      'high': 'அதிகம் (High)',
                      'urgent': 'அவசரம் (Urgent)',
                    }.entries)
                      ChoiceChip(
                        label: Text(entry.value),
                        selected: _priority == entry.key,
                        onSelected: (_) => setState(() => _priority = entry.key),
                      ),
                  ],
                ),
                const SizedBox(height: 16),

                // External Reference Link (Phase 3)
                const Text('பணி / குறிப்பு இணைப்பு (Task Reference Link)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _externalLinkController,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    hintText: 'https://... (விருப்பத்தேர்வு)',
                    prefixIcon: const Icon(Icons.link_rounded),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 16),

                // Media Attachments (Phase 3 & 7 - Optional; Leader can also send videos manually on WhatsApp)
                const Text('படம் / வீடியோ இணைப்பு (விருப்பத்தேர்வு — WhatsApp-லும் அனுப்பலாம்)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _pickAttachment('image'),
                      icon: const Icon(Icons.image_outlined, size: 18),
                      label: const Text('படம் சேர் (Image)'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () => _pickAttachment('video'),
                      icon: const Icon(Icons.videocam_outlined, size: 18),
                      label: const Text('வீடியோ சேர் (Video)'),
                    ),
                  ],
                ),
                if (_pendingFiles.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: List.generate(_pendingFiles.length, (i) {
                      final f = _pendingFiles[i];
                      final isVid = f['mediaType'] == 'video';
                      return Chip(
                        avatar: Icon(isVid ? Icons.videocam : Icons.image, size: 16),
                        label: Text(
                          f['name']?.toString() ?? 'Attachment ${i + 1}',
                          overflow: TextOverflow.ellipsis,
                        ),
                        onDeleted: () => setState(() => _pendingFiles.removeAt(i)),
                      );
                    }),
                  ),
                ],
                const SizedBox(height: 20),

                // Reminders Config (24h and 2h before deadline)
                const Text('நினைவூட்டல் நேரங்கள் (Reminders)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    FilterChip(
                      label: const Text('24 மணிநேரத்திற்கு முன் (24h)'),
                      selected: _remindersConfig.contains(24),
                      onSelected: (val) {
                        setState(() {
                          if (val) {
                            _remindersConfig.add(24);
                          } else {
                            _remindersConfig.remove(24);
                          }
                        });
                      },
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('2 மணிநேரத்திற்கு முன் (2h)'),
                      selected: _remindersConfig.contains(2),
                      onSelected: (val) {
                        setState(() {
                          if (val) {
                            _remindersConfig.add(2);
                          } else {
                            _remindersConfig.remove(2);
                          }
                        });
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Member Assignment Checklist with Select All & Refresh
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Text(
                          'பணியாளர் ஒதுக்கீடு (${_selectedMemberIds.length}/${teamProv.members.length})',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        IconButton(
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          tooltip: 'உறுப்பினர்களைப் புதுப்பி',
                          onPressed: _reloadTeamMembers,
                        ),
                      ],
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _userEditedSelection = true;
                          if (_selectedMemberIds.length == teamProv.members.length) {
                            _selectedMemberIds.clear();
                          } else {
                            _selectedMemberIds.addAll(teamProv.members.map((m) => m.memberId));
                          }
                        });
                      },
                      child: Text(
                        _selectedMemberIds.length == teamProv.members.length
                            ? 'அனைத்தும் நீக்கு'
                            : loc.text('select_all'),
                      ),
                    ),
                  ],
                ),
                if (teamProv.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: Text(
                      teamProv.errorMessage!,
                      style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                    ),
                  ),
                const SizedBox(height: 4),

                if (teamProv.groups.isNotEmpty) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: teamProv.groups.map((grp) {
                        final grpId = grp['id'] as String;
                        final grpMemberIds = teamProv.members
                            .where((m) => m.groupId == grpId)
                            .map((m) => m.memberId)
                            .toList();
                        final allGrpSelected = grpMemberIds.isNotEmpty &&
                            grpMemberIds.every((id) => _selectedMemberIds.contains(id));
                        return Padding(
                          padding: const EdgeInsets.only(right: 8.0, bottom: 8.0),
                          child: FilterChip(
                            label: Text('${grp['name']} (${grpMemberIds.length})'),
                            selected: allGrpSelected,
                            onSelected: (val) {
                              setState(() {
                                if (val) {
                                  _selectedMemberIds.addAll(grpMemberIds);
                                } else {
                                  _selectedMemberIds.removeAll(grpMemberIds);
                                }
                              });
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],

                if (teamProv.members.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16.0),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.amber.shade200),
                    ),
                    child: Column(
                      children: [
                        if (teamProv.isLoading)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 10),
                            child: CircularProgressIndicator(),
                          )
                        else ...[
                          const Text(
                            'பணி ஒதுக்க அணியில் இன்னும் செயலில் உள்ள உறுப்பினர்கள் இல்லை.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          if (teamProv.incomingRequests.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            ...teamProv.incomingRequests.map((req) {
                              final handle = (req['sender_handle'] ?? '').toString();
                              final name = (req['sender_name'] ?? '').toString();
                              return Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.orange.shade200),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text('$name (@$handle) சேரக் கோரியுள்ளார்',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                    ),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.green.shade700,
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      ),
                                      onPressed: () async {
                                        await teamProv.respondToInviteOrRequest(
                                          requestId: req['id'],
                                          action: 'accepted',
                                          isLeader: true,
                                        );
                                        if (mounted) {
                                          setState(() {
                                            _selectedMemberIds.addAll(teamProv.members.map((m) => m.memberId));
                                          });
                                        }
                                      },
                                      child: const Text('ஏற்கவும்', style: TextStyle(fontSize: 11, color: Colors.white)),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                          if (teamProv.outgoingRequests.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              'அழைப்பு நிலுவையில் உள்ளவர்கள்: ${teamProv.outgoingRequests.map((e) => '@${e['recipient_handle']}').join(', ')}\n(அவர்கள் தங்கள் போனில் "ஏற்கவும்" தட்டியதும் இங்கே தோன்றுவார்கள்)',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12, color: Colors.orange.shade900),
                            ),
                          ],
                        ],
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const MyTeamScreen()),
                            );
                            if (mounted) {
                              await _reloadTeamMembers();
                            }
                          },
                          icon: const Icon(Icons.group_add_rounded),
                          label: const Text('எனது அணி / உறுப்பினர் சேர்க்க'),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: teamProv.members.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final member = teamProv.members[index];
                        final isSelected = _selectedMemberIds.contains(member.memberId);

                        return CheckboxListTile(
                          value: isSelected,
                          onChanged: (val) {
                            setState(() {
                              _userEditedSelection = true;
                              if (val == true) {
                                _selectedMemberIds.add(member.memberId);
                              } else {
                                _selectedMemberIds.remove(member.memberId);
                              }
                            });
                          },
                          title: Text(member.fullName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          subtitle: Text('@${member.handle} • ${member.partyPosition}', style: const TextStyle(fontSize: 12)),
                          controlAffinity: ListTileControlAffinity.trailing,
                        );
                      },
                    ),
                  ),

                const SizedBox(height: 20),

                // Save as Template checkbox
                SwitchListTile(
                  value: _saveAsTemplate,
                  onChanged: (val) => setState(() => _saveAsTemplate = val),
                  title: Text(loc.text('save_as_template'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: const Text('அடுத்தமுறை எளிதாக மீண்டும் பயன்படுத்த'),
                  contentPadding: EdgeInsets.zero,
                ),

                if (_saveAsTemplate) ...[
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _templateNameController,
                    decoration: InputDecoration(
                      hintText: 'டெம்ப்ளேட் பெயர்',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],

                const SizedBox(height: 32),

                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: taskProv.isLoading ? null : _submitTask,
                    child: taskProv.isLoading
                        ? const CircularProgressIndicator(color: Colors.white)
                        : Text(loc.text('create_task')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlatformChip(String label, String key, IconData icon) {
    final isSelected = _selectedPlatforms.contains(key);
    final theme = Theme.of(context);

    return FilterChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: isSelected ? Colors.white : Colors.black87),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: isSelected ? Colors.white : Colors.black87)),
        ],
      ),
      selected: isSelected,
      selectedColor: theme.primaryColor,
      checkmarkColor: Colors.white,
      onSelected: (val) {
        setState(() {
          if (val) {
            _selectedPlatforms.add(key);
          } else {
            _selectedPlatforms.remove(key);
          }
        });
      },
    );
  }

  void _showTemplatesDialog(TaskProvider taskProv) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('சேமிக்கப்பட்ட டெம்ப்ளேட்டுகள்', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              if (taskProv.templates.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24.0),
                  child: Center(child: Text('டெம்ப்ளேட்டுகள் எதுவும் இல்லை')),
                )
              else
                ...taskProv.templates.map((tpl) => ListTile(
                  title: Text(tpl.templateName ?? tpl.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(tpl.title),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () {
                    setState(() {
                      _titleController.text = tpl.title;
                      _eventController.text = tpl.eventName ?? '';
                      _notesController.text = tpl.notes ?? '';
                      _selectedPlatforms.clear();
                      _selectedPlatforms.addAll(tpl.platforms);
                    });
                    Navigator.of(context).pop();
                  },
                )),
            ],
          ),
        );
      },
    );
  }
}
