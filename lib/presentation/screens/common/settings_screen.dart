import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/localization/app_localizations.dart';
import '../../providers/auth_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/account_settings_actions.dart';
import '../../widgets/disclaimer_banner.dart';
import '../../widgets/party_glass_card.dart';
import '../auth/signin_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final auth = Provider.of<AuthProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(loc.text('settings')),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const DisclaimerBanner(),
              const SizedBox(height: 16),

              // Appearance & Accessibility Section
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Text('தோற்றம் & அணுகல்தன்மை (Accessibility)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
              const SizedBox(height: 8),
              PartyGlassCard(
                child: Column(
                  children: [
                    // Language Switch
                    ListTile(
                      leading: const Icon(Icons.language_rounded),
                      title: Text(loc.text('language')),
                      subtitle: Text(themeProvider.locale.languageCode == 'ta' ? 'தமிழ் (முன்னிருப்பு)' : 'English'),
                      trailing: DropdownButton<String>(
                        value: themeProvider.locale.languageCode,
                        underline: const SizedBox.shrink(),
                        items: const [
                          DropdownMenuItem(value: 'ta', child: Text('தமிழ்')),
                          DropdownMenuItem(value: 'en', child: Text('English')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            themeProvider.setLocale(Locale(val));
                          }
                        },
                      ),
                    ),
                    const Divider(height: 1),

                    // Dark Mode
                    SwitchListTile(
                      secondary: const Icon(Icons.dark_mode_outlined),
                      value: themeProvider.isDarkMode,
                      onChanged: (val) => themeProvider.toggleDarkMode(val),
                      title: Text(loc.text('dark_mode')),
                    ),
                    const Divider(height: 1),

                    // Reduce Animations (Target 60fps & low-end fallback)
                    SwitchListTile(
                      secondary: const Icon(Icons.speed_rounded),
                      value: themeProvider.reduceAnimations,
                      onChanged: (val) => themeProvider.toggleReduceAnimations(val),
                      title: Text(loc.text('reduce_animations')),
                      subtitle: const Text('குறைந்த ரேம் (2GB) போன்களுக்கு ஏற்றது; செயலியை வேகமாக இயக்கும்.'),
                    ),
                    const Divider(height: 1),

                    // Large Text Option
                    SwitchListTile(
                      secondary: const Icon(Icons.text_fields_rounded),
                      value: themeProvider.largeTextEnabled,
                      onChanged: (val) => themeProvider.toggleLargeText(val),
                      title: Text(loc.text('large_text')),
                      subtitle: const Text('எழுத்துருக்களைப் பெரிதாக்கி எளிதாகப் படிக்க உதவும்.'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Privacy & DPDP Act Section
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Text('தனியுரிமை & பாதுகாப்பு (DPDP Act 2023)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
              const SizedBox(height: 8),
              PartyGlassCard(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.security_rounded),
                      title: const Text('தரவு பாதுகாப்பு சாசனம்'),
                      subtitle: const Text('டிஜிட்டல் தனிநபர் தரவு பாதுகாப்பு சட்டம் 2023-ன் கீழ் பாதுகாக்கப்பட்டது.'),
                      onTap: () {
                        showDialog(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('DPDP Act 2023 Compliance'),
                            content: const Text(
                              '1. உங்கள் தொலைபேசி எண், முகவரி மற்றும் சமூக ஊடக இணைப்புகள் அணித் தலைவரைத் தவிர வேறு யாருக்கும் பகிரப்படாது.\n'
                              '2. பொது சுயவிவரத்தில் உங்கள் நேரடி ஒப்புதல் இல்லாமல் விவரங்கள் தெரியாது.\n'
                              '3. கணக்கு நீக்கக் கோரிக்கை 30 நாட்கள் மீட்பு அவகாசம் கொண்டது.',
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('சரி')),
                            ],
                          ),
                        );
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.alternate_email_rounded),
                      title: const Text('ஹேண்டில் மாற்றுக (Rename Handle)'),
                      subtitle: Text('@${auth.userProfile?.handle ?? ''}'),
                      onTap: () => AccountSettingsActions.showRenameHandleDialog(context),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.file_download_outlined),
                      title: Text(loc.text('data_export')),
                      onTap: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('தரவு ஏற்றுமதி கோரிக்கை பதிவு செய்யப்பட்டது.')),
                        );
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.delete_forever_outlined, color: Colors.red),
                      title: const Text(
                        'நிரந்தர கணக்கு நீக்கம் (Permanent Delete Account)',
                        style: TextStyle(color: Colors.red, fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text('உங்கள் கணக்கு மற்றும் அனைத்து தரவுகளையும் நிரந்தரமாக நீக்கு'),
                      onTap: () => AccountSettingsActions.showPermanentDeleteDialog(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Sign Out
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await auth.signOut();
                      if (context.mounted) {
                        Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(builder: (_) => const SignInScreen()),
                          (route) => false,
                        );
                      }
                    },
                    icon: const Icon(Icons.logout_rounded, color: Colors.red),
                    label: Text(loc.text('logout'), style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.red),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 30),

              // Version Note
              Center(
                child: Text(
                  '${AppConstants.appName} v${AppConstants.appVersion}',
                  style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
