import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../providers/auth_provider.dart';
import '../../providers/task_provider.dart';
import '../../providers/team_provider.dart';
import '../../providers/theme_provider.dart';

class TaskCreateScreen extends StatefulWidget {
  const TaskCreateScreen({super.key});

  @override
  State<TaskCreateScreen> createState() => _TaskCreateScreenState();
}

class _TaskCreateScreenState extends State<TaskCreateScreen> {
  final _titleController = TextEditingController();
  final _eventController = TextEditingController();
  final _notesController = TextEditingController();
  final _templateNameController = TextEditingController();

  DateTime _deadline = DateTime.now().add(const Duration(days: 1, hours: 2));
  final Set<String> _selectedPlatforms = {'instagram', 'facebook', 'x', 'whatsapp'};
  final Set<String> _selectedMemberIds = {};
  bool _selectAllMembers = true;
  bool _saveAsTemplate = false;
  List<int> _remindersConfig = [24, 2]; // 24 hours & 2 hours before deadline

  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    final teamProv = Provider.of<TeamProvider>(context, listen: false);
    // Select all members by default
    _selectedMemberIds.addAll(teamProv.members.map((m) => m.memberId));
  }

  @override
  void dispose() {
    _titleController.dispose();
    _eventController.dispose();
    _notesController.dispose();
    _templateNameController.dispose();
    super.dispose();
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

    final taskId = await taskProv.createTask(
      teamId: teamId,
      title: _titleController.text.trim(),
      eventName: _eventController.text.trim().isNotEmpty ? _eventController.text.trim() : null,
      deadline: _deadline,
      platforms: _selectedPlatforms.toList(),
      notes: _notesController.text.trim().isNotEmpty ? _notesController.text.trim() : null,
      assignedMemberIds: _selectedMemberIds.toList(),
      saveAsTemplate: _saveAsTemplate,
      templateName: _templateNameController.text.trim().isNotEmpty ? _templateNameController.text.trim() : null,
      remindersConfig: _remindersConfig,
    );

    if (taskId != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('பணி வெற்றிகரமாக உருவாக்கப்பட்டு உறுப்பினர்களுக்கு ஒதுக்கப்பட்டது!')),
      );
      Navigator.of(context).pop();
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
                    hintText: 'பணியாளர்கள் பின்பற்ற வேண்டிய வழிகாட்டுதல்கள் (ஊடகங்கள் WhatsApp வழியாக பகிரப்படும்)',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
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

                // Member Assignment Checklist with Select All
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'பணியாளர் ஒதுக்கீடு (${_selectedMemberIds.length}/${teamProv.members.length})',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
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
                const SizedBox(height: 4),

                if (teamProv.members.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Text('அணியில் உறுப்பினர்கள் இல்லை. உறுப்பினர்களை இணைக்கவும்.'),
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
                              if (val == true) {
                                _selectedMemberIds.add(member.memberId);
                              } else {
                                _selectedMemberIds.remove(member.memberId);
                              }
                            });
                          },
                          title: Text(member.fullName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          subtitle: Text('@${member.handle} &bull; ${member.partyPosition}', style: const TextStyle(fontSize: 12)),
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
