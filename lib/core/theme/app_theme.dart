import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class PastelStyle {
  final Color background;
  final Color foreground;
  final IconData icon;

  const PastelStyle({
    required this.background,
    required this.foreground,
    required this.icon,
  });
}

class AppTheme {
  // Hisabill Brand Palette (Deep Retail Navy + Warm Terracotta + Crisp Off-White)
  static const Color primaryColor = Color(0xFF122752); // Hisabill Brand Navy
  static const Color accentColor = Color(0xFFD16B3F); // Hisabill Terracotta
  static const Color inkColor = Color(0xFF101D3B);
  static const Color mutedText = Color(0xFF64748B);
  static const Color subtleText = Color(0xFF94A3B8);
  static const Color backgroundColor = Color(0xFFF6F7FA); // Crisp Cool Off-White
  static const Color surfaceColor = Colors.white;
  static const Color borderColor = Color(0xFFE4E8F1);
  static const Color softFill = Color(0xFFEEF1F7);

  // Semantic & Brand Accents
  static const Color secondaryColor = Color(0xFFD16B3F); // Terracotta Accent
  static const Color pulseGreen = Color(0xFF10B981);
  static const Color successColor = Color(0xFF16A34A);
  static const Color warningColor = Color(0xFFD97706);
  static const Color errorColor = Color(0xFFEF4444);
  static const Color darkSlate = Color(0xFF122752);
  static const Color darkNavy = Color(0xFF0C1A3A);

  static const List<(Color background, Color foreground)> _itemBadgePalettes = [
    (Color(0xFFEFF6FF), Color(0xFF2563EB)), // Cobalt Blue
    (Color(0xFFECFDF5), Color(0xFF059669)), // Emerald Green
    (Color(0xFFFFF7ED), Color(0xFFEA580C)), // Warm Orange
    (Color(0xFFF5F3FF), Color(0xFF7C3AED)), // Violet
    (Color(0xFFFDF2F8), Color(0xFFDB2777)), // Rose
    (Color(0xFFF0FDFA), Color(0xFF0D9488)), // Teal
    (Color(0xFFFFFBEB), Color(0xFFD97706)), // Amber
    (Color(0xFFEEF2FF), Color(0xFF4F46E5)), // Indigo
  ];

  /// Common product icon with deterministic pastel colors per item.
  static PastelStyle productPastelStyle(String name, {String? category}) {
    final key = '${name.trim().toLowerCase()}|${(category ?? '').trim().toLowerCase()}';
    var hash = 0;
    for (var i = 0; i < key.length; i++) {
      hash = (hash * 31 + key.codeUnitAt(i)) & 0x7fffffff;
    }
    final (bg, fg) = _itemBadgePalettes[hash % _itemBadgePalettes.length];
    return PastelStyle(
      background: bg,
      foreground: fg,
      icon: Icons.inventory_2_outlined,
    );
  }

  static final TextTheme textTheme = GoogleFonts.plusJakartaSansTextTheme()
      .copyWith(
        bodyLarge: GoogleFonts.plusJakartaSans(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: inkColor,
        ),
        labelLarge: GoogleFonts.plusJakartaSans(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          height: 1.0,
        ).copyWith(leadingDistribution: TextLeadingDistribution.even),
      );

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      visualDensity: VisualDensity.standard,
      primaryColor: primaryColor,
      scaffoldBackgroundColor: backgroundColor,
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
      ),
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryColor,
        primary: primaryColor,
        secondary: secondaryColor,
        surface: surfaceColor,
        error: errorColor,
        surfaceContainerLowest: surfaceColor,
        surfaceContainerLow: backgroundColor,
        surfaceContainer: surfaceColor,
        surfaceContainerHigh: surfaceColor,
        surfaceContainerHighest: softFill,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: borderColor),
        ),
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: inkColor,
          fontWeight: FontWeight.w800,
          fontSize: 18,
        ),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: mutedText,
          fontSize: 14,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surfaceColor,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: borderColor),
        ),
      ),
      textTheme: textTheme.apply(
        bodyColor: inkColor,
        displayColor: inkColor,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: backgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: inkColor,
          fontWeight: FontWeight.w700,
          fontSize: 18,
        ),
        iconTheme: const IconThemeData(color: inkColor),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: borderColor),
        ),
        color: surfaceColor,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceColor,
        hintStyle: const TextStyle(
          color: subtleText,
          fontWeight: FontWeight.normal,
          fontSize: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primaryColor, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: errorColor, width: 1.5),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          elevation: 0,
          visualDensity: VisualDensity.standard,
          alignment: Alignment.center,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          minimumSize: const Size(64, 46),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            height: 1.0,
            leadingDistribution: TextLeadingDistribution.even,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryColor,
          side: const BorderSide(color: borderColor, width: 1.2),
          backgroundColor: surfaceColor,
          visualDensity: VisualDensity.standard,
          alignment: Alignment.center,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          minimumSize: const Size(64, 46),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
            height: 1.0,
            leadingDistribution: TextLeadingDistribution.even,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primaryColor,
          visualDensity: VisualDensity.standard,
          alignment: Alignment.center,
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
            height: 1.0,
            leadingDistribution: TextLeadingDistribution.even,
          ),
        ),
      ),
    );
  }
}
