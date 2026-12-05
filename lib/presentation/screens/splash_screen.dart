import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_constants.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/supabase_service.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import 'auth/signin_screen.dart';
import 'auth/signup_screen.dart';
import 'common/deep_link_task_resolver_screen.dart';
import 'language_selection_screen.dart';
import 'leader/leader_dashboard_screen.dart';
import 'member/member_home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;
  bool _hasLoadError = false;
  bool _isRetrying = false;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeIn,
    );

    _scaleAnimation = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutBack),
    );

    _animController.forward();
    _checkInitialNavigation();
  }

  Future<void> _checkInitialNavigation() async {
    await Future.delayed(const Duration(milliseconds: 1600));
    if (!mounted) return;

    final prefs = await SharedPreferences.getInstance();
    final hasChosenLanguage = prefs.containsKey(AppConstants.prefLanguage);

    if (!hasChosenLanguage) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const LanguageSelectionScreen(isFirstLaunch: true)),
      );
      return;
    }

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final status = await authProvider.loadCurrentUserProfile();

    if (!mounted) return;

    if (status == ProfileLoadStatus.error) {
      setState(() {
        _hasLoadError = true;
        _isRetrying = false;
      });
      return;
    }

    if (status == ProfileLoadStatus.ok && authProvider.userProfile != null) {
      final user = authProvider.userProfile!;
      // Set active party theme using party code (fallback to TVK if unavailable)
      Provider.of<ThemeProvider>(context, listen: false).setPartyCode(user.partyCode ?? 'TVK');

      final pendingToken = NotificationService.instance.pendingTaskToken;
      NotificationService.instance.pendingTaskToken = null;

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => user.isLeader ? const LeaderDashboardScreen() : const MemberHomeScreen(),
        ),
      );

      if (pendingToken != null && pendingToken.isNotEmpty) {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => DeepLinkTaskResolverScreen(token: pendingToken)),
        );
      }
    } else if (status == ProfileLoadStatus.notFound && authProvider.isAuthenticated) {
      // First-time signup (or fresh re-signup after deletion) missing profile row
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const SignUpScreen(skipEmailOtp: true)),
      );
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const SignInScreen()),
      );
    }
  }

  Future<void> _retryProfileLoad() async {
    setState(() {
      _isRetrying = true;
      _hasLoadError = false;
    });
    await _checkInitialNavigation();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final partyTheme = themeProvider.currentPartyTheme;

    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: partyTheme.headerGradient,
        ),
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Spacer(),
              ScaleTransition(
                scale: _scaleAnimation,
                child: FadeTransition(
                  opacity: _fadeAnimation,
                  child: Container(
                    width: 110,
                    height: 110,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Icon(
                        Icons.campaign_rounded,
                        size: 60,
                        color: partyTheme.primaryColor,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              FadeTransition(
                opacity: _fadeAnimation,
                child: Column(
                  children: [
                    Text(
                      AppConstants.appName,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      AppConstants.appNameEn,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withOpacity(0.9),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'சுயாதீன களப்பணி தளம் • Independent Platform',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (_hasLoadError) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    children: [
                      const Text(
                        'சுயவிவரத்தை ஏற்ற முடியவில்லை. இணைய இணைப்பைச் சரிபார்த்து மீண்டும் முயற்சிக்கவும்.\nFailed to load profile. Please check your connection and retry.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white, fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: partyTheme.primaryColor,
                            ),
                            onPressed: _isRetrying ? null : _retryProfileLoad,
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('மீண்டும் முயற்சி / Retry'),
                          ),
                          const SizedBox(width: 10),
                          TextButton(
                            onPressed: () async {
                              await Provider.of<AuthProvider>(context, listen: false).signOut();
                              if (!context.mounted) return;
                              Navigator.of(context).pushReplacement(
                                MaterialPageRoute(builder: (_) => const SignInScreen()),
                              );
                            },
                            child: const Text('Sign Out', style: TextStyle(color: Colors.white70)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ] else
                const CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white70),
                ),
              const SizedBox(height: 36),
            ],
          ),
        ),
      ),
    );
  }
}
