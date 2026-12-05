import 'package:flutter/foundation.dart';

import 'package:kinetic_notes/database/database_helper.dart';
import 'package:kinetic_notes/models/note.dart';
import 'package:kinetic_notes/models/tag.dart';
import 'package:kinetic_notes/utils/string_utils.dart';

/// Provider for managing tags, hierarchical tag namespaces (#project/phase1),
/// and note-tag junction records with SQLite persistence.
class TagProvider extends ChangeNotifier {
  List<Tag> _tags = [];
  final Map<String, List<Tag>> _noteTagsCache = {};
  final Map<String, int> _tagNoteCounts = {};
  bool _isLoading = false;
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

  List<Tag> get tags => List.unmodifiable(_tags);

  bool get isLoading => _isLoading;

  String? get error => _error;

  Map<String, int> get tagNoteCounts => Map.unmodifiable(_tagNoteCounts);

  /// Returns tags for a specific note from cache.
  List<Tag> tagsForNote(String noteId) =>
      List.unmodifiable(_noteTagsCache[noteId] ?? []);

  /// Returns tags grouped by their top-level prefix.
  Map<String, List<Tag>> get tagsByGroup {
    final groups = <String, List<Tag>>{};
    for (final tag in _tags) {
      final prefix = tag.name.contains('/') ? tag.name.split('/').first : 'General';
      groups.putIfAbsent(prefix, () => []).add(tag);
    }
    return groups;
  }

  /// Get a tag by ID, or null if not found.
  Tag? getTagById(String id) {
    try {
      return _tags.firstWhere((t) => t.id == id);
    } catch (_) {
      return null;
    }
  }

  /// Get a tag by name (case-insensitive), or null if not found.
  Tag? getTagByName(String name) {
    try {
      return _tags.firstWhere(
        (t) => t.name.toLowerCase() == name.toLowerCase(),
      );
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Data Loading
  // ---------------------------------------------------------------------------

  /// Load all tags from SQLite.
  Future<void> loadTags() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _tags = await DatabaseHelper.instance.getAllTags();
      await loadTagNoteCounts();
    } catch (e) {
      _error = 'Failed to load tags: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Load tags assigned to a specific note.
  Future<List<Tag>> loadTagsForNote(String noteId) async {
    try {
      final noteTags = await DatabaseHelper.instance.getTagsForNote(noteId);
      _noteTagsCache[noteId] = noteTags;
      notifyListeners();
      return noteTags;
    } catch (e) {
      _error = 'Failed to load tags for note: $e';
      notifyListeners();
      return [];
    }
  }

  /// Load count of notes associated with each tag.
  Future<void> loadTagNoteCounts() async {
    try {
      _tagNoteCounts.clear();
      for (final tag in _tags) {
        final notes = await DatabaseHelper.instance.getNotesForTag(tag.id);
        _tagNoteCounts[tag.id] = notes.length;
      }
      notifyListeners();
    } catch (e) {
      debugPrint('[TagProvider] Error loading tag note counts: $e');
    }
  }

  /// Gets notes that have a specific tag.
  Future<List<Note>> getNotesForTag(String tagId) async {
    try {
      return await DatabaseHelper.instance.getNotesForTag(tagId);
    } catch (e) {
      debugPrint('[TagProvider] Error fetching notes for tag: $e');
      return [];
    }
  }

  // ---------------------------------------------------------------------------
  // Tag Creation & Sync
  // ---------------------------------------------------------------------------

  /// Create a new tag if not already existing.
  Future<Tag> createTag({
    required String name,
    int color = 0xFF4CAF50,
  }) async {
    final cleanName = name.replaceAll('#', '').trim();
    final existing = getTagByName(cleanName);
    if (existing != null) return existing;

    final tag = Tag.create(
      name: cleanName,
      color: color,
    );

    try {
      await DatabaseHelper.instance.insertTag(tag);
      _tags.add(tag);
      _tags.sort((a, b) => a.name.compareTo(b.name));
      notifyListeners();
    } catch (e) {
      _error = 'Failed to create tag: $e';
      notifyListeners();
    }

    return tag;
  }

  /// Synchronize inline hashtags from note text with SQLite.
  /// Automatically creates tags and updates note_tags junction records.
  Future<void> syncTagsFromContent(String noteId, String content) async {
    try {
      final hashtags = StringUtils.extractHashtags(content);
      final currentAssigned = await DatabaseHelper.instance.getTagsForNote(noteId);

      // Add missing tags
      final targetTags = <Tag>[];
      for (final rawTag in hashtags) {
        final tag = await createTag(name: rawTag);
        targetTags.add(tag);
        if (!currentAssigned.any((t) => t.id == tag.id)) {
          await DatabaseHelper.instance.addTagToNote(NoteTag(noteId: noteId, tagId: tag.id));
        }
      }

      // Remove unreferenced tags that were auto-created
      for (final existing in currentAssigned) {
        if (!targetTags.any((t) => t.id == existing.id)) {
          await DatabaseHelper.instance.removeTagFromNote(noteId, existing.id);
        }
      }

      _noteTagsCache[noteId] = targetTags;
      await loadTagNoteCounts();
      notifyListeners();
    } catch (e) {
      debugPrint('[TagProvider] Error syncing tags: $e');
    }
  }

  /// Add a tag to a note.
  Future<void> addTagToNote(String noteId, String tagId) async {
    try {
      await DatabaseHelper.instance.addTagToNote(NoteTag(noteId: noteId, tagId: tagId));
      await loadTagsForNote(noteId);
      await loadTagNoteCounts();
    } catch (e) {
      _error = 'Failed to assign tag: $e';
      notifyListeners();
    }
  }

  /// Remove a tag from a note.
  Future<void> removeTagFromNote(String noteId, String tagId) async {
    try {
      await DatabaseHelper.instance.removeTagFromNote(noteId, tagId);
      await loadTagsForNote(noteId);
      await loadTagNoteCounts();
    } catch (e) {
      _error = 'Failed to remove tag: $e';
      notifyListeners();
    }
  }

  /// Delete a tag entirely.
  Future<void> deleteTag(String tagId) async {
    try {
      await DatabaseHelper.instance.deleteTag(tagId);
      _tags.removeWhere((t) => t.id == tagId);
      _tagNoteCounts.remove(tagId);
      for (final list in _noteTagsCache.values) {
        list.removeWhere((t) => t.id == tagId);
      }
      notifyListeners();
    } catch (e) {
      _error = 'Failed to delete tag: $e';
      notifyListeners();
    }
  }
}
