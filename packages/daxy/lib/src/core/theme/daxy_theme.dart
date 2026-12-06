// Third-party widgets (e.g. FlexTable, TypeAheadField) still read
// `package:flutter/material.dart`'s Theme, so we bridge DaxyTheme to it.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as material;
import 'package:material_ui/material_ui.dart';

/// Shared animation defaults used across the GUI.
class const DaxyAnimation._() {
  /// The default easing curve for transitions.
  static const standardCurve = Curves.fastEaseInToSlowEaseOut;

  /// The default duration for transitions.
  static const standardDuration = Duration(milliseconds: 300);
}

/// A small scale of padding values used throughout the GUI.
class const DaxyPadding._() {
  /// Large (16 logical pixels).
  static const lg = 16.0;

  /// Medium (8 logical pixels).
  static const md = 8.0;

  /// Small (4 logical pixels).
  static const sm = 4.0;

  /// Extra-large (24 logical pixels).
  static const xl = 24.0;
}

/// The application's [ThemeData] and the color/typography constants that back it.
class const DaxyTheme._() {
  /// The primary accent color used for filled buttons and highlights.
  static const accent = Color(0xFF7C3AED);

  // ── Core Palette ──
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

  /// The monospace font used for code-like content (bodies, URIs, etc.).
  static final monospace = TextStyle(
    color: DaxyTheme.textPrimary,
    fontFamily: 'monospace',
    fontFamilyFallback: <String>['Courier', 'Courier New'],
  );

  /// Builds a matching `package:flutter/material.dart` dark [material.ThemeData]
  /// for third-party widgets (such as `FlexTable` and `TypeAheadField`) that
  /// read `material.Theme.of(context)` instead of `material_ui`'s theme.
  static material.ThemeData get materialTheme {
    final base = material.ThemeData.dark(useMaterial3: true);

    return base.copyWith(
      canvasColor: background,
      colorScheme: const material.ColorScheme.dark(
        error: error,
        onSecondary: Colors.white,
        onSurface: onSurface,
        primary: primary,
        primaryContainer: primaryContainer,
        secondary: secondary,
        surface: surface,
        surfaceContainerHighest: surfaceContainer,
      ),
      dividerTheme: const material.DividerThemeData(color: border),
      inputDecorationTheme: material.InputDecorationTheme(
        border: material.OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: material.OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: border),
        ),
        fillColor: background,
        filled: true,
        focusedBorder: material.OutlineInputBorder(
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
    );
  }

  /// Builds the app's dark [ThemeData], layering the Daxy palette and component
  /// styles on top of the Material 3 dark theme.
  static ThemeData get theme {
    final base = ThemeData.dark(useMaterial3: true);

    return base.copyWith(
      canvasColor: background,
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
          enabledMouseCursor: SystemMouseCursors.click,
          foregroundColor: background,
          padding: const EdgeInsets.symmetric(
            horizontal: DaxyPadding.xl,
            vertical: DaxyPadding.lg,
          ),
          shape: RoundedRectangleBorder(),
          textStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          enabledMouseCursor: SystemMouseCursors.click,
          foregroundColor: Colors.white,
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
          enabledMouseCursor: SystemMouseCursors.click,
          foregroundColor: onSurfaceDim,
          shape: RoundedRectangleBorder(),
          textStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }
}
