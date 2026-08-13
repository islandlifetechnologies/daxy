import 'package:flutter/material.dart';

class DaxyAnimation {
  const DaxyAnimation._();

  static const standardCurve = Curves.fastEaseInToSlowEaseOut;
  static const standardDuration = Duration(milliseconds: 300);
}

class DaxyPadding {
  const DaxyPadding._();

  static const sm = 4.0;
  static const md = 8.0;
  static const lg = 16.0;
  static const xl = 24.0;
}

class DaxyTheme {
  const DaxyTheme._();

  static final monospace = TextStyle(
    color: DaxyTheme.textPrimary,
    fontFamily: 'monospace',
    fontFamilyFallback: <String>['Courier', 'Courier New'],
  );

  // ── Core Palette ──
  static const accent = Color(0xFF7C3AED);
  static const accentBlue = Color(0xFF1F6FEB);
  static const accentCyan = Color(0xFF06B6D4);
  static const accentLight = Color(0xFFB794F4);
  static const background = Color(0xFF181818);
  static const backgroundDark = Color(0xFF101010);
  static const border = Color(0xFF30363D);
  static const cardBackground = Color(0xFF21262D);
  static const danger = Color(0xFFDA3633);
  static const dangerLight = Color(0xFFE67775);
  static const dialogBackground = Color(0xFF1C2128);
  static const elevatedBackground = Color(0xFF181818);
  static const error = Color(0xFFFF5252);
  static const gradientStart = Color(0xFF1A0B2E);
  static const iconOnAccent = Color(0xFF14141F);
  static const onSurface = Color(0xFFE0E0E0);
  static const onSurfaceDim = Color(0xFF9E9EAE);
  static const primary = Color(0xFF00BFA5);
  static const primaryContainer = Color(0xFF1DE9B6);
  static const secondary = Color(0xFF238636);
  static const snackBarBackground = Color(0xFF21262D);
  static const surface = Color(0xFF1E1E2C);
  static const surfaceContainer = Color(0xFF2A2A3D);
  static const textHint = Color(0xFF484F58);
  static const textPrimary = Color(0xFFE6EDF3);
  static const textSecondary = Color(0xFF8B949E);

  static ThemeData get theme {
    final base = ThemeData.dark(useMaterial3: true);

    return base.copyWith(
      colorScheme: const ColorScheme.dark(
        error: error,
        onSecondary: Colors.white,
        onSurface: onSurface,
        primary: primary,
        primaryContainer: primaryContainer,
        secondary: secondary,
        surface: surface,
        surfaceContainerHighest: surfaceContainer,
      ),
      canvasColor: background,
      dialogTheme: DialogThemeData(
        backgroundColor: background,
        shape: RoundedRectangleBorder(),
        titleTextStyle: TextStyle(
          color: onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
      ),
      dividerTheme: DividerThemeData(color: border),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: background,
          enabledMouseCursor: SystemMouseCursors.click,
          padding: const EdgeInsets.symmetric(
            horizontal: DaxyPadding.xl,
            vertical: DaxyPadding.lg,
          ),
          shape: RoundedRectangleBorder(),
          textStyle: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          enabledMouseCursor: SystemMouseCursors.click,
          shape: RoundedRectangleBorder(),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          mouseCursor: WidgetStateProperty.all<MouseCursor>(
            SystemMouseCursors.click,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: border),
        ),
        fillColor: background,
        filled: true,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: accent, width: 2),
        ),
        hintStyle: TextStyle(
          color: DaxyTheme.textPrimary.withValues(alpha: 0.5),
        ),
        labelStyle: const TextStyle(color: textSecondary),
      ),
      primaryColor: background,
      scaffoldBackgroundColor: background,
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: snackBarBackground,
        contentTextStyle: TextStyle(color: textPrimary),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: onSurfaceDim,
          enabledMouseCursor: SystemMouseCursors.click,
          shape: RoundedRectangleBorder(),
          textStyle: TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
        ),
      ),
    );
  }
}
