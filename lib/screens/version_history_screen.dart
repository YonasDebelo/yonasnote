import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:kinetic_notes/models/note.dart';
import 'package:kinetic_notes/models/note_version.dart';
import 'package:kinetic_notes/providers/note_provider.dart';
import 'package:kinetic_notes/providers/version_provider.dart';
import 'package:kinetic_notes/services/note_content_service.dart';

/// Screen displaying snapshot versions of a note with instant rollback/restore.
class VersionHistoryScreen extends StatefulWidget {
  final Note note;
  final ValueChanged<NoteVersion>? onRestore;

  const VersionHistoryScreen({
    super.key,
    required this.note,
    this.onRestore,
  });

  static Future<NoteVersion?> show(BuildContext context, Note note) {
    return Navigator.of(context).push<NoteVersion>(
      MaterialPageRoute(
        builder: (ctx) => VersionHistoryScreen(
          note: note,
          onRestore: (ver) => Navigator.of(ctx).pop(ver),
        ),
      ),
    );
  }

  @override
  State<VersionHistoryScreen> createState() => _VersionHistoryScreenState();
}

class _VersionHistoryScreenState extends State<VersionHistoryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<VersionProvider>().loadVersionsForNote(widget.note.id);
    });
  }

  Future<void> _restoreVersion(NoteVersion version) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore Snapshot?'),
        content: Text(
          'Revert "${widget.note.title}" to Version ${version.versionNumber} captured on ${version.createdAt.toString().substring(0, 16)}?',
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
      final noteProvider = context.read<NoteProvider>();
      final reverted = widget.note.copyWith(
        title: version.title,
        content: version.content,
      );
      await noteProvider.updateNote(reverted, snapshotVersion: true);

      if (mounted) {
        if (widget.onRestore != null) {
          widget.onRestore!(version);
        } else {
          Navigator.of(context).pop(version);
        }
      }
    }
  }

  void _previewVersion(NoteVersion version) {
    final plainText = NoteContentService.instance.toPlainText(version.content);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Version ${version.versionNumber}: ${version.title}'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(plainText.isEmpty ? '(Empty Content)' : plainText),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.restore),
            label: const Text('Restore This Version'),
            onPressed: () {
              Navigator.of(ctx).pop();
              _restoreVersion(version);
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final versionProvider = context.watch<VersionProvider>();
    final versions = versionProvider.versionsForNote(widget.note.id);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Version Snapshots'),
      ),
      body: versionProvider.isLoading
          ? const Center(child: CircularProgressIndicator())
          : versions.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.history_toggle_off, size: 64, color: Colors.grey.shade400),
                      const SizedBox(height: 16),
                      Text(
                        'No previous snapshots saved yet.',
                        style: theme.textTheme.titleMedium?.copyWith(color: Colors.grey.shade600),
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Text(
                          'Kinetic Notes automatically takes local snapshots when significant changes are made, safeguarding against accidental deletions.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey.shade500),
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: versions.length,
                  itemBuilder: (context, index) {
                    final version = versions[index];
                    final preview = NoteContentService.instance.generateExcerpt(version.content, maxLength: 80);

                    return Card(
                      elevation: 1,
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Text('v${version.versionNumber}'),
                        ),
                        title: Text(
                          version.title.isEmpty ? 'Untitled' : version.title,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text(
                              preview.isEmpty ? '(Empty snapshot)' : preview,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Captured: ${version.createdAt.toString().substring(0, 16)}',
                              style: theme.textTheme.labelSmall?.copyWith(color: Colors.grey),
                            ),
                          ],
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.restore),
                          tooltip: 'Restore',
                          onPressed: () => _restoreVersion(version),
                        ),
                        onTap: () => _previewVersion(version),
                      ),
                    );
                  },
                ),
    );
  }
}
