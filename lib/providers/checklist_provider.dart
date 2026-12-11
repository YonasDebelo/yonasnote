import 'package:flutter/foundation.dart';

import 'package:kinetic_notes/database/database_helper.dart';
import 'package:kinetic_notes/models/checklist_item.dart';

/// Shared controller contract for Progressive Checklist widgets, supporting both
/// SQLite-backed legacy checklists and Quill-embedded checklist groups.
abstract class ChecklistController extends ChangeNotifier {
  List<ChecklistItem> get items;
  int get completedCount;
  int get totalCount;
  double get averagePercentage;
  double get overallCompletion;

  void addItem(String text);
  void removeItem(String itemId);
  void updatePercentage(String itemId, int percentage);
  void updateComment(String itemId, String comment);
  void updateText(String itemId, String text);
  void reorder(int oldIndex, int newIndex);
}

/// Provider that manages Progressive Checklist items with SQLite persistence.
class ChecklistProvider extends ChangeNotifier implements ChecklistController {
  List<ChecklistItem> _items = [];
  String _noteId = '';
  bool _isLoading = false;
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

  @override
  List<ChecklistItem> get items => List.unmodifiable(_items);
  String get noteId => _noteId;
  bool get isLoading => _isLoading;

  /// Number of completed tasks (100%).
  @override
  int get completedCount => _items.where((i) => i.percentage == 100).length;

  /// Total number of tasks.
  @override
  int get totalCount => _items.length;

  /// Average completion percentage across all items.
  @override
  double get averagePercentage {
    if (_items.isEmpty) return 0.0;
    final total = _items.fold<int>(0, (sum, i) => sum + i.percentage);
    return total / _items.length;
  }

  /// Overall completion as a ratio (0.0 to 1.0).
  @override
  double get overallCompletion => averagePercentage / 100.0;

  /// Load checklist items for a note from SQLite.
  Future<void> loadItems(String noteId) async {
    _noteId = noteId;
    _isLoading = true;
    notifyListeners();

    try {
      _items = await DatabaseHelper.instance.getChecklistItems(noteId);
      _items.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    } catch (e) {
      debugPrint('[ChecklistProvider] Error loading items: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Add a new checklist item and persist to SQLite.
  @override
  Future<void> addItem(String text) async {
    if (text.trim().isEmpty) return;
    final item = ChecklistItem.create(
      noteId: _noteId,
      text: text.trim(),
      sortOrder: _items.length,
    );
    _items.add(item);
    notifyListeners();

    try {
      await DatabaseHelper.instance.insertChecklistItem(item);
    } catch (e) {
      debugPrint('[ChecklistProvider] Error inserting item: $e');
    }
  }

  /// Remove an item by ID from SQLite and state.
  @override
  Future<void> removeItem(String itemId) async {
    _items.removeWhere((i) => i.id == itemId);
    _reindex();
    notifyListeners();

    try {
      await DatabaseHelper.instance.deleteChecklistItem(itemId);
      await DatabaseHelper.instance.updateChecklistSortOrders(_items);
    } catch (e) {
      debugPrint('[ChecklistProvider] Error removing item: $e');
    }
  }

  /// Update percentage of an item and persist.
  @override
  Future<void> updatePercentage(String itemId, int percentage) async {
    final index = _items.indexWhere((i) => i.id == itemId);
    if (index == -1) return;
    final updated = _items[index].copyWith(
      percentage: percentage.clamp(0, 100),
      isChecked: percentage >= 100,
      updatedAt: DateTime.now(),
    );
    _items[index] = updated;
    notifyListeners();

    try {
      await DatabaseHelper.instance.updateChecklistItem(updated);
    } catch (e) {
      debugPrint('[ChecklistProvider] Error updating percentage: $e');
    }
  }

  /// Update the comment of an item and persist.
  @override
  Future<void> updateComment(String itemId, String comment) async {
    final index = _items.indexWhere((i) => i.id == itemId);
    if (index == -1) return;
    final updated = _items[index].copyWith(
      comment: comment,
      updatedAt: DateTime.now(),
    );
    _items[index] = updated;
    notifyListeners();

    try {
      await DatabaseHelper.instance.updateChecklistItem(updated);
    } catch (e) {
      debugPrint('[ChecklistProvider] Error updating comment: $e');
    }
  }

  /// Update the text of an item and persist.
  @override
  Future<void> updateText(String itemId, String text) async {
    final index = _items.indexWhere((i) => i.id == itemId);
    if (index == -1) return;
    final updated = _items[index].copyWith(
      text: text,
      updatedAt: DateTime.now(),
    );
    _items[index] = updated;
    notifyListeners();

    try {
      await DatabaseHelper.instance.updateChecklistItem(updated);
    } catch (e) {
      debugPrint('[ChecklistProvider] Error updating text: $e');
    }
  }

  /// Reorder items and persist new sort orders.
  @override
  Future<void> reorder(int oldIndex, int newIndex) async {
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    final item = _items.removeAt(oldIndex);
    _items.insert(newIndex, item);
    _reindex();
    notifyListeners();

    try {
      await DatabaseHelper.instance.updateChecklistSortOrders(_items);
    } catch (e) {
      debugPrint('[ChecklistProvider] Error reordering items: $e');
    }
  }

  void _reindex() {
    for (int i = 0; i < _items.length; i++) {
      _items[i] = _items[i].copyWith(sortOrder: i);
    }
  }
}

/// Controller for a document-positioned Progressive Checklist embed group.
///
/// Stores its state as a [ChecklistGroup] serialized into the note's Quill
/// Delta JSON and notifies [onGroupChanged] whenever items, percentages,
/// comments, order, or overall visibility change.
class EmbeddedChecklistController extends ChangeNotifier
    implements ChecklistController {
  EmbeddedChecklistController({
    required ChecklistGroup initialGroup,
    this.onGroupChanged,
  }) : _group = initialGroup.copyWith(
          items: List<ChecklistItem>.from(initialGroup.items)
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
        );

  ChecklistGroup _group;
  ValueChanged<ChecklistGroup>? onGroupChanged;

  String get id => _group.id;
  String get noteId => _group.noteId;
  String get title => _group.title;
  bool get isVisible => _group.isVisible;

  @override
  List<ChecklistItem> get items => List.unmodifiable(_group.items);

  @override
  int get completedCount =>
      _group.items.where((i) => i.percentage == 100).length;

  @override
  int get totalCount => _group.items.length;

  @override
  double get averagePercentage {
    if (_group.items.isEmpty) return 0.0;
    final total = _group.items.fold<int>(0, (sum, i) => sum + i.percentage);
    return total / _group.items.length;
  }

  @override
  double get overallCompletion => averagePercentage / 100.0;

  ChecklistGroup toGroup() => _group;

  String toJsonString() => _group.toJsonString();

  /// Replaces internal state from an updated Delta embed payload (for example,
  /// after Undo/Redo or Version History restore) without re-triggering sync.
  void syncFromGroup(ChecklistGroup group) {
    final incomingJson = group.toJsonString();
    if (incomingJson == _group.toJsonString()) return;
    _group = group.copyWith(
      items: List<ChecklistItem>.from(group.items)
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
    );
    notifyListeners();
  }

  void setVisibility(bool visible) {
    if (_group.isVisible == visible) return;
    _group = _group.copyWith(isVisible: visible);
    _commitChange();
  }

  void toggleVisibility() {
    setVisibility(!_group.isVisible);
  }

  @override
  void addItem(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final updated = List<ChecklistItem>.from(_group.items)
      ..add(
        ChecklistItem.create(
          noteId: _group.noteId,
          text: trimmed,
          sortOrder: _group.items.length,
        ),
      );
    _group = _group.copyWith(items: updated);
    _commitChange();
  }

  @override
  void removeItem(String itemId) {
    final updated = List<ChecklistItem>.from(_group.items)
      ..removeWhere((i) => i.id == itemId);
    _reindexList(updated);
    _group = _group.copyWith(items: updated);
    _commitChange();
  }

  @override
  void updatePercentage(String itemId, int percentage) {
    final updated = List<ChecklistItem>.from(_group.items);
    final index = updated.indexWhere((i) => i.id == itemId);
    if (index == -1) return;
    final clamped = percentage.clamp(0, 100);
    updated[index] = updated[index].copyWith(
      percentage: clamped,
      isChecked: clamped >= 100,
      updatedAt: DateTime.now(),
    );
    _group = _group.copyWith(items: updated);
    _commitChange();
  }

  @override
  void updateComment(String itemId, String comment) {
    final updated = List<ChecklistItem>.from(_group.items);
    final index = updated.indexWhere((i) => i.id == itemId);
    if (index == -1) return;
    updated[index] = updated[index].copyWith(
      comment: comment,
      updatedAt: DateTime.now(),
    );
    _group = _group.copyWith(items: updated);
    _commitChange();
  }

  @override
  void updateText(String itemId, String text) {
    final updated = List<ChecklistItem>.from(_group.items);
    final index = updated.indexWhere((i) => i.id == itemId);
    if (index == -1) return;
    updated[index] = updated[index].copyWith(
      text: text,
      updatedAt: DateTime.now(),
    );
    _group = _group.copyWith(items: updated);
    _commitChange();
  }

  @override
  void reorder(int oldIndex, int newIndex) {
    final updated = List<ChecklistItem>.from(_group.items);
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    final item = updated.removeAt(oldIndex);
    updated.insert(newIndex, item);
    _reindexList(updated);
    _group = _group.copyWith(items: updated);
    _commitChange();
  }

  void _reindexList(List<ChecklistItem> list) {
    for (int i = 0; i < list.length; i++) {
      list[i] = list[i].copyWith(sortOrder: i);
    }
  }

  void _commitChange() {
    notifyListeners();
    onGroupChanged?.call(_group);
  }
}
