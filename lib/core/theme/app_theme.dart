import 'package:flutter/material.dart';

class AppColors {
  // Fond et surfaces ultra-premium (Thème Dark / Carbon)
  static const Color background = Color(0xFF090D16); // Deep space slate
  static const Color surface = Color(0xFF101726);    // Carte principale
  static const Color surfaceElevated = Color(0xFF162032); // Surfaces interactives
  static const Color surfaceLight = Color(0xFF1E2B42);
  static const Color border = Color(0xFF223049);     // Bordures subtiles
  static const Color borderHighlight = Color(0xFF3B82F6); // Bordure active

  // Accents vibrants
  static const Color primary = Color(0xFF6366F1);      // Indigo électrique
  static const Color primaryGlow = Color(0xFF4F46E5);
  static const Color secondary = Color(0xFF06B6D4);    // Cyber Cyan
  static const Color accentPurple = Color(0xFF8B5CF6); // Violet néon

  // Statuts & Indicateurs
  static const Color success = Color(0xFF10B981);      // Émeraude
  static const Color successGlow = Color(0x3310B981);
  static const Color warning = Color(0xFFF59E0B);      // Ambre
  static const Color danger = Color(0xFFEF4444);       // Rouge corail
  static const Color info = Color(0xFF38BDF8);         // Bleu ciel

  // Opérateurs de paiement
  static const Color waveBlue = Color(0xFF1DA1F2);
  static const Color orangeMoney = Color(0xFFFF6600);
  static const Color cashGreen = Color(0xFF059669);

  // Textes & Typographie
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);

  // Alias de compatibilité
  static const Color textMutedLight = textMuted;
  static const Color borderLight = border;
  static const Color borderDark = border;
  static const Color bgDark = background;
  static const Color primaryDark = Color(0xFF3730A3);
}

class AppTheme {
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.background,
      primaryColor: AppColors.primary,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.primary,
        secondary: AppColors.secondary,
        surface: AppColors.surface,
        error: AppColors.danger,
      ),
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: AppColors.textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shadowColor: AppColors.primary.withValues(alpha: 0.3),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          side: const BorderSide(color: AppColors.border),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceElevated,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        labelStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
        hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.primary.withValues(alpha: 0.2),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.secondary,
            );
          }
          return const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.textMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: AppColors.secondary, size: 24);
          }
          return const IconThemeData(color: AppColors.textMuted, size: 22);
        }),
      ),
    );
  }

  // Utiliser darkTheme par défaut pour une esthétique classe "Operations Center"
  static ThemeData get lightTheme => darkTheme;
}
