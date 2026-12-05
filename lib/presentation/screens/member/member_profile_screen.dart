import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../providers/auth_provider.dart';
import '../../providers/gamification_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/account_settings_actions.dart';
import '../../widgets/party_glass_card.dart';

class MemberProfileScreen extends StatefulWidget {
  const MemberProfileScreen({super.key});

  @override
  State<MemberProfileScreen> createState() => _MemberProfileScreenState();
}

class _MemberProfileScreenState extends State<MemberProfileScreen> {
  late bool _showPublicProfile;

  @override
  void initState() {
    super.initState();
    final user = Provider.of<AuthProvider>(context, listen: false).userProfile;
    _showPublicProfile = user?.showPublicProfile ?? false;
  }

  void _exportData() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('தங்களின் அனைத்து தகவல்களும் (DPDP Act 2023) JSON கோப்பாக தயார் செய்யப்படுகிறது...')),
    );
  }

  void _confirmDeleteAccount() {
    AccountSettingsActions.showPermanentDeleteDialog(context);
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final auth = Provider.of<AuthProvider>(context);
    final gameProv = Provider.of<GamificationProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;
    final user = auth.userProfile;

    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('எனது சுயவிவரம்'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar & Basic Info Card
              Center(
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 44,
                      backgroundColor: partyTheme.primaryColor.withOpacity(0.12),
                      child: Text(
                        user.fullName.isNotEmpty ? user.fullName.substring(0, 1) : 'U',
                        style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: partyTheme.primaryColor),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          user.fullName,
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(width: 6),
                        if (user.isVerified)
                          const Icon(Icons.verified, color: Colors.blue, size: 20)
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
                      '@${user.handle}',
                      style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${user.partyPosition} &bull; ${partyTheme.nameTa}',
                      style: TextStyle(fontSize: 13, color: partyTheme.primaryColor, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // DPDP Public Profile Toggle
              PartyGlassCard(
                margin: EdgeInsets.zero,
                child: SwitchListTile(
                  value: _showPublicProfile,
                  onChanged: (val) {
                    setState(() {
                      _showPublicProfile = val;
                    });
                  },
                  title: Text(
                    loc.text('show_public_profile'),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  subtitle: const Text(
                    'இயக்கினால் மட்டுமே ஒரே கட்சியின் பிற உறுப்பினர்கள் உங்களின் சாதனைகளைப் பார்க்க முடியும்.',
                    style: TextStyle(fontSize: 12),
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const SizedBox(height: 16),

              // Private Info Notice
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.lock_outline, color: Colors.blue.shade900, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'தகவல் பாதுகாப்பு: தங்களின் தொலைபேசி எண், முகவரி மற்றும் சமூக ஊடக இணைப்புகள் தங்களின் அணித் தலைவருக்கு மட்டுமே தெரியும்.',
                        style: TextStyle(fontSize: 12, color: Colors.blue.shade900),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Profile Details
              Text('களப்பணி விவரங்கள்', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              PartyGlassCard(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    _buildDetailRow('மாவட்டம்', user.district),
                    const Divider(height: 16),
                    _buildDetailRow('சட்டமன்ற தொகுதி', user.constituency),
                    const Divider(height: 16),
                    _buildDetailRow('வார்டு / பகுதி', user.ward),
                    const Divider(height: 16),
                    _buildDetailRow('பொறுப்பு', user.partyPosition),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // DPDP Act 2023 Compliance Actions
              Text('தனியுரிமை மற்றும் தரவு மேலாண்மை (DPDP Act)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.alternate_email_rounded, color: Colors.indigo),
                title: const Text('ஹேண்டில் மாற்றுக (Rename Handle)'),
                subtitle: Text('@${user.handle}'),
                onTap: () => AccountSettingsActions.showRenameHandleDialog(context),
              ),
              ListTile(
                leading: const Icon(Icons.download_rounded, color: Colors.blue),
                title: Text(loc.text('data_export')),
                subtitle: const Text('தங்களின் அனைத்து தகவல்களையும் ஏற்றுமதி செய்க'),
                onTap: _exportData,
              ),
              ListTile(
                leading: const Icon(Icons.delete_forever_outlined, color: Colors.red),
                title: const Text(
                  'நிரந்தர கணக்கு நீக்கம் (Permanent Delete Account)',
                  style: TextStyle(color: Colors.red),
                ),
                subtitle: const Text('மீட்டெடுக்க முடியாத நிரந்தர கணக்கு மற்றும் தரவு நீக்கம்'),
                onTap: _confirmDeleteAccount,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 14)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
      ],
    );
  }
}
