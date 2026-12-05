import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'package:kinetic_notes/utils/constants.dart';

/// Seed colour for Material 3 colour scheme generation.
const Color _seedColor = Color(0xFF3F51B5); // Indigo

// ─────────────────────────────────────────────────────────────────────────────
// Light Theme
// ─────────────────────────────────────────────────────────────────────────────

final ThemeData lightTheme = _buildTheme(Brightness.light);

// ─────────────────────────────────────────────────────────────────────────────
// Dark Theme
// ─────────────────────────────────────────────────────────────────────────────

final ThemeData darkTheme = _buildTheme(Brightness.dark);

// ─────────────────────────────────────────────────────────────────────────────
// AMOLED Pitch-Black Theme
// ─────────────────────────────────────────────────────────────────────────────

final ThemeData amoledTheme = _buildTheme(Brightness.dark, isAmoled: true);

class AppTheme {
  AppTheme._();
  static ThemeData get lightTheme => kineticNotesLightTheme;
  static ThemeData get darkTheme => kineticNotesDarkTheme;
  static ThemeData get amoledTheme => kineticNotesAmoledTheme;
}

final ThemeData kineticNotesLightTheme = lightTheme;
final ThemeData kineticNotesDarkTheme = darkTheme;
final ThemeData kineticNotesAmoledTheme = amoledTheme;

// ─────────────────────────────────────────────────────────────────────────────
// Builder
// ─────────────────────────────────────────────────────────────────────────────

ThemeData _buildTheme(Brightness brightness, {bool isAmoled = false}) {
  final baseScheme = ColorScheme.fromSeed(
    seedColor: _seedColor,
    brightness: brightness,
  );

  final ColorScheme colorScheme = isAmoled
      ? baseScheme.copyWith(
          surface: Colors.black,
          surfaceContainerLowest: Colors.black,
          surfaceContainerLow: const Color(0xFF070707),
          surfaceContainer: const Color(0xFF0E0E0E),
          surfaceContainerHigh: const Color(0xFF151515),
          surfaceContainerHighest: const Color(0xFF1E1E1E),
          onSurface: const Color(0xFFF5F5F5),
          onSurfaceVariant: const Color(0xFFA5A5A5),
          outline: const Color(0xFF333333),
          outlineVariant: const Color(0xFF222222),
          primary: const Color(0xFF818CF8),
          onPrimary: Colors.black,
          primaryContainer: const Color(0xFF1E1B4B),
          onPrimaryContainer: const Color(0xFFE0E7FF),
        )
      : baseScheme;

  final bool isDark = brightness == Brightness.dark;
  final Color textPrimaryColor = isAmoled
      ? const Color(0xFFF5F5F5)
      : (isDark ? const Color(0xFFF5F5F5) : const Color(0xFF1E1E1E));
  final Color textSecondaryColor = isAmoled
      ? const Color(0xFFA5A5A5)
      : (isDark ? const Color(0xFFA5A5A5) : const Color(0xFF666666));

  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    brightness: brightness,

    // ── Scaffold ───────────────────────────────────────────────────────────
    scaffoldBackgroundColor: isAmoled ? Colors.black : colorScheme.surface,
    canvasColor: isAmoled ? Colors.black : colorScheme.surface,

    // ── AppBar ─────────────────────────────────────────────────────────────
    appBarTheme: AppBarTheme(
      elevation: 0,
      scrolledUnderElevation: isAmoled ? 0 : 2,
      centerTitle: false,
      backgroundColor: isAmoled ? Colors.black : colorScheme.surface,
      foregroundColor: colorScheme.onSurface,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: colorScheme.onSurface,
        letterSpacing: -0.2,
      ),
    ),

    // ── Card ───────────────────────────────────────────────────────────────
    cardTheme: CardThemeData(
      elevation: isAmoled ? 0 : (isDark ? 2 : 1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.cardBorderRadius),
        side: isAmoled
            ? const BorderSide(color: Color(0xFF222222), width: 1)
            : BorderSide.none,
      ),
      color: isAmoled ? const Color(0xFF0A0A0A) : colorScheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    ),

    // ── Drawer ─────────────────────────────────────────────────────────────
    drawerTheme: DrawerThemeData(
      backgroundColor: isAmoled ? Colors.black : colorScheme.surface,
    ),

    // ── Dialog ─────────────────────────────────────────────────────────────
    dialogTheme: DialogThemeData(
      elevation: isAmoled ? 0 : 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: isAmoled
            ? const BorderSide(color: Color(0xFF262626), width: 1)
            : BorderSide.none,
      ),
      backgroundColor: isAmoled ? const Color(0xFF0E0E0E) : colorScheme.surfaceContainerHigh,
      titleTextStyle: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w600,
        color: colorScheme.onSurface,
      ),
    ),

    // ── BottomSheet ────────────────────────────────────────────────────────
    bottomSheetTheme: BottomSheetThemeData(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppConstants.bottomSheetBorderRadius),
        ),
      ),
      backgroundColor: isAmoled ? const Color(0xFF0A0A0A) : colorScheme.surfaceContainerLow,
      showDragHandle: true,
    ),

    // ── Input Decoration ───────────────────────────────────────────────────
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isAmoled
          ? const Color(0xFF0D0D0D)
          : colorScheme.surfaceContainerHighest.withAlpha(100),
      hintStyle: TextStyle(
        color: textSecondaryColor,
        fontSize: 14,
      ),
      labelStyle: TextStyle(
        color: textPrimaryColor,
        fontSize: 14,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: isAmoled
            ? const BorderSide(color: Color(0xFF262626))
            : BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: isAmoled
            ? const BorderSide(color: Color(0xFF262626))
            : BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colorScheme.primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),

    // ── Chip ───────────────────────────────────────────────────────────────
    chipTheme: ChipThemeData(
      backgroundColor: isAmoled
          ? const Color(0xFF141414)
          : colorScheme.surfaceContainerHighest,
      selectedColor: colorScheme.secondaryContainer,
      labelStyle: TextStyle(color: colorScheme.onSurface, fontSize: 13),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
      ),
    ),

    // ── Divider ────────────────────────────────────────────────────────────
    dividerTheme: DividerThemeData(
      color: isAmoled
          ? const Color(0xFF1E1E1E)
          : colorScheme.outlineVariant.withAlpha(80),
      thickness: 1,
      space: 1,
    ),

    // ── SnackBar ───────────────────────────────────────────────────────────
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),

    // ── Text Theme ─────────────────────────────────────────────────────────
    textTheme: TextTheme(
      displayLarge: TextStyle(fontSize: 57, fontWeight: FontWeight.w400, letterSpacing: -0.25, color: textPrimaryColor),
      displayMedium: TextStyle(fontSize: 45, fontWeight: FontWeight.w400, color: textPrimaryColor),
      displaySmall: TextStyle(fontSize: 36, fontWeight: FontWeight.w400, color: textPrimaryColor),
      headlineLarge: TextStyle(fontSize: 32, fontWeight: FontWeight.w600, letterSpacing: -0.2, color: textPrimaryColor),
      headlineMedium: TextStyle(fontSize: 28, fontWeight: FontWeight.w600, color: textPrimaryColor),
      headlineSmall: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: textPrimaryColor),
      titleLarge: TextStyle(fontSize: 22, fontWeight: FontWeight.w500, color: textPrimaryColor),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, letterSpacing: 0.15, color: textPrimaryColor),
      titleSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: 0.1, color: textPrimaryColor),
      bodyLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w400, letterSpacing: 0.5, color: textPrimaryColor),
      bodyMedium: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, letterSpacing: 0.25, color: textPrimaryColor),
      bodySmall: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, letterSpacing: 0.4, color: textSecondaryColor),
      labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: 0.1, color: textPrimaryColor),
      labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, letterSpacing: 0.5, color: textPrimaryColor),
      labelSmall: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, letterSpacing: 0.5, color: textSecondaryColor),
    ),
    primaryTextTheme: TextTheme(
      bodyLarge: TextStyle(color: textPrimaryColor),
      bodyMedium: TextStyle(color: textPrimaryColor),
    ),

    // ── Page Transitions ───────────────────────────────────────────────────
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
      },
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// ThemeNotifier — persists selected theme mode to a local file
// ─────────────────────────────────────────────────────────────────────────────

/// A [ChangeNotifier] that exposes and persists the user's [ThemeMode].
///
/// Persistence uses a simple plain-text file so this class has zero
/// dependency on the database layer (which may not be initialised yet when the
/// theme is loaded at startup).
class ThemeNotifier extends ChangeNotifier {
  ThemeNotifier() {
    _loadFromDisk();
  }

  ThemeMode _themeMode = ThemeMode.system;

  /// Current theme mode.
  ThemeMode get themeMode => _themeMode;

  /// Cycle through: system → light → dark → system.
  void toggleTheme() {
    switch (_themeMode) {
      case ThemeMode.system:
        _themeMode = ThemeMode.light;
      case ThemeMode.light:
        _themeMode = ThemeMode.dark;
      case ThemeMode.dark:
        _themeMode = ThemeMode.system;
    }
    notifyListeners();
    _saveToDisk();
  }

  /// Set a specific theme mode.
  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    _saveToDisk();
  }

  // ── Persistence helpers ──────────────────────────────────────────────────

  Future<File> _getSettingsFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/${AppConstants.appName.replaceAll(' ', '_').toLowerCase()}_theme.txt');
  }

  Future<void> _loadFromDisk() async {
    try {
      final file = await _getSettingsFile();
      if (await file.exists()) {
        final content = (await file.readAsString()).trim();
        switch (content) {
          case 'light':
            _themeMode = ThemeMode.light;
          case 'dark':
            _themeMode = ThemeMode.dark;
          default:
            _themeMode = ThemeMode.system;
        }
        notifyListeners();
      }
    } catch (_) {
      // Silently fall back to system theme on any I/O error.
    }
  }

  Future<void> _saveToDisk() async {
    try {
      final file = await _getSettingsFile();
      final label = switch (_themeMode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };
      await file.writeAsString(label);
    } catch (_) {
      // Best-effort persistence; non-critical failure.
    }
  }
}
