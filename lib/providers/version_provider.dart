import 'package:flutter/foundation.dart';

import 'package:kinetic_notes/database/database_helper.dart';
import 'package:kinetic_notes/models/note_version.dart';

/// Provider for managing note version history snapshots in SQLite.
class VersionProvider extends ChangeNotifier {
  List<NoteVersion> _versions = [];
  bool _isLoading = false;
  String? _error;

  // ---------------------------------------------------------------------------
  // Getters
  // ---------------------------------------------------------------------------

  List<NoteVersion> get versions => List.unmodifiable(_versions);

  bool get isLoading => _isLoading;

  String? get error => _error;

  /// Returns versions for a specific note, sorted by version number descending.
  List<NoteVersion> versionsForNote(String noteId) {
    final noteVersions = _versions.where((v) => v.noteId == noteId).toList();
    noteVersions.sort((a, b) => b.versionNumber.compareTo(a.versionNumber));
    return noteVersions;
  }

  // ---------------------------------------------------------------------------
  // Data Loading
  // ---------------------------------------------------------------------------

  /// Load all version snapshots for a specific note from SQLite.
  Future<void> loadVersionsForNote(String noteId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _versions = await DatabaseHelper.instance.getNoteVersions(noteId);
    } catch (e) {
      _error = 'Failed to load versions: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Delete all versions for a note.
  Future<void> deleteVersionsForNote(String noteId) async {
    try {
      await DatabaseHelper.instance.deleteNoteVersions(noteId);
      _versions.removeWhere((v) => v.noteId == noteId);
      notifyListeners();
    } catch (e) {
      _error = 'Failed to delete versions: $e';
      notifyListeners();
    }
  }
}
