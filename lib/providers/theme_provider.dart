import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'package:kinetic_notes/theme/app_theme.dart';
import 'package:kinetic_notes/utils/constants.dart';

/// Provider for managing app theme state with light, dark, and true AMOLED pitch-black modes.
class ThemeProvider extends ChangeNotifier {
  ThemeProvider() {
    _loadFromDisk();
  }

  ThemeMode _themeMode = ThemeMode.system;
  Color _accentColor = Colors.deepPurple;
  bool _isAmoled = false;

  // ---------------------------------------------------------------------------
  // Getters
  // ---------------------------------------------------------------------------

  ThemeMode get themeMode => _themeMode;

  Color get accentColor => _accentColor;

  bool get isAmoled => _isAmoled;

  bool get isDarkMode => _themeMode == ThemeMode.dark;

  bool get isLightMode => _themeMode == ThemeMode.light;

  bool get isSystemMode => _themeMode == ThemeMode.system;

  /// Light theme data.
  ThemeData get lightTheme => AppTheme.lightTheme;

  /// Dark theme data (returns true AMOLED pitch-black when [isAmoled] is enabled).
  ThemeData get darkTheme =>
      _isAmoled ? AppTheme.amoledTheme : AppTheme.darkTheme;

  // ---------------------------------------------------------------------------
  // Operations
  // ---------------------------------------------------------------------------

  /// Set the theme mode.
  void setThemeMode(ThemeMode mode) {
    _themeMode = mode;
    notifyListeners();
    _saveToDisk();
  }

  /// Toggle or set true pitch-black AMOLED mode.
  void setAmoled(bool value) {
    _isAmoled = value;
    if (_isAmoled && _themeMode != ThemeMode.dark) {
      _themeMode = ThemeMode.dark;
    }
    notifyListeners();
    _saveToDisk();
  }

  void toggleAmoled() {
    setAmoled(!_isAmoled);
  }

  /// Cycle through theme modes: System → Light → Dark → System.
  void cycleThemeMode() {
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

  /// Toggle between light and dark mode.
  void toggleTheme() {
    _themeMode = _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    notifyListeners();
    _saveToDisk();
  }

  /// Set the accent color.
  void setAccentColor(Color color) {
    _accentColor = color;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Persistence
  // ---------------------------------------------------------------------------

  Future<File?> _getSettingsFile() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      return File(
          '${dir.path}/${AppConstants.appName.replaceAll(' ', '_').toLowerCase()}_theme_v2.txt');
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadFromDisk() async {
    if (kIsWeb) return;
    try {
      final file = await _getSettingsFile();
      if (file != null && await file.exists()) {
        final content = (await file.readAsString()).trim();
        final parts = content.split(';');
        final modeStr = parts.isNotEmpty ? parts[0] : 'system';
        final amoledStr = parts.length > 1 ? parts[1] : 'false';

        switch (modeStr) {
          case 'light':
            _themeMode = ThemeMode.light;
          case 'dark':
            _themeMode = ThemeMode.dark;
          default:
            _themeMode = ThemeMode.system;
        }

        _isAmoled = amoledStr == 'true';
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _saveToDisk() async {
    if (kIsWeb) return;
    try {
      final file = await _getSettingsFile();
      if (file != null) {
        final modeStr = switch (_themeMode) {
          ThemeMode.light => 'light',
          ThemeMode.dark => 'dark',
          ThemeMode.system => 'system',
        };
        await file.writeAsString('$modeStr;$_isAmoled');
      }
    } catch (_) {}
  }
}
