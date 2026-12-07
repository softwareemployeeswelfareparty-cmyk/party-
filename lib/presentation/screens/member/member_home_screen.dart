import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/notification_service.dart';
import '../../providers/auth_provider.dart';
import '../../providers/gamification_provider.dart';
import '../../providers/task_provider.dart';
import '../../providers/team_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/disclaimer_banner.dart';
import '../../widgets/particle_celebration.dart';
import '../../widgets/party_glass_card.dart';
import '../common/announcements_screen.dart';
import '../common/deep_link_task_resolver_screen.dart';
import '../common/events_screen.dart';
import '../common/notifications_screen.dart';
import '../common/settings_screen.dart';
import 'member_profile_screen.dart';
import 'member_team_screen.dart';
import 'task_submit_screen.dart';

class MemberHomeScreen extends StatefulWidget {
  const MemberHomeScreen({super.key});

  @override
  State<MemberHomeScreen> createState() => _MemberHomeScreenState();
}

class _MemberHomeScreenState extends State<MemberHomeScreen> {
  String _selectedTaskFilter = 'active'; // Default: unfinished tasks first (Not Started + In Progress)

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  void _loadData() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final taskProv = Provider.of<TaskProvider>(context, listen: false);
    final gameProv = Provider.of<GamificationProvider>(context, listen: false);
    final teamProv = Provider.of<TeamProvider>(context, listen: false);

    if (auth.userProfile != null) {
      teamProv.subscribeRealtime(isLeader: false);
      taskProv.subscribeRealtime(isLeader: false);
      taskProv.fetchTasks(teamId: '', isLeader: false);
      gameProv.loadGamificationData();
      teamProv.loadMemberTeamState();
    }
  }

  void _openTaskByLinkDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('பணி இணைப்பைத் திற (Open Task Link)'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'WhatsApp-ல் வந்த பணி இணைப்பு (https://partytask.tn/...) அல்லது குறியீட்டை ஒட்டவும்',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('ரத்து'),
          ),
          ElevatedButton(
            onPressed: () {
              final raw = controller.text.trim();
              if (raw.isEmpty) return;
              final urlMatch = RegExp(r'https?://[^\s]+|tvktracker://[^\s]+').firstMatch(raw);
              final candidate = urlMatch?.group(0) ?? raw;
              final token = NotificationService.extractTaskIdFromDeepLink(candidate) ?? candidate;
              Navigator.of(ctx).pop();
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => DeepLinkTaskResolverScreen(token: token)),
              );
            },
            child: const Text('திற (Open)'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final auth = Provider.of<AuthProvider>(context);
    final taskProv = Provider.of<TaskProvider>(context);
    final gameProv = Provider.of<GamificationProvider>(context);
    final teamProv = Provider.of<TeamProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;

    final allTasks = taskProv.tasks;
    final pendingTasksCount = allTasks
        .where((t) => t.assignmentStatus == 'pending' || t.assignmentStatus == 'in_progress')
        .length;
    final filteredTasks = _selectedTaskFilter == 'active'
        ? allTasks
            .where((t) => t.assignmentStatus == 'pending' || t.assignmentStatus == 'in_progress')
            .toList()
        : _selectedTaskFilter == 'all'
            ? allTasks
            : _selectedTaskFilter == 'completed'
                ? allTasks
                    .where((t) => t.assignmentStatus == 'completed' || t.assignmentStatus == 'submitted')
                    .toList()
                : allTasks.where((t) => t.assignmentStatus == _selectedTaskFilter).toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            Text(partyTheme.nameTa, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text(loc.text('member_home'), style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.link_rounded),
            tooltip: 'பணி லிங்க் திற (Open Task Link)',
            onPressed: _openTaskByLinkDialog,
          ),
          Stack(
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_outlined),
                tooltip: 'அறிவிப்புகள்',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const NotificationsScreen()),
                ),
              ),
              if (teamProv.unreadNotificationCount > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                    child: Text(
                      '${teamProv.unreadNotificationCount}',
                      style: const TextStyle(fontSize: 9, color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
            ],
          ),
          Stack(
            children: [
              IconButton(
                icon: const Icon(Icons.groups_outlined),
                tooltip: 'எனது அணி & அழைப்புகள்',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const MemberTeamScreen()),
                ),
              ),
              if (teamProv.incomingRequests.isNotEmpty)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                    child: Text(
                      '${teamProv.incomingRequests.length}',
                      style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.campaign_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AnnouncementsScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.event_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const EventsScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.person_outline),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const MemberProfileScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const DisclaimerBanner(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async => _loadData(),
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Member Role & Handle Identity Card (Clear distinction vs Leader)
                      if (auth.userProfile != null)
                        Container(
                          margin: const EdgeInsets.only(left: 16, right: 16, bottom: 14),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.teal.shade200),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.03),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: Colors.teal.shade50,
                                child: Icon(Icons.person_rounded, color: Colors.teal.shade700, size: 26),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.teal.shade600,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Text(
                                        '🙋 கள உறுப்பினர் (MEMBER)',
                                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      auth.userProfile!.fullName,
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                    ),
                                    Row(
                                      children: [
                                        Text(
                                          'என் ஹேண்டில்: @${auth.userProfile!.handle}',
                                          style: TextStyle(fontSize: 12, color: Colors.teal.shade800, fontWeight: FontWeight.w600),
                                        ),
                                        const SizedBox(width: 4),
                                        InkWell(
                                          onTap: () {
                                            Clipboard.setData(ClipboardData(text: '@${auth.userProfile!.handle}'));
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text('உங்கள் ஹேண்டில் நகலெடுக்கப்பட்டது: @${auth.userProfile!.handle}')),
                                            );
                                          },
                                          child: Icon(Icons.copy_rounded, color: Colors.teal.shade600, size: 15),
                                        ),
                                      ],
                                    ),
                                    if (teamProv.memberCurrentTeam != null)
                                      Text(
                                        'அணி: ${teamProv.memberCurrentTeam!['team_name']} (@${teamProv.memberCurrentTeam!['leader_handle']})',
                                        style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                                      ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.groups_rounded, color: Colors.indigo),
                                tooltip: 'எனது அணி',
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => const MemberTeamScreen()),
                                ),
                              ),
                            ],
                          ),
                        ),

                      // Pending Tasks Prominent Banner (Requirement 10)
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 16.0),
                        padding: const EdgeInsets.all(16.0),
                        decoration: BoxDecoration(
                          gradient: partyTheme.headerGradient,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: partyTheme.primaryColor.withOpacity(0.25),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.2),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.pending_actions_rounded, color: Colors.white, size: 32),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '$pendingTasksCount${loc.text('pending_tasks_banner')}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'இன்றைய சமூக ஊடக பணிகளை விரைந்து முடிக்கவும்.',
                                    style: TextStyle(color: Colors.white.withOpacity(0.9), fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Team Invites / Join Team Banner
                      if (teamProv.incomingRequests.isNotEmpty || teamProv.memberCurrentTeam == null)
                        Padding(
                          padding: const EdgeInsets.only(left: 16, right: 16, bottom: 14),
                          child: InkWell(
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const MemberTeamScreen()),
                            ),
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: teamProv.incomingRequests.isNotEmpty
                                    ? Colors.orange.shade50
                                    : Colors.indigo.shade50,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: teamProv.incomingRequests.isNotEmpty
                                      ? Colors.orange.shade300
                                      : Colors.indigo.shade200,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    teamProv.incomingRequests.isNotEmpty
                                        ? Icons.mark_email_unread_rounded
                                        : Icons.group_add_rounded,
                                    color: teamProv.incomingRequests.isNotEmpty
                                        ? Colors.deepOrange
                                        : Colors.indigo,
                                    size: 28,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          teamProv.incomingRequests.isNotEmpty
                                              ? 'உங்களுக்கு ${teamProv.incomingRequests.length} அணி அழைப்பு வந்துள்ளது!'
                                              : 'அணியில் சேர / கோரிக்கை அனுப்ப',
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                        ),
                                        Text(
                                          teamProv.incomingRequests.isNotEmpty
                                              ? 'தட்டி அழைப்பை ஏற்கவும் (Tap to Accept)'
                                              : 'தலைவரின் @handle அல்லது Team Code மூலம் சேரவும்',
                                          style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                                ],
                              ),
                            ),
                          ),
                        ),

                      // Achievements Summary: Points & Badges
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: Colors.grey.shade200),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.stars_rounded, color: Colors.amber, size: 30),
                                    const SizedBox(width: 10),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${gameProv.totalPoints}',
                                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                                        ),
                                        Text(
                                          loc.text('points_earned'),
                                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: Colors.grey.shade200),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.workspace_premium_rounded, color: Colors.orange, size: 30),
                                    const SizedBox(width: 10),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${gameProv.earnedBadges.length}',
                                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                                        ),
                                        Text(
                                          loc.text('badges_title'),
                                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // 5-Section Member Dashboard Tasks Section (Phase 4)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: Text(
                          'எனது பணிகள் (${allTasks.length})',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            for (final entry in const {
                              'active': 'Unfinished',
                              'pending': 'Not Started',
                              'in_progress': 'In Progress',
                              'completed': 'Completed',
                              'all': 'All',
                            }.entries)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(
                                    '${entry.value} (${entry.key == 'active' ? pendingTasksCount : entry.key == 'all' ? allTasks.length : entry.key == 'completed' ? allTasks.where((t) => t.assignmentStatus == 'completed' || t.assignmentStatus == 'submitted').length : allTasks.where((t) => t.assignmentStatus == entry.key).length})',
                                  ),
                                  selected: _selectedTaskFilter == entry.key,
                                  onSelected: (_) => setState(() => _selectedTaskFilter = entry.key),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),

                      if (filteredTasks.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(32.0),
                          child: Center(
                            child: Column(
                              children: [
                                const Icon(Icons.celebration_rounded, size: 52, color: Colors.amber),
                                const SizedBox(height: 10),
                                Text(
                                  _selectedTaskFilter == 'all'
                                      ? 'வாழ்த்துகள்! அனைத்து பணிகளும் முடிக்கப்பட்டுவிட்டன.'
                                      : 'இந்தப் பிரிவில் பணிகள் இல்லை.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: filteredTasks.length,
                          itemBuilder: (context, index) {
                            final task = filteredTasks[index];

                            return PartyGlassCard(
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => TaskSubmitScreen(task: task),
                                  ),
                                );
                              },
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: partyTheme.primaryColor.withOpacity(0.1),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              'பணி #${task.taskNumber}',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: partyTheme.primaryColor,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Colors.indigo.shade50,
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              task.assignmentStatus.toUpperCase(),
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.indigo.shade800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        'காலக்கெடு: ${task.deadline.day}/${task.deadline.month} ${task.deadline.hour}:${task.deadline.minute.toString().padLeft(2, '0')}',
                                        style: const TextStyle(fontSize: 12, color: Colors.red, fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    task.title,
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'உருவாக்கம்: ${task.createdAt.toLocal().day}/${task.createdAt.toLocal().month} ${task.createdAt.toLocal().hour.toString().padLeft(2, '0')}:${task.createdAt.toLocal().minute.toString().padLeft(2, '0')}',
                                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                  ),
                                  if (task.leaderName != null) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      'தலைவர்: ${task.leaderName}${task.leaderHandle != null ? ' (@${task.leaderHandle})' : ''}',
                                      style: TextStyle(fontSize: 12, color: Colors.indigo.shade600),
                                    ),
                                  ],
                                  if (task.notes != null) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      task.notes!,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                                    ),
                                  ],
                                  const SizedBox(height: 14),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Wrap(
                                        spacing: 6,
                                        children: task.platforms.map((p) => _buildPlatformIcon(p)).toList(),
                                      ),
                                      ElevatedButton(
                                        onPressed: () {
                                          Navigator.of(context).push(
                                            MaterialPageRoute(
                                              builder: (_) => TaskSubmitScreen(task: task),
                                            ),
                                          );
                                        },
                                        style: ElevatedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                        ),
                                        child: Text(loc.text('submit_task'), style: const TextStyle(fontSize: 13)),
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
          ],
        ),
      ),
    );
  }

  Widget _buildPlatformIcon(String platform) {
    IconData icon;
    Color color;

    switch (platform.toLowerCase()) {
      case 'instagram':
        icon = Icons.camera_alt;
        color = Colors.purple;
        break;
      case 'facebook':
        icon = Icons.facebook;
        color = Colors.blue.shade800;
        break;
      case 'youtube':
        icon = Icons.play_circle_fill;
        color = Colors.red;
        break;
      case 'x':
        icon = Icons.alternate_email;
        color = Colors.black87;
        break;
      default:
        icon = Icons.chat;
        color = Colors.green;
    }

    return CircleAvatar(
      radius: 13,
      backgroundColor: color.withOpacity(0.12),
      child: Icon(icon, size: 14, color: color),
    );
  }
}
