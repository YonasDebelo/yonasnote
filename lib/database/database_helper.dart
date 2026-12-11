import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'database_factory_stub.dart'
    if (dart.library.js_interop) 'database_factory_web.dart';

import '../models/checklist_item.dart';
import '../models/folder.dart';
import '../models/note.dart';
import '../models/note_link.dart';
import '../models/note_version.dart';
import '../models/tag.dart';

/// Singleton SQLite database manager for Kinetic Notes.
///
/// Provides full CRUD for every model, recursive cascade deletes,
/// search, backlinks, version history, and tag management.
class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  static Database? _database;

  /// Returns the singleton [Database], creating it on first access.
  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  static const String _databaseName = 'kinetic_notes.db';

  Future<Database> _initDatabase() async {
    initializeDatabaseFactory();
    final String path;
    if (kIsWeb) {
      path = _databaseName;
    } else {
      final dbPath = await getDatabasesPath();
      path = join(dbPath, _databaseName);
    }

    return openDatabase(
      path,
      version: 2,
      onConfigure: (db) async {
        final needsNotesMigration = await _needsNullableFolderIdMigration(db);
        if (!needsNotesMigration) {
          await db.execute('PRAGMA foreign_keys = ON');
        }
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: _onOpen,
    );
  }

  Future<bool> _needsNullableFolderIdMigration(Database db) async {
    try {
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'notes'",
      );
      if (tables.isEmpty) return false;
      final columns = await db.rawQuery('PRAGMA table_info(notes)');
      for (final col in columns) {
        if (col['name'] == 'folderId') {
          return (col['notnull'] as int?) == 1;
        }
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // Schema & Migrations
  // ---------------------------------------------------------------------------

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      try {
        await db.execute('ALTER TABLE folders ADD COLUMN isSmart INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE folders ADD COLUMN smartTag TEXT');
      } catch (_) {}
    }
  }

  Future<void> _onOpen(Database db) async {
    // Fail-safe migration to ensure smart folder columns exist
    try {
      await db.execute('ALTER TABLE folders ADD COLUMN isSmart INTEGER NOT NULL DEFAULT 0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE folders ADD COLUMN smartTag TEXT');
    } catch (_) {}

    // Fail-safe migration to allow root-level notes (folderId IS NULL)
    // without touching existing folders, notes, or FK-linked tables.
    if (await _needsNullableFolderIdMigration(db)) {
      await db.transaction((txn) async {
        await txn.execute('''
          CREATE TABLE notes_migrated (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            content TEXT NOT NULL,
            folderId TEXT,
            isLocked INTEGER NOT NULL DEFAULT 0,
            lockType TEXT NOT NULL DEFAULT 'none',
            pinHash TEXT,
            isPinned INTEGER NOT NULL DEFAULT 0,
            color INTEGER NOT NULL,
            sortOrder INTEGER NOT NULL DEFAULT 0,
            createdAt TEXT NOT NULL,
            updatedAt TEXT NOT NULL,
            FOREIGN KEY (folderId) REFERENCES folders(id) ON DELETE CASCADE
          )
        ''');
        await txn.execute('''
          INSERT INTO notes_migrated (
            id, title, content, folderId, isLocked, lockType, pinHash,
            isPinned, color, sortOrder, createdAt, updatedAt
          )
          SELECT
            id, title, content, folderId, isLocked, lockType, pinHash,
            isPinned, color, sortOrder, createdAt, updatedAt
          FROM notes
        ''');
        await txn.execute('DROP TABLE notes');
        await txn.execute('ALTER TABLE notes_migrated RENAME TO notes');
        await txn.execute(
          'CREATE INDEX IF NOT EXISTS idx_notes_folderId ON notes(folderId)',
        );
      });
    }

    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();

    // Folders
    batch.execute('''
      CREATE TABLE folders (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        parentId TEXT,
        color INTEGER NOT NULL,
        icon TEXT NOT NULL,
        isLocked INTEGER NOT NULL DEFAULT 0,
        lockType TEXT NOT NULL DEFAULT 'none',
        pinHash TEXT,
        sortOrder INTEGER NOT NULL DEFAULT 0,
        isSmart INTEGER NOT NULL DEFAULT 0,
        smartTag TEXT,
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL,
        FOREIGN KEY (parentId) REFERENCES folders(id) ON DELETE CASCADE
      )
    ''');
    batch.execute(
        'CREATE INDEX idx_folders_parentId ON folders(parentId)');

    // Notes
    batch.execute('''
      CREATE TABLE notes (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        folderId TEXT,
        isLocked INTEGER NOT NULL DEFAULT 0,
        lockType TEXT NOT NULL DEFAULT 'none',
        pinHash TEXT,
        isPinned INTEGER NOT NULL DEFAULT 0,
        color INTEGER NOT NULL,
        sortOrder INTEGER NOT NULL DEFAULT 0,
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL,
        FOREIGN KEY (folderId) REFERENCES folders(id) ON DELETE CASCADE
      )
    ''');
    batch.execute(
        'CREATE INDEX idx_notes_folderId ON notes(folderId)');

    // Tags
    batch.execute('''
      CREATE TABLE tags (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL UNIQUE,
        color INTEGER NOT NULL,
        createdAt TEXT NOT NULL
      )
    ''');

    // Note ↔ Tag junction
    batch.execute('''
      CREATE TABLE note_tags (
        noteId TEXT NOT NULL,
        tagId TEXT NOT NULL,
        PRIMARY KEY (noteId, tagId),
        FOREIGN KEY (noteId) REFERENCES notes(id) ON DELETE CASCADE,
        FOREIGN KEY (tagId) REFERENCES tags(id) ON DELETE CASCADE
      )
    ''');

    // Note links (wiki-links / backlinks)
    batch.execute('''
      CREATE TABLE note_links (
        id TEXT PRIMARY KEY,
        sourceNoteId TEXT NOT NULL,
        targetNoteId TEXT NOT NULL,
        createdAt TEXT NOT NULL,
        FOREIGN KEY (sourceNoteId) REFERENCES notes(id) ON DELETE CASCADE,
        FOREIGN KEY (targetNoteId) REFERENCES notes(id) ON DELETE CASCADE
      )
    ''');
    batch.execute(
        'CREATE INDEX idx_note_links_source ON note_links(sourceNoteId)');
    batch.execute(
        'CREATE INDEX idx_note_links_target ON note_links(targetNoteId)');

    // Note versions (history snapshots)
    batch.execute('''
      CREATE TABLE note_versions (
        id TEXT PRIMARY KEY,
        noteId TEXT NOT NULL,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        versionNumber INTEGER NOT NULL,
        createdAt TEXT NOT NULL,
        FOREIGN KEY (noteId) REFERENCES notes(id) ON DELETE CASCADE
      )
    ''');
    batch.execute(
        'CREATE INDEX idx_note_versions_noteId ON note_versions(noteId)');

    // Checklist items
    batch.execute('''
      CREATE TABLE checklist_items (
        id TEXT PRIMARY KEY,
        noteId TEXT NOT NULL,
        text TEXT NOT NULL,
        isChecked INTEGER NOT NULL DEFAULT 0,
        percentage INTEGER NOT NULL DEFAULT 0,
        comment TEXT NOT NULL DEFAULT '',
        sortOrder INTEGER NOT NULL DEFAULT 0,
        parentId TEXT,
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL,
        FOREIGN KEY (noteId) REFERENCES notes(id) ON DELETE CASCADE,
        FOREIGN KEY (parentId) REFERENCES checklist_items(id) ON DELETE CASCADE
      )
    ''');
    batch.execute(
        'CREATE INDEX idx_checklist_items_noteId ON checklist_items(noteId)');

    await batch.commit(noResult: true);
  }

  // ---------------------------------------------------------------------------
  // Folder CRUD
  // ---------------------------------------------------------------------------

  /// Insert a new folder.
  Future<void> insertFolder(Folder folder) async {
    final db = await database;
    await db.insert('folders', folder.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Update an existing folder.
  Future<void> updateFolder(Folder folder) async {
    final db = await database;
    await db.update('folders', folder.toMap(),
        where: 'id = ?', whereArgs: [folder.id]);
  }

  /// Delete a folder and all its children / notes (cascade via FK).
  Future<void> deleteFolder(String folderId) async {
    final db = await database;
    // The ON DELETE CASCADE foreign key handles recursive child deletion
    // as long as PRAGMA foreign_keys = ON (set in onConfigure).
    await db.delete('folders', where: 'id = ?', whereArgs: [folderId]);
  }

  /// Get a single folder by id.
  Future<Folder?> getFolder(String id) async {
    final db = await database;
    final maps = await db.query('folders', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return Folder.fromMap(maps.first);
  }

  /// Get root-level folders (no parent).
  Future<List<Folder>> getRootFolders() async {
    final db = await database;
    final maps = await db.query('folders',
        where: 'parentId IS NULL', orderBy: 'sortOrder ASC, name ASC');
    return maps.map(Folder.fromMap).toList();
  }

  /// Get direct child folders of [parentId].
  Future<List<Folder>> getChildFolders(String parentId) async {
    final db = await database;
    final maps = await db.query('folders',
        where: 'parentId = ?',
        whereArgs: [parentId],
        orderBy: 'sortOrder ASC, name ASC');
    return maps.map(Folder.fromMap).toList();
  }

  /// Get all folders.
  Future<List<Folder>> getAllFolders() async {
    final db = await database;
    final maps =
        await db.query('folders', orderBy: 'sortOrder ASC, name ASC');
    return maps.map(Folder.fromMap).toList();
  }

  // ---------------------------------------------------------------------------
  // Note CRUD
  // ---------------------------------------------------------------------------

  /// Insert a new note.
  Future<void> insertNote(Note note) async {
    final db = await database;
    await db.insert('notes', note.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Update an existing note.
  Future<void> updateNote(Note note) async {
    final db = await database;
    await db.update('notes', note.toMap(),
        where: 'id = ?', whereArgs: [note.id]);
  }

  /// Delete a note by id.
  Future<void> deleteNote(String noteId) async {
    final db = await database;
    await db.delete('notes', where: 'id = ?', whereArgs: [noteId]);
  }

  /// Get a single note by id.
  Future<Note?> getNote(String id) async {
    final db = await database;
    final maps = await db.query('notes', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return Note.fromMap(maps.first);
  }

  /// Get notes belonging to a folder (or root-level notes when [folderId] is
  /// `null`), pinned first.
  Future<List<Note>> getNotesByFolder(String? folderId) async {
    final db = await database;
    final maps = folderId == null
        ? await db.query('notes',
            where: 'folderId IS NULL',
            orderBy: 'isPinned DESC, sortOrder ASC, updatedAt DESC')
        : await db.query('notes',
            where: 'folderId = ?',
            whereArgs: [folderId],
            orderBy: 'isPinned DESC, sortOrder ASC, updatedAt DESC');
    return maps.map(Note.fromMap).toList();
  }

  /// Get root-level notes whose folderId is null, pinned first.
  Future<List<Note>> getRootNotes() => getNotesByFolder(null);

  /// Full-text search across note title and content.
  Future<List<Note>> searchNotes(String query) async {
    final db = await database;
    final pattern = '%$query%';
    final maps = await db.query('notes',
        where: 'title LIKE ? OR content LIKE ?',
        whereArgs: [pattern, pattern],
        orderBy: 'updatedAt DESC');
    return maps.map(Note.fromMap).toList();
  }

  /// Get all notes.
  Future<List<Note>> getAllNotes() async {
    final db = await database;
    final maps = await db.query('notes',
        orderBy: 'isPinned DESC, updatedAt DESC');
    return maps.map(Note.fromMap).toList();
  }

  // ---------------------------------------------------------------------------
  // Tag CRUD
  // ---------------------------------------------------------------------------

  /// Insert a new tag.
  Future<void> insertTag(Tag tag) async {
    final db = await database;
    await db.insert('tags', tag.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Update an existing tag.
  Future<void> updateTag(Tag tag) async {
    final db = await database;
    await db.update('tags', tag.toMap(),
        where: 'id = ?', whereArgs: [tag.id]);
  }

  /// Delete a tag by id.
  Future<void> deleteTag(String tagId) async {
    final db = await database;
    await db.delete('tags', where: 'id = ?', whereArgs: [tagId]);
  }

  /// Get all tags, sorted alphabetically.
  Future<List<Tag>> getAllTags() async {
    final db = await database;
    final maps = await db.query('tags', orderBy: 'name ASC');
    return maps.map(Tag.fromMap).toList();
  }

  /// Get a single tag by id.
  Future<Tag?> getTag(String id) async {
    final db = await database;
    final maps = await db.query('tags', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return Tag.fromMap(maps.first);
  }

  // ---------------------------------------------------------------------------
  // NoteTag junction
  // ---------------------------------------------------------------------------

  /// Link a tag to a note.
  Future<void> addTagToNote(NoteTag noteTag) async {
    final db = await database;
    await db.insert('note_tags', noteTag.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  /// Remove a tag from a note.
  Future<void> removeTagFromNote(String noteId, String tagId) async {
    final db = await database;
    await db.delete('note_tags',
        where: 'noteId = ? AND tagId = ?', whereArgs: [noteId, tagId]);
  }

  /// Get all tags assigned to a note.
  Future<List<Tag>> getTagsForNote(String noteId) async {
    final db = await database;
    final maps = await db.rawQuery('''
      SELECT t.* FROM tags t
      INNER JOIN note_tags nt ON nt.tagId = t.id
      WHERE nt.noteId = ?
      ORDER BY t.name ASC
    ''', [noteId]);
    return maps.map(Tag.fromMap).toList();
  }

  /// Get all notes that have a given tag.
  Future<List<Note>> getNotesForTag(String tagId) async {
    final db = await database;
    final maps = await db.rawQuery('''
      SELECT n.* FROM notes n
      INNER JOIN note_tags nt ON nt.noteId = n.id
      WHERE nt.tagId = ?
      ORDER BY n.updatedAt DESC
    ''', [tagId]);
    return maps.map(Note.fromMap).toList();
  }

  // ---------------------------------------------------------------------------
  // NoteLink (wiki-links / backlinks)
  // ---------------------------------------------------------------------------

  /// Insert a note link.
  Future<void> insertNoteLink(NoteLink link) async {
    final db = await database;
    await db.insert('note_links', link.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Delete a note link by id.
  Future<void> deleteNoteLink(String id) async {
    final db = await database;
    await db.delete('note_links', where: 'id = ?', whereArgs: [id]);
  }

  /// Delete all outgoing links from a source note.
  Future<void> deleteOutgoingLinks(String sourceNoteId) async {
    final db = await database;
    await db.delete('note_links',
        where: 'sourceNoteId = ?', whereArgs: [sourceNoteId]);
  }

  /// Get all notes that link **to** [noteId] (backlinks / incoming).
  Future<List<Note>> getBacklinks(String noteId) async {
    final db = await database;
    final maps = await db.rawQuery('''
      SELECT DISTINCT n.* FROM notes n
      INNER JOIN note_links nl ON nl.sourceNoteId = n.id
      WHERE nl.targetNoteId = ?
      ORDER BY n.updatedAt DESC
    ''', [noteId]);
    return maps.map(Note.fromMap).toList();
  }

  /// Get all notes that [noteId] links **to** (outgoing / forward links).
  Future<List<Note>> getOutgoingLinks(String noteId) async {
    final db = await database;
    final maps = await db.rawQuery('''
      SELECT DISTINCT n.* FROM notes n
      INNER JOIN note_links nl ON nl.targetNoteId = n.id
      WHERE nl.sourceNoteId = ?
      ORDER BY n.updatedAt DESC
    ''', [noteId]);
    return maps.map(Note.fromMap).toList();
  }

  /// Get raw NoteLink rows for a given source note.
  Future<List<NoteLink>> getNoteLinksForSource(String sourceNoteId) async {
    final db = await database;
    final maps = await db.query('note_links',
        where: 'sourceNoteId = ?', whereArgs: [sourceNoteId]);
    return maps.map(NoteLink.fromMap).toList();
  }

  // ---------------------------------------------------------------------------
  // NoteVersion (history snapshots)
  // ---------------------------------------------------------------------------

  /// Snapshot the current state of a note before editing.
  ///
  /// Automatically assigns the next [versionNumber].
  Future<void> saveNoteVersion(Note note) async {
    final db = await database;

    // Determine next version number
    final result = await db.rawQuery(
      'SELECT MAX(versionNumber) as maxVer FROM note_versions WHERE noteId = ?',
      [note.id],
    );
    final maxVer = (result.first['maxVer'] as int?) ?? 0;

    final version = NoteVersion.create(
      noteId: note.id,
      title: note.title,
      content: note.content,
      versionNumber: maxVer + 1,
    );

    await db.insert('note_versions', version.toMap());
  }

  /// Get all versions of a note, newest first.
  Future<List<NoteVersion>> getNoteVersions(String noteId) async {
    final db = await database;
    final maps = await db.query('note_versions',
        where: 'noteId = ?',
        whereArgs: [noteId],
        orderBy: 'versionNumber DESC');
    return maps.map(NoteVersion.fromMap).toList();
  }

  /// Delete all versions of a note.
  Future<void> deleteNoteVersions(String noteId) async {
    final db = await database;
    await db.delete('note_versions',
        where: 'noteId = ?', whereArgs: [noteId]);
  }

  // ---------------------------------------------------------------------------
  // ChecklistItem CRUD
  // ---------------------------------------------------------------------------

  /// Insert a checklist item.
  Future<void> insertChecklistItem(ChecklistItem item) async {
    final db = await database;
    await db.insert('checklist_items', item.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Update a checklist item.
  Future<void> updateChecklistItem(ChecklistItem item) async {
    final db = await database;
    await db.update('checklist_items', item.toMap(),
        where: 'id = ?', whereArgs: [item.id]);
  }

  /// Delete a checklist item (sub-items cascade via FK).
  Future<void> deleteChecklistItem(String id) async {
    final db = await database;
    await db.delete('checklist_items', where: 'id = ?', whereArgs: [id]);
  }

  /// Get all checklist items for a note, ordered by sortOrder.
  Future<List<ChecklistItem>> getChecklistItems(String noteId) async {
    final db = await database;
    final maps = await db.query('checklist_items',
        where: 'noteId = ?',
        whereArgs: [noteId],
        orderBy: 'sortOrder ASC');
    return maps.map(ChecklistItem.fromMap).toList();
  }

  /// Get only root-level checklist items (no parent).
  Future<List<ChecklistItem>> getRootChecklistItems(String noteId) async {
    final db = await database;
    final maps = await db.query('checklist_items',
        where: 'noteId = ? AND parentId IS NULL',
        whereArgs: [noteId],
        orderBy: 'sortOrder ASC');
    return maps.map(ChecklistItem.fromMap).toList();
  }

  /// Get sub-items of a checklist item.
  Future<List<ChecklistItem>> getSubChecklistItems(String parentId) async {
    final db = await database;
    final maps = await db.query('checklist_items',
        where: 'parentId = ?',
        whereArgs: [parentId],
        orderBy: 'sortOrder ASC');
    return maps.map(ChecklistItem.fromMap).toList();
  }

  // ---------------------------------------------------------------------------
  // Batch / Transaction helpers
  // ---------------------------------------------------------------------------

  /// Run an arbitrary operation inside a transaction.
  Future<T> runTransaction<T>(Future<T> Function(Transaction txn) action) async {
    final db = await database;
    return db.transaction(action);
  }

  /// Batch-insert multiple folders in a single transaction.
  Future<void> insertFoldersBatch(List<Folder> folders) async {
    final db = await database;
    final batch = db.batch();
    for (final folder in folders) {
      batch.insert('folders', folder.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  /// Batch-insert multiple notes in a single transaction.
  Future<void> insertNotesBatch(List<Note> notes) async {
    final db = await database;
    final batch = db.batch();
    for (final note in notes) {
      batch.insert('notes', note.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  /// Batch-update sort orders for checklist items.
  Future<void> updateChecklistSortOrders(
      List<ChecklistItem> items) async {
    final db = await database;
    final batch = db.batch();
    for (final item in items) {
      batch.update(
        'checklist_items',
        {'sortOrder': item.sortOrder, 'updatedAt': item.updatedAt.toIso8601String()},
        where: 'id = ?',
        whereArgs: [item.id],
      );
    }
    await batch.commit(noResult: true);
  }

  // ---------------------------------------------------------------------------
  // Utilities
  // ---------------------------------------------------------------------------

  /// Close the database.
  Future<void> close() async {
    final db = await database;
    await db.close();
    _database = null;
  }

  /// Delete the entire database file. Used for testing / reset.
  Future<void> deleteDatabase_() async {
    initializeDatabaseFactory();
    final String path;
    if (kIsWeb) {
      path = _databaseName;
    } else {
      final dbPath = await getDatabasesPath();
      path = join(dbPath, _databaseName);
    }
    await close();
    await deleteDatabase(path);
  }
}
