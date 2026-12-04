import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../providers/auth_provider.dart';
import '../../providers/team_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/party_glass_card.dart';
import '../common/public_profile_screen.dart';

class MyTeamScreen extends StatefulWidget {
  final int initialTab;

  const MyTeamScreen({super.key, this.initialTab = 0});

  @override
  State<MyTeamScreen> createState() => _MyTeamScreenState();
}

class _MyTeamScreenState extends State<MyTeamScreen> with SingleTickerProviderStateMixin {
  final _inviteHandleController = TextEditingController();
  final _groupNameController = TextEditingController();
  late TabController _tabController;
  String? _selectedGroupId; // null = All members
  bool _isSendingInvite = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this, initialIndex: widget.initialTab.clamp(0, 1));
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
      await teamProv.fetchConnectionHistory();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _inviteHandleController.dispose();
    _groupNameController.dispose();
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

  void _showCreateGroupDialog() {
    _groupNameController.clear();
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('புதிய குழு உருவாக்கு (Create Group)'),
          content: TextField(
            controller: _groupNameController,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'எ.கா: Ward 5 அல்லது Video Team',
              helperText: 'உங்கள் அணியின் கீழ் துணைக் குழுக்களை உருவாக்கலாம்',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('ரத்து'),
            ),
            ElevatedButton(
              onPressed: () async {
                final name = _groupNameController.text.trim();
                if (name.isEmpty) return;
                Navigator.of(dialogContext).pop();

                final teamProv = Provider.of<TeamProvider>(context, listen: false);
                final ok = await teamProv.createTeamGroup(name);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(ok ? '"$name" குழு உருவாக்கப்பட்டது!' : (teamProv.errorMessage ?? 'பிழை ஏற்பட்டது.')),
                    backgroundColor: ok ? Colors.green.shade700 : Colors.red.shade700,
                  ),
                );
              },
              child: const Text('உருவாக்கு'),
            ),
          ],
        );
      },
    );
  }

  void _showAssignGroupSheet(String memberId, String memberName, String? currentGroupId) {
    final teamProv = Provider.of<TeamProvider>(context, listen: false);
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$memberName - குழு ஒதுக்கீடு', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              if (teamProv.groups.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('முதலில் "+ புதிய குழு" மூலம் ஒரு குழுவை உருவாக்கவும்.'),
                )
              else
                ...teamProv.groups.map((grp) {
                  final grpId = grp['id'] as String;
                  final isCurrent = currentGroupId == grpId;
                  return ListTile(
                    leading: Icon(isCurrent ? Icons.check_circle : Icons.group_work_outlined,
                        color: isCurrent ? Colors.green : Colors.indigo),
                    title: Text((grp['name'] ?? '').toString()),
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      await teamProv.assignMemberToGroup(memberId, grpId);
                    },
                  );
                }),
              if (currentGroupId != null)
                ListTile(
                  leading: const Icon(Icons.remove_circle_outline, color: Colors.red),
                  title: const Text('குழுவிலிருந்து நீக்கு (No Group)'),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    await teamProv.assignMemberToGroup(memberId, null);
                  },
                ),
            ],
          ),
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
    final auth = Provider.of<AuthProvider>(context);
    final teamProv = Provider.of<TeamProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;

    final filteredMembers = _selectedGroupId == null
        ? teamProv.members
        : teamProv.members.where((m) => m.groupId == _selectedGroupId).toList();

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
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: [
            Tab(text: 'அணி & குழுக்கள் (${teamProv.members.length})'),
            Tab(text: 'இணைப்பு வரலாறு (${teamProv.connectionHistory.length})'),
          ],
        ),
      ),
      body: SafeArea(
        child: TabBarView(
          controller: _tabController,
          children: [
            // TAB 1: Team, Groups, Requests & Members
            _buildTeamAndMembersTab(context, loc, auth, teamProv, partyTheme, filteredMembers),
            // TAB 2: Connected Handles & Full History
            _buildHistoryTab(context, teamProv, partyTheme),
          ],
        ),
      ),
    );
  }

  Widget _buildTeamAndMembersTab(
    BuildContext context,
    AppLocalizations loc,
    AuthProvider auth,
    TeamProvider teamProv,
    dynamic partyTheme,
    List<dynamic> filteredMembers,
  ) {
    final incomingRequests = teamProv.incomingRequests;
    final sentInvites = teamProv.outgoingRequests;

    return RefreshIndicator(
      onRefresh: _refreshTeam,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Team & Leader Handle Info Card
            PartyGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              teamProv.team?.teamName ?? 'எனது அணி',
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            if (auth.userProfile != null)
                              Text(
                                'தலைவர் ஹேண்டில்: @${auth.userProfile!.handle}',
                                style: TextStyle(fontSize: 12, color: partyTheme.primaryColor, fontWeight: FontWeight.w600),
                              ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.indigo.shade50,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '1 அணி • ${teamProv.groups.length} குழுக்கள்',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.indigo.shade800),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(loc.text('team_code'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Text(
                                teamProv.team?.teamCode ?? '------',
                                style: TextStyle(
                                  fontSize: 24,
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
                        icon: const Icon(Icons.refresh, size: 16),
                        label: Text(loc.text('regenerate_code'), style: const TextStyle(fontSize: 12)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.grey.shade800,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _showInviteDialog,
                      icon: const Icon(Icons.person_add_alt_1_rounded),
                      label: const Text('@handle மூலம் உறுப்பினரை அழைக்க'),
                    ),
                  ),
                ],
              ),
            ),

            // Sub-Groups / Teams Section
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'துணைக் குழுக்கள் / அணிகள் (${teamProv.groups.length})',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  TextButton.icon(
                    onPressed: _showCreateGroupDialog,
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    label: const Text('+ புதிய குழு'),
                  ),
                ],
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text('அனைவரும் (${teamProv.members.length})'),
                    selected: _selectedGroupId == null,
                    onSelected: (_) => setState(() => _selectedGroupId = null),
                  ),
                  const SizedBox(width: 8),
                  ...teamProv.groups.map((grp) {
                    final grpId = grp['id'] as String;
                    final count = grp['member_count'] ?? 0;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: ChoiceChip(
                        label: Text('${grp['name']} ($count)'),
                        selected: _selectedGroupId == grpId,
                        onSelected: (_) => setState(() => _selectedGroupId = grpId),
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Incoming Join Requests / Invites
            if (incomingRequests.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Text(
                  'உள்வரும் கோரிக்கைகள் / அழைப்புகள் (${incomingRequests.length})',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
              ),
              ...incomingRequests.map((req) {
                final name = (req['sender_name'] ?? 'உறுப்பினர்').toString();
                final handle = (req['sender_handle'] ?? '').toString();
                final position = (req['sender_position'] ?? '').toString();
                final isInvite = req['type'] == 'invite';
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
                            Text(
                              '@$handle${position.isNotEmpty ? ' • $position' : ''}',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                            ),
                            Text(
                              isInvite ? 'அணி அழைப்பு (Invite)' : 'சேரக் கோரிக்கை (Join Request)',
                              style: const TextStyle(fontSize: 11, color: Colors.deepOrange, fontWeight: FontWeight.w600),
                            ),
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

            // Outgoing Pending Invites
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
                'அணி உறுப்பினர்கள் (${filteredMembers.length})',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),

            if (teamProv.isLoading)
              const Padding(
                padding: EdgeInsets.all(24.0),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (filteredMembers.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32.0),
                child: Center(
                  child: Text(
                    'இந்த அணியில்/குழுவில் உறுப்பினர்கள் இல்லை.\nமேலே உள்ள "@handle மூலம் அழைக்க" பொத்தானை அழுத்தி அழைப்பு அனுப்பவும்.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filteredMembers.length,
                itemBuilder: (context, index) {
                  final member = filteredMembers[index];

                  return PartyGlassCard(
                    onTap: () {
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
                            if (val == 'group') {
                              _showAssignGroupSheet(member.memberId, member.fullName, member.groupId);
                            } else if (val == 'inactive') {
                              teamProv.updateMemberStatus(member.memberId, 'inactive');
                            } else if (val == 'remove') {
                              teamProv.updateMemberStatus(member.memberId, 'removed');
                            }
                          },
                          itemBuilder: (context) => [
                            const PopupMenuItem(
                              value: 'group',
                              child: Text('குழுவில் சேர்க்க (Assign Group)'),
                            ),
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
    );
  }

  Widget _buildHistoryTab(BuildContext context, TeamProvider teamProv, dynamic partyTheme) {
    final history = teamProv.connectionHistory;
    final stats = teamProv.historyStats;

    return RefreshIndicator(
      onRefresh: _refreshTeam,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // History Summary Banner
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Row(
                children: [
                  _buildMiniStatCard('மொத்த இணைப்புகள்', '${stats['total_events'] ?? history.length}', Colors.indigo),
                  const SizedBox(width: 8),
                  _buildMiniStatCard('சேர்ந்தவர்கள்', '${stats['accepted_count'] ?? 0}', Colors.green),
                  const SizedBox(width: 8),
                  _buildMiniStatCard('நிலுவையில்', '${stats['pending_count'] ?? 0}', Colors.orange),
                ],
              ),
            ),
            const SizedBox(height: 16),

            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.0),
              child: Text(
                'ஹேண்ட்லர் இணைப்பு வரலாறு (Handle History)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 8),

            if (history.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32.0),
                child: Center(
                  child: Text(
                    'இதுவரை எந்த ஹேண்ட்லர் இணைப்பு வரலாறும் இல்லை.',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              )
            else
              ...history.map((item) {
                final status = (item['status'] ?? 'pending').toString();
                final direction = (item['direction'] ?? 'outgoing').toString();
                final otherName = (item['other_name'] ?? 'பயனர்').toString();
                final otherHandle = (item['other_handle'] ?? '').toString();
                final teamName = (item['team_name'] ?? '').toString();
                final updatedAt = item['updated_at'] ?? item['created_at'];
                String dateStr = '';
                if (updatedAt != null) {
                  final dt = DateTime.tryParse(updatedAt.toString())?.toLocal();
                  if (dt != null) {
                    dateStr = '${dt.day}/${dt.month}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
                  }
                }

                Color badgeBg;
                Color badgeFg;
                String statusTa;
                switch (status) {
                  case 'accepted':
                    badgeBg = Colors.green.shade100;
                    badgeFg = Colors.green.shade900;
                    statusTa = 'இணைக்கப்பட்டது (Accepted)';
                    break;
                  case 'rejected':
                    badgeBg = Colors.red.shade100;
                    badgeFg = Colors.red.shade900;
                    statusTa = 'நிராகரிக்கப்பட்டது (Rejected)';
                    break;
                  case 'cancelled':
                    badgeBg = Colors.grey.shade200;
                    badgeFg = Colors.grey.shade800;
                    statusTa = 'ரத்து (Cancelled)';
                    break;
                  default:
                    badgeBg = Colors.amber.shade100;
                    badgeFg = Colors.amber.shade900;
                    statusTa = 'நிலுவையில் (Pending)';
                }

                return PartyGlassCard(
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: direction == 'outgoing' ? Colors.blue.shade50 : Colors.purple.shade50,
                        child: Icon(
                          direction == 'outgoing' ? Icons.call_made_rounded : Icons.call_received_rounded,
                          color: direction == 'outgoing' ? Colors.blue.shade700 : Colors.purple.shade700,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$otherName (@$otherHandle)',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            Text(
                              '${direction == 'outgoing' ? 'நீங்கள் அனுப்பியது' : 'உங்களுக்கு வந்தது'} • $teamName',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                            ),
                            if (dateStr.isNotEmpty)
                              Text(dateStr, style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(8)),
                        child: Text(statusTa, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: badgeFg)),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniStatCard(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 4),
            Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
          ],
        ),
      ),
    );
  }
}
