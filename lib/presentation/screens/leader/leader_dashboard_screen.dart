import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/utils/task_share_helper.dart';
import '../../providers/auth_provider.dart';
import '../../providers/task_provider.dart';
import '../../providers/team_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/disclaimer_banner.dart';
import '../../widgets/party_glass_card.dart';
import '../common/announcements_screen.dart';
import '../common/events_screen.dart';
import '../common/notifications_screen.dart';
import '../common/settings_screen.dart';
import 'deputy_management_screen.dart';
import 'edit_requests_screen.dart';
import 'my_team_screen.dart';
import 'task_create_screen.dart';
import 'task_review_screen.dart';

class LeaderDashboardScreen extends StatefulWidget {
  const LeaderDashboardScreen({super.key});

  @override
  State<LeaderDashboardScreen> createState() => _LeaderDashboardScreenState();
}

class _LeaderDashboardScreenState extends State<LeaderDashboardScreen> {
  String _taskFilter = 'all'; // 'all', 'pending', 'overdue', 'completed'

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDashboardData();
    });
  }

  Future<void> _loadDashboardData() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final teamProv = Provider.of<TeamProvider>(context, listen: false);
    final taskProv = Provider.of<TaskProvider>(context, listen: false);

    if (auth.userProfile != null) {
      final realTeamId = await teamProv.ensureAndLoadLeaderTeam();
      if (realTeamId != null) {
        teamProv.subscribeRealtime(isLeader: true, teamId: realTeamId);
        taskProv.subscribeRealtime(isLeader: true, teamId: realTeamId);
        await taskProv.fetchTasks(teamId: realTeamId, isLeader: true);
        await teamProv.fetchEditRequests();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final auth = Provider.of<AuthProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final taskProv = Provider.of<TaskProvider>(context);
    final teamProv = Provider.of<TeamProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            Text(partyTheme.nameTa, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text(loc.text('dashboard'), style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ],
        ),
        actions: [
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
                onRefresh: () async => _loadDashboardData(),
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Leader Role & Handle Identity Banner (Clear distinction vs Member)
                      if (auth.userProfile != null)
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 16.0),
                          padding: const EdgeInsets.all(16.0),
                          decoration: BoxDecoration(
                            gradient: partyTheme.headerGradient,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: partyTheme.primaryColor.withOpacity(0.22),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: Colors.white.withOpacity(0.2),
                                child: const Icon(Icons.shield_rounded, color: Colors.amber, size: 28),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.amber.shade400,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Text(
                                        '👑 அணித் தலைவர் (LEADER)',
                                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black87),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      auth.userProfile!.fullName,
                                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                                    ),
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            'என் ஹேண்டில்: @${auth.userProfile!.handle}',
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(color: Colors.white.withOpacity(0.95), fontSize: 13, fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        InkWell(
                                          onTap: () {
                                            Clipboard.setData(ClipboardData(text: '@${auth.userProfile!.handle}'));
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text('உங்கள் ஹேண்டில் நகலெடுக்கப்பட்டது: @${auth.userProfile!.handle}')),
                                            );
                                          },
                                          child: const Icon(Icons.copy_rounded, color: Colors.white70, size: 15),
                                        ),
                                      ],
                                    ),
                                    if (teamProv.team != null)
                                      Text(
                                        '${teamProv.team!.teamName} • Code: ${teamProv.team!.teamCode}',
                                        style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 11),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 14),

                      // Header Stats Overview (Tappable to enter Team & History)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _buildMetricCard(
                                    title: 'அணிகள் / குழுக்கள்',
                                    value: '1 • ${teamProv.groups.length} குழு',
                                    icon: Icons.workspaces_rounded,
                                    color: Colors.indigo,
                                    onTap: () async {
                                      await Navigator.of(context).push(
                                        MaterialPageRoute(builder: (_) => const MyTeamScreen(initialTab: 0)),
                                      );
                                      _loadDashboardData();
                                    },
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildMetricCard(
                                    title: 'இணைந்த ஹேண்ட்லர்கள்',
                                    value: '${teamProv.members.length}',
                                    icon: Icons.group_outlined,
                                    color: partyTheme.secondaryColor,
                                    onTap: () async {
                                      await Navigator.of(context).push(
                                        MaterialPageRoute(builder: (_) => const MyTeamScreen(initialTab: 0)),
                                      );
                                      _loadDashboardData();
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildMetricCard(
                                    title: loc.text('active_tasks'),
                                    value: '${taskProv.tasks.length}',
                                    icon: Icons.assignment_outlined,
                                    color: partyTheme.primaryColor,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildMetricCard(
                                    title: 'இணைப்பு வரலாறு',
                                    value: '${teamProv.historyStats['total_events'] ?? teamProv.connectionHistory.length}',
                                    icon: Icons.history_rounded,
                                    color: Colors.teal,
                                    onTap: () async {
                                      await Navigator.of(context).push(
                                        MaterialPageRoute(builder: (_) => const MyTeamScreen(initialTab: 1)),
                                      );
                                      _loadDashboardData();
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Inactive Member Alert (if any member has no task in 2 weeks)
                      if (teamProv.inactiveMembers.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.amber.shade300),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.warning_amber_rounded, color: Colors.amber.shade900),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'எச்சரிக்கை: ${teamProv.inactiveMembers.length} உறுப்பினர்கள் கடந்த 2 வாரங்களாக பணியில் இல்லை!',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.amber.shade900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      // Quick Action Navigation Bar
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _buildQuickActionBtn(
                                label: loc.text('create_task'),
                                icon: Icons.add_task_rounded,
                                color: partyTheme.primaryColor,
                                onTap: () async {
                                  await Navigator.of(context).push(
                                    MaterialPageRoute(builder: (_) => const TaskCreateScreen()),
                                  );
                                  _loadDashboardData();
                                },
                              ),
                            ),
                            Expanded(
                              child: _buildQuickActionBtn(
                                label: loc.text('my_team'),
                                icon: Icons.groups_rounded,
                                color: Colors.indigo,
                                badgeCount: teamProv.incomingRequests.length,
                                onTap: () async {
                                  await Navigator.of(context).push(
                                    MaterialPageRoute(builder: (_) => const MyTeamScreen()),
                                  );
                                  _loadDashboardData();
                                },
                              ),
                            ),
                            Expanded(
                              child: _buildQuickActionBtn(
                                label: loc.text('deputy_leader'),
                                icon: Icons.security_rounded,
                                color: Colors.teal,
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => const DeputyManagementScreen()),
                                ),
                              ),
                            ),
                            Expanded(
                              child: _buildQuickActionBtn(
                                label: 'திருத்தங்கள்',
                                icon: Icons.edit_note_rounded,
                                color: Colors.deepOrange,
                                badgeCount: teamProv.editRequests.length,
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => const EditRequestsScreen()),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Tasks List Section with Per-Task Stats & Monitoring Filters (All / Pending / Overdue / Completed)
                      Builder(
                        builder: (context) {
                          final allLeaderTasks = taskProv.tasks;
                          final pendingList = allLeaderTasks
                              .where((t) => !t.isExpired && (t.assignedCount == 0 || t.pendingCount > 0))
                              .toList();
                          final overdueList = allLeaderTasks
                              .where((t) => t.isExpired && (t.assignedCount == 0 || t.pendingCount > 0))
                              .toList();
                          final completedList = allLeaderTasks
                              .where((t) => t.assignedCount > 0 && t.pendingCount == 0)
                              .toList();
                          final shownTasks = _taskFilter == 'pending'
                              ? pendingList
                              : _taskFilter == 'overdue'
                                  ? overdueList
                                  : _taskFilter == 'completed'
                                      ? completedList
                                      : allLeaderTasks;

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        loc.text('active_tasks'),
                                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => Navigator.of(context).push(
                                        MaterialPageRoute(builder: (_) => const TaskCreateScreen()),
                                      ),
                                      child: Text(
                                        '+ ${loc.text('create_task')}',
                                        style: TextStyle(color: partyTheme.primaryColor, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                child: Row(
                                  children: [
                                    for (final entry in {
                                      'all': 'All (${allLeaderTasks.length})',
                                      'pending': 'Pending (${pendingList.length})',
                                      'overdue': 'Overdue (${overdueList.length})',
                                      'completed': 'Completed (${completedList.length})',
                                    }.entries)
                                      Padding(
                                        padding: const EdgeInsets.only(right: 8),
                                        child: ChoiceChip(
                                          label: Text(entry.value),
                                          selected: _taskFilter == entry.key,
                                          onSelected: (_) => setState(() => _taskFilter = entry.key),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (shownTasks.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.all(32.0),
                                  child: Center(
                                    child: Column(
                                      children: [
                                        Icon(Icons.task_alt, size: 48, color: Colors.grey.shade400),
                                        const SizedBox(height: 8),
                                        const Text('இந்தப் பிரிவில் பணிகள் இல்லை'),
                                      ],
                                    ),
                                  ),
                                )
                              else
                                ListView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: shownTasks.length,
                                  itemBuilder: (context, index) {
                                    final task = shownTasks[index];
                            return PartyGlassCard(
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => TaskReviewScreen(
                                      taskId: task.id,
                                      taskTitle: task.title,
                                      shareToken: task.shareToken,
                                    ),
                                  ),
                                );
                              },
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                                      Text(
                                        'காலக்கெடு: ${task.deadline.day}/${task.deadline.month} ${task.deadline.hour}:${task.deadline.minute.toString().padLeft(2, '0')}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: task.isExpired ? Colors.red : Colors.grey.shade700,
                                          fontWeight: task.isExpired ? FontWeight.bold : FontWeight.normal,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    task.title,
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                  ),
                                  if (task.eventName != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'நிகழ்வு: ${task.eventName!}',
                                      style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                                    ),
                                  ],
                                  const SizedBox(height: 12),

                                  // Assigned vs Done vs Pending Metrics + WhatsApp Share
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: [
                                            _buildStatusBadge(
                                              label: 'ஒதுக்கப்பட்டவை: ${task.assignedCount}',
                                              color: Colors.blue.shade100,
                                              textColor: Colors.blue.shade900,
                                            ),
                                            _buildStatusBadge(
                                              label: 'முடிக்கப்பட்டவை: ${task.doneCount}',
                                              color: Colors.green.shade100,
                                              textColor: Colors.green.shade900,
                                            ),
                                            _buildStatusBadge(
                                              label: 'நிலுவை: ${task.pendingCount}',
                                              color: Colors.orange.shade100,
                                              textColor: Colors.orange.shade900,
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.share_rounded, color: Colors.green, size: 22),
                                        tooltip: 'WhatsApp-ல் பகிர்',
                                        onPressed: () {
                                          final msg = TaskShareHelper.buildWhatsAppMessage(
                                            taskId: task.id,
                                            taskNumber: task.taskNumber,
                                            shareToken: task.shareToken,
                                            title: task.title,
                                            eventName: task.eventName,
                                            deadline: task.deadline,
                                            platforms: task.platforms,
                                            notes: task.notes,
                                            externalLink: task.externalLink,
                                            priority: task.priority,
                                          );
                                          TaskShareHelper.openWhatsAppShare(context, msg);
                                        },
                                      ),
                                    ],
                                  ),
                                  ],
                                ),
                              );
                            },
                          ),
                            ],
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

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade200),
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
              radius: 18,
              backgroundColor: color.withOpacity(0.12),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionBtn({
    required String label,
    required IconData icon,
    required Color color,
    int badgeCount = 0,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        children: [
          Stack(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 26),
              ),
              if (badgeCount > 0)
                Positioned(
                  right: 0,
                  top: 0,
                  child: CircleAvatar(
                    radius: 9,
                    backgroundColor: Colors.red,
                    child: Text(
                      '$badgeCount',
                      style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge({
    required String label,
    required Color color,
    required Color textColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: textColor),
      ),
    );
  }
}
