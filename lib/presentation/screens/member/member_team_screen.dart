import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/team_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/party_glass_card.dart';

class MemberTeamScreen extends StatefulWidget {
  const MemberTeamScreen({super.key});

  @override
  State<MemberTeamScreen> createState() => _MemberTeamScreenState();
}

class _MemberTeamScreenState extends State<MemberTeamScreen> {
  final _targetController = TextEditingController();
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<TeamProvider>(context, listen: false).loadMemberTeamState();
    });
  }

  @override
  void dispose() {
    _targetController.dispose();
    super.dispose();
  }

  Future<void> _sendJoinRequest() async {
    final target = _targetController.text.trim();
    if (target.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('தலைவரின் @handle அல்லது அணிக் குறியீட்டை (Team Code) உள்ளிடவும்')),
      );
      return;
    }

    setState(() => _isSending = true);
    final teamProv = Provider.of<TeamProvider>(context, listen: false);
    final ok = await teamProv.requestJoinTeam(target);
    if (!mounted) return;
    setState(() => _isSending = false);

    if (ok) {
      _targetController.clear();
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'அணியில் சேரக் கோரிக்கை வெற்றிகரமாக அனுப்பப்பட்டது!'
              : (teamProv.errorMessage ?? 'கோரிக்கை அனுப்ப முடியவில்லை.'),
        ),
        backgroundColor: ok ? Colors.green.shade700 : Colors.red.shade700,
      ),
    );
  }

  Future<void> _respond(String requestId, String action, String msg) async {
    final teamProv = Provider.of<TeamProvider>(context, listen: false);
    final ok = await teamProv.respondToInviteOrRequest(
      requestId: requestId,
      action: action,
      isLeader: false,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? msg : (teamProv.errorMessage ?? 'செயல்பாட்டில் பிழை ஏற்பட்டது.')),
        backgroundColor: ok ? Colors.green.shade700 : Colors.red.shade700,
      ),
    );
  }

  Future<void> _confirmLeaveTeam() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('அணியிலிருந்து வெளியேறவா?'),
        content: const Text('நீங்கள் எப்போது வேண்டுமானாலும் இந்த அணியிலிருந்து வெளியேறலாம்.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('ரத்து')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('வெளியேறு', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      final teamProv = Provider.of<TeamProvider>(context, listen: false);
      final ok = await teamProv.leaveCurrentTeam();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? 'அணியிலிருந்து வெளியேறிவிட்டீர்கள்.' : (teamProv.errorMessage ?? 'பிழை ஏற்பட்டது.')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final teamProv = Provider.of<TeamProvider>(context);
    final partyTheme = Provider.of<ThemeProvider>(context).currentPartyTheme;

    final currentTeam = teamProv.memberCurrentTeam;
    final incomingInvites = teamProv.incomingRequests;
    final outgoingRequests = teamProv.outgoingRequests;
    final history = teamProv.connectionHistory;

    return Scaffold(
      appBar: AppBar(
        title: const Text('எனது அணி & அழைப்புகள்'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => teamProv.loadMemberTeamState(),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 0. My Handle Identity
                if (auth.userProfile != null)
                  PartyGlassCard(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('உங்கள் ஹேண்டில் (My Handle)', style: TextStyle(fontSize: 12, color: Colors.grey)),
                            const SizedBox(height: 2),
                            Text(
                              '@${auth.userProfile!.handle}',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: partyTheme.primaryColor),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy_rounded),
                          tooltip: 'ஹேண்டில் நகலெடு',
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: '@${auth.userProfile!.handle}'));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('நகலெடுக்கப்பட்டது: @${auth.userProfile!.handle}')),
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                // 1. Current Active Team Card
                if (currentTeam != null)
                  PartyGlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: partyTheme.primaryColor.withOpacity(0.12),
                              child: Icon(Icons.groups_rounded, color: partyTheme.primaryColor),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('தற்போதைய அணி', style: TextStyle(fontSize: 12, color: Colors.grey)),
                                  Text(
                                    (currentTeam['team_name'] ?? '').toString(),
                                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                                  ),
                                  Text(
                                    'தலைவர்: ${currentTeam['leader_name'] ?? ''} (@${currentTeam['leader_handle'] ?? ''})',
                                    style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red.shade700,
                              side: BorderSide(color: Colors.red.shade300),
                            ),
                            onPressed: _confirmLeaveTeam,
                            icon: const Icon(Icons.exit_to_app_rounded, size: 18),
                            label: const Text('அணியிலிருந்து வெளியேறு (Leave Team)'),
                          ),
                        ),
                      ],
                    ),
                  ),

                // 2. Incoming Invites from Leaders
                if (incomingInvites.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
                    child: Text(
                      'அணி அழைப்புகள் (${incomingInvites.length})',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                  ),
                  ...incomingInvites.map((inv) {
                    final teamName = (inv['team_name'] ?? 'அணி').toString();
                    final senderName = (inv['sender_name'] ?? '').toString();
                    final senderHandle = (inv['sender_handle'] ?? '').toString();
                    return PartyGlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$teamName அணியில் சேர அழைப்பு',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'அனுப்பியவர்: $senderName (@$senderHandle)',
                            style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              OutlinedButton(
                                onPressed: () => _respond(inv['id'], 'rejected', 'அழைப்பு நிராகரிக்கப்பட்டது'),
                                child: const Text('நிராகரி'),
                              ),
                              const SizedBox(width: 10),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade700),
                                onPressed: () => _respond(inv['id'], 'accepted', '$teamName அணியில் இணைந்துவிட்டீர்கள்!'),
                                icon: const Icon(Icons.check, size: 18, color: Colors.white),
                                label: const Text('ஏற்கவும்', style: TextStyle(color: Colors.white)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
                ],

                // 3. Request to Join by Leader @handle or Team Code
                PartyGlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'புதிய அணியில் சேரக் கோரிக்கை அனுப்புக',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'உங்கள் கட்சித் தலைவரின் @handle அல்லது 6-இலக்க Team Code-ஐ உள்ளிடவும்.',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _targetController,
                        decoration: InputDecoration(
                          hintText: '@leader_handle அல்லது TVK123',
                          prefixIcon: const Icon(Icons.alternate_email_rounded),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: _isSending ? null : _sendJoinRequest,
                          icon: _isSending
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.send_rounded),
                          label: const Text('சேரக் கோரிக்கை அனுப்புக'),
                        ),
                      ),
                    ],
                  ),
                ),

                // 4. Outgoing Join Requests
                if (outgoingRequests.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
                    child: Text(
                      'நீங்கள் அனுப்பிய கோரிக்கைகள் (${outgoingRequests.length})',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  ...outgoingRequests.map((req) {
                    final teamName = (req['team_name'] ?? '').toString();
                    final leaderHandle = (req['recipient_handle'] ?? '').toString();
                    return PartyGlassCard(
                      child: Row(
                        children: [
                          const Icon(Icons.hourglass_top_rounded, color: Colors.amber),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(teamName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                Text('தலைவர்: @$leaderHandle • ஒப்புதலுக்காகக் காத்திருக்கிறது',
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => _respond(req['id'], 'cancelled', 'கோரிக்கை ரத்து செய்யப்பட்டது'),
                            child: const Text('ரத்து', style: TextStyle(color: Colors.red)),
                          ),
                        ],
                      ),
                    );
                  }),
                ],

                // 5. Connection History
                if (history.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
                    child: Text(
                      'இணைப்பு வரலாறு (${history.length})',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  ...history.map((item) {
                    final status = (item['status'] ?? 'pending').toString();
                    final otherHandle = (item['other_handle'] ?? '').toString();
                    final teamName = (item['team_name'] ?? '').toString();
                    return PartyGlassCard(
                      child: Row(
                        children: [
                          Icon(
                            status == 'accepted'
                                ? Icons.check_circle_rounded
                                : status == 'rejected'
                                    ? Icons.cancel_rounded
                                    : Icons.history_rounded,
                            color: status == 'accepted'
                                ? Colors.green
                                : status == 'rejected'
                                    ? Colors.red
                                    : Colors.amber,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('$teamName (@$otherHandle)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                Text('நிலை: $status', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
