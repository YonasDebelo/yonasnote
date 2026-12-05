import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'package:kinetic_notes/utils/constants.dart';

/// Utilities for creating, restoring, listing and deleting Kinetic Notes
/// backups.
///
/// Backups are gzip-compressed JSON files stored in the app's documents
/// directory under a `backups/` sub-folder.
class BackupUtils {
  BackupUtils._();

  // ── Tables included in every backup ────────────────────────────────────

  static const List<String> _tables = [
    'folders',
    'notes',
    'tags',
    'note_tags',
    'note_links',
    'note_versions',
    'checklist_items',
    'settings',
  ];

  // ── Create Backup ──────────────────────────────────────────────────────

  /// Exports every supported table from [db] into a gzip-compressed JSON
  /// file and returns that [File].
  ///
  /// The backup filename encodes the creation timestamp so users can
  /// identify it later (e.g. `kinetic_notes_2026-11-06_094512.knbak`).
  static Future<File> createBackup(Database db) async {
    final backupDir = await _ensureBackupDirectory();

    // Serialise all tables into a single map.
    final Map<String, dynamic> payload = {
      'app': AppConstants.appName,
      'version': AppConstants.appVersion,
      'dbVersion': AppConstants.databaseVersion,
      'createdAt': DateTime.now().toIso8601String(),
      'tables': <String, dynamic>{},
    };

    for (final table in _tables) {
      try {
        final rows = await db.query(table);
        (payload['tables'] as Map<String, dynamic>)[table] = rows;
      } catch (_) {
        // Table may not exist yet – skip gracefully.
        (payload['tables'] as Map<String, dynamic>)[table] = <Map<String, dynamic>>[];
      }
    }

    // JSON → UTF-8 → GZIP.
    final jsonString = jsonEncode(payload);
    final jsonBytes = utf8.encode(jsonString);
    final compressed = gzip.encode(jsonBytes);

    // Write to file.
    final timestamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '')
        .replaceAll('-', '')
        .split('.')
        .first;
    final fileName =
        'kinetic_notes_$timestamp${AppConstants.backupFileExtension}';
    final file = File('${backupDir.path}/$fileName');
    await file.writeAsBytes(compressed, flush: true);

    return file;
  }

  // ── Restore Backup ─────────────────────────────────────────────────────

  /// Reads and decompresses [backupFile], then replaces the contents of
  /// every supported table in [db] with the backup data.
  ///
  /// Returns `true` on success.
  static Future<bool> restoreBackup(File backupFile, Database db) async {
    try {
      final compressedBytes = await backupFile.readAsBytes();
      final jsonBytes = gzip.decode(compressedBytes);
      final jsonString = utf8.decode(jsonBytes);
      final payload = jsonDecode(jsonString) as Map<String, dynamic>;

      // Basic validation.
      if (payload['app'] != AppConstants.appName) {
        return false;
      }

      final tables = payload['tables'] as Map<String, dynamic>?;
      if (tables == null) return false;

      // Use a transaction to ensure atomicity.
      await db.transaction((txn) async {
        // Clear existing data in reverse order to respect foreign keys.
        for (final table in _tables.reversed) {
          try {
            await txn.delete(table);
          } catch (_) {
            // Table may not exist.
          }
        }

        // Re-insert backed-up rows.
        for (final table in _tables) {
          final rows = tables[table];
          if (rows == null || rows is! List) continue;
          for (final row in rows) {
            if (row is Map<String, dynamic>) {
              try {
                await txn.insert(
                  table,
                  row,
                  conflictAlgorithm: ConflictAlgorithm.replace,
                );
              } catch (_) {
                // Skip individual rows that fail (schema drift etc.).
              }
            }
          }
        }
      });

      return true;
    } catch (_) {
      return false;
    }
  }

  // ── List Backups ───────────────────────────────────────────────────────

  /// Returns all backup files in the backup directory, sorted newest-first.
  static Future<List<File>> getBackupFiles() async {
    final backupDir = await _ensureBackupDirectory();
    final files = backupDir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith(AppConstants.backupFileExtension))
        .toList();

    // Sort by last-modified date descending.
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

    return files;
  }

  // ── Delete Backup ──────────────────────────────────────────────────────

  /// Permanently deletes [backupFile] from disk.
  static Future<void> deleteBackup(File backupFile) async {
    if (await backupFile.exists()) {
      await backupFile.delete();
    }
  }

  // ── Private Helpers ────────────────────────────────────────────────────

  /// Returns the backup directory, creating it if necessary.
  static Future<Directory> _ensureBackupDirectory() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final backupDir =
        Directory('${docsDir.path}/${AppConstants.backupDirectoryName}');
    if (!await backupDir.exists()) {
      await backupDir.create(recursive: true);
    }
    return backupDir;
  }
}
