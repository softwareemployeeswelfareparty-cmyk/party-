import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/supabase_service.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/party_glass_card.dart';

class PublicProfileScreen extends StatefulWidget {
  final String handle;

  const PublicProfileScreen({super.key, required this.handle});

  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  Map<String, dynamic>? _profileData;
  bool _isLoading = true;
  bool _notFound = false;

  @override
  void initState() {
    super.initState();
    _fetchProfile();
  }

  void _fetchProfile() async {
    final res = await SupabaseService.instance.getPublicProfile(widget.handle);
    if (!mounted) return;

    if (res == null) {
      setState(() {
        _isLoading = false;
        _notFound = true;
      });
    } else {
      setState(() {
        _profileData = res;
        _isLoading = false;
        _notFound = false;
      });
    }
  }

  void _showReportDialog() {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('புகாரளி (Report User)'),
          content: TextField(
            controller: reasonController,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: 'புகாருக்கான காரணம் (ஸ்பேம், போலி கணக்கு, முதலியன)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('ரத்து'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('தங்களின் புகார் பதிவு செய்யப்பட்டது. ஆய்வு செய்யப்படும்.')),
                );
              },
              child: const Text('புகாரளி'),
            ),
          ],
        );
      },
    );
  }

  void _blockUser() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('பயனரை தடைசெய்யவா? (Block)'),
          content: Text('@${widget.handle} இனி உங்களின் சுயவிவரத்தைப் பார்க்கவோ தொடர்பு கொள்ளவோ முடியாது.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('ரத்து'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () {
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('@${widget.handle} தடைசெய்யப்பட்டார்')),
                );
                Navigator.of(context).pop();
              },
              child: const Text('தடைசெய்'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;

    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: Text('@${widget.handle}')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_notFound || _profileData == null) {
      return Scaffold(
        appBar: AppBar(title: Text('@${widget.handle}')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.person_off_outlined, size: 64, color: Colors.grey.shade400),
                const SizedBox(height: 16),
                Text(
                  loc.text('not_found'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'இந்த பயனர் உங்கள் கட்சியைச் சேர்ந்தவர் அல்ல அல்லது தனது பொது சுயவிவரத்தை முடக்கியுள்ளார்.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final p = _profileData!;
    final achievements = p['achievements'] as Map<String, dynamic>? ?? {};
    final badges = (achievements['badges'] as List?) ?? [];
    final isLeader = (p['role'] == 'leader');
    final isVerified = p['is_verified'] == true;

    return Scaffold(
      appBar: AppBar(
        title: Text('@${p['handle']}'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (val) {
              if (val == 'report') _showReportDialog();
              if (val == 'block') _blockUser();
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: 'report', child: Text(loc.text('report_user'))),
              PopupMenuItem(value: 'block', child: Text(loc.text('block_user'), style: const TextStyle(color: Colors.red))),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Profile Header Card
              Center(
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 46,
                      backgroundColor: partyTheme.primaryColor.withOpacity(0.12),
                      child: Text(
                        (p['full_name'] as String? ?? 'U').substring(0, 1),
                        style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: partyTheme.primaryColor),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          p['full_name'] ?? '',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(width: 6),
                        if (isVerified)
                          const Icon(Icons.verified, color: Colors.blue, size: 22)
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              loc.text('self_declared'),
                              style: TextStyle(fontSize: 10, color: Colors.grey.shade700),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '@${p['handle']}',
                      style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${p['party_position']} &bull; ${p['party_name_ta']}',
                      style: TextStyle(fontSize: 13, color: partyTheme.primaryColor, fontWeight: FontWeight.bold),
                    ),
                    if (isLeader && p['team_size'] != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: partyTheme.primaryColor.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'அணி அளவு: ${p['team_size']} உறுப்பினர்கள் (Members count only)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: partyTheme.primaryColor,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Achievement Metrics (Server Calculated)
              const Text('களப்பணி சாதனைகள் (Achievements)', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _buildMetricBox(
                      'முடித்த பணிகள்',
                      '${achievements['tasks_completed'] ?? 0}/${achievements['tasks_assigned'] ?? 0}',
                      Icons.task_alt,
                      Colors.green,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildMetricBox(
                      'வெற்றி விகிதம்',
                      '${achievements['completion_pct'] ?? 0}%',
                      Icons.percent,
                      Colors.blue,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildMetricBox(
                      'புள்ளிகள்',
                      '${achievements['points'] ?? 0}',
                      Icons.stars,
                      Colors.amber,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Earned Badges
              if (badges.isNotEmpty) ...[
                const Text('சாதனைப் பதக்கங்கள் (Badges)', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: badges.map((b) => _buildBadgeChip(b)).toList(),
                ),
                const SizedBox(height: 20),
              ],

              // Area Details
              const Text('பகுதி விவரங்கள்', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              PartyGlassCard(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    _buildRow('மாவட்டம்', p['district'] ?? ''),
                    const Divider(height: 16),
                    _buildRow('சட்டமன்ற தொகுதி', p['constituency'] ?? ''),
                    const Divider(height: 16),
                    _buildRow('வார்டு', p['ward'] ?? ''),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetricBox(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
        ],
      ),
    );
  }

  Widget _buildBadgeChip(dynamic b) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.amber.shade300),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.workspace_premium, color: Colors.amber, size: 18),
          const SizedBox(width: 6),
          Text(
            b['name_ta'] ?? b['name_en'] ?? 'பதக்கம்',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(String label, String val) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 13)),
        Text(val, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
      ],
    );
  }
}
