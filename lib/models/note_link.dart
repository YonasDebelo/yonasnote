import 'package:uuid/uuid.dart';

/// Wiki-link model for `[[Note Name]]` backlinks.
///
/// Tracks a directed link from [sourceNoteId] → [targetNoteId].
class NoteLink {
  final String id;
  final String sourceNoteId;
  final String targetNoteId;
  final DateTime createdAt;

  const NoteLink({
    required this.id,
    required this.sourceNoteId,
    required this.targetNoteId,
    required this.createdAt,
  });

  /// Create a new NoteLink with a generated UUID and timestamp.
  factory NoteLink.create({
    required String sourceNoteId,
    required String targetNoteId,
  }) {
    return NoteLink(
      id: const Uuid().v4(),
      sourceNoteId: sourceNoteId,
      targetNoteId: targetNoteId,
      createdAt: DateTime.now(),
    );
  }

  /// Deserialize from a SQLite row map.
  factory NoteLink.fromMap(Map<String, dynamic> map) {
    return NoteLink(
      id: map['id'] as String,
      sourceNoteId: map['sourceNoteId'] as String,
      targetNoteId: map['targetNoteId'] as String,
      createdAt: DateTime.parse(map['createdAt'] as String),
    );
  }

  /// Serialize to a SQLite row map.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'sourceNoteId': sourceNoteId,
      'targetNoteId': targetNoteId,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  /// Create a copy with the given fields replaced.
  NoteLink copyWith({
    String? id,
    String? sourceNoteId,
    String? targetNoteId,
    DateTime? createdAt,
  }) {
    return NoteLink(
      id: id ?? this.id,
      sourceNoteId: sourceNoteId ?? this.sourceNoteId,
      targetNoteId: targetNoteId ?? this.targetNoteId,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is NoteLink && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() =>
      'NoteLink(id: $id, source: $sourceNoteId, target: $targetNoteId)';
}
