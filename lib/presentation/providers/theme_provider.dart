import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_constants.dart';
import '../../core/constants/party_themes.dart';

class ThemeProvider extends ChangeNotifier {
  String _activePartyCode = 'TVK';
  Locale _locale = const Locale('ta'); // Default to Tamil
  bool _isDarkMode = false;
  bool _reduceAnimations = false;
  bool _largeTextEnabled = false;
  bool _isLowEndDevice = false;

  String get activePartyCode => _activePartyCode;
  Locale get locale => _locale;
  bool get isDarkMode => _isDarkMode;
  bool get reduceAnimations => _reduceAnimations || _isLowEndDevice;
  bool get largeTextEnabled => _largeTextEnabled;
  bool get isLowEndDevice => _isLowEndDevice;
  PartyThemeData get currentPartyTheme => PartyThemes.getTheme(_activePartyCode);

  ThemeProvider() {
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    _locale = Locale(prefs.getString(AppConstants.prefLanguage) ?? 'ta');
    _activePartyCode = prefs.getString(AppConstants.prefPartyCode) ?? 'TVK';
    _reduceAnimations = prefs.getBool(AppConstants.prefReduceAnimations) ?? false;
    _largeTextEnabled = prefs.getBool(AppConstants.prefLargeText) ?? false;
    _isDarkMode = prefs.getBool(AppConstants.prefDarkMode) ?? false;
    notifyListeners();
  }

  void setPartyCode(String code) async {
    _activePartyCode = code;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.prefPartyCode, code);
  }

  void setLocale(Locale loc) async {
    _locale = loc;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.prefLanguage, loc.languageCode);
  }

  void toggleDarkMode(bool val) async {
    _isDarkMode = val;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.prefDarkMode, val);
  }

  void toggleReduceAnimations(bool val) async {
    _reduceAnimations = val;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.prefReduceAnimations, val);
  }

  void toggleLargeText(bool val) async {
    _largeTextEnabled = val;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.prefLargeText, val);
  }

  ThemeData get themeData {
    final theme = currentPartyTheme;
    final baseFont = GoogleFonts.notoSansTamilTextTheme();

    final textTheme = _largeTextEnabled 
        ? baseFont.apply(fontSizeFactor: 1.2)
        : baseFont;

    return ThemeData(
      useMaterial3: true,
      brightness: _isDarkMode ? Brightness.dark : Brightness.light,
      primaryColor: theme.primaryColor,
      scaffoldBackgroundColor: _isDarkMode ? const Color(0xFF121212) : const Color(0xFFF8FAFC),
      colorScheme: ColorScheme.fromSeed(
        seedColor: theme.primaryColor,
        brightness: _isDarkMode ? Brightness.dark : Brightness.light,
        primary: theme.primaryColor,
        secondary: theme.secondaryColor,
        surface: _isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
      ),
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: theme.primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: GoogleFonts.notoSansTamil(
          fontSize: _largeTextEnabled ? 22 : 18,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: theme.primaryColor,
          foregroundColor: Colors.white,
          elevation: 2,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: GoogleFonts.notoSansTamil(
            fontSize: _largeTextEnabled ? 18 : 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 3,
        shadowColor: Colors.black.withOpacity(0.06),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        color: _isDarkMode ? const Color(0xFF242424) : Colors.white,
      ),
    );
  }
}
