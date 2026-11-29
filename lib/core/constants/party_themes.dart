import 'package:flutter/material.dart';

class PartyThemeData {
  final String code;
  final String nameEn;
  final String nameTa;
  final Color primaryColor;
  final Color secondaryColor;
  final Color accentColor;
  final Color gradientStart;
  final Color gradientEnd;
  final Color cardBackground;
  final Color badgeBackground;
  final Color badgeText;

  const PartyThemeData({
    required this.code,
    required this.nameEn,
    required this.nameTa,
    required this.primaryColor,
    required this.secondaryColor,
    required this.accentColor,
    required this.gradientStart,
    required this.gradientEnd,
    required this.cardBackground,
    required this.badgeBackground,
    required this.badgeText,
  });

  LinearGradient get headerGradient => LinearGradient(
    colors: [gradientStart, gradientEnd],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

class PartyThemes {
  static const Map<String, PartyThemeData> parties = {
    'TVK': PartyThemeData(
      code: 'TVK',
      nameEn: 'Tamilaga Vettri Kazhagam',
      nameTa: 'தமிழக வெற்றிக் கழகம்',
      primaryColor: Color(0xFF800020), // Maroon
      secondaryColor: Color(0xFFFFD700), // Gold
      accentColor: Color(0xFFD4AF37),
      gradientStart: Color(0xFF800020),
      gradientEnd: Color(0xFFA00028),
      cardBackground: Color(0xFFFFFDF5),
      badgeBackground: Color(0xFFFFF8E1),
      badgeText: Color(0xFF800020),
    ),
    'DMK': PartyThemeData(
      code: 'DMK',
      nameEn: 'Dravida Munnetra Kazhagam',
      nameTa: 'திராவிட முன்னேற்றக் கழகம்',
      primaryColor: Color(0xFF1A1A1A), // Black
      secondaryColor: Color(0xFFE50914), // Red
      accentColor: Color(0xFFD32F2F),
      gradientStart: Color(0xFF1A1A1A),
      gradientEnd: Color(0xFFD32F2F),
      cardBackground: Color(0xFFFAFAFA),
      badgeBackground: Color(0xFFFFEBEE),
      badgeText: Color(0xFFC62828),
    ),
    'AIADMK': PartyThemeData(
      code: 'AIADMK',
      nameEn: 'All India Anna Dravida Munnetra Kazhagam',
      nameTa: 'அனைத்திந்திய அண்ணா திராவிட முன்னேற்றக் கழகம்',
      primaryColor: Color(0xFF1B5E20), // Dark Green
      secondaryColor: Color(0xFFD32F2F), // Red
      accentColor: Color(0xFF000000), // Black
      gradientStart: Color(0xFF1B5E20),
      gradientEnd: Color(0xFF2E7D32),
      cardBackground: Color(0xFFF1F8E9),
      badgeBackground: Color(0xFFE8F5E9),
      badgeText: Color(0xFF1B5E20),
    ),
    'BJP': PartyThemeData(
      code: 'BJP',
      nameEn: 'Bharatiya Janata Party',
      nameTa: 'பாரதிய ஜனதா கட்சி',
      primaryColor: Color(0xFFFF9933), // Saffron
      secondaryColor: Color(0xFF138808), // Green
      accentColor: Color(0xFF000080),
      gradientStart: Color(0xFFFF9933),
      gradientEnd: Color(0xFFE67E22),
      cardBackground: Color(0xFFFFFBF5),
      badgeBackground: Color(0xFFFFF3E0),
      badgeText: Color(0xFFE65100),
    ),
    'INC': PartyThemeData(
      code: 'INC',
      nameEn: 'Indian National Congress',
      nameTa: 'இந்திய தேசிய காங்கிரஸ்',
      primaryColor: Color(0xFF0055A5), // Blue
      secondaryColor: Color(0xFF388E3C), // Green
      accentColor: Color(0xFF1976D2),
      gradientStart: Color(0xFF0055A5),
      gradientEnd: Color(0xFF1976D2),
      cardBackground: Color(0xFFF5F9FD),
      badgeBackground: Color(0xFFE3F2FD),
      badgeText: Color(0xFF0D47A1),
    ),
    'NTK': PartyThemeData(
      code: 'NTK',
      nameEn: 'Naam Tamilar Katchi',
      nameTa: 'நாம் தமிழர் கட்சி',
      primaryColor: Color(0xFFB71C1C), // Deep Crimson
      secondaryColor: Color(0xFFFBC02D), // Yellow
      accentColor: Color(0xFF212121),
      gradientStart: Color(0xFFB71C1C),
      gradientEnd: Color(0xFFD32F2F),
      cardBackground: Color(0xFFFFF8F8),
      badgeBackground: Color(0xFFFFEBEE),
      badgeText: Color(0xFFB71C1C),
    ),
    'PMK': PartyThemeData(
      code: 'PMK',
      nameEn: 'Pattali Makkal Katchi',
      nameTa: 'பாட்டாளி மக்கள் கட்சி',
      primaryColor: Color(0xFFF57F17), // Mango Yellow
      secondaryColor: Color(0xFF1565C0), // Blue
      accentColor: Color(0xFFD32F2F),
      gradientStart: Color(0xFFF57F17),
      gradientEnd: Color(0xFFFBC02D),
      cardBackground: Color(0xFFFFFDE7),
      badgeBackground: Color(0xFFFFFDE7),
      badgeText: Color(0xFFF57F17),
    ),
  };

  static PartyThemeData getTheme(String? code) {
    if (code != null && parties.containsKey(code)) {
      return parties[code]!;
    }
    return parties['TVK']!; // Default to TVK
  }
}
