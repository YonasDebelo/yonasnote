import 'package:uuid/uuid.dart';

/// Tag model supporting hierarchy via slash notation (e.g. `#project/phase1`).
class Tag {
  final String id;
  final String name;
  final int color;
  final DateTime createdAt;

  const Tag({
    required this.id,
    required this.name,
    this.color = 0xFF66BB6A, // Colors.green.shade400
    required this.createdAt,
  });

  /// Create a new Tag with a generated UUID and timestamp.
  factory Tag.create({
    required String name,
    int color = 0xFF66BB6A,
  }) {
    return Tag(
      id: const Uuid().v4(),
      name: name,
      color: color,
      createdAt: DateTime.now(),
    );
  }

  /// Deserialize from a SQLite row map.
  factory Tag.fromMap(Map<String, dynamic> map) {
    return Tag(
      id: map['id'] as String,
      name: map['name'] as String,
      color: map['color'] as int,
      createdAt: DateTime.parse(map['createdAt'] as String),
    );
  }

  /// Serialize to a SQLite row map.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'color': color,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  /// Create a copy with the given fields replaced.
  Tag copyWith({
    String? id,
    String? name,
    int? color,
    DateTime? createdAt,
  }) {
    return Tag(
      id: id ?? this.id,
      name: name ?? this.name,
      color: color ?? this.color,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  /// Returns the parent path segments.
  ///
  /// For a tag named `project/phase1/task`, returns `['project', 'phase1']`.
  List<String> get parentSegments {
    final parts = name.split('/');
    return parts.length > 1 ? parts.sublist(0, parts.length - 1) : [];
  }

  /// Returns the leaf (last segment) of the tag name.
  ///
  /// For `project/phase1`, returns `phase1`.
  String get leafName {
    final parts = name.split('/');
    return parts.last;
  }

  /// Whether this tag has a parent (contains a `/`).
  bool get isChild => name.contains('/');

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Tag && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Tag(id: $id, name: $name)';
}

/// Junction model linking a [Note] to a [Tag].
class NoteTag {
  final String noteId;
  final String tagId;

  const NoteTag({
    required this.noteId,
    required this.tagId,
  });

  /// Deserialize from a SQLite row map.
  factory NoteTag.fromMap(Map<String, dynamic> map) {
    return NoteTag(
      noteId: map['noteId'] as String,
      tagId: map['tagId'] as String,
    );
  }

  /// Serialize to a SQLite row map.
  Map<String, dynamic> toMap() {
    return {
      'noteId': noteId,
      'tagId': tagId,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NoteTag && noteId == other.noteId && tagId == other.tagId;

  @override
  int get hashCode => Object.hash(noteId, tagId);

  @override
  String toString() => 'NoteTag(noteId: $noteId, tagId: $tagId)';
}
