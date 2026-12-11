import 'package:flutter/foundation.dart';

import 'package:kinetic_notes/database/database_helper.dart';
import 'package:kinetic_notes/models/enums.dart';
import 'package:kinetic_notes/models/folder.dart';
import 'package:kinetic_notes/services/auth_service.dart';

/// Provider for managing folder state, hierarchy, and security unlocking.
class FolderProvider extends ChangeNotifier {
  List<Folder> _folders = [];
  Folder? _currentFolder;
  bool _isLoading = false;
  String? _error;

  /// IDs of locked folders that have been unlocked in the current session.
  final Set<String> _unlockedFolderIds = {};

  // ---------------------------------------------------------------------------
  // Getters
  // ---------------------------------------------------------------------------

  List<Folder> get folders => List.unmodifiable(_folders);

  Folder? get currentFolder => _currentFolder;

  bool get isLoading => _isLoading;

  String? get error => _error;

  Set<String> get unlockedFolderIds => Set.unmodifiable(_unlockedFolderIds);

  /// Checks if a folder is currently locked and unauthenticated in this session.
  bool isFolderLocked(Folder folder) {
    if (!folder.isLocked) return false;
    return !_unlockedFolderIds.contains(folder.id);
  }

  /// Checks if [folderId] or any of its ancestor folders is currently locked
  /// and unauthenticated in this session.
  bool isFolderOrAncestorLocked(String? folderId) {
    String? currentId = folderId;
    while (currentId != null) {
      final folder = getFolderById(currentId);
      if (folder == null) break;
      if (isFolderLocked(folder)) return true;
      currentId = folder.parentId;
    }
    return false;
  }

  /// Returns the closest locked ancestor (or the folder itself) for [folderId].
  Folder? findBlockingLockedFolder(String? folderId) {
    String? currentId = folderId;
    while (currentId != null) {
      final folder = getFolderById(currentId);
      if (folder == null) break;
      if (isFolderLocked(folder)) return folder;
      currentId = folder.parentId;
    }
    return null;
  }

  /// Returns top-level folders (no parent).
  List<Folder> get rootFolders =>
      _folders.where((f) => f.parentId == null).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  /// Returns child folders for the given parent ID.
  List<Folder> childrenOf(String parentId) =>
      _folders.where((f) => f.parentId == parentId).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  /// Checks if a folder has any sub-folders.
  bool hasChildren(String folderId) =>
      _folders.any((f) => f.parentId == folderId);

  /// Get a folder by ID, or null if not found.
  Folder? getFolderById(String id) {
    try {
      return _folders.firstWhere((f) => f.id == id);
    } catch (_) {
      return null;
    }
  }

  /// Get the full breadcrumb trail of folders.
  List<Folder> getBreadcrumbs(String? folderId) {
    final trail = <Folder>[];
    String? currentId = folderId;
    while (currentId != null) {
      final folder = getFolderById(currentId);
      if (folder == null) break;
      trail.insert(0, folder);
      currentId = folder.parentId;
    }
    return trail;
  }

  /// Get the full path string (e.g. "Work / Projects / Flutter").
  String getFolderPath(String folderId) {
    return getBreadcrumbs(folderId).map((f) => f.name).join(' / ');
  }

  // ---------------------------------------------------------------------------
  // Session Unlocking
  // ---------------------------------------------------------------------------

  void unlockFolder(String folderId) {
    _unlockedFolderIds.add(folderId);
    notifyListeners();
  }

  void lockFolder(String folderId) {
    _unlockedFolderIds.remove(folderId);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Data Loading
  // ---------------------------------------------------------------------------

  /// Load all folders from the SQLite database.
  Future<void> loadFolders() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _folders = await DatabaseHelper.instance.getAllFolders();
      // If current folder was deleted or updated externally, sync it
      if (_currentFolder != null) {
        _currentFolder = getFolderById(_currentFolder!.id);
      }
    } catch (e) {
      _error = 'Failed to load folders: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Navigation
  // ---------------------------------------------------------------------------

  void setCurrentFolder(Folder? folder) {
    _currentFolder = folder;
    notifyListeners();
  }

  void navigateToFolder(String? folderId) {
    if (folderId == null) {
      _currentFolder = null;
    } else {
      _currentFolder = getFolderById(folderId);
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // CRUD Operations
  // ---------------------------------------------------------------------------

  /// Create a new folder in SQLite and memory.
  Future<Folder> createFolder({
    required String name,
    String? parentId,
    int color = 0xFF3F51B5,
    String icon = 'folder',
    LockType lockType = LockType.none,
    String? lockPin,
    bool isSmart = false,
    String? smartTag,
  }) async {
    final folder = Folder.create(
      name: name,
      parentId: parentId,
      color: color,
      icon: icon,
      isLocked: lockType != LockType.none,
      lockType: lockType,
      pinHash: lockPin != null ? AuthService.instance.hashPin(lockPin) : null,
      sortOrder: _folders.length,
      isSmart: isSmart,
      smartTag: smartTag,
    );

    try {
      await DatabaseHelper.instance.insertFolder(folder);
      _folders.add(folder);
      notifyListeners();
    } catch (e) {
      _error = 'Failed to create folder: $e';
      notifyListeners();
    }

    return folder;
  }

  /// Update an existing folder.
  Future<void> updateFolder(Folder folder) async {
    try {
      final updated = folder.copyWith(updatedAt: DateTime.now());
      await DatabaseHelper.instance.updateFolder(updated);
      final index = _folders.indexWhere((f) => f.id == updated.id);
      if (index != -1) {
        _folders[index] = updated;
        if (_currentFolder?.id == updated.id) {
          _currentFolder = updated;
        }
        notifyListeners();
      }
    } catch (e) {
      _error = 'Failed to update folder: $e';
      notifyListeners();
    }
  }

  /// Delete a folder by ID with cascade deletion.
  Future<void> deleteFolder(String folderId) async {
    try {
      await DatabaseHelper.instance.deleteFolder(folderId);
      // Recursively remove from memory
      _removeRecursively(folderId);
      if (_currentFolder?.id == folderId) {
        _currentFolder = null;
      }
      notifyListeners();
    } catch (e) {
      _error = 'Failed to delete folder: $e';
      notifyListeners();
    }
  }

  void _removeRecursively(String parentId) {
    final children = childrenOf(parentId);
    for (final child in children) {
      _removeRecursively(child.id);
    }
    _folders.removeWhere((f) => f.id == parentId);
    _unlockedFolderIds.remove(parentId);
  }

  /// Clear any error.
  void clearError() {
    _error = null;
    notifyListeners();
  }
}
