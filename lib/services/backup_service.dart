import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

import 'package:kinetic_notes/database/database_helper.dart';
import 'package:kinetic_notes/utils/backup_utils.dart';

/// Service coordinating backup creation, sharing, manual restoration,
/// and SD card / external storage export.
class BackupService {
  BackupService._internal();
  static final BackupService instance = BackupService._internal();

  /// Creates a complete offline backup file and returns it.
  Future<File?> createBackup() async {
    if (kIsWeb) return null;
    try {
      final db = await DatabaseHelper.instance.database;
      final file = await BackupUtils.createBackup(db);
      return file;
    } catch (e) {
      debugPrint('[BackupService] Failed to create backup: $e');
      return null;
    }
  }

  /// Exports/shares a backup file to external apps (Google Drive, SD card, etc.)
  Future<void> shareBackup(File backupFile) async {
    if (kIsWeb) return;
    try {
      final xFile = XFile(backupFile.path);
      await Share.shareXFiles([xFile], text: 'Kinetic Notes Encrypted Backup');
    } catch (e) {
      debugPrint('[BackupService] Share backup failed: $e');
    }
  }

  /// Prompts the user to pick a `.knbak` file from storage and restores the database.
  Future<bool> pickAndRestoreBackup() async {
    if (kIsWeb) return false;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
      );
      if (result == null || result.files.single.path == null) {
        return false;
      }

      final file = File(result.files.single.path!);
      final db = await DatabaseHelper.instance.database;
      final success = await BackupUtils.restoreBackup(file, db);
      return success;
    } catch (e) {
      debugPrint('[BackupService] Restore failed: $e');
      return false;
    }
  }

  /// Restores directly from a known local backup [File].
  Future<bool> restoreFromFile(File backupFile) async {
    if (kIsWeb) return false;
    try {
      final db = await DatabaseHelper.instance.database;
      return await BackupUtils.restoreBackup(backupFile, db);
    } catch (e) {
      debugPrint('[BackupService] Restore from file failed: $e');
      return false;
    }
  }

  /// Lists all local backup files in the app's backup directory.
  Future<List<File>> listBackups() async {
    if (kIsWeb) return [];
    return BackupUtils.getBackupFiles();
  }

  /// Deletes a backup file.
  Future<void> deleteBackup(File backupFile) async {
    if (kIsWeb) return;
    await BackupUtils.deleteBackup(backupFile);
  }
}
