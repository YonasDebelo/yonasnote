import 'package:uuid/uuid.dart';

import 'enums.dart';

/// Note model.
///
/// [content] stores the rich-text document as a flutter_quill Delta JSON string.
class Note {
  final String id;
  final String title;
  final String content;
  final String? folderId;
  final bool isLocked;
  final LockType lockType;
  final String? pinHash;
  final bool isPinned;
  final int color;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Note({
    required this.id,
    required this.title,
    required this.content,
    this.folderId,
    this.isLocked = false,
    this.lockType = LockType.none,
    this.pinHash,
    this.isPinned = false,
    this.color = 0xFFFFFFFF,
    this.sortOrder = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Create a new Note with a generated UUID and timestamps.
  factory Note.create({
    required String title,
    String content = '[{"insert":"\\n"}]',
    String? folderId,
    bool isLocked = false,
    LockType lockType = LockType.none,
    String? pinHash,
    bool isPinned = false,
    int color = 0xFFFFFFFF,
    int sortOrder = 0,
  }) {
    final now = DateTime.now();
    return Note(
      id: const Uuid().v4(),
      title: title,
      content: content,
      folderId: folderId,
      isLocked: isLocked,
      lockType: lockType,
      pinHash: pinHash,
      isPinned: isPinned,
      color: color,
      sortOrder: sortOrder,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Deserialize from a SQLite row map.
  factory Note.fromMap(Map<String, dynamic> map) {
    return Note(
      id: map['id'] as String,
      title: map['title'] as String,
      content: map['content'] as String,
      folderId: map['folderId'] as String?,
      isLocked: (map['isLocked'] as int) == 1,
      lockType: LockType.fromDbString(map['lockType'] as String),
      pinHash: map['pinHash'] as String?,
      isPinned: (map['isPinned'] as int) == 1,
      color: map['color'] as int,
      sortOrder: map['sortOrder'] as int,
      createdAt: DateTime.parse(map['createdAt'] as String),
      updatedAt: DateTime.parse(map['updatedAt'] as String),
    );
  }

  /// Serialize to a SQLite row map.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'content': content,
      'folderId': folderId,
      'isLocked': isLocked ? 1 : 0,
      'lockType': lockType.toDbString(),
      'pinHash': pinHash,
      'isPinned': isPinned ? 1 : 0,
      'color': color,
      'sortOrder': sortOrder,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  static const Object _unset = Object();

  /// Create a copy with the given fields replaced.
  Note copyWith({
    String? id,
    String? title,
    String? content,
    Object? folderId = _unset,
    bool? isLocked,
    LockType? lockType,
    String? Function()? pinHash,
    bool? isPinned,
    int? color,
    int? sortOrder,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Note(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      folderId: identical(folderId, _unset)
          ? this.folderId
          : folderId as String?,
      isLocked: isLocked ?? this.isLocked,
      lockType: lockType ?? this.lockType,
      pinHash: pinHash != null ? pinHash() : this.pinHash,
      isPinned: isPinned ?? this.isPinned,
      color: color ?? this.color,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Note && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Note(id: $id, title: $title, folderId: $folderId)';
}
