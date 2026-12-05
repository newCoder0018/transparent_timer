import 'package:flutter/material.dart';

class AppTheme {
  // Theme Colors - Dark
  static const Color darkBg = Color(0xFF0F172A); // Slate 900
  static const Color darkCard = Color(0xFF1E293B); // Slate 800
  static const Color darkCardBorder = Color(0xFF334155); // Slate 700
  static const Color darkTextPrimary = Color(0xFFF8FAFC); // Slate 50
  static const Color darkTextSecondary = Color(0xFF94A3B8); // Slate 400

  // Theme Colors - Light
  static const Color lightBg = Color(0xFFF8FAFC); // Slate 50
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightCardBorder = Color(0xFFE2E8F0); // Slate 200
  static const Color lightTextPrimary = Color(0xFF0F172A); // Slate 900
  static const Color lightTextSecondary = Color(0xFF64748B); // Slate 500

  // Accent Colors
  static const Color primary = Color(0xFF6366F1); // Indigo 500
  static const Color primaryLight = Color(0xFF818CF8); // Indigo 400
  static const Color secondary = Color(0xFF14B8A6); // Teal 500
  static const Color accentPurple = Color(0xFFA855F7); // Purple 500
  static const Color accentRose = Color(0xFFF43F5E); // Rose 500
  static const Color accentAmber = Color(0xFFF59E0B); // Amber 500
  static const Color accentGreen = Color(0xFF10B981); // Emerald 500

  // Category Theme Mapper
  static Color getCategoryColor(String categoryName) {
    switch (categoryName) {
      case 'is':
        return primary;
      case 'kisisel':
        return accentAmber;
      case 'saglik':
        return accentGreen;
      case 'egitim':
        return accentPurple;
      case 'alisveris':
        return accentRose;
      default:
        return Color(0xFF64748B); // Slate 500
    }
  }

  static IconData getCategoryIcon(String categoryName) {
    switch (categoryName) {
      case 'is':
        return Icons.work_outline_rounded;
      case 'kisisel':
        return Icons.person_outline_rounded;
      case 'saglik':
        return Icons.favorite_border_rounded;
      case 'egitim':
        return Icons.school_outlined;
      case 'alisveris':
        return Icons.shopping_bag_outlined;
      default:
        return Icons.notifications_none_rounded;
    }
  }

  static String getCategoryTitle(String categoryName) {
    switch (categoryName) {
      case 'is':
        return 'İş / Profesyonel';
      case 'kisisel':
        return 'Kişisel / Günlük';
      case 'saglik':
        return 'Sağlık / Yaşam';
      case 'egitim':
        return 'Eğitim / Öğrenim';
      case 'alisveris':
        return 'Alışveriş / İhtiyaç';
      default:
        return 'Diğer';
    }
  }

  // Priority Theme Mapper
  static Color getPriorityColor(String priorityName) {
    switch (priorityName) {
      case 'dusuk':
        return accentGreen;
      case 'orta':
        return accentAmber;
      case 'yuksek':
        return accentRose;
      default:
        return Colors.grey;
    }
  }

  static String getPriorityTitle(String priorityName) {
    switch (priorityName) {
      case 'dusuk':
        return 'Düşük';
      case 'orta':
        return 'Orta';
      case 'yuksek':
        return 'Yüksek';
      default:
        return 'Normal';
    }
  }

  // Dark ThemeData
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: darkBg,
      colorScheme: ColorScheme.dark(
        background: darkBg,
        surface: darkCard,
        primary: primary,
        secondary: secondary,
        onBackground: darkTextPrimary,
        onSurface: darkTextPrimary,
      ),
      cardTheme: CardThemeData(
        color: darkCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: darkCardBorder, width: 1),
        ),
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: darkTextPrimary),
        headlineMedium: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: darkTextPrimary),
        titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: darkTextPrimary),
        titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: darkTextPrimary),
        bodyLarge: TextStyle(fontSize: 16, color: darkTextPrimary),
        bodyMedium: TextStyle(fontSize: 14, color: darkTextSecondary),
        bodySmall: TextStyle(fontSize: 12, color: darkTextSecondary),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: darkBg,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: darkTextPrimary),
        iconTheme: IconThemeData(color: darkTextPrimary),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: darkCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
    );
  }

  // Light ThemeData
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: lightBg,
      colorScheme: ColorScheme.light(
        background: lightBg,
        surface: lightCard,
        primary: primary,
        secondary: secondary,
        onBackground: lightTextPrimary,
        onSurface: lightTextPrimary,
      ),
      cardTheme: CardThemeData(
        color: lightCard,
        elevation: 2,
        shadowColor: lightCardBorder.withOpacity(0.4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: lightCardBorder, width: 1),
        ),
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: lightTextPrimary),
        headlineMedium: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: lightTextPrimary),
        titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: lightTextPrimary),
        titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: lightTextPrimary),
        bodyLarge: TextStyle(fontSize: 16, color: lightTextPrimary),
        bodyMedium: TextStyle(fontSize: 14, color: lightTextSecondary),
        bodySmall: TextStyle(fontSize: 12, color: lightTextSecondary),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: lightBg,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: lightTextPrimary),
        iconTheme: IconThemeData(color: lightTextPrimary),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: lightCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
    );
  }
}
