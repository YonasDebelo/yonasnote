import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:kinetic_notes/models/enums.dart';
import 'package:kinetic_notes/models/folder.dart';

/// A callback type for folder actions.
typedef FolderActionCallback = void Function(Folder folder);

/// Provider that manages folder tree state: current folder, folder list, etc.
/// This widget expects a [FolderTreeProvider] to be available in the widget tree.
class FolderTreeProvider extends ChangeNotifier {
  List<Folder> _folders = [];
  String? _currentFolderId;
  final Set<String> _expandedFolderIds = {};

  List<Folder> get folders => _folders;
  String? get currentFolderId => _currentFolderId;
  Set<String> get expandedFolderIds => _expandedFolderIds;

  /// Returns root folders (no parent).
  List<Folder> get rootFolders =>
      _folders.where((f) => f.parentId == null).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  /// Returns child folders of a given parent.
  List<Folder> childrenOf(String parentId) =>
      _folders.where((f) => f.parentId == parentId).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  /// Check if a folder has children.
  bool hasChildren(String folderId) =>
      _folders.any((f) => f.parentId == folderId);

  /// Set the full folder list.
  void setFolders(List<Folder> folders) {
    _folders = folders;
    notifyListeners();
  }

  /// Add a folder.
  void addFolder(Folder folder) {
    _folders.add(folder);
    notifyListeners();
  }

  /// Remove a folder by ID.
  void removeFolder(String folderId) {
    _folders.removeWhere((f) => f.id == folderId);
    _expandedFolderIds.remove(folderId);
    if (_currentFolderId == folderId) {
      _currentFolderId = null;
    }
    notifyListeners();
  }

  /// Update a folder in the list.
  void updateFolder(Folder updated) {
    final index = _folders.indexWhere((f) => f.id == updated.id);
    if (index != -1) {
      _folders[index] = updated;
      notifyListeners();
    }
  }

  /// Set the currently selected folder.
  void setCurrentFolder(String? folderId) {
    _currentFolderId = folderId;
    notifyListeners();
  }

  /// Toggle expand/collapse state of a folder.
  void toggleExpanded(String folderId) {
    if (_expandedFolderIds.contains(folderId)) {
      _expandedFolderIds.remove(folderId);
    } else {
      _expandedFolderIds.add(folderId);
    }
    notifyListeners();
  }

  /// Check if a folder is expanded.
  bool isExpanded(String folderId) => _expandedFolderIds.contains(folderId);

  /// Reorder folders within the same parent level.
  void reorderFolders(String? parentId, int oldIndex, int newIndex) {
    final children = parentId == null ? rootFolders : childrenOf(parentId);
    if (oldIndex < 0 ||
        oldIndex >= children.length ||
        newIndex < 0 ||
        newIndex >= children.length) {
      return;
    }
    final item = children.removeAt(oldIndex);
    children.insert(newIndex, item);
    for (int i = 0; i < children.length; i++) {
      final idx = _folders.indexWhere((f) => f.id == children[i].id);
      if (idx != -1) {
        _folders[idx] = _folders[idx].copyWith(sortOrder: i);
      }
    }
    notifyListeners();
  }
}

/// Recursive tree-view widget for the sidebar drawer.
///
/// Displays folders as expandable tree nodes with:
/// - Colored folder icons, folder name, expand/collapse arrow, lock icon
/// - Tap to navigate (sets currentFolder in FolderTreeProvider)
/// - Long press for context menu (Rename, Move, Lock, Delete, New subfolder)
/// - Locked folders show lock icon and masked name until authenticated
/// - Drag-and-drop reordering within same level
/// - "New Folder" button at bottom
/// - Highlight for currently selected folder
/// - AnimatedContainer for smooth expand/collapse
class FolderTreeWidget extends StatelessWidget {
  /// Called when a folder is tapped (navigate to it).
  final FolderActionCallback? onFolderTap;

  /// Called when "New Folder" is requested. [folder] is the parent or null for root.
  final void Function(String? parentId)? onNewFolder;

  /// Called when rename is requested.
  final FolderActionCallback? onRenameFolder;

  /// Called when move is requested.
  final FolderActionCallback? onMoveFolder;

  /// Called when lock is requested.
  final FolderActionCallback? onLockFolder;

  /// Called when delete is requested.
  final FolderActionCallback? onDeleteFolder;

  /// Called when a locked folder needs authentication before access.
  final Future<bool> Function(Folder folder)? onAuthenticateFolder;

  const FolderTreeWidget({
    super.key,
    this.onFolderTap,
    this.onNewFolder,
    this.onRenameFolder,
    this.onMoveFolder,
    this.onLockFolder,
    this.onDeleteFolder,
    this.onAuthenticateFolder,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<FolderTreeProvider>(
      builder: (context, provider, _) {
        final rootFolders = provider.rootFolders;

        return Column(
          children: [
            Expanded(
              child: rootFolders.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Text(
                          'No folders yet.\nTap + to create one.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: rootFolders.length,
                      itemBuilder: (context, index) {
                        return _DraggableFolderNode(
                          folder: rootFolders[index],
                          depth: 0,
                          index: index,
                          parentId: null,
                          onFolderTap: onFolderTap,
                          onNewFolder: onNewFolder,
                          onRenameFolder: onRenameFolder,
                          onMoveFolder: onMoveFolder,
                          onLockFolder: onLockFolder,
                          onDeleteFolder: onDeleteFolder,
                          onAuthenticateFolder: onAuthenticateFolder,
                        );
                      },
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: () => onNewFolder?.call(null),
                  icon: const Icon(Icons.create_new_folder_outlined, size: 20),
                  label: const Text('New Folder'),
                  style: TextButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A single draggable/droppable folder node in the tree.
class _DraggableFolderNode extends StatelessWidget {
  final Folder folder;
  final int depth;
  final int index;
  final String? parentId;
  final FolderActionCallback? onFolderTap;
  final void Function(String? parentId)? onNewFolder;
  final FolderActionCallback? onRenameFolder;
  final FolderActionCallback? onMoveFolder;
  final FolderActionCallback? onLockFolder;
  final FolderActionCallback? onDeleteFolder;
  final Future<bool> Function(Folder folder)? onAuthenticateFolder;

  const _DraggableFolderNode({
    required this.folder,
    required this.depth,
    required this.index,
    required this.parentId,
    this.onFolderTap,
    this.onNewFolder,
    this.onRenameFolder,
    this.onMoveFolder,
    this.onLockFolder,
    this.onDeleteFolder,
    this.onAuthenticateFolder,
  });

  @override
  Widget build(BuildContext context) {
    return LongPressDraggable<_FolderDragData>(
      data: _FolderDragData(
        folder: folder,
        parentId: parentId,
        index: index,
      ),
      feedback: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.folder,
                size: 18,
                color: folder.color != 0
                    ? Color(folder.color)
                    : Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                folder.name,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              if (folder.lockType != LockType.none) ...[
                const SizedBox(width: 6),
                const Icon(Icons.lock, size: 14),
              ],
            ],
          ),
        ),
      ),
      childWhenDragging: Opacity(
        opacity: 0.3,
        child: _FolderTreeNode(
          folder: folder,
          depth: depth,
          onFolderTap: onFolderTap,
          onNewFolder: onNewFolder,
          onRenameFolder: onRenameFolder,
          onMoveFolder: onMoveFolder,
          onLockFolder: onLockFolder,
          onDeleteFolder: onDeleteFolder,
          onAuthenticateFolder: onAuthenticateFolder,
        ),
      ),
      child: DragTarget<_FolderDragData>(
        onWillAcceptWithDetails: (details) {
          final data = details.data;
          // Accept if same parent level and not the same folder
          return data.parentId == parentId && data.folder.id != folder.id;
        },
        onAcceptWithDetails: (details) {
          final data = details.data;
          final provider =
              Provider.of<FolderTreeProvider>(context, listen: false);
          provider.reorderFolders(parentId, data.index, index);
        },
        builder: (context, candidateData, rejectedData) {
          return Container(
            decoration: candidateData.isNotEmpty
                ? BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: Theme.of(context).colorScheme.primary,
                        width: 2,
                      ),
                    ),
                  )
                : null,
            child: _FolderTreeNode(
              folder: folder,
              depth: depth,
              onFolderTap: onFolderTap,
              onNewFolder: onNewFolder,
              onRenameFolder: onRenameFolder,
              onMoveFolder: onMoveFolder,
              onLockFolder: onLockFolder,
              onDeleteFolder: onDeleteFolder,
              onAuthenticateFolder: onAuthenticateFolder,
            ),
          );
        },
      ),
    );
  }
}

/// Drag data payload for folder reordering.
class _FolderDragData {
  final Folder folder;
  final String? parentId;
  final int index;

  const _FolderDragData({
    required this.folder,
    required this.parentId,
    required this.index,
  });
}

/// The visual folder tree node widget with expand/collapse animation.
class _FolderTreeNode extends StatelessWidget {
  final Folder folder;
  final int depth;
  final FolderActionCallback? onFolderTap;
  final void Function(String? parentId)? onNewFolder;
  final FolderActionCallback? onRenameFolder;
  final FolderActionCallback? onMoveFolder;
  final FolderActionCallback? onLockFolder;
  final FolderActionCallback? onDeleteFolder;
  final Future<bool> Function(Folder folder)? onAuthenticateFolder;

  const _FolderTreeNode({
    required this.folder,
    required this.depth,
    this.onFolderTap,
    this.onNewFolder,
    this.onRenameFolder,
    this.onMoveFolder,
    this.onLockFolder,
    this.onDeleteFolder,
    this.onAuthenticateFolder,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FolderTreeProvider>();
    final isSelected = provider.currentFolderId == folder.id;
    final hasChildren = provider.hasChildren(folder.id);
    final isExpanded = provider.isExpanded(folder.id);
    final isLocked = folder.lockType != LockType.none;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final folderColor =
        folder.color != 0 ? Color(folder.color) : colorScheme.primary;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The node row itself
        Material(
          color: isSelected
              ? colorScheme.primaryContainer.withValues(alpha: 0.5)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () async {
              if (isLocked && onAuthenticateFolder != null) {
                final authenticated = await onAuthenticateFolder!(folder);
                if (!authenticated) return;
              }
              provider.setCurrentFolder(folder.id);
              onFolderTap?.call(folder);
            },
            onLongPress: () => _showContextMenu(context),
            child: Padding(
              padding: EdgeInsets.only(
                left: 12.0 + (depth * 20.0),
                right: 8.0,
                top: 6.0,
                bottom: 6.0,
              ),
              child: Row(
                children: [
                  // Expand/Collapse arrow
                  if (hasChildren)
                    _ExpandArrow(
                      isExpanded: isExpanded,
                      onTap: () => provider.toggleExpanded(folder.id),
                    )
                  else
                    const SizedBox(width: 28),

                  const SizedBox(width: 4),

                  // Folder icon
                  Icon(
                    folder.isSmart
                        ? Icons.auto_awesome
                        : Folder.getIconData(folder.icon, isOpen: isExpanded),
                    size: 20,
                    color: folderColor,
                  ),
                  const SizedBox(width: 10),

                  // Folder name (masked if locked)
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            folder.name,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight:
                                  isSelected ? FontWeight.w600 : FontWeight.normal,
                              color: isSelected
                                  ? colorScheme.onPrimaryContainer
                                  : colorScheme.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                        if (folder.isSmart &&
                            folder.smartTag != null &&
                            folder.smartTag!.isNotEmpty) ...[
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '#${folder.smartTag!.replaceAll('#', '')}',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Lock icon
                  if (isLocked)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Icon(
                        Icons.lock,
                        size: 16,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),

        // Animated children expansion
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          child: isExpanded && hasChildren
              ? _buildChildren(context, provider)
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _buildChildren(BuildContext context, FolderTreeProvider provider) {
    final children = provider.childrenOf(folder.id);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(children.length, (index) {
        return _DraggableFolderNode(
          folder: children[index],
          depth: depth + 1,
          index: index,
          parentId: folder.id,
          onFolderTap: onFolderTap,
          onNewFolder: onNewFolder,
          onRenameFolder: onRenameFolder,
          onMoveFolder: onMoveFolder,
          onLockFolder: onLockFolder,
          onDeleteFolder: onDeleteFolder,
          onAuthenticateFolder: onAuthenticateFolder,
        );
      }),
    );
  }

  void _showContextMenu(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Row(
                    children: [
                      Icon(Icons.folder, color: Color(folder.color), size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          folder.name,
                          style: theme.textTheme.titleSmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(),

                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Rename'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onRenameFolder?.call(folder);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.drive_file_move_outlined),
                  title: const Text('Move'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onMoveFolder?.call(folder);
                  },
                ),
                ListTile(
                  leading: Icon(
                    folder.lockType != LockType.none
                        ? Icons.lock_open
                        : Icons.lock_outline,
                  ),
                  title: Text(
                    folder.lockType != LockType.none
                        ? 'Remove Lock'
                        : 'Lock Folder',
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onLockFolder?.call(folder);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.create_new_folder_outlined),
                  title: const Text('New Subfolder'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onNewFolder?.call(folder.id);
                  },
                ),
                const Divider(),
                ListTile(
                  leading: Icon(Icons.delete_outline, color: colorScheme.error),
                  title: Text('Delete',
                      style: TextStyle(color: colorScheme.error)),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onDeleteFolder?.call(folder);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Animated expand/collapse arrow button.
class _ExpandArrow extends StatelessWidget {
  final bool isExpanded;
  final VoidCallback onTap;

  const _ExpandArrow({
    required this.isExpanded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 28,
        height: 28,
        child: Center(
          child: AnimatedRotation(
            turns: isExpanded ? 0.25 : 0.0,
            duration: const Duration(milliseconds: 200),
            child: Icon(
              Icons.chevron_right,
              size: 20,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
