import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../providers/auth_provider.dart';
import '../../providers/task_provider.dart';
import '../../providers/team_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/disclaimer_banner.dart';
import '../../widgets/party_glass_card.dart';
import '../common/announcements_screen.dart';
import '../common/events_screen.dart';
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
  int _selectedTab = 0;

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
                      // Header Stats Overview
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: Row(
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
                                title: 'மொத்த உறுப்பினர்கள்',
                                value: '${teamProv.members.length}',
                                icon: Icons.group_outlined,
                                color: partyTheme.secondaryColor,
                              ),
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
                        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildQuickActionBtn(
                              label: loc.text('create_task'),
                              icon: Icons.add_task_rounded,
                              color: partyTheme.primaryColor,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const TaskCreateScreen()),
                              ),
                            ),
                            _buildQuickActionBtn(
                              label: loc.text('my_team'),
                              icon: Icons.groups_rounded,
                              color: Colors.indigo,
                              badgeCount: teamProv.incomingRequests.length,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const MyTeamScreen()),
                              ),
                            ),
                            _buildQuickActionBtn(
                              label: loc.text('deputy_leader'),
                              icon: Icons.security_rounded,
                              color: Colors.teal,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const DeputyManagementScreen()),
                              ),
                            ),
                            _buildQuickActionBtn(
                              label: 'திருத்தங்கள்',
                              icon: Icons.edit_note_rounded,
                              color: Colors.deepOrange,
                              badgeCount: teamProv.editRequests.length,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const EditRequestsScreen()),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Tasks List Section with Per-Task Stats (Assigned, Done, Pending)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              loc.text('active_tasks'),
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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

                      if (taskProv.tasks.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(32.0),
                          child: Center(
                            child: Column(
                              children: [
                                Icon(Icons.task_alt, size: 48, color: Colors.grey.shade400),
                                const SizedBox(height: 8),
                                const Text('தற்போது எந்த பணிகளும் உருவாக்கப்படவில்லை'),
                              ],
                            ),
                          ),
                        )
                      else
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: taskProv.tasks.length,
                          itemBuilder: (context, index) {
                            final task = taskProv.tasks[index];
                            return PartyGlassCard(
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => TaskReviewScreen(taskId: task.id, taskTitle: task.title),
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

                                  // Assigned vs Done vs Pending Metrics
                                  Row(
                                    children: [
                                      _buildStatusBadge(
                                        label: 'ஒதுக்கப்பட்டவை: ${task.assignedCount}',
                                        color: Colors.blue.shade100,
                                        textColor: Colors.blue.shade900,
                                      ),
                                      const SizedBox(width: 8),
                                      _buildStatusBadge(
                                        label: 'முடிக்கப்பட்டவை: ${task.doneCount}',
                                        color: Colors.green.shade100,
                                        textColor: Colors.green.shade900,
                                      ),
                                      const SizedBox(width: 8),
                                      _buildStatusBadge(
                                        label: 'நிலுவை: ${task.pendingCount}',
                                        color: Colors.orange.shade100,
                                        textColor: Colors.orange.shade900,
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

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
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
            backgroundColor: color.withOpacity(0.12),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              Text(
                title,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ),
        ],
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
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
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
