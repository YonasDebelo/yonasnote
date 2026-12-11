import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:kinetic_notes/database/database_helper.dart';
import 'package:kinetic_notes/models/note.dart';
import 'package:kinetic_notes/models/note_link.dart';
import 'package:kinetic_notes/services/note_content_service.dart';
import 'package:kinetic_notes/utils/string_utils.dart';

/// Prefix used on Quill [Attribute.link] attributes for internal wiki-links.
const String kWikiLinkUriPrefix = 'kinetic-note://';

/// Provider for managing wiki-links (`[[Note Name]]` and `kinetic-note://<id>`)
/// and bidirectional backlinks with SQLite persistence.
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
  // Target Resolution & Sync
  // ---------------------------------------------------------------------------

  /// Extracts unique target note IDs referenced by `kinetic-note://<id>` link
  /// attributes in [content] (Quill Delta JSON).
  static Set<String> extractWikiLinkIds(String content) {
    final ids = <String>{};
    if (content.trim().isEmpty) return ids;
    try {
      final decoded = jsonDecode(content);
      final List<dynamic> ops;
      if (decoded is List) {
        ops = decoded;
      } else if (decoded is Map && decoded.containsKey('ops')) {
        ops = decoded['ops'] as List<dynamic>;
      } else {
        return ids;
      }

      for (final op in ops) {
        if (op is! Map) continue;
        final attrs = op['attributes'];
        if (attrs is! Map) continue;
        final link = attrs['link']?.toString() ?? '';
        if (link.startsWith(kWikiLinkUriPrefix)) {
          final id = link.substring(kWikiLinkUriPrefix.length).trim();
          if (id.isNotEmpty) {
            ids.add(id);
          }
        }
      }
    } catch (_) {
      // Plain text content has no Delta link attributes.
    }
    return ids;
  }

  /// Resolves a tapped wiki-link to its target [Note] without relying on
  /// unreliable title-only guessing when an ID or relationship exists.
  ///
  /// Priority:
  /// 1. Stable `kinetic-note://<id>` URI -> exact lookup by [Note.id].
  /// 2. Existing persisted `note_links` outgoing relationship for [sourceNoteId]
  ///    matching [linkTitle].
  /// 3. Unique exact title match in [allNotes] (excluding [sourceNoteId]) for
  ///    newly typed `[[Title]]` links not yet persisted.
  Future<Note?> resolveWikiLinkTarget({
    required String sourceNoteId,
    String? linkUri,
    String? linkTitle,
    required List<Note> allNotes,
  }) async {
    if (linkUri != null && linkUri.startsWith(kWikiLinkUriPrefix)) {
      final targetId =
          linkUri.substring(kWikiLinkUriPrefix.length).trim();
      if (targetId.isEmpty) return null;
      for (final note in allNotes) {
        if (note.id == targetId) return note;
      }
      try {
        return await DatabaseHelper.instance.getNote(targetId);
      } catch (_) {
        return null;
      }
    }

    final normalizedTitle = _stripBrackets(linkTitle ?? '').trim().toLowerCase();
    if (normalizedTitle.isEmpty) return null;

    // Prefer existing persisted note_links relationship from sourceNoteId.
    try {
      final outgoing =
          await DatabaseHelper.instance.getOutgoingLinks(sourceNoteId);
      final linkedMatches = outgoing
          .where((n) => n.title.trim().toLowerCase() == normalizedTitle)
          .toList();
      if (linkedMatches.length == 1) {
        return linkedMatches.first;
      }
      if (linkedMatches.isNotEmpty) {
        return linkedMatches.first;
      }
    } catch (e) {
      debugPrint('[LinkProvider] Error reading outgoing links: $e');
    }

    // Fallback for newly typed [[Title]] not yet flushed to note_links.
    final titleMatches = allNotes
        .where(
          (n) =>
              n.id != sourceNoteId &&
              n.title.trim().toLowerCase() == normalizedTitle,
        )
        .toList();
    if (titleMatches.length == 1) {
      return titleMatches.first;
    }
    return null;
  }

  static String _stripBrackets(String value) {
    final trimmed = value.trim();
    if (trimmed.startsWith('[[') && trimmed.endsWith(']]') && trimmed.length >= 4) {
      return trimmed.substring(2, trimmed.length - 2);
    }
    return trimmed;
  }

  /// Synchronize wiki-links from note content by resolving `kinetic-note://<id>`
  /// link attributes and `[[Note Name]]` patterns, deduplicating relationships
  /// so opening or editing a note never creates duplicate `note_links` rows.
  Future<void> syncLinksFromContent(
    String sourceNoteId,
    String content,
    List<Note> allNotes,
  ) async {
    try {
      final existingRows =
          await DatabaseHelper.instance.getNoteLinksForSource(sourceNoteId);
      final existingByTargetId = <String, NoteLink>{
        for (final row in existingRows) row.targetNoteId: row,
      };

      final notesById = <String, Note>{
        for (final note in allNotes) note.id: note,
      };

      final resolvedTargetIds = <String>{};

      // 1. Collect explicit stable IDs from Delta link attributes.
      for (final targetId in extractWikiLinkIds(content)) {
        if (targetId != sourceNoteId && notesById.containsKey(targetId)) {
          resolvedTargetIds.add(targetId);
        }
      }

      // 2. Collect plain-text [[Title]] wiki-links not already represented by
      // an explicit ID link pointing to a matching title.
      final plainText = NoteContentService.instance.toPlainText(content);
      final linkedNames = StringUtils.extractWikiLinks(plainText);
      for (final rawName in linkedNames) {
        final normalized = rawName.trim().toLowerCase();
        if (normalized.isEmpty) continue;

        final alreadyResolvedById = resolvedTargetIds.any((id) {
          final n = notesById[id];
          return n != null && n.title.trim().toLowerCase() == normalized;
        });
        if (alreadyResolvedById) continue;

        // Prefer an existing persisted relationship whose title matches.
        String? matchedId;
        for (final existingId in existingByTargetId.keys) {
          final existingNote = notesById[existingId];
          if (existingNote != null &&
              existingNote.id != sourceNoteId &&
              existingNote.title.trim().toLowerCase() == normalized) {
            matchedId = existingId;
            break;
          }
        }

        if (matchedId == null) {
          final matches = allNotes
              .where(
                (n) =>
                    n.id != sourceNoteId &&
                    n.title.trim().toLowerCase() == normalized,
              )
              .toList();
          if (matches.isNotEmpty) {
            matchedId = matches.first.id;
          }
        }

        if (matchedId != null) {
          resolvedTargetIds.add(matchedId);
        }
      }

      // Skip DB rewrite if the deduplicated set of targets is unchanged and
      // there were no existing duplicate rows in SQLite.
      final hasDbDuplicates = existingRows.length != existingByTargetId.length;
      final setsMatch = !hasDbDuplicates &&
          existingByTargetId.length == resolvedTargetIds.length &&
          resolvedTargetIds.every(existingByTargetId.containsKey);

      if (setsMatch) {
        _links.removeWhere((l) => l.sourceNoteId == sourceNoteId);
        _links.addAll(existingRows);
        notifyListeners();
        return;
      }

      await DatabaseHelper.instance.deleteOutgoingLinks(sourceNoteId);
      _links.removeWhere((l) => l.sourceNoteId == sourceNoteId);

      for (final targetId in resolvedTargetIds) {
        final link = NoteLink.create(
          sourceNoteId: sourceNoteId,
          targetNoteId: targetId,
        );
        await DatabaseHelper.instance.insertNoteLink(link);
        _links.add(link);
      }

      notifyListeners();
    } catch (e) {
      debugPrint('[LinkProvider] Error syncing wiki links: $e');
    }
  }
}
