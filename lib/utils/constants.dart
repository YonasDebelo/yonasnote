import 'package:flutter/material.dart';

/// App-wide constants for Kinetic Notes.
class AppConstants {
  AppConstants._();

  // ── App Info ──────────────────────────────────────────────────────────────
  static const String appName = 'Kinetic Notes';
  static const String appVersion = '1.0.0';
  static const int appBuildNumber = 1;
  static const String appDescription =
      'Premium local-first note-taking app with infinite folders, '
      'biometric security, wiki-linking, and progressive checklists.';

  // ── Database ──────────────────────────────────────────────────────────────
  static const String databaseName = 'kinetic_notes.db';
  static const int databaseVersion = 1;

  // ── Folder Hierarchy ─────────────────────────────────────────────────────
  /// Safety limit to prevent infinitely deep folder nesting.
  static const int maxFolderDepth = 20;

  // ── Note Defaults ─────────────────────────────────────────────────────────
  /// Index into [AppNoteColors.colors] used for new notes/folders.
  static const int defaultNoteColorIndex = 0;

  /// Maximum length of generated note excerpts.
  static const int excerptMaxLength = 150;

  // ── Animation Durations ──────────────────────────────────────────────────
  static const Duration animFast = Duration(milliseconds: 150);
  static const Duration animDefault = Duration(milliseconds: 300);
  static const Duration animSlow = Duration(milliseconds: 500);
  static const Duration animPageTransition = Duration(milliseconds: 350);

  // ── Backup ────────────────────────────────────────────────────────────────
  static const String backupFileExtension = '.knbak';
  static const String backupDirectoryName = 'backups';

  // ── Theme Persistence ─────────────────────────────────────────────────────
  static const String themeSettingsKey = 'theme_mode';

  // ── Search ────────────────────────────────────────────────────────────────
  /// Debounce delay before executing a search query.
  static const Duration searchDebounce = Duration(milliseconds: 350);

  // ── UI ────────────────────────────────────────────────────────────────────
  static const double cardBorderRadius = 12.0;
  static const double bottomSheetBorderRadius = 20.0;
  static const EdgeInsets screenPadding =
      EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0);
}
