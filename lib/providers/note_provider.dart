import 'package:flutter/foundation.dart';

import 'package:kinetic_notes/database/database_helper.dart';
import 'package:kinetic_notes/models/enums.dart';
import 'package:kinetic_notes/models/folder.dart';
import 'package:kinetic_notes/models/note.dart';
import 'package:kinetic_notes/utils/string_utils.dart';

/// Provider for managing notes state with SQLite persistence,
/// session security unlocking, version history snapshots, and search.
class NoteProvider extends ChangeNotifier {
  List<Note> _notes = [];
  List<Note> _filteredNotes = [];
  bool _isLoading = false;
  String? _error;
  String _searchQuery = '';
  SortMode _sortMode = SortMode.dateModified;
  final Set<String> _selectedNoteIds = {};
  bool _isSelectionMode = false;

  /// IDs of locked notes that have been authenticated in this session.
  final Set<String> _unlockedNoteIds = {};
  bool _isDisposed = false;

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Getters
  // ---------------------------------------------------------------------------

  List<Note> get notes => _searchQuery.isEmpty
      ? List.unmodifiable(_notes)
      : List.unmodifiable(_filteredNotes);

  List<Note> get allNotes => List.unmodifiable(_notes);

  bool get isLoading => _isLoading;

  String? get error => _error;

  String get searchQuery => _searchQuery;

  SortMode get sortMode => _sortMode;

  Set<String> get selectedNoteIds => Set.unmodifiable(_selectedNoteIds);

  bool get isSelectionMode => _isSelectionMode;

  int get selectedCount => _selectedNoteIds.length;

  /// Checks if a note is currently locked and unauthenticated in this session.
  bool isNoteLocked(Note note) {
    if (!note.isLocked) return false;
    return !_unlockedNoteIds.contains(note.id);
  }

  void unlockNote(String noteId) {
    _unlockedNoteIds.add(noteId);
    notifyListeners();
  }

  void lockNote(String noteId) {
    _unlockedNoteIds.remove(noteId);
    notifyListeners();
  }

  /// Returns notes filtered to a specific folder, or root-level notes
  /// (`folderId == null`) when [folderId] is `null`.
  ///
  /// For iPhone-style Smart Folders, automatically gathers all notes matching
  /// the designated hashtag (e.g. #scripture).
  List<Note> notesForFolder(String? folderId, {Folder? folder}) {
    if (folderId == null) {
      return _notes.where((n) => n.folderId == null).toList();
    }
    if (folder != null &&
        folder.isSmart &&
        folder.smartTag != null &&
        folder.smartTag!.trim().isNotEmpty) {
      final cleanTag =
          folder.smartTag!.trim().replaceAll('#', '').toLowerCase();
      final tagWithHash = '#$cleanTag';
      return _notes.where((n) {
        if (n.folderId == folderId) return true;
        final titleLower = n.title.toLowerCase();
        final contentLower = n.content.toLowerCase();
        if (titleLower.contains(tagWithHash) ||
            contentLower.contains(tagWithHash)) {
          return true;
        }
        final hashtags =
            StringUtils.extractHashtags('${n.title} ${n.content}');
        return hashtags.any((h) => h.toLowerCase() == cleanTag);
      }).toList();
    }
    return _notes.where((n) => n.folderId == folderId).toList();
  }

  /// Returns root-level notes (`folderId == null`) sorted by pin & [_sortMode].
  List<Note> get sortedRootNotes => sortedNotesForFolder(null);

  /// Returns pinned notes first, then the rest sorted by [_sortMode].
  List<Note> get sortedNotes {
    final list = List<Note>.from(notes);
    list.sort((a, b) {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      switch (_sortMode) {
        case SortMode.alphabetical:
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        case SortMode.dateCreated:
          return b.createdAt.compareTo(a.createdAt);
        case SortMode.dateModified:
          return b.updatedAt.compareTo(a.updatedAt);
        case SortMode.manual:
          return a.sortOrder.compareTo(b.sortOrder);
      }
    });
    return list;
  }

  /// Returns sorted notes for a specific folder or root when [folderId] is `null`.
  List<Note> sortedNotesForFolder(String? folderId, {Folder? folder}) {
    final list = notesForFolder(folderId, folder: folder);
    list.sort((a, b) {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      switch (_sortMode) {
        case SortMode.alphabetical:
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        case SortMode.dateCreated:
          return b.createdAt.compareTo(a.createdAt);
        case SortMode.dateModified:
          return b.updatedAt.compareTo(a.updatedAt);
        case SortMode.manual:
          return a.sortOrder.compareTo(b.sortOrder);
      }
    });
    return list;
  }

  /// Get a note by ID, or null if not found.
  Note? getNoteById(String id) {
    try {
      return _notes.firstWhere((n) => n.id == id);
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Data Loading
  // ---------------------------------------------------------------------------

  /// Load all notes from the SQLite database.
  Future<void> loadNotes() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _notes = await DatabaseHelper.instance.getAllNotes();
      _applyFilter();
    } catch (e) {
      _error = 'Failed to load notes: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Load notes for a specific folder (or root notes when [folderId] is `null`)
  /// from the SQLite database.
  Future<void> loadNotesForFolder(String? folderId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final folderNotes =
          await DatabaseHelper.instance.getNotesByFolder(folderId);
      // Merge into _notes list
      _notes.removeWhere((n) => n.folderId == folderId);
      _notes.addAll(folderNotes);
      _applyFilter();
    } catch (e) {
      _error = 'Failed to load folder notes: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // CRUD Operations
  // ---------------------------------------------------------------------------

  /// Create a new note and persist it to SQLite.
  Future<Note> createNote({
    required String title,
    String content = '[{"insert":"\\n"}]',
    String? folderId,
    int color = 0xFFFFFFFF,
  }) async {
    final note = Note.create(
      title: title.isEmpty ? 'Untitled Note' : title,
      content: content,
      folderId: folderId,
      color: color,
    );

    try {
      await DatabaseHelper.instance.insertNote(note);
      _notes.insert(0, note);
      _applyFilter();
      notifyListeners();
    } catch (e) {
      _error = 'Failed to create note: $e';
      notifyListeners();
    }

    return note;
  }

  /// Update an existing note, snapshotting version history first.
  Future<void> updateNote(Note note, {bool snapshotVersion = false}) async {
    try {
      if (snapshotVersion) {
        final existing = getNoteById(note.id);
        if (existing != null && existing.content != note.content) {
          await DatabaseHelper.instance.saveNoteVersion(existing);
        }
      }

      final updated = note.copyWith(updatedAt: DateTime.now());
      await DatabaseHelper.instance.updateNote(updated);

      final index = _notes.indexWhere((n) => n.id == updated.id);
      if (index != -1) {
        _notes[index] = updated;
        _applyFilter();
        notifyListeners();
      }
    } catch (e) {
      _error = 'Failed to update note: $e';
      notifyListeners();
    }
  }

  /// Delete a note by ID.
  Future<void> deleteNote(String noteId) async {
    try {
      await DatabaseHelper.instance.deleteNote(noteId);
      _notes.removeWhere((n) => n.id == noteId);
      _selectedNoteIds.remove(noteId);
      _unlockedNoteIds.remove(noteId);
      _applyFilter();
      notifyListeners();
    } catch (e) {
      _error = 'Failed to delete note: $e';
      notifyListeners();
    }
  }

  /// Delete multiple notes at once.
  Future<void> deleteNotes(Set<String> noteIds) async {
    try {
      for (final id in noteIds) {
        await DatabaseHelper.instance.deleteNote(id);
        _notes.removeWhere((n) => n.id == id);
      }
      _selectedNoteIds.removeAll(noteIds);
      _applyFilter();
      notifyListeners();
    } catch (e) {
      _error = 'Failed to delete notes: $e';
      notifyListeners();
    }
  }

  /// Toggle pin status for a note.
  Future<void> togglePin(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null) return;
    await updateNote(note.copyWith(isPinned: !note.isPinned));
  }

  /// Move a note to a different folder (or root when [targetFolderId] is `null`).
  Future<void> moveNote(String noteId, String? targetFolderId) async {
    final note = getNoteById(noteId);
    if (note == null) return;
    await updateNote(note.copyWith(folderId: targetFolderId));
  }

  /// Move multiple notes to a folder (or root when [targetFolderId] is `null`).
  Future<void> moveNotes(Set<String> noteIds, String? targetFolderId) async {
    for (final id in noteIds) {
      await moveNote(id, targetFolderId);
    }
  }

  /// Duplicate a note.
  Future<Note?> duplicateNote(String noteId) async {
    final note = getNoteById(noteId);
    if (note == null) return null;
    return createNote(
      title: '${note.title} (Copy)',
      content: note.content,
      folderId: note.folderId,
      color: note.color,
    );
  }

  /// Update note color.
  Future<void> updateNoteColor(String noteId, int color) async {
    final note = getNoteById(noteId);
    if (note == null) return;
    await updateNote(note.copyWith(color: color));
  }

  // ---------------------------------------------------------------------------
  // Search & Filter
  // ---------------------------------------------------------------------------

  void setSearchQuery(String query) {
    _searchQuery = query;
    _applyFilter();
    notifyListeners();
  }

  void clearSearch() {
    _searchQuery = '';
    _filteredNotes = [];
    notifyListeners();
  }

  void setSortMode(SortMode mode) {
    _sortMode = mode;
    notifyListeners();
  }

  void _applyFilter() {
    if (_searchQuery.isEmpty) {
      _filteredNotes = [];
      return;
    }
    final query = _searchQuery.toLowerCase();
    _filteredNotes = _notes.where((note) {
      return note.title.toLowerCase().contains(query) ||
          note.content.toLowerCase().contains(query);
    }).toList();
  }

  // ---------------------------------------------------------------------------
  // Selection
  // ---------------------------------------------------------------------------

  void toggleSelectionMode() {
    _isSelectionMode = !_isSelectionMode;
    if (!_isSelectionMode) {
      _selectedNoteIds.clear();
    }
    notifyListeners();
  }

  void toggleNoteSelection(String noteId) {
    if (_selectedNoteIds.contains(noteId)) {
      _selectedNoteIds.remove(noteId);
    } else {
      _selectedNoteIds.add(noteId);
    }
    if (_selectedNoteIds.isEmpty) {
      _isSelectionMode = false;
    }
    notifyListeners();
  }

  void selectAll() {
    _selectedNoteIds.addAll(_notes.map((n) => n.id));
    notifyListeners();
  }

  void clearSelection() {
    _selectedNoteIds.clear();
    _isSelectionMode = false;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}
