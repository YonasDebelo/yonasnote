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
import 'package:kinetic_notes/theme/app_colors.dart';
import 'package:kinetic_notes/widgets/lock_screen_widget.dart';
import 'package:kinetic_notes/widgets/note_card.dart';

/// Main application home screen with folder-first navigation,
/// root-level notes, contextual folder creation, breadcrumbs, and locks.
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

  Future<bool> _ensureFolderUnlocked(Folder folder) async {
    final folderProvider = context.read<FolderProvider>();
    if (!folderProvider.isFolderLocked(folder)) return true;

    final success = await LockScreenWidget.show(
      context: context,
      lockType: folder.lockType,
      storedPinHash: folder.pinHash,
      title: folder.name,
    );
    if (success) {
      folderProvider.unlockFolder(folder.id);
    }
    return success;
  }

  Future<void> _createNote() async {
    final folderProvider = context.read<FolderProvider>();
    final currentFolder = folderProvider.currentFolder;

    if (currentFolder != null) {
      final unlocked = await _ensureFolderUnlocked(currentFolder);
      if (!unlocked || !mounted) return;
    }

    final initialContent = (currentFolder != null &&
            currentFolder.isSmart &&
            currentFolder.smartTag != null &&
            currentFolder.smartTag!.trim().isNotEmpty)
        ? '[{"insert":"#${currentFolder.smartTag!.replaceAll('#', '').trim()} \\n"}]'
        : '[{"insert":"\\n"}]';

    final note = await context.read<NoteProvider>().createNote(
          title: '',
          content: initialContent,
          folderId: currentFolder?.id,
        );

    if (mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (ctx) => NoteEditorScreen(note: note),
        ),
      );
    }
  }

  Future<void> _createContextualFolder() async {
    final folderProvider = context.read<FolderProvider>();
    final currentFolder = folderProvider.currentFolder;

    if (currentFolder != null) {
      final unlocked = await _ensureFolderUnlocked(currentFolder);
      if (!unlocked || !mounted) return;
    }

    final createdName = await showDialog<({String name, int color})>(
      context: context,
      builder: (ctx) => _CreateFolderDialog(
        parentFolderName: currentFolder?.name,
      ),
    );

    if (createdName == null || !mounted) return;
    await folderProvider.createFolder(
      name: createdName.name,
      parentId: currentFolder?.id,
      color: createdName.color,
    );
  }

  Future<void> _openNote(Note note) async {
    final folderProvider = context.read<FolderProvider>();
    final blockingFolder = folderProvider.findBlockingLockedFolder(note.folderId);
    if (blockingFolder != null) {
      final folderUnlocked = await _ensureFolderUnlocked(blockingFolder);
      if (!folderUnlocked || !mounted) return;
    }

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

  Future<void> _openFolder(Folder? folder, {bool closeDrawer = false}) async {
    final folderProvider = context.read<FolderProvider>();
    if (folder != null) {
      final unlocked = await _ensureFolderUnlocked(folder);
      if (!unlocked) return;
    }

    folderProvider.setCurrentFolder(folder);
    if (closeDrawer && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final folderProvider = context.watch<FolderProvider>();
    final noteProvider = context.watch<NoteProvider>();

    final currentFolder = folderProvider.currentFolder;
    final isCurrentFolderLocked =
        currentFolder != null && folderProvider.isFolderLocked(currentFolder);
    final breadcrumbs = folderProvider.getBreadcrumbs(currentFolder?.id);

    final childFolders = isCurrentFolderLocked
        ? const <Folder>[]
        : (currentFolder == null
            ? folderProvider.rootFolders
            : folderProvider.childrenOf(currentFolder.id));

    final notes = isCurrentFolderLocked
        ? const <Note>[]
        : (currentFolder == null
            ? noteProvider.sortedNotesForFolder(null)
            : noteProvider.sortedNotesForFolder(
                currentFolder.id,
                folder: currentFolder,
              ));

    return PopScope(
      canPop: currentFolder == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && currentFolder != null) {
          folderProvider.navigateToFolder(currentFolder.parentId);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      currentFolder?.name ?? 'Kinetic Notes',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (currentFolder != null && currentFolder.isSmart) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome,
                            size: 12,
                            color: colorScheme.primary,
                          ),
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
            if (currentFolder != null)
              IconButton(
                icon: const Icon(Icons.arrow_upward_rounded),
                tooltip: 'Up to Parent Folder',
                onPressed: () =>
                    folderProvider.navigateToFolder(currentFolder.parentId),
              ),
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
              icon: Icon(
                _viewMode == ViewMode.list
                    ? Icons.grid_view
                    : Icons.view_agenda_outlined,
              ),
              tooltip: 'Toggle View',
              onPressed: () {
                setState(() {
                  _viewMode = _viewMode == ViewMode.list
                      ? ViewMode.grid
                      : ViewMode.list;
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
                  case 'settings':
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (ctx) => const SettingsScreen(),
                      ),
                    );
                  case 'new_folder':
                    _createContextualFolder();
                }
              },
              itemBuilder: (ctx) => [
                PopupMenuItem(
                  value: 'new_folder',
                  child: Row(
                    children: [
                      const Icon(Icons.create_new_folder_outlined),
                      const SizedBox(width: 8),
                      Text(
                        currentFolder == null
                            ? 'New Folder'
                            : 'New Subfolder',
                      ),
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
                    color: colorScheme.primaryContainer.withValues(alpha: 0.4),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.folder_copy,
                        color: colorScheme.primary,
                        size: 28,
                      ),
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

                // Home (Root) navigation option
                ListTile(
                  leading: Icon(
                    Icons.home_outlined,
                    color: currentFolder == null ? colorScheme.primary : null,
                  ),
                  title: Text(
                    'Home',
                    style: TextStyle(
                      fontWeight: currentFolder == null
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: currentFolder == null ? colorScheme.primary : null,
                    ),
                  ),
                  trailing: Text('${noteProvider.sortedRootNotes.length}'),
                  selected: currentFolder == null,
                  onTap: () => _openFolder(null, closeDrawer: true),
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
                      MaterialPageRoute(
                        builder: (ctx) => const SettingsScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),

        // Folder-First Body: Top contextual bar + Folders + Notes
        body: Column(
          children: [
            _buildTopActionBar(
              context: context,
              currentFolder: currentFolder,
              breadcrumbs: breadcrumbs,
            ),
            Expanded(
              child: isCurrentFolderLocked
                  ? _buildLockedFolderGate(context, currentFolder)
                  : RefreshIndicator(
                      onRefresh: _loadData,
                      child: (childFolders.isEmpty && notes.isEmpty)
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                SizedBox(
                                  height:
                                      MediaQuery.of(context).size.height * 0.55,
                                  child: Center(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 24,
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            currentFolder != null
                                                ? Icons.folder_open_outlined
                                                : Icons.note_alt_outlined,
                                            size: 64,
                                            color: Colors.grey.shade400,
                                          ),
                                          const SizedBox(height: 16),
                                          Text(
                                            currentFolder != null
                                                ? 'No folders or notes in "${currentFolder.name}"'
                                                : 'No folders or root notes yet',
                                            textAlign: TextAlign.center,
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            'Tap + New Folder above or New Note below to get started.',
                                            textAlign: TextAlign.center,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: Colors.grey.shade500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : _buildFolderAndNoteContent(
                              context: context,
                              childFolders: childFolders,
                              notes: notes,
                            ),
                    ),
            ),
          ],
        ),

        floatingActionButton: FloatingActionButton.extended(
          onPressed: _createNote,
          icon: const Icon(Icons.edit_note),
          label: const Text('New Note'),
        ),
      ),
    );
  }

  Widget _buildTopActionBar({
    required BuildContext context,
    required Folder? currentFolder,
    required List<Folder> breadcrumbs,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _openFolder(null),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.home_outlined,
                            size: 16,
                            color: currentFolder == null
                                ? colorScheme.primary
                                : colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Home',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: currentFolder == null
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                              fontWeight: currentFolder == null
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  for (final crumb in breadcrumbs) ...[
                    Icon(
                      Icons.chevron_right,
                      size: 16,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: crumb.id == currentFolder?.id
                          ? null
                          : () => _openFolder(crumb),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Text(
                          crumb.name,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: crumb.id == currentFolder?.id
                                ? colorScheme.primary
                                : colorScheme.onSurfaceVariant,
                            fontWeight: crumb.id == currentFolder?.id
                                ? FontWeight.bold
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonalIcon(
            onPressed: _createContextualFolder,
            icon: const Icon(Icons.create_new_folder_outlined, size: 18),
            label: const Text('+ New Folder'),
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLockedFolderGate(BuildContext context, Folder folder) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline, size: 56, color: colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              folder.name,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'This folder is locked. Unlock to view its contents.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => _ensureFolderUnlocked(folder),
              icon: const Icon(Icons.lock_open),
              label: const Text('Unlock Folder'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFolderAndNoteContent({
    required BuildContext context,
    required List<Folder> childFolders,
    required List<Note> notes,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (childFolders.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Text(
                'FOLDERS',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => _buildFolderTile(context, childFolders[index]),
              childCount: childFolders.length,
            ),
          ),
        ],
        if (notes.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text(
                'NOTES',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          if (_viewMode == ViewMode.list)
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final note = notes[index];
                  return NoteCard(
                    note: note,
                    viewMode: ViewMode.list,
                    onTap: () => _openNote(note),
                  );
                },
                childCount: notes.length,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.all(8),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: 0.95,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final note = notes[index];
                    return NoteCard(
                      note: note,
                      viewMode: ViewMode.grid,
                      onTap: () => _openNote(note),
                    );
                  },
                  childCount: notes.length,
                ),
              ),
            ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 88)),
      ],
    );
  }

  Widget _buildFolderTile(BuildContext context, Folder folder) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final folderProvider = context.watch<FolderProvider>();
    final noteProvider = context.watch<NoteProvider>();
    final isLocked = folderProvider.isFolderLocked(folder);
    final childCount = folderProvider.childrenOf(folder.id).length;
    final noteCount =
        noteProvider.notesForFolder(folder.id, folder: folder).length;
    final folderColor = Color(folder.color);

    final String subtitleText;
    if (isLocked) {
      subtitleText = 'Locked folder';
    } else if (folder.isSmart &&
        folder.smartTag != null &&
        folder.smartTag!.isNotEmpty) {
      subtitleText = 'Smart #${folder.smartTag!.replaceAll('#', '')} • $noteCount notes';
    } else {
      final parts = <String>[
        if (childCount > 0) '$childCount ${childCount == 1 ? 'folder' : 'folders'}',
        '$noteCount ${noteCount == 1 ? 'note' : 'notes'}',
      ];
      subtitleText = parts.join(' • ');
    }

    return Card(
      elevation: 0.5,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: folderColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            folder.isSmart
                ? Icons.auto_awesome
                : Folder.getIconData(
                    folder.icon,
                    isOpen: !isLocked && childCount > 0,
                  ),
            color: folderColor,
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                folder.name,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isLocked) ...[
              const SizedBox(width: 6),
              Icon(
                Icons.lock,
                size: 16,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ],
        ),
        subtitle: Text(
          subtitleText,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: Icon(
          isLocked ? Icons.lock_outline : Icons.chevron_right,
          size: 20,
          color: colorScheme.onSurfaceVariant,
        ),
        onTap: () => _openFolder(folder),
        onLongPress: () async {
          final unlocked = await _ensureFolderUnlocked(folder);
          if (!unlocked || !context.mounted) return;
          FolderManagementScreen.show(context, existingFolder: folder);
        },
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
              folder.isSmart
                  ? Icons.auto_awesome
                  : Folder.getIconData(
                      folder.icon,
                      isOpen: !isLocked && children.isNotEmpty,
                    ),
              color: color,
              size: 20,
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    folder.name,
                    style: TextStyle(
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isSelected
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isLocked) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.lock,
                    size: 15,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ],
                if (folder.isSmart &&
                    folder.smartTag != null &&
                    folder.smartTag!.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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
                  onPressed: () async {
                    final unlocked = await _ensureFolderUnlocked(folder);
                    if (!unlocked || !mounted) return;
                    Navigator.of(context).pop();
                    FolderManagementScreen.show(
                      context,
                      initialParentId: folder.id,
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.edit, size: 16),
                  tooltip: 'Edit folder',
                  onPressed: () async {
                    final unlocked = await _ensureFolderUnlocked(folder);
                    if (!unlocked || !mounted) return;
                    Navigator.of(context).pop();
                    FolderManagementScreen.show(
                      context,
                      existingFolder: folder,
                    );
                  },
                ),
              ],
            ),
            onTap: () => _openFolder(folder, closeDrawer: true),
          ),
        ),
        // Do not expose child folders while the parent folder is locked
        if (!isLocked)
          ...children.map((child) => _buildFolderNode(child, depth + 1)),
      ],
    );
  }
}

class _CreateFolderDialog extends StatefulWidget {
  const _CreateFolderDialog({this.parentFolderName});

  final String? parentFolderName;

  @override
  State<_CreateFolderDialog> createState() => _CreateFolderDialogState();
}

class _CreateFolderDialogState extends State<_CreateFolderDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  int _selectedColor = AppColors.palette.first.toARGB32();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.of(context).pop((
        name: _nameController.text.trim(),
        color: _selectedColor,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AlertDialog(
      title: Text(
        widget.parentFolderName == null ? 'New Folder' : 'New Subfolder',
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.parentFolderName != null) ...[
                Text(
                  'Inside "${widget.parentFolderName}"',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: colorScheme.onSurface),
                decoration: InputDecoration(
                  labelText: 'Folder name',
                  hintText: 'Enter folder name...',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (val) => val == null || val.trim().isEmpty
                    ? 'Please enter a folder name'
                    : null,
                onFieldSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AppColors.palette.take(6).map((c) {
                  final colorVal = c.toARGB32();
                  final isSelected = _selectedColor == colorVal;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedColor = colorVal),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.outlineVariant,
                          width: isSelected ? 2.5 : 1,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Create'),
        ),
      ],
    );
  }
}
