import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../providers/team_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/party_glass_card.dart';

class DeputyManagementScreen extends StatefulWidget {
  const DeputyManagementScreen({super.key});

  @override
  State<DeputyManagementScreen> createState() => _DeputyManagementScreenState();
}

class _DeputyManagementScreenState extends State<DeputyManagementScreen> {
  String? _selectedDeputyMemberId;
  DateTimeRange? _leaveDateRange;
  bool _enableLeaveMode = false;

  @override
  void initState() {
    super.initState();
    final teamProv = Provider.of<TeamProvider>(context, listen: false);
    _selectedDeputyMemberId = teamProv.team?.deputyId;
    if (teamProv.team?.deputyActiveFrom != null && teamProv.team?.deputyActiveUntil != null) {
      _enableLeaveMode = true;
      _leaveDateRange = DateTimeRange(
        start: teamProv.team!.deputyActiveFrom!,
        end: teamProv.team!.deputyActiveUntil!,
      );
    }
  }

  void _pickLeaveDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 180)),
      initialDateRange: _leaveDateRange ??
          DateTimeRange(
            start: DateTime.now(),
            end: DateTime.now().add(const Duration(days: 7)),
          ),
    );

    if (picked != null) {
      setState(() {
        _leaveDateRange = picked;
      });
    }
  }

  void _saveDeputy() async {
    final teamProv = Provider.of<TeamProvider>(context, listen: false);

    final success = await teamProv.setDeputyLeader(
      deputyUserId: _selectedDeputyMemberId,
      leaveModeStart: _enableLeaveMode ? _leaveDateRange?.start : null,
      leaveModeEnd: _enableLeaveMode ? _leaveDateRange?.end : null,
    );

    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('துணைத் தலைவர் விவரங்கள் வெற்றிகரமாக சேமிக்கப்பட்டன!')),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final teamProv = Provider.of<TeamProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(loc.text('deputy_leader')),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Permissions Info Box
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.shield_outlined, color: Colors.blue.shade800),
                        const SizedBox(width: 8),
                        Text(
                          'துணைத் தலைவர் அதிகார வரம்புகள்',
                          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blue.shade900),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '&bull; செய்யக்கூடியவை: பணிகளை உருவாக்குதல், உறுப்பினர்களுக்கு ஒதுக்குதல், பதிவுகளுக்கு ஒப்புதல்/நிராகரிப்பு.\n'
                      '&bull; செய்யக்கூடாதவை: உறுப்பினர்களை நீக்குதல், அணிக் குறியீட்டை மாற்றுதல், உறுப்பினர்களின் தொலைபேசி எண் மற்றும் முகவரியைப் பார்த்தல்.\n'
                      '&bull; அனைத்து நடவடிக்கைகளும் தணிக்கை பதிவேட்டில் (Audit Log) தலைவருக்கு காண்பிக்கப்படும்.',
                      style: TextStyle(fontSize: 12, height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Select Deputy from Team Members
              const Text('துணைத் தலைவரை தேர்வு செய்க', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _selectedDeputyMemberId,
                decoration: InputDecoration(
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  hintText: 'உறுப்பினரைத் தேர்வு செய்யவும்',
                ),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('துணைத் தலைவர் யாரும் இல்லை (நீக்கு)'),
                  ),
                  ...teamProv.members.map((m) => DropdownMenuItem(
                    value: m.memberId,
                    child: Text('${m.fullName} (@${m.handle})'),
                  )),
                ],
                onChanged: (val) {
                  setState(() {
                    _selectedDeputyMemberId = val;
                  });
                },
              ),
              const SizedBox(height: 24),

              // Leave Mode
              SwitchListTile(
                value: _enableLeaveMode,
                onChanged: (val) => setState(() => _enableLeaveMode = val),
                title: Text(loc.text('leave_mode'), style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('தலைவர் விடுப்பில் இருக்கும் குறிப்பிட்ட தேதிகளில் மட்டும் அதிகாரம் இயங்கும்.'),
                contentPadding: EdgeInsets.zero,
              ),

              if (_enableLeaveMode) ...[
                const SizedBox(height: 10),
                InkWell(
                  onTap: _pickLeaveDateRange,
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
                          _leaveDateRange != null
                              ? '${_leaveDateRange!.start.day}/${_leaveDateRange!.start.month} முதல் ${_leaveDateRange!.end.day}/${_leaveDateRange!.end.month} வரை'
                              : 'விடுப்பு தேதிகளைத் தேர்வு செய்யவும்',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const Icon(Icons.date_range_rounded),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 36),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: teamProv.isLoading ? null : _saveDeputy,
                  child: teamProv.isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Text(loc.text('save')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
