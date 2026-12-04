import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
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
  bool _isSendingInvite = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshTeam();
    });
  }

  Future<void> _refreshTeam() async {
    final teamProv = Provider.of<TeamProvider>(context, listen: false);
    if (teamProv.team == null) {
      await teamProv.ensureAndLoadLeaderTeam();
    } else {
      await teamProv.loadTeamData(teamProv.team!.id);
      await teamProv.fetchInvitesAndRequests();
    }
  }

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
    _inviteHandleController.clear();
    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('உறுப்பினரை அழைக்க (Invite by Handle)'),
              content: TextField(
                controller: _inviteHandleController,
                autofocus: true,
                decoration: const InputDecoration(
                  prefixText: '@',
                  hintText: 'karthi_123',
                  helperText: 'ஒரே கட்சியைச் சார்ந்த உறுப்பினர்களை மட்டுமே அழைக்க முடியும்',
                  helperMaxLines: 2,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: _isSendingInvite ? null : () => Navigator.of(dialogContext).pop(),
                  child: const Text('ரத்து'),
                ),
                ElevatedButton(
                  onPressed: _isSendingInvite
                      ? null
                      : () async {
                          final handle = _inviteHandleController.text.trim().replaceAll('@', '');
                          if (handle.isEmpty) return;

                          setDialogState(() => _isSendingInvite = true);
                          final teamProv = Provider.of<TeamProvider>(this.context, listen: false);
                          final ok = await teamProv.sendTeamInvite(handle);
                          setDialogState(() => _isSendingInvite = false);

                          if (!mounted) return;
                          Navigator.of(dialogContext).pop();

                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? '@$handle-க்கு அழைப்பு அனுப்பப்பட்டது! அவர் ஏற்றவுடன் அணியில் சேர்வார்.'
                                    : (teamProv.errorMessage ?? 'அழைப்பு அனுப்ப முடியவில்லை.'),
                              ),
                              backgroundColor: ok ? Colors.green.shade700 : Colors.red.shade700,
                            ),
                          );
                        },
                  child: _isSendingInvite
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('அழைப்பு அனுப்புக'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _respondRequest(String requestId, String action, String label) async {
    final teamProv = Provider.of<TeamProvider>(context, listen: false);
    final ok = await teamProv.respondToInviteOrRequest(
      requestId: requestId,
      action: action,
      isLeader: true,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? label : (teamProv.errorMessage ?? 'செயல்பாட்டில் பிழை ஏற்பட்டது.'),
        ),
        backgroundColor: ok ? Colors.green.shade700 : Colors.red.shade700,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final teamProv = Provider.of<TeamProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;

    final joinRequests = teamProv.incomingRequests;
    final sentInvites = teamProv.outgoingRequests;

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
        child: RefreshIndicator(
          onRefresh: _refreshTeam,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Team Code Card with Copy & Regenerate Feature
                PartyGlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (teamProv.team != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: Text(
                            teamProv.team!.teamName,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                        ),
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
                              Row(
                                children: [
                                  Text(
                                    teamProv.team?.teamCode ?? '------',
                                    style: TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 3,
                                      color: partyTheme.primaryColor,
                                    ),
                                  ),
                                  if (teamProv.team != null)
                                    IconButton(
                                      icon: const Icon(Icons.copy_rounded, size: 18),
                                      tooltip: 'குறியீட்டை நகலெடு',
                                      onPressed: () {
                                        Clipboard.setData(ClipboardData(text: teamProv.team!.teamCode));
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text('அணிக் குறியீடு நகலெடுக்கப்பட்டது: ${teamProv.team!.teamCode}')),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                          ElevatedButton.icon(
                            onPressed: teamProv.team == null ? null : _regenerateCode,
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
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _showInviteDialog,
                          icon: const Icon(Icons.person_add_alt_1_rounded),
                          label: const Text('@handle மூலம் உறுப்பினரை அழைக்க'),
                        ),
                      ),
                    ],
                  ),
                ),

                // Incoming Join Requests from Members
                if (joinRequests.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                    child: Text(
                      'சேர்க்கைக் கோரிக்கைகள் (${joinRequests.length})',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                  ),
                  ...joinRequests.map((req) {
                    final name = (req['sender_name'] ?? 'உறுப்பினர்').toString();
                    final handle = (req['sender_handle'] ?? '').toString();
                    final position = (req['sender_position'] ?? '').toString();
                    return PartyGlassCard(
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: Colors.orange.withOpacity(0.15),
                            child: Text(
                              name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'M',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                Text('@$handle${position.isNotEmpty ? ' • $position' : ''}',
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, color: Colors.red),
                            tooltip: 'நிராகரி',
                            onPressed: () => _respondRequest(req['id'], 'rejected', 'கோரிக்கை நிராகரிக்கப்பட்டது'),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green.shade700,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            ),
                            onPressed: () => _respondRequest(req['id'], 'accepted', '@$handle அணியில் சேர்க்கப்பட்டார்!'),
                            child: const Text('ஏற்கவும்', style: TextStyle(fontSize: 12, color: Colors.white)),
                          ),
                        ],
                      ),
                    );
                  }),
                ],

                // Outgoing Pending Invites Sent by Leader
                if (sentInvites.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                    child: Text(
                      'அனுப்பப்பட்ட அழைப்புகள் (${sentInvites.length})',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  ...sentInvites.map((inv) {
                    final name = (inv['recipient_name'] ?? 'உறுப்பினர்').toString();
                    final handle = (inv['recipient_handle'] ?? '').toString();
                    return PartyGlassCard(
                      child: Row(
                        children: [
                          const Icon(Icons.hourglass_top_rounded, color: Colors.amber, size: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('$name (@$handle)', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                                const Text('உறுப்பினர் ஏற்புக்காகக் காத்திருக்கிறது',
                                    style: TextStyle(fontSize: 11, color: Colors.grey)),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => _respondRequest(inv['id'], 'cancelled', 'அழைப்பு ரத்து செய்யப்பட்டது'),
                            child: const Text('ரத்து', style: TextStyle(color: Colors.red)),
                          ),
                        ],
                      ),
                    );
                  }),
                ],

                // Members List Header
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: Text(
                    'அணி உறுப்பினர்கள் (${teamProv.members.length})',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),

                if (teamProv.isLoading)
                  const Padding(
                    padding: EdgeInsets.all(24.0),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (teamProv.members.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32.0),
                    child: Center(
                      child: Text(
                        'அணியில் உறுப்பினர்கள் இல்லை.\nமேலே உள்ள "@handle மூலம் அழைக்க" பொத்தானை அழுத்தி அழைப்பு அனுப்பவும்.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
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
                                member.fullName.isNotEmpty ? member.fullName.substring(0, 1) : 'M',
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
                                    '@${member.handle} • ${member.ward}',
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
      ),
    );
  }
}
