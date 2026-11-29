import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../providers/auth_provider.dart';
import '../../providers/team_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/party_glass_card.dart';
import '../common/public_profile_screen.dart';

class MyTeamScreen extends StatefulWidget {
  const MyTeamScreen({super.key});

  @override
  State<MyTeamScreen> createState() => _MyTeamScreenState();
}

class _MyTeamScreenState extends State<MyTeamScreen> {
  final _inviteHandleController = TextEditingController();

  @override
  void dispose() {
    _inviteHandleController.dispose();
    super.dispose();
  }

  void _regenerateCode() async {
    final teamProv = Provider.of<TeamProvider>(context, listen: false);
    final newCode = await teamProv.regenerateTeamCode();
    if (newCode != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('புதிய அணிக் குறியீடு உருவாக்கப்பட்டது: $newCode (பழைய குறியீடு செயலிழந்தது)')),
      );
    }
  }

  void _showInviteDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('உறுப்பினரை அழைக்க (Invite by Handle)'),
          content: TextField(
            controller: _inviteHandleController,
            decoration: const InputDecoration(
              prefixText: '@',
              hintText: 'karthi_123',
              helperText: 'ஒரே கட்சியைச் சார்ந்த உறுப்பினர்களை மட்டுமே அழைக்க முடியும்',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('ரத்து'),
            ),
            ElevatedButton(
              onPressed: () {
                final handle = _inviteHandleController.text.trim();
                if (handle.isEmpty) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('@$handle-க்கு அழைப்பு அனுப்பப்பட்டது!')),
                );
                Navigator.of(context).pop();
              },
              child: const Text('அழைப்பு அனுப்புக'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final teamProv = Provider.of<TeamProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(loc.text('my_team')),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_add_rounded),
            tooltip: 'உறுப்பினரை அழைக்க',
            onPressed: _showInviteDialog,
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Team Code Card with Regenerate Feature
              PartyGlassCard(
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              loc.text('team_code'),
                              style: const TextStyle(fontSize: 13, color: Colors.grey),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              teamProv.team?.teamCode ?? 'TVK123',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 3,
                                color: partyTheme.primaryColor,
                              ),
                            ),
                          ],
                        ),
                        ElevatedButton.icon(
                          onPressed: _regenerateCode,
                          icon: const Icon(Icons.refresh, size: 18),
                          label: Text(loc.text('regenerate_code'), style: const TextStyle(fontSize: 12)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.grey.shade800,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'குறிப்பு: குறியீட்டை மாற்றினால் பழைய குறியீடு உடனடியாக செயலிழந்துவிடும்.',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),

              // Members List Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Text(
                  'அணி உறுப்பினர்கள் (${teamProv.members.length})',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),

              if (teamProv.members.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32.0),
                  child: Center(child: Text('அணியில் உறுப்பினர்கள் இல்லை')),
                )
              else
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: teamProv.members.length,
                  itemBuilder: (context, index) {
                    final member = teamProv.members[index];

                    return PartyGlassCard(
                      onTap: () {
                        // Open DPDP Compliant Public Profile
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => PublicProfileScreen(handle: member.handle),
                          ),
                        );
                      },
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: partyTheme.primaryColor.withOpacity(0.1),
                            child: Text(
                              member.fullName.substring(0, 1),
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: partyTheme.primaryColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  member.fullName,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                ),
                                Text(
                                  '@${member.handle} &bull; ${member.ward}',
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                ),
                                const SizedBox(height: 6),
                                // Performance rate (weekly)
                                Text(
                                  'வாராந்திர பணி: ${member.weeklyCompleted}/${member.weeklyAssigned} (${member.weeklyCompletionRate.toStringAsFixed(0)}%)',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: member.weeklyCompletionRate >= 70 ? Colors.green : Colors.orange,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (val) {
                              if (val == 'inactive') {
                                teamProv.updateMemberStatus(member.memberId, 'inactive');
                              } else if (val == 'remove') {
                                teamProv.updateMemberStatus(member.memberId, 'removed');
                              }
                            },
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: 'inactive',
                                child: Text('செயலற்றவராக குறிக்க'),
                              ),
                              const PopupMenuItem(
                                value: 'remove',
                                child: Text('அணியிலிருந்து நீக்கு', style: TextStyle(color: Colors.red)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
