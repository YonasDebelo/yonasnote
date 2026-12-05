import 'dart:convert';

import 'package:uuid/uuid.dart';

/// Progressive checklist item model.
///
/// Supports sub-tasks via [parentId] and partial completion via [percentage].
/// The [comment] field stores the inline dropdown comment text.
class ChecklistItem {
  final String id;
  final String noteId;
  final String text;
  final bool isChecked;
  final int percentage;
  final String comment;
  final int sortOrder;
  final String? parentId;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ChecklistItem({
    required this.id,
    required this.noteId,
    required this.text,
    this.isChecked = false,
    this.percentage = 0,
    this.comment = '',
    this.sortOrder = 0,
    this.parentId,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Create a new ChecklistItem with a generated UUID and timestamps.
  factory ChecklistItem.create({
    required String noteId,
    required String text,
    bool isChecked = false,
    int percentage = 0,
    String comment = '',
    int sortOrder = 0,
    String? parentId,
  }) {
    final now = DateTime.now();
    return ChecklistItem(
      id: const Uuid().v4(),
      noteId: noteId,
      text: text,
      isChecked: isChecked,
      percentage: percentage,
      comment: comment,
      sortOrder: sortOrder,
      parentId: parentId,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Deserialize from a SQLite row map.
  factory ChecklistItem.fromMap(Map<String, dynamic> map) {
    return ChecklistItem(
      id: map['id'] as String,
      noteId: map['noteId'] as String,
      text: map['text'] as String,
      isChecked: (map['isChecked'] as int) == 1,
      percentage: map['percentage'] as int,
      comment: map['comment'] as String,
      sortOrder: map['sortOrder'] as int,
      parentId: map['parentId'] as String?,
      createdAt: DateTime.parse(map['createdAt'] as String),
      updatedAt: DateTime.parse(map['updatedAt'] as String),
    );
  }

  /// Serialize to a SQLite row map.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'noteId': noteId,
      'text': text,
      'isChecked': isChecked ? 1 : 0,
      'percentage': percentage,
      'comment': comment,
      'sortOrder': sortOrder,
      'parentId': parentId,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  /// Deserialize from a Quill Delta embed JSON map.
  factory ChecklistItem.fromJson(Map<String, dynamic> json) {
    final rawChecked = json['isChecked'];
    final bool checked;
    if (rawChecked is bool) {
      checked = rawChecked;
    } else if (rawChecked is num) {
      checked = rawChecked.toInt() == 1;
    } else {
      checked = false;
    }

    final rawPct = (json['percentage'] as num?)?.toInt() ?? (checked ? 100 : 0);
    final now = DateTime.now();

    return ChecklistItem(
      id: (json['id'] as String?) ?? const Uuid().v4(),
      noteId: (json['noteId'] as String?) ?? '',
      text: (json['text'] as String?) ?? '',
      isChecked: checked || rawPct >= 100,
      percentage: rawPct.clamp(0, 100),
      comment: (json['comment'] as String?) ?? '',
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
      parentId: json['parentId'] as String?,
      createdAt: json['createdAt'] is String
          ? DateTime.tryParse(json['createdAt'] as String) ?? now
          : now,
      updatedAt: json['updatedAt'] is String
          ? DateTime.tryParse(json['updatedAt'] as String) ?? now
          : now,
    );
  }

  /// Serialize to a JSON-encodable map for Quill Delta embed storage.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'noteId': noteId,
      'text': text,
      'isChecked': isChecked,
      'percentage': percentage,
      'comment': comment,
      'sortOrder': sortOrder,
      'parentId': parentId,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  /// Create a copy with the given fields replaced.
  ChecklistItem copyWith({
    String? id,
    String? noteId,
    String? text,
    bool? isChecked,
    int? percentage,
    String? comment,
    int? sortOrder,
    String? Function()? parentId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ChecklistItem(
      id: id ?? this.id,
      noteId: noteId ?? this.noteId,
      text: text ?? this.text,
      isChecked: isChecked ?? this.isChecked,
      percentage: percentage ?? this.percentage,
      comment: comment ?? this.comment,
      sortOrder: sortOrder ?? this.sortOrder,
      parentId: parentId != null ? parentId() : this.parentId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Whether this item is a sub-task (has a parent).
  bool get isSubTask => parentId != null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ChecklistItem && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() =>
      'ChecklistItem(id: $id, text: $text, checked: $isChecked, '
      'percentage: $percentage%)';
}

/// A bordered Progressive Checklist group embedded in a note's Quill Delta.
class ChecklistGroup {
  final String id;
  final String noteId;
  final String title;
  final bool isVisible;
  final List<ChecklistItem> items;

  const ChecklistGroup({
    required this.id,
    this.noteId = '',
    this.title = 'Progressive Checklist',
    this.isVisible = true,
    this.items = const [],
  });

  factory ChecklistGroup.create({
    String noteId = '',
    String title = 'Progressive Checklist',
    bool isVisible = true,
    List<ChecklistItem> items = const [],
  }) {
    return ChecklistGroup(
      id: const Uuid().v4(),
      noteId: noteId,
      title: title,
      isVisible: isVisible,
      items: List<ChecklistItem>.from(items),
    );
  }

  factory ChecklistGroup.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final parsedItems = <ChecklistItem>[];
    if (rawItems is List) {
      for (final entry in rawItems) {
        if (entry is Map<String, dynamic>) {
          parsedItems.add(ChecklistItem.fromJson(entry));
        } else if (entry is Map) {
          parsedItems.add(
            ChecklistItem.fromJson(Map<String, dynamic>.from(entry)),
          );
        }
      }
    }
    parsedItems.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    return ChecklistGroup(
      id: (json['id'] as String?) ?? const Uuid().v4(),
      noteId: (json['noteId'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'Progressive Checklist',
      isVisible: (json['isVisible'] as bool?) ?? true,
      items: parsedItems,
    );
  }

  factory ChecklistGroup.fromJsonString(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return ChecklistGroup.fromJson(decoded);
      }
      if (decoded is Map) {
        return ChecklistGroup.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return ChecklistGroup.create();
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'noteId': noteId,
      'title': title,
      'isVisible': isVisible,
      'items': items.map((e) => e.toJson()).toList(),
    };
  }

  String toJsonString() => jsonEncode(toJson());

  ChecklistGroup copyWith({
    String? id,
    String? noteId,
    String? title,
    bool? isVisible,
    List<ChecklistItem>? items,
  }) {
    return ChecklistGroup(
      id: id ?? this.id,
      noteId: noteId ?? this.noteId,
      title: title ?? this.title,
      isVisible: isVisible ?? this.isVisible,
      items: items ?? this.items,
    );
  }
}
