import 'package:flutter/foundation.dart';

import 'package:kinetic_notes/database/database_helper.dart';
import 'package:kinetic_notes/models/note.dart';
import 'package:kinetic_notes/models/note_link.dart';
import 'package:kinetic_notes/utils/string_utils.dart';

/// Provider for managing wiki-links (`[[Note Name]]`) and bidirectional
/// backlinks with SQLite persistence.
class LinkProvider extends ChangeNotifier {
  final List<NoteLink> _links = [];
  final bool _isLoading = false;
  String? _error;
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

  List<NoteLink> get links => List.unmodifiable(_links);

  bool get isLoading => _isLoading;

  String? get error => _error;

  /// Returns outgoing links from a note.
  List<NoteLink> outgoingLinks(String noteId) =>
      _links.where((l) => l.sourceNoteId == noteId).toList();

  /// Returns incoming backlinks to a note.
  List<NoteLink> backlinks(String noteId) =>
      _links.where((l) => l.targetNoteId == noteId).toList();

  // ---------------------------------------------------------------------------
  // Data Loading
  // ---------------------------------------------------------------------------

  /// Load outgoing links for a note.
  Future<List<Note>> getOutgoingNotes(String noteId) async {
    try {
      return await DatabaseHelper.instance.getOutgoingLinks(noteId);
    } catch (e) {
      debugPrint('[LinkProvider] Failed to load outgoing notes: $e');
      return [];
    }
  }

  /// Load incoming backlinks for a note.
  Future<List<Note>> getBacklinkNotes(String noteId) async {
    try {
      return await DatabaseHelper.instance.getBacklinks(noteId);
    } catch (e) {
      debugPrint('[LinkProvider] Failed to load backlinks: $e');
      return [];
    }
  }

  // ---------------------------------------------------------------------------
  // Sync
  // ---------------------------------------------------------------------------

  /// Synchronize wiki-links from note content by parsing `[[Note Name]]` patterns.
  /// Resolves note names against existing notes, updates `note_links` in SQLite.
  Future<void> syncLinksFromContent(
    String sourceNoteId,
    String content,
    List<Note> allNotes,
  ) async {
    try {
      final linkedNames = StringUtils.extractWikiLinks(content);

      // Remove existing outgoing links from DB
      await DatabaseHelper.instance.deleteOutgoingLinks(sourceNoteId);
      _links.removeWhere((l) => l.sourceNoteId == sourceNoteId);

      // Add new resolved links
      for (final name in linkedNames) {
        final matches = allNotes.where(
          (n) => n.title.trim().toLowerCase() == name.trim().toLowerCase(),
        );
        if (matches.isNotEmpty) {
          final target = matches.first;
          if (target.id != sourceNoteId) {
            final link = NoteLink.create(
              sourceNoteId: sourceNoteId,
              targetNoteId: target.id,
            );
            await DatabaseHelper.instance.insertNoteLink(link);
            _links.add(link);
          }
        }
      }

      notifyListeners();
    } catch (e) {
      debugPrint('[LinkProvider] Error syncing wiki links: $e');
    }
  }
}
