import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../providers/team_provider.dart';
import '../../widgets/party_glass_card.dart';

class EditRequestsScreen extends StatelessWidget {
  const EditRequestsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final teamProv = Provider.of<TeamProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('சுயவிவர திருத்தக் கோரிக்கைகள்'),
      ),
      body: SafeArea(
        child: teamProv.editRequests.isEmpty
            ? const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.check_circle_outline, size: 56, color: Colors.green),
                    SizedBox(height: 12),
                    Text('நிலுவையில் உள்ள திருத்தக் கோரிக்கைகள் எதுவும் இல்லை!'),
                  ],
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 12),
                itemCount: teamProv.editRequests.length,
                itemBuilder: (context, index) {
                  final req = teamProv.editRequests[index];
                  final profile = req['profiles'] as Map<String, dynamic>?;
                  final changes = req['requested_changes'] as Map<String, dynamic>? ?? {};

                  return PartyGlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile?['full_name'] ?? 'கள உறுப்பினர்',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Text(
                          '@${profile?['handle'] ?? 'member'}',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                        ),
                        const Divider(height: 16),
                        const Text(
                          'கோரப்பட்ட திருத்தங்கள்:',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        const SizedBox(height: 6),
                        ...changes.entries.map((e) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2.0),
                          child: Text(
                            '&bull; ${e.key}: ${e.value}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        )),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () => teamProv.reviewEditRequest(req['id'], false, rejectionReason: 'Leader rejected'),
                              child: const Text('நிராகரி', style: TextStyle(color: Colors.red)),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: () => teamProv.reviewEditRequest(req['id'], true),
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                              child: const Text('ஒப்புதல் அளி'),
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
