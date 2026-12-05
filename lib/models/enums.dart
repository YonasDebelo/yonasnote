/// Lock type for folders and notes.
enum LockType {
  none,
  pin,
  biometric;

  /// Convert to a string for SQLite storage.
  String toDbString() => name;

  /// Parse from a SQLite string value.
  static LockType fromDbString(String value) {
    return LockType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => LockType.none,
    );
  }
}

/// Sort mode for listing folders or notes.
enum SortMode {
  manual,
  alphabetical,
  dateCreated,
  dateModified;

  String toDbString() => name;

  static SortMode fromDbString(String value) {
    return SortMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => SortMode.manual,
    );
  }
}

/// View mode for the note list.
enum ViewMode {
  list,
  grid;

  String toDbString() => name;

  static ViewMode fromDbString(String value) {
    return ViewMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ViewMode.list,
    );
  }
}
