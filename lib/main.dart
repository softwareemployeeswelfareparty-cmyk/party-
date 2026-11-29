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
import 'presentation/screens/splash_screen.dart';
import 'presentation/widgets/error_boundary.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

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

class PoliticalPartyApp extends StatelessWidget {
  const PoliticalPartyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);

    return ErrorBoundary(
      child: MaterialApp(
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
        home: const SplashScreen(),
      ),
    );
  }
}
