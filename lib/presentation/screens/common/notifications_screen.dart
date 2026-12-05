import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/services/notification_service.dart';
import '../../providers/team_provider.dart';
import '../../widgets/party_glass_card.dart';
import 'deep_link_task_resolver_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final teamProv = Provider.of<TeamProvider>(context, listen: false);
      await teamProv.fetchNotifications();
      await teamProv.markAllNotificationsRead();
    });
  }

  @override
  Widget build(BuildContext context) {
    final teamProv = Provider.of<TeamProvider>(context);
    final notifs = teamProv.notifications;

    return Scaffold(
      appBar: AppBar(
        title: const Text('அறிவிப்புகள் (Notifications)'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => teamProv.fetchNotifications(),
          child: notifs.isEmpty
              ? ListView(
                  children: const [
                    SizedBox(height: 120),
                    Center(
                      child: Column(
                        children: [
                          Icon(Icons.notifications_none_rounded, size: 56, color: Colors.grey),
                          SizedBox(height: 12),
                          Text('புதிய அறிவிப்புகள் இல்லை', style: TextStyle(color: Colors.grey)),
                        ],
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  itemCount: notifs.length,
                  itemBuilder: (context, index) {
                    final n = notifs[index];
                    final type = (n['type'] ?? '').toString();
                    final deepLink = n['deep_link'] as String?;
                    final createdAt = DateTime.tryParse((n['created_at'] ?? '').toString())?.toLocal();
                    final dateStr = createdAt != null
                        ? '${createdAt.day}/${createdAt.month} ${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}'
                        : '';

                    IconData icon = Icons.notifications_rounded;
                    Color iconColor = Colors.indigo;
                    if (type == 'member_deleted' || type == 'leader_deleted') {
                      icon = Icons.person_remove_rounded;
                      iconColor = Colors.red;
                    } else if (type == 'task_reassignment') {
                      icon = Icons.assignment_late_rounded;
                      iconColor = Colors.deepOrange;
                    } else if (type == 'friend_request' || type == 'friend_accepted') {
                      icon = Icons.group_add_rounded;
                      iconColor = Colors.green;
                    }

                    return PartyGlassCard(
                      onTap: deepLink != null && deepLink.isNotEmpty
                          ? () {
                              final tok = NotificationService.extractTaskIdFromDeepLink(deepLink);
                              if (tok != null) {
                                Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => DeepLinkTaskResolverScreen(token: tok)),
                                );
                              }
                            }
                          : null,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            backgroundColor: iconColor.withOpacity(0.12),
                            child: Icon(icon, color: iconColor, size: 22),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (n['title'] ?? '').toString(),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  (n['body'] ?? '').toString(),
                                  style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                                ),
                                if (dateStr.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(dateStr, style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
