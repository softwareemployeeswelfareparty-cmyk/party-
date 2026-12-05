import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'core/localization/app_localizations.dart';
import 'core/services/offline_sync_service.dart';
import 'core/services/notification_service.dart';
import 'core/services/supabase_service.dart';
import 'presentation/providers/auth_provider.dart';
import 'presentation/providers/gamification_provider.dart';
import 'presentation/providers/task_provider.dart';
import 'presentation/providers/team_provider.dart';
import 'presentation/providers/theme_provider.dart';
import 'presentation/screens/common/deep_link_task_resolver_screen.dart';
import 'presentation/screens/splash_screen.dart';
import 'presentation/widgets/error_boundary.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Prevent red screen in release/debug by replacing default ErrorWidget
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      color: Colors.white,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(Icons.refresh_rounded, size: 48, color: Color(0xFF800020)),
                SizedBox(height: 12),
                Text(
                  'செயலி மீட்டமைக்கப்படுகிறது...\n(App is recovering...)',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.black87),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  };

  // Fast asynchronous initialization
  try {
    await SupabaseService.initialize();
    OfflineSyncService.instance.initialize();
    await NotificationService.instance.initialize();
  } catch (e) {
    debugPrint('Service initialization note: $e');
  }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => TaskProvider()),
        ChangeNotifierProvider(create: (_) => TeamProvider()),
        ChangeNotifierProvider(create: (_) => GamificationProvider()),
      ],
      child: const PoliticalPartyApp(),
    ),
  );
}

class PoliticalPartyApp extends StatefulWidget {
  const PoliticalPartyApp({super.key});

  @override
  State<PoliticalPartyApp> createState() => _PoliticalPartyAppState();
}

class _PoliticalPartyAppState extends State<PoliticalPartyApp> {
  StreamSubscription<String>? _deepLinkSub;

  @override
  void initState() {
    super.initState();
    _deepLinkSub = NotificationService.instance.deepLinkStream.listen((token) {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      if (auth.isAuthenticated && auth.userProfile != null) {
        NotificationService.instance.pendingTaskToken = null;
        rootNavigatorKey.currentState?.push(
          MaterialPageRoute(
            builder: (_) => DeepLinkTaskResolverScreen(token: token),
          ),
        );
      }
      // If not yet logged in, NotificationService.pendingTaskToken stays set
      // and SplashScreen / OtpVerificationScreen / SignUpScreen will open it post-login.
    });
  }

  @override
  void dispose() {
    _deepLinkSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);

    return MaterialApp(
      navigatorKey: rootNavigatorKey,
      title: 'களப்பணி தளம்',
      debugShowCheckedModeBanner: false,
      theme: themeProvider.themeData,
      locale: themeProvider.locale,
      supportedLocales: const [
        Locale('ta'), // Tamil (Default)
        Locale('en'), // English
      ],
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        return ErrorBoundary(child: child ?? const SizedBox.shrink());
      },
      home: const SplashScreen(),
    );
  }
}
