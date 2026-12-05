import 'package:uuid/uuid.dart';

/// Immutable version-history snapshot of a note.
///
/// A new [NoteVersion] is created before every edit so the user can
/// browse and restore previous revisions.
class NoteVersion {
  final String id;
  final String noteId;
  final String title;
  final String content;
  final int versionNumber;
  final DateTime createdAt;

  const NoteVersion({
    required this.id,
    required this.noteId,
    required this.title,
    required this.content,
    required this.versionNumber,
    required this.createdAt,
  });

  /// Create a new NoteVersion with a generated UUID and timestamp.
  factory NoteVersion.create({
    required String noteId,
    required String title,
    required String content,
    required int versionNumber,
  }) {
    return NoteVersion(
      id: const Uuid().v4(),
      noteId: noteId,
      title: title,
      content: content,
      versionNumber: versionNumber,
      createdAt: DateTime.now(),
    );
  }

  /// Deserialize from a SQLite row map.
  factory NoteVersion.fromMap(Map<String, dynamic> map) {
    return NoteVersion(
      id: map['id'] as String,
      noteId: map['noteId'] as String,
      title: map['title'] as String,
      content: map['content'] as String,
      versionNumber: map['versionNumber'] as int,
      createdAt: DateTime.parse(map['createdAt'] as String),
    );
  }

  /// Serialize to a SQLite row map.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'noteId': noteId,
      'title': title,
      'content': content,
      'versionNumber': versionNumber,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  /// Create a copy with the given fields replaced.
  NoteVersion copyWith({
    String? id,
    String? noteId,
    String? title,
    String? content,
    int? versionNumber,
    DateTime? createdAt,
  }) {
    return NoteVersion(
      id: id ?? this.id,
      noteId: noteId ?? this.noteId,
      title: title ?? this.title,
      content: content ?? this.content,
      versionNumber: versionNumber ?? this.versionNumber,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is NoteVersion && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() =>
      'NoteVersion(id: $id, noteId: $noteId, v$versionNumber)';
}
