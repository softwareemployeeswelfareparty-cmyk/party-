import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/supabase_service.dart';
import '../../providers/auth_provider.dart';
import '../../providers/team_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/party_glass_card.dart';

class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  List<Map<String, dynamic>> _events = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchEvents();
  }

  void _fetchEvents() async {
    try {
      final res = await SupabaseService.instance.client
          .from('events')
          .select('''
            *,
            profiles:creator_id(full_name),
            event_rsvps(rsvp_status, user_id)
          ''')
          .isFilter('deleted_at', null)
          .order('event_date', ascending: true);

      if (mounted) {
        setState(() {
          _events = List<Map<String, dynamic>>.from(res as List);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _submitRsvp(String eventId, String status) async {
    final user = SupabaseService.instance.currentUser;
    if (user == null) return;

    try {
      await SupabaseService.instance.client.from('event_rsvps').upsert({
        'event_id': eventId,
        'user_id': user.id,
        'rsvp_status': status,
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'event_id,user_id');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(status == 'coming' ? 'வருகை பதிவு செய்யப்பட்டது (Coming)!' : 'வருகையின்மை பதிவு செய்யப்பட்டது.')),
      );
      _fetchEvents();
    } catch (_) {}
  }

  void _showCreateEventDialog() {
    final titleController = TextEditingController();
    final descController = TextEditingController();
    final locController = TextEditingController();
    DateTime eventDate = DateTime.now().add(const Duration(days: 3));

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('புதிய கட்சி நிகழ்வு உருவாக்கு'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: titleController, decoration: const InputDecoration(hintText: 'நிகழ்வு தலைப்பு')),
                const SizedBox(height: 10),
                TextField(controller: descController, decoration: const InputDecoration(hintText: 'விளக்கம்')),
                const SizedBox(height: 10),
                TextField(controller: locController, decoration: const InputDecoration(hintText: 'இடம் (Location)')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('ரத்து')),
            ElevatedButton(
              onPressed: () async {
                final user = SupabaseService.instance.currentUser;
                final teamProv = Provider.of<TeamProvider>(context, listen: false);
                if (user == null || titleController.text.trim().isEmpty) return;

                final teamId = teamProv.team?.id ?? await teamProv.ensureAndLoadLeaderTeam();
                if (teamId == null) return;

                await SupabaseService.instance.client.from('events').insert({
                  'team_id': teamId,
                  'creator_id': user.id,
                  'title': titleController.text.trim(),
                  'description': descController.text.trim(),
                  'location': locController.text.trim(),
                  'event_date': eventDate.toIso8601String(),
                });

                Navigator.of(context).pop();
                _fetchEvents();
              },
              child: const Text('உருவாக்கு'),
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
    final currentUserId = SupabaseService.instance.currentUser?.id;

    return Scaffold(
      appBar: AppBar(
        title: const Text('கட்சி நிகழ்வுகள் & கூட்டங்கள்'),
        actions: [
          if (auth.userProfile?.isLeader == true)
            IconButton(
              icon: const Icon(Icons.add_box_rounded),
              tooltip: 'நிகழ்வைச் சேர்',
              onPressed: _showCreateEventDialog,
            ),
        ],
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _events.isEmpty
                ? const Center(child: Text('நிகழ்வுகள் எதுவும் இல்லை'))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    itemCount: _events.length,
                    itemBuilder: (context, index) {
                      final item = _events[index];
                      final date = DateTime.parse(item['event_date']);
                      final rsvps = (item['event_rsvps'] as List?) ?? [];
                      final myRsvp = rsvps.firstWhere(
                        (r) => r['user_id'] == currentUserId,
                        orElse: () => null,
                      );
                      final myStatus = myRsvp?['rsvp_status'];

                      return PartyGlassCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  item['title'] ?? '',
                                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.shade100,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${date.day}/${date.month}/${date.year}',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blue.shade900),
                                  ),
                                ),
                              ],
                            ),
                            if (item['location'] != null) ...[
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(Icons.location_on_outlined, size: 16, color: Colors.grey),
                                  const SizedBox(width: 4),
                                  Text(item['location'], style: const TextStyle(fontSize: 13, color: Colors.grey)),
                                ],
                              ),
                            ],
                            const SizedBox(height: 8),
                            Text(item['description'] ?? '', style: const TextStyle(fontSize: 14)),
                            const Divider(height: 20),

                            // RSVP Action Row
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'தங்களின் நிலை: ${myStatus == 'coming' ? 'வருகிறேன் (Coming)' : myStatus == 'cant_come' ? 'வர இயலவில்லை' : 'பதிவு செய்யப்படவில்லை'}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: myStatus == 'coming' ? Colors.green : Colors.grey.shade700,
                                  ),
                                ),
                                Row(
                                  children: [
                                    OutlinedButton(
                                      onPressed: () => _submitRsvp(item['id'], 'cant_come'),
                                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10)),
                                      child: const Text('வர இயலவில்லை', style: TextStyle(fontSize: 11)),
                                    ),
                                    const SizedBox(width: 8),
                                    ElevatedButton(
                                      onPressed: () => _submitRsvp(item['id'], 'coming'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.green,
                                        padding: const EdgeInsets.symmetric(horizontal: 12),
                                      ),
                                      child: const Text('வருகிறேன்', style: TextStyle(fontSize: 11)),
                                    ),
                                  ],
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
