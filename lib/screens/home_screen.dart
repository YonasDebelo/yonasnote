import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:kinetic_notes/models/enums.dart';
import 'package:kinetic_notes/models/folder.dart';
import 'package:kinetic_notes/models/note.dart';
import 'package:kinetic_notes/providers/folder_provider.dart';
import 'package:kinetic_notes/providers/note_provider.dart';
import 'package:kinetic_notes/providers/tag_provider.dart';
import 'package:kinetic_notes/screens/folder_management_screen.dart';
import 'package:kinetic_notes/screens/note_editor_screen.dart';
import 'package:kinetic_notes/screens/search_screen.dart';
import 'package:kinetic_notes/screens/settings_screen.dart';
import 'package:kinetic_notes/screens/tag_screen.dart';
import 'package:kinetic_notes/widgets/lock_screen_widget.dart';
import 'package:kinetic_notes/widgets/note_card.dart';

/// Main application home screen with infinite folder hierarchy drawer,
/// notes stream, breadcrumbs, search shortcut, and security locks.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  ViewMode _viewMode = ViewMode.list;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  Future<void> _loadData() async {
    await context.read<FolderProvider>().loadFolders();
    await context.read<NoteProvider>().loadNotes();
    await context.read<TagProvider>().loadTags();
  }

  void _createNote() async {
    final folderProvider = context.read<FolderProvider>();
    final currentFolder = folderProvider.currentFolder;

    // Check if current folder is locked
    if (currentFolder != null && folderProvider.isFolderLocked(currentFolder)) {
      final success = await LockScreenWidget.show(
        context: context,
        lockType: currentFolder.lockType,
        storedPinHash: currentFolder.pinHash,
        title: currentFolder.name,
      );
      if (!success) return;
      folderProvider.unlockFolder(currentFolder.id);
    }

    final targetFolderId = currentFolder?.id ??
        (folderProvider.rootFolders.isNotEmpty
            ? folderProvider.rootFolders.first.id
            : (await folderProvider.createFolder(name: 'Quick Notes')).id);

    final initialContent = (currentFolder != null &&
            currentFolder.isSmart &&
            currentFolder.smartTag != null &&
            currentFolder.smartTag!.trim().isNotEmpty)
        ? '[{"insert":"#${currentFolder.smartTag!.replaceAll('#', '').trim()} \\n"}]'
        : '[{"insert":"\\n"}]';

    final note = await context.read<NoteProvider>().createNote(
          title: '',
          content: initialContent,
          folderId: targetFolderId,
        );

    if (mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (ctx) => NoteEditorScreen(note: note),
        ),
      );
    }
  }

  Future<void> _openNote(Note note) async {
    final noteProvider = context.read<NoteProvider>();

    if (noteProvider.isNoteLocked(note)) {
      final success = await LockScreenWidget.show(
        context: context,
        lockType: note.lockType,
        storedPinHash: note.pinHash,
        title: note.title.isEmpty ? 'Protected Note' : note.title,
      );
      if (!success) return;
      noteProvider.unlockNote(note.id);
    }

    if (mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (ctx) => NoteEditorScreen(note: note),
        ),
      );
    }
  }

  Future<void> _selectFolder(Folder? folder) async {
    final folderProvider = context.read<FolderProvider>();
    if (folder != null && folderProvider.isFolderLocked(folder)) {
      final success = await LockScreenWidget.show(
        context: context,
        lockType: folder.lockType,
        storedPinHash: folder.pinHash,
        title: folder.name,
      );
      if (!success) return;
      folderProvider.unlockFolder(folder.id);
    }

    folderProvider.setCurrentFolder(folder);
    if (mounted) Navigator.of(context).pop(); // Close drawer
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final folderProvider = context.watch<FolderProvider>();
    final noteProvider = context.watch<NoteProvider>();

    final currentFolder = folderProvider.currentFolder;
    final breadcrumbs = folderProvider.getBreadcrumbs(currentFolder?.id);

    // Filter notes by current folder (or all notes if root)
    final notes = currentFolder == null
        ? noteProvider.sortedNotes
        : noteProvider.sortedNotesForFolder(currentFolder.id, folder: currentFolder);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    currentFolder?.name ?? 'All Notes',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (currentFolder != null && currentFolder.isSmart) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.auto_awesome, size: 12, color: colorScheme.primary),
                        const SizedBox(width: 4),
                        Text(
                          '#${currentFolder.smartTag?.replaceAll('#', '') ?? ''}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            if (breadcrumbs.length > 1)
              Text(
                breadcrumbs.map((f) => f.name).join(' › '),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: 'Search',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (ctx) => const SearchScreen()),
              );
            },
          ),
          IconButton(
            icon: Icon(_viewMode == ViewMode.list ? Icons.grid_view : Icons.view_agenda_outlined),
            tooltip: 'Toggle View',
            onPressed: () {
              setState(() {
                _viewMode = _viewMode == ViewMode.list ? ViewMode.grid : ViewMode.list;
              });
            },
          ),
          PopupMenuButton<String>(
            onSelected: (val) {
              switch (val) {
                case 'tags':
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (ctx) => const TagScreen()),
                  );
                  break;
                case 'settings':
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (ctx) => const SettingsScreen()),
                  );
                  break;
                case 'new_subfolder':
                  FolderManagementScreen.show(context, initialParentId: currentFolder?.id);
                  break;
              }
            },
            itemBuilder: (ctx) => [
              if (currentFolder != null)
                const PopupMenuItem(
                  value: 'new_subfolder',
                  child: Row(
                    children: [
                      Icon(Icons.create_new_folder_outlined),
                      SizedBox(width: 8),
                      Text('New Subfolder'),
                    ],
                  ),
                ),
              const PopupMenuItem(
                value: 'tags',
                child: Row(
                  children: [
                    Icon(Icons.tag),
                    SizedBox(width: 8),
                    Text('Browse Tags'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'settings',
                child: Row(
                  children: [
                    Icon(Icons.settings_outlined),
                    SizedBox(width: 8),
                    Text('Settings & Backup'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),

      // Infinite Folder Hierarchy Drawer
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer.withOpacity(0.4),
                ),
                child: Row(
                  children: [
                    Icon(Icons.folder_copy, color: colorScheme.primary, size: 28),
                    const SizedBox(width: 12),
                    Text(
                      'Folders & Index',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      tooltip: 'New Root Folder',
                      onPressed: () {
                        Navigator.of(context).pop();
                        FolderManagementScreen.show(context);
                      },
                    ),
                  ],
                ),
              ),

              // "All Notes" option
              ListTile(
                leading: Icon(
                  Icons.all_inbox_rounded,
                  color: currentFolder == null ? colorScheme.primary : null,
                ),
                title: Text(
                  'All Notes',
                  style: TextStyle(
                    fontWeight: currentFolder == null ? FontWeight.bold : FontWeight.normal,
                    color: currentFolder == null ? colorScheme.primary : null,
                  ),
                ),
                trailing: Text('${noteProvider.allNotes.length}'),
                selected: currentFolder == null,
                onTap: () => _selectFolder(null),
              ),

              const Divider(height: 1),

              // Recursive Folder Tree
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: folderProvider.rootFolders.map((rootFolder) {
                    return _buildFolderNode(rootFolder, 0);
                  }).toList(),
                ),
              ),

              // Drawer Footer Shortcuts
              const Divider(height: 1),
              ListTile(
                dense: true,
                leading: const Icon(Icons.tag),
                title: const Text('Tags Hierarchy'),
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (ctx) => const TagScreen()),
                  );
                },
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.settings),
                title: const Text('Settings & Offline Backup'),
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (ctx) => const SettingsScreen()),
                  );
                },
              ),
            ],
          ),
        ),
      ),

      // Notes Stream Body
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: notes.isEmpty
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.note_alt_outlined, size: 64, color: Colors.grey.shade400),
                    const SizedBox(height: 16),
                    Text(
                      currentFolder != null
                          ? 'No notes in "${currentFolder.name}"'
                          : 'No notes yet',
                      style: theme.textTheme.titleMedium?.copyWith(color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tap the + button below to create your first note.',
                      style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey.shade500),
                    ),
                  ],
                ),
              )
            : _viewMode == ViewMode.list
                ? ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: notes.length,
                    itemBuilder: (context, index) {
                      final note = notes[index];
                      return NoteCard(
                        note: note,
                        viewMode: ViewMode.list,
                        onTap: () => _openNote(note),
                      );
                    },
                  )
                : GridView.builder(
                    padding: const EdgeInsets.all(8),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: 0.95,
                    ),
                    itemCount: notes.length,
                    itemBuilder: (context, index) {
                      final note = notes[index];
                      return NoteCard(
                        note: note,
                        viewMode: ViewMode.grid,
                        onTap: () => _openNote(note),
                      );
                    },
                  ),
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createNote,
        icon: const Icon(Icons.edit_note),
        label: const Text('New Note'),
      ),
    );
  }

  /// Builds a tree node supporting infinite nesting
  Widget _buildFolderNode(Folder folder, int depth) {
    final folderProvider = context.watch<FolderProvider>();
    final children = folderProvider.childrenOf(folder.id);
    final isSelected = folderProvider.currentFolder?.id == folder.id;
    final isLocked = folderProvider.isFolderLocked(folder);
    final color = Color(folder.color);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(left: depth * 16.0),
          child: ListTile(
            dense: true,
            selected: isSelected,
            leading: Icon(
              isLocked
                  ? Icons.lock
                  : (folder.isSmart
                      ? Icons.auto_awesome
                      : Folder.getIconData(folder.icon, isOpen: children.isNotEmpty)),
              color: color,
              size: 20,
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    isLocked ? '●●●●● (Locked)' : folder.name,
                    style: TextStyle(
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isSelected ? Theme.of(context).colorScheme.primary : null,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (folder.isSmart && folder.smartTag != null && folder.smartTag!.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '#${folder.smartTag!.replaceAll('#', '')}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.add, size: 16),
                  tooltip: 'Add subfolder',
                  onPressed: () {
                    Navigator.of(context).pop();
                    FolderManagementScreen.show(context, initialParentId: folder.id);
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.edit, size: 16),
                  tooltip: 'Edit folder',
                  onPressed: () {
                    Navigator.of(context).pop();
                    FolderManagementScreen.show(context, existingFolder: folder);
                  },
                ),
              ],
            ),
            onTap: () => _selectFolder(folder),
          ),
        ),
        // Render child folders recursively (Infinite Hierarchy)
        ...children.map((child) => _buildFolderNode(child, depth + 1)),
      ],
    );
  }
}
