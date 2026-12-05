import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import 'enums.dart';

/// Folder model supporting infinite nesting via [parentId] and iPhone-style Smart Folders.
///
/// A folder with a `null` [parentId] lives at the root level.
class Folder {
  final String id;
  final String name;
  final String? parentId;
  final int color;
  final String icon;
  final bool isLocked;
  final LockType lockType;
  final String? pinHash;
  final int sortOrder;
  final bool isSmart;
  final String? smartTag;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Folder({
    required this.id,
    required this.name,
    this.parentId,
    this.color = 0xFF42A5F5,
    this.icon = 'folder',
    this.isLocked = false,
    this.lockType = LockType.none,
    this.pinHash,
    this.sortOrder = 0,
    this.isSmart = false,
    this.smartTag,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Create a new Folder with a generated UUID and timestamps.
  factory Folder.create({
    required String name,
    String? parentId,
    int color = 0xFF42A5F5,
    String icon = 'folder',
    bool isLocked = false,
    LockType lockType = LockType.none,
    String? pinHash,
    int sortOrder = 0,
    bool isSmart = false,
    String? smartTag,
  }) {
    final now = DateTime.now();
    return Folder(
      id: const Uuid().v4(),
      name: name,
      parentId: parentId,
      color: color,
      icon: icon,
      isLocked: isLocked,
      lockType: lockType,
      pinHash: pinHash,
      sortOrder: sortOrder,
      isSmart: isSmart,
      smartTag: smartTag,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Deserialize from a SQLite row map.
  factory Folder.fromMap(Map<String, dynamic> map) {
    return Folder(
      id: map['id'] as String,
      name: map['name'] as String,
      parentId: map['parentId'] as String?,
      color: map['color'] as int,
      icon: map['icon'] as String,
      isLocked: (map['isLocked'] as int) == 1,
      lockType: LockType.fromDbString(map['lockType'] as String),
      pinHash: map['pinHash'] as String?,
      sortOrder: map['sortOrder'] as int,
      isSmart: (map['isSmart'] as int?) == 1,
      smartTag: map['smartTag'] as String?,
      createdAt: DateTime.parse(map['createdAt'] as String),
      updatedAt: DateTime.parse(map['updatedAt'] as String),
    );
  }

  /// Serialize to a SQLite row map.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'parentId': parentId,
      'color': color,
      'icon': icon,
      'isLocked': isLocked ? 1 : 0,
      'lockType': lockType.toDbString(),
      'pinHash': pinHash,
      'sortOrder': sortOrder,
      'isSmart': isSmart ? 1 : 0,
      'smartTag': smartTag,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  /// Create a copy with the given fields replaced.
  ///
  /// Nullable fields use a `Function()?` pattern so callers can
  /// explicitly set them to `null`:
  /// ```dart
  /// folder.copyWith(parentId: () => null)
  /// ```
  Folder copyWith({
    String? id,
    String? name,
    String? Function()? parentId,
    int? color,
    String? icon,
    bool? isLocked,
    LockType? lockType,
    String? Function()? pinHash,
    int? sortOrder,
    bool? isSmart,
    String? Function()? smartTag,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Folder(
      id: id ?? this.id,
      name: name ?? this.name,
      parentId: parentId != null ? parentId() : this.parentId,
      color: color ?? this.color,
      icon: icon ?? this.icon,
      isLocked: isLocked ?? this.isLocked,
      lockType: lockType ?? this.lockType,
      pinHash: pinHash != null ? pinHash() : this.pinHash,
      sortOrder: sortOrder ?? this.sortOrder,
      isSmart: isSmart ?? this.isSmart,
      smartTag: smartTag != null ? smartTag() : this.smartTag,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Resolves the corresponding Material [IconData] for a folder icon name.
  static IconData getIconData(String name, {bool isOpen = false}) {
    switch (name) {
      case 'church':
        return Icons.church;
      case 'terminal':
        return Icons.terminal;
      case 'folder_special':
        return Icons.folder_special;
      case 'work':
        return Icons.work_outline;
      case 'school':
        return Icons.school_outlined;
      case 'code':
        return Icons.code;
      case 'book':
        return Icons.menu_book_outlined;
      case 'lock':
        return Icons.lock_outline;
      case 'star':
        return Icons.star_border;
      case 'favorite':
        return Icons.favorite_border;
      case 'label':
        return Icons.label_outline;
      case 'home':
        return Icons.home_outlined;
      case 'business':
        return Icons.business_center_outlined;
      case 'folder':
      default:
        return isOpen ? Icons.folder_open : Icons.folder_outlined;
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Folder && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() =>
      'Folder(id: $id, name: $name, parentId: $parentId, isSmart: $isSmart, smartTag: $smartTag)';
}
