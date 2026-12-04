import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/supabase_service.dart';
import '../../providers/auth_provider.dart';
import '../../providers/team_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/party_glass_card.dart';

class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({super.key});

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  List<Map<String, dynamic>> _announcements = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchAnnouncements();
  }

  void _fetchAnnouncements() async {
    try {
      final res = await SupabaseService.instance.client
          .from('announcements')
          .select('''
            *,
            profiles:sender_id(full_name, party_position)
          ''')
          .isFilter('deleted_at', null)
          .order('created_at', ascending: false);

      if (mounted) {
        setState(() {
          _announcements = List<Map<String, dynamic>>.from(res as List);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _markAsRead(String announcementId) async {
    final user = SupabaseService.instance.currentUser;
    if (user == null) return;
    try {
      await SupabaseService.instance.client.from('announcement_reads').upsert({
        'announcement_id': announcementId,
        'user_id': user.id,
        'read_at': DateTime.now().toIso8601String(),
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('படித்ததாக குறிக்கப்பட்டது!')),
      );
    } catch (_) {}
  }

  void _showCreateAnnouncementDialog() {
    final titleController = TextEditingController();
    final contentController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('புதிய அறிவிப்பு உருவாக்கு'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(hintText: 'அறிவிப்பு தலைப்பு'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: contentController,
                maxLines: 4,
                decoration: const InputDecoration(hintText: 'அறிவிப்பு விவரம்'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('ரத்து'),
            ),
            ElevatedButton(
              onPressed: () async {
                final user = SupabaseService.instance.currentUser;
                final teamProv = Provider.of<TeamProvider>(context, listen: false);
                if (user == null || titleController.text.trim().isEmpty) return;

                final teamId = teamProv.team?.id ?? await teamProv.ensureAndLoadLeaderTeam();
                if (teamId == null) return;

                await SupabaseService.instance.client.from('announcements').insert({
                  'team_id': teamId,
                  'sender_id': user.id,
                  'title': titleController.text.trim(),
                  'content': contentController.text.trim(),
                });

                Navigator.of(context).pop();
                _fetchAnnouncements();
              },
              child: const Text('வெளியிடு'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('கட்சி அறிவிப்புகள்'),
        actions: [
          if (auth.userProfile?.isLeader == true)
            IconButton(
              icon: const Icon(Icons.add_comment_rounded),
              tooltip: 'அறிவிப்பு உருவாக்கு',
              onPressed: _showCreateAnnouncementDialog,
            ),
        ],
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _announcements.isEmpty
                ? const Center(child: Text('அறிவிப்புகள் எதுவும் இல்லை'))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    itemCount: _announcements.length,
                    itemBuilder: (context, index) {
                      final item = _announcements[index];
                      final sender = item['profiles'] as Map<String, dynamic>?;

                      return PartyGlassCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  item['title'] ?? '',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: partyTheme.primaryColor.withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text('முக்கிய அறிவிப்பு', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              item['content'] ?? '',
                              style: const TextStyle(fontSize: 14, height: 1.4),
                            ),
                            const Divider(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'வெளியிட்டவர்: ${sender?['full_name'] ?? 'தலைவர்'}',
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                ),
                                TextButton.icon(
                                  onPressed: () => _markAsRead(item['id']),
                                  icon: const Icon(Icons.done_all, size: 16),
                                  label: const Text('படித்தேன்', style: TextStyle(fontSize: 12)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
