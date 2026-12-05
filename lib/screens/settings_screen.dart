import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:kinetic_notes/providers/folder_provider.dart';
import 'package:kinetic_notes/providers/note_provider.dart';
import 'package:kinetic_notes/providers/tag_provider.dart';
import 'package:kinetic_notes/providers/theme_provider.dart';
import 'package:kinetic_notes/services/backup_service.dart';

/// Screen for app settings, theme toggling, and offline local backups.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  List<File> _localBackups = [];
  bool _isLoadingBackups = false;

  @override
  void initState() {
    super.initState();
    _loadBackups();
  }

  Future<void> _loadBackups() async {
    setState(() => _isLoadingBackups = true);
    final backups = await BackupService.instance.listBackups();
    if (!mounted) return;
    setState(() {
      _localBackups = backups;
      _isLoadingBackups = false;
    });
  }

  Future<void> _createBackup() async {
    final file = await BackupService.instance.createBackup();
    if (!mounted) return;
    if (file != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Backup created: ${file.path.split(Platform.pathSeparator).last}'),
          action: SnackBarAction(
            label: 'Export',
            onPressed: () => BackupService.instance.shareBackup(file),
          ),
        ),
      );
      _loadBackups();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to generate local backup.')),
      );
    }
  }

  Future<void> _restoreBackup(File file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore Backup?'),
        content: const Text(
          'Restoring this backup will replace current notes with the snapshot data. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await BackupService.instance.restoreFromFile(file);
      if (!mounted) return;
      if (success) {
        // Reload all state
        await context.read<FolderProvider>().loadFolders();
        await context.read<NoteProvider>().loadNotes();
        await context.read<TagProvider>().loadTags();

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Database restored successfully!')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to restore backup file.')),
        );
      }
    }
  }

  Future<void> _importBackupFromFile() async {
    final success = await BackupService.instance.pickAndRestoreBackup();
    if (!mounted) return;
    if (success) {
      await context.read<FolderProvider>().loadFolders();
      await context.read<NoteProvider>().loadNotes();
      await context.read<TagProvider>().loadTags();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('External backup restored successfully!')),
      );
      _loadBackups();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final themeProvider = context.watch<ThemeProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings & Security'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          // Privacy & Sovereignty Card
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [colorScheme.primaryContainer, colorScheme.tertiaryContainer],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.verified_user, color: colorScheme.primary),
                    const SizedBox(width: 8),
                    Text(
                      '100% Free & Local-First',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Kinetic Notes runs on your device with zero cloud lock-in, zero third-party ads, zero tracking, and zero locked paywalls. Your notes are stored entirely in your local SQLite engine.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),

          // Theme Settings
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'APPEARANCE',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.primary,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.brightness_6),
            title: const Text('Theme Mode'),
            subtitle: Text(
              themeProvider.isSystemMode
                  ? 'Follow System'
                  : (themeProvider.isDarkMode ? 'Dark Mode' : 'Light Mode'),
            ),
            trailing: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(
                  value: ThemeMode.light,
                  icon: Icon(Icons.light_mode, size: 16),
                  tooltip: 'Light',
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  icon: Icon(Icons.dark_mode, size: 16),
                  tooltip: 'Dark',
                ),
                ButtonSegment(
                  value: ThemeMode.system,
                  icon: Icon(Icons.brightness_auto, size: 16),
                  tooltip: 'System',
                ),
              ],
              selected: {themeProvider.themeMode},
              onSelectionChanged: (set) => themeProvider.setThemeMode(set.first),
            ),
          ),
          SwitchListTile(
            secondary: Icon(
              Icons.nightlight_round,
              color: themeProvider.isAmoled ? Colors.amber : colorScheme.onSurfaceVariant,
            ),
            title: Row(
              children: [
                const Text('AMOLED Deep-Black'),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.amber.shade700, width: 1),
                  ),
                  child: const Text(
                    '#000000',
                    style: TextStyle(
                      color: Colors.amber,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
            subtitle: const Text(
              'True pitch-black palette for OLED displays. Eliminates pixel power draw and delivers premium contrast.',
            ),
            value: themeProvider.isAmoled,
            onChanged: (val) => themeProvider.setAmoled(val),
          ),

          const Divider(),

          // Data Protection & Backup
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'DATA PROTECTION & BACKUPS',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.primary,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.archive_outlined),
            title: const Text('Create Local Encrypted Backup'),
            subtitle: const Text('Pack database and media into a .knbak bundle'),
            trailing: ElevatedButton(
              onPressed: _createBackup,
              child: const Text('Backup Now'),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.file_upload_outlined),
            title: const Text('Import Backup File'),
            subtitle: const Text('Restore from SD card, Drive, or external storage'),
            trailing: OutlinedButton(
              onPressed: _importBackupFromFile,
              child: const Text('Choose File'),
            ),
          ),

          if (_isLoadingBackups)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_localBackups.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                'Available Snapshots (${_localBackups.length})',
                style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            ..._localBackups.map((b) {
              final name = b.path.split(Platform.pathSeparator).last;
              return ListTile(
                dense: true,
                leading: const Icon(Icons.description, size: 20),
                title: Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.share, size: 18),
                      tooltip: 'Export',
                      onPressed: () => BackupService.instance.shareBackup(b),
                    ),
                    IconButton(
                      icon: const Icon(Icons.restore, size: 18),
                      tooltip: 'Restore',
                      onPressed: () => _restoreBackup(b),
                    ),
                  ],
                ),
              );
            }),
          ],

          const Divider(),

          // About Section
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'ABOUT',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.primary,
              ),
            ),
          ),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Kinetic Notes'),
            subtitle: Text('Version 1.0.0+1 • Premium Local Architecture'),
          ),
        ],
      ),
    );
  }
}
