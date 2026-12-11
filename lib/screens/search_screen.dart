import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:kinetic_notes/models/note.dart';
import 'package:kinetic_notes/providers/folder_provider.dart';
import 'package:kinetic_notes/providers/note_provider.dart';
import 'package:kinetic_notes/screens/note_editor_screen.dart';
import 'package:kinetic_notes/services/note_content_service.dart';
import 'package:kinetic_notes/widgets/lock_screen_widget.dart';

/// Full-text search screen for finding notes by title, body content, and keywords.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<NoteProvider>().clearSearch();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String query) {
    context.read<NoteProvider>().setSearchQuery(query);
  }

  Future<void> _openNote(Note note) async {
    final folderProvider = context.read<FolderProvider>();
    final blockingFolder =
        folderProvider.findBlockingLockedFolder(note.folderId);
    if (blockingFolder != null) {
      final unlocked = await LockScreenWidget.show(
        context: context,
        lockType: blockingFolder.lockType,
        storedPinHash: blockingFolder.pinHash,
        title: blockingFolder.name,
      );
      if (!unlocked || !mounted) return;
      folderProvider.unlockFolder(blockingFolder.id);
    }

    final noteProvider = context.read<NoteProvider>();
    if (noteProvider.isNoteLocked(note)) {
      final unlocked = await LockScreenWidget.show(
        context: context,
        lockType: note.lockType,
        storedPinHash: note.pinHash,
        title: note.title.isEmpty ? 'Protected Note' : note.title,
      );
      if (!unlocked || !mounted) return;
      noteProvider.unlockNote(note.id);
    }

    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => NoteEditorScreen(note: note),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final noteProvider = context.watch<NoteProvider>();
    final folderProvider = context.watch<FolderProvider>();
    final notes = noteProvider.notes;
    final query = noteProvider.searchQuery;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _searchController,
          autofocus: true,
          style: TextStyle(color: colorScheme.onSurface),
          decoration: InputDecoration(
            hintText: 'Search notes, contents, tags...',
            border: InputBorder.none,
            hintStyle: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
          onChanged: _onQueryChanged,
        ),
        actions: [
          if (_searchController.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear),
              onPressed: () {
                _searchController.clear();
                _onQueryChanged('');
              },
            ),
        ],
      ),
      body: query.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.search, size: 64, color: Colors.grey.shade400),
                  const SizedBox(height: 12),
                  Text(
                    'Search across all notes and indices',
                    style: theme.textTheme.bodyMedium?.copyWith(color: Colors.grey.shade600),
                  ),
                ],
              ),
            )
          : notes.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.sentiment_dissatisfied, size: 64, color: Colors.grey.shade400),
                      const SizedBox(height: 12),
                      Text(
                        'No notes match "$query"',
                        style: theme.textTheme.titleMedium?.copyWith(color: Colors.grey.shade700),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: notes.length,
                  itemBuilder: (context, index) {
                    final note = notes[index];
                    final isFolderProtected =
                        folderProvider.isFolderOrAncestorLocked(note.folderId);
                    final isProtected = note.isLocked || isFolderProtected;
                    final excerpt = isProtected
                        ? '🔒 Protected content'
                        : NoteContentService.instance
                            .generateExcerpt(note.content, maxLength: 100);

                    return Card(
                      elevation: 1,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Color(note.color).withValues(alpha: 0.8),
                          child: Icon(
                            isProtected ? Icons.lock : Icons.note,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        title: Text(
                          note.title.isEmpty ? 'Untitled Note' : note.title,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          excerpt,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                        onTap: () => _openNote(note),
                      ),
                    );
                  },
                ),
    );
  }
}
